import Foundation

/// 统一天气数据聚合引擎：按数据源偏好并发拉取彩云（公里级街道格点）与小米聚合源，并精确追踪每项数据的来源
final class WeatherAggregatorService {
    static let shared = WeatherAggregatorService()

    private let caiyun = CaiyunWeatherService.shared
    private let xiaomi = XiaomiWeatherService.shared

    private init() {}

    func fetchDashboard(for city: SavedCity, mode: DataSourceMode, customCaiyunToken: String = "") async throws -> WeatherDashboard {
        switch mode {
        case .caiyunOnly:
            let cy = try await caiyun.fetchWeather(latitude: city.latitude, longitude: city.longitude, customToken: customCaiyunToken)
            return try buildCaiyunPrimaryDashboard(city: city, caiyun: cy, xiaomi: nil)

        case .xiaomiOnly:
            let mi = try await xiaomi.fetchRawWeather(for: city)
            return try buildXiaomiOnlyDashboard(city: city, raw: mi)

        case .caiyunFirst:
            async let cyTask: CaiyunFetchResult? = try? await caiyun.fetchWeather(latitude: city.latitude, longitude: city.longitude, customToken: customCaiyunToken)
            async let miTask: XiaomiWeatherResponse? = try? await xiaomi.fetchRawWeather(for: city)
            let (cyRes, miRes) = await (cyTask, miTask)

            if let cyRes {
                return try buildCaiyunPrimaryDashboard(city: city, caiyun: cyRes, xiaomi: miRes)
            }
            if let miRes {
                return try buildXiaomiOnlyDashboard(city: city, raw: miRes)
            }
            // 两路都失败时抛出真实主源错误
            let cyRetry = try await caiyun.fetchWeather(latitude: city.latitude, longitude: city.longitude, customToken: customCaiyunToken)
            return try buildCaiyunPrimaryDashboard(city: city, caiyun: cyRetry, xiaomi: nil)
        }
    }

    // MARK: - 彩云为主（公里级街道格点，与彩云 H5 一致）+ 小米补充

    private func buildCaiyunPrimaryDashboard(
        city: SavedCity,
        caiyun fetchResult: CaiyunFetchResult,
        xiaomi mi: XiaomiWeatherResponse?
    ) throws -> WeatherDashboard {
        let cyResp = fetchResult.response
        let channel = fetchResult.channel
        let channelDesc = channel == .caiyunV26 ? "彩云 v2.6 公里级格点" : "彩云 H5 公里级格点"
        let coordText = city.coordinateLabel

        guard let result = cyResp.result,
              let rt = result.realtime,
              let temp = rt.temperature?.value else {
            throw WeatherServiceError.emptyWeatherData
        }

        let now = Date()
        let pubTime: Date? = cyResp.serverTime?.value.map { Date(timeIntervalSince1970: TimeInterval($0)) } ?? now
        let condition = WeatherConditionInfo.from(caiyunSkycon: rt.skycon)

        // 1. 解析彩云 15 天逐日预报
        let dailyPoints = parseCaiyunDaily(result.daily, fallbackNow: now)
        let todaySunrise = dailyPoints.first?.sunrise
        let todaySunset = dailyPoints.first?.sunset
        let isNightNow: Bool = {
            if let sky = rt.skycon?.uppercased() {
                if sky.hasSuffix("_NIGHT") { return true }
                if sky.hasSuffix("_DAY") { return false }
            }
            return checkIsNight(date: now, sunrise: todaySunrise, sunset: todaySunset)
        }()

        // 2. 解析彩云 72 小时逐小时预报（取前 24 小时展示）
        let hourlyPoints = parseCaiyunHourly(result.hourly, sunrise: todaySunrise, sunset: todaySunset, fallbackNow: now)

        // 3. 解析彩云未来 2 小时 120 分钟降水
        let rawMins = result.minutely?.precipitation2h ?? []
        let minutePoints: [MinutePoint] = rawMins.prefix(120).enumerated().map { idx, val in
            MinutePoint(id: idx, intensity: max(0, val.value ?? 0))
        }
        let hasRain2h = minutePoints.contains { $0.intensity > 0.03 }
        let rainCountdown = computeRainCountdown(points: minutePoints, isSnow: condition.animation == .snow)
        let nearestDistRaw = rt.precipitation?.nearest?.distance?.value
        let nearestDist: Double? = (nearestDistRaw ?? 9999) < 500 ? nearestDistRaw : nil
        let dayPhase = computeDayPhase(date: now, sunrise: todaySunrise, sunset: todaySunset, isNightFallback: isNightNow)

        // 双源对照快照（供用户同屏对比彩云 vs 小米气象局）
        let comparison: SourceComparisonSnapshot? = {
            guard let miCur = mi?.current else { return nil }
            let cyEntry = ProviderComparisonEntry(
                providerLabel: "\(channel.rawValue) (公里级格点)",
                temperature: temp,
                feelsLike: rt.apparentTemperature?.value,
                conditionName: condition.name,
                humidity: rt.humidity?.value.map { Int(($0 * 100.0).rounded()) },
                windSpeed: rt.wind?.speed?.value,
                aqi: rt.airQuality?.aqi?.chn?.value
            )
            let miCond = WeatherConditionInfo.from(code: miCur.weather?.value)
            let miEntry = ProviderComparisonEntry(
                providerLabel: "小米聚合 (区县气象局)",
                temperature: miCur.temperature?.value?.value,
                feelsLike: miCur.feelsLike?.value?.value,
                conditionName: miCond.name,
                humidity: miCur.humidity?.value?.value.map { Int($0.rounded()) },
                windSpeed: miCur.wind?.speed?.value?.value,
                aqi: mi?.aqi?.aqi?.value
            )
            return SourceComparisonSnapshot(caiyun: cyEntry, xiaomi: miEntry)
        }()

        // 4. 空气质量（优先彩云，缺失则回落小米 CNEMC）
        let cyAQ = rt.airQuality
        let aqiChn = cyAQ?.aqi?.chn?.value ?? mi?.aqi?.aqi?.value
        let aqiFromCaiyun = cyAQ?.aqi?.chn?.value != nil
        let aqiUS = cyAQ?.aqi?.usa?.value
        let aqiSuggest = mi?.aqi?.suggest ?? cyAQ?.description?.chn.map { "当前空气质量\($0)" }
        let aqiSourceText = aqiFromCaiyun ? "\(channel.rawValue) · 公里级格点" : (mi?.aqi?.src ?? "中国环境监测总站")

        // 5. 气象预警（合并彩云预警与小米气象局预警，按标题去重）
        var combinedAlerts: [XiaomiAlert] = parseCaiyunAlerts(result.alert?.content)
        var alertProvider: SourceProviderKind = channel
        if let miAlerts = mi?.alerts {
            let existingTitles = Set(combinedAlerts.compactMap { $0.title })
            for var item in miAlerts {
                let valid = (item.title?.isEmpty == false) || (item.detail?.isEmpty == false)
                if valid && !existingTitles.contains(item.title ?? "") {
                    item.sourceLabel = "小米 · 气象局"
                    if combinedAlerts.isEmpty { alertProvider = .cma }
                    combinedAlerts.append(item)
                }
            }
        }

        // 6. 生活指数（优先彩云生活指数，洗车/运动可由小米补齐）
        let dailyLife = result.daily?.lifeIndex
        let carWash = dailyLife?.carWashing?.first?.desc ?? mapCarWash(mi)
        let dressing = dailyLife?.dressing?.first?.desc
        let comfort = rt.lifeIndex?.comfort?.desc ?? dailyLife?.comfort?.first?.desc
        let coldRisk = dailyLife?.coldRisk?.first?.desc
        let sports = mapSports(mi)

        let humidityPct = rt.humidity?.value.map { Int(($0 * 100.0).rounded()) }
        let pressureHpa = rt.pressure?.value.map { Int(($0 / 100.0).rounded()) }
        let cloudPct = rt.cloudrate?.value.map { Int(($0 * 100.0).rounded()) }
        let uvVal = rt.lifeIndex?.ultraviolet?.index?.value ?? mi?.current?.uvIndex?.value
        let uvFromCaiyun = rt.lifeIndex?.ultraviolet?.index?.value != nil
        let uvDesc = rt.lifeIndex?.ultraviolet?.desc

        let yesterdayMax = mi?.yesterday?.tempMax?.value
        let yesterdayMin = mi?.yesterday?.tempMin?.value

        // 7. 构建逐模块 & 逐字段透明归属
        let heroBadge = SourceBadgeInfo(
            provider: channel,
            label: "\(channel.rawValue) · 街道级",
            precision: "公里级格点"
        )
        let minutelyBadge = SourceBadgeInfo(
            provider: channel,
            label: "\(channel.rawValue) · 雷达网格",
            precision: "1km 逐分钟"
        )
        let hourlyBadge = SourceBadgeInfo(
            provider: channel,
            label: "\(channel.rawValue)",
            precision: "公里级格点"
        )
        let dailyBadge = SourceBadgeInfo(
            provider: channel,
            label: "\(channel.rawValue)",
            precision: "公里级格点"
        )
        let aqiBadge = SourceBadgeInfo(
            provider: aqiFromCaiyun ? channel : .cnemc,
            label: aqiFromCaiyun ? "\(channel.rawValue) · 国标" : "环境监测总站",
            precision: aqiFromCaiyun ? "公里级格点" : "国控站点"
        )
        let alertBadge = SourceBadgeInfo(
            provider: alertProvider,
            label: alertProvider == .cma ? "小米 · 气象局" : "\(channel.rawValue) · 预警",
            precision: "官方发布"
        )
        let metricsBadge = SourceBadgeInfo(
            provider: channel,
            label: "\(channel.rawValue)" + (sports != nil ? " + 小米" : ""),
            precision: "公里级格点"
        )

        var fields: [FieldSourceItem] = [
            FieldSourceItem(
                id: "temp",
                fieldName: "实时温度",
                valueSummary: String(format: "%.1f°C", temp),
                provider: channel,
                detail: "\(channelDesc) (\(coordText))"
            ),
            FieldSourceItem(
                id: "apparent",
                fieldName: "体感温度",
                valueSummary: rt.apparentTemperature?.value.map { String(format: "%.1f°C", $0) } ?? "--",
                provider: channel,
                detail: "\(channelDesc) 实况计算"
            ),
            FieldSourceItem(
                id: "skycon",
                fieldName: "天气现象",
                valueSummary: condition.name,
                provider: channel,
                detail: "\(channelDesc) (\(rt.skycon ?? "--"))"
            ),
            FieldSourceItem(
                id: "humidity",
                fieldName: "相对湿度 / 气压",
                valueSummary: "\(humidityPct.map { "\($0)%" } ?? "--") · \(pressureHpa.map { "\($0) hPa" } ?? "--")",
                provider: channel,
                detail: channelDesc
            ),
            FieldSourceItem(
                id: "wind",
                fieldName: "风向 / 风速",
                valueSummary: "\(WindFormatter.directionText(degrees: rt.wind?.direction?.value)) · \(WindFormatter.scaleText(kmh: rt.wind?.speed?.value))",
                provider: channel,
                detail: channelDesc
            ),
            FieldSourceItem(
                id: "uv",
                fieldName: "紫外线指数",
                valueSummary: uvVal.map { "\($0)\(uvDesc.map { " (\($0))" } ?? "")" } ?? "--",
                provider: uvFromCaiyun ? channel : .moji,
                detail: uvFromCaiyun ? channelDesc : "小米聚合 · 墨迹天气"
            ),
            FieldSourceItem(
                id: "minutely",
                fieldName: "未来 2 小时降水",
                valueSummary: "\(minutePoints.count) 分钟逐分格点",
                provider: channel,
                detail: "\(channelDesc) 短临降水引擎"
            ),
            FieldSourceItem(
                id: "hourly",
                fieldName: "逐小时预报",
                valueSummary: "\(hourlyPoints.count) 小时",
                provider: channel,
                detail: channelDesc
            ),
            FieldSourceItem(
                id: "daily",
                fieldName: "15 天逐日预报",
                valueSummary: "\(dailyPoints.count) 天",
                provider: channel,
                detail: channelDesc
            ),
            FieldSourceItem(
                id: "aqi",
                fieldName: "空气质量 (AQI)",
                valueSummary: aqiChn.map { "国标 \($0)" + (aqiUS.map { " / 美标 \($0)" } ?? "") } ?? "--",
                provider: aqiFromCaiyun ? channel : .cnemc,
                detail: aqiFromCaiyun ? "\(channelDesc) 空气质量" : "小米聚合 · \(mi?.aqi?.src ?? "中国环境监测总站")"
            ),
            FieldSourceItem(
                id: "radar",
                fieldName: "地图动态雷达",
                valueSummary: "彩云官方雷达动图",
                provider: channel,
                detail: "彩云天气 wx_share 高清雷达动图（含降雨/空气/台风）"
            )
        ]

        if yesterdayMax != nil {
            fields.append(FieldSourceItem(
                id: "yesterday",
                fieldName: "昨日温差对比",
                valueSummary: "昨高 \(Int((yesterdayMax ?? 0).rounded()))°",
                provider: .xiaomi,
                detail: "小米聚合源补充（彩云未提供昨日实况）"
            ))
        }

        var sourceNames = [channel.rawValue]
        if yesterdayMax != nil || !aqiFromCaiyun || alertProvider == .cma || !uvFromCaiyun {
            sourceNames.append("小米天气(补充)")
        }

        let attribution = DashboardAttribution(
            hero: heroBadge,
            minutely: minutelyBadge,
            hourly: hourlyBadge,
            daily: dailyBadge,
            aqi: aqiBadge,
            alerts: alertBadge,
            metrics: metricsBadge,
            fields: fields,
            summaryText: "主数据源：\(channelDesc)" + (mi != nil ? " · 小米补充昨日/预警" : "")
        )

        return WeatherDashboard(
            city: city,
            fetchedAt: now,
            pubTime: pubTime,
            temperature: temp,
            feelsLike: rt.apparentTemperature?.value,
            humidity: humidityPct,
            pressure: pressureHpa,
            uvIndex: uvVal,
            uvDesc: uvDesc,
            visibilityKm: rt.visibility?.value,
            cloudCoverPct: cloudPct,
            windSpeed: rt.wind?.speed?.value,
            windDirection: rt.wind?.direction?.value,
            condition: condition,
            isNight: isNightNow,
            dayPhase: dayPhase,
            forecastKeypoint: result.forecastKeypoint ?? result.hourly?.description,
            todayMax: dailyPoints.first?.tempMax,
            todayMin: dailyPoints.first?.tempMin,
            todaySunrise: todaySunrise,
            todaySunset: todaySunset,
            yesterdayMax: yesterdayMax,
            yesterdayMin: yesterdayMin,
            minutelyDescription: result.minutely?.description ?? result.forecastKeypoint,
            rainCountdownHeadline: rainCountdown,
            minutelyDistanceKm: nearestDist,
            minutelyPoints: minutePoints,
            hasRainInNext2Hours: hasRain2h,
            hourly: hourlyPoints,
            daily: dailyPoints,
            aqi: aqiChn,
            aqiUS: aqiUS,
            aqiSuggest: aqiSuggest,
            aqiSource: aqiSourceText,
            pm25: cyAQ?.pm25?.value ?? mi?.aqi?.pm25?.value,
            pm10: cyAQ?.pm10?.value ?? mi?.aqi?.pm10?.value,
            o3: cyAQ?.o3?.value ?? mi?.aqi?.o3?.value,
            no2: cyAQ?.no2?.value ?? mi?.aqi?.no2?.value,
            so2: cyAQ?.so2?.value ?? mi?.aqi?.so2?.value,
            co: cyAQ?.co?.value ?? mi?.aqi?.co?.value,
            alerts: combinedAlerts,
            carWashLevel: carWash,
            sportsLevel: sports,
            dressingDesc: dressing,
            comfortDesc: comfort,
            coldRiskDesc: coldRisk,
            sourceNames: sourceNames,
            attribution: attribution,
            comparison: comparison
        )
    }

    // MARK: - 小米聚合源模式（完整解析 sourceMaps 并透明标明气象局/彩云/墨迹归属）

    private func buildXiaomiOnlyDashboard(city: SavedCity, raw: XiaomiWeatherResponse) throws -> WeatherDashboard {
        guard let current = raw.current,
              let temp = current.temperature?.value?.value else {
            throw WeatherServiceError.emptyWeatherData
        }

        let now = Date()
        let pubTime = WeatherDateParser.parse(current.pubTime)
        let condition = WeatherConditionInfo.from(code: current.weather?.value)

        let dailyTempList = raw.forecastDaily?.temperature?.value ?? []
        let dailyWeatherList = raw.forecastDaily?.weather?.value ?? []
        let dailySunList = raw.forecastDaily?.sunRiseSet?.value ?? []
        let dailyPrecipList = raw.forecastDaily?.precipitationProbability?.value ?? []
        let dailyAQIList = raw.forecastDaily?.aqi?.value ?? []
        let dailyWindDirList = raw.forecastDaily?.wind?.direction?.value ?? []
        let dailyWindSpdList = raw.forecastDaily?.wind?.speed?.value ?? []

        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: now)

        var dailyPoints: [DailyPoint] = []
        for idx in 0..<dailyTempList.count {
            let tItem = dailyTempList[idx]
            guard let tFrom = tItem.from?.value, let tTo = tItem.to?.value else { continue }
            let sunItem = idx < dailySunList.count ? dailySunList[idx] : nil
            let sunrise = WeatherDateParser.parse(sunItem?.from)
            let sunset = WeatherDateParser.parse(sunItem?.to)
            let dayDate = sunrise ?? cal.date(byAdding: .day, value: idx, to: todayStart) ?? now
            let wItem = idx < dailyWeatherList.count ? dailyWeatherList[idx] : nil

            dailyPoints.append(DailyPoint(
                id: idx,
                date: dayDate,
                tempMax: max(tFrom, tTo),
                tempMin: min(tFrom, tTo),
                dayCondition: WeatherConditionInfo.from(code: wItem?.from?.value),
                nightCondition: WeatherConditionInfo.from(code: wItem?.to?.value ?? wItem?.from?.value),
                precipProbability: max(0, min(100, idx < dailyPrecipList.count ? (dailyPrecipList[idx].value ?? 0) : 0)),
                aqi: idx < dailyAQIList.count ? dailyAQIList[idx].value : nil,
                sunrise: sunrise,
                sunset: sunset,
                windDirection: idx < dailyWindDirList.count ? dailyWindDirList[idx].from?.value : nil,
                windSpeed: idx < dailyWindSpdList.count ? dailyWindSpdList[idx].from?.value : nil
            ))
        }

        let todaySunrise = dailyPoints.first?.sunrise
        let todaySunset = dailyPoints.first?.sunset
        let isNightNow = checkIsNight(date: now, sunrise: todaySunrise, sunset: todaySunset)

        let hourlyTempList = raw.forecastHourly?.temperature?.value ?? []
        let hourlyWeatherList = raw.forecastHourly?.weather?.value ?? []
        let hourlyWindList = raw.forecastHourly?.wind?.value ?? []
        let hourlyAQIList = raw.forecastHourly?.aqi?.value ?? []
        let hourlyPrecipList = raw.forecastHourly?.precipitationProbability?.value ?? []
        let hourlyBaseDate = WeatherDateParser.parse(raw.forecastHourly?.temperature?.pubTime) ?? now

        let currentHourStart = cal.dateInterval(of: .hour, for: now)?.start ?? now
        var hourlyPoints: [HourlyPoint] = []
        for idx in 0..<hourlyTempList.count {
            guard let hTemp = hourlyTempList[idx].value else { continue }
            let windItem = idx < hourlyWindList.count ? hourlyWindList[idx] : nil
            let hDate = WeatherDateParser.parse(windItem?.datetime)
                ?? cal.date(byAdding: .hour, value: idx, to: hourlyBaseDate)
                ?? now
            if hDate < currentHourStart.addingTimeInterval(-300) { continue }
            let hCondCode = idx < hourlyWeatherList.count ? hourlyWeatherList[idx].value : current.weather?.value

            hourlyPoints.append(HourlyPoint(
                id: hourlyPoints.count,
                date: hDate,
                temperature: hTemp,
                condition: WeatherConditionInfo.from(code: hCondCode),
                precipProbability: idx < hourlyPrecipList.count ? hourlyPrecipList[idx].value : nil,
                windSpeed: windItem?.speed?.value,
                windDirection: windItem?.direction?.value,
                aqi: idx < hourlyAQIList.count ? hourlyAQIList[idx].value : nil,
                isNight: checkIsNight(date: hDate, sunrise: todaySunrise, sunset: todaySunset)
            ))
            if hourlyPoints.count >= 24 { break }
        }

        let rawMinutes = raw.minutely?.precipitation?.value ?? []
        let minutePoints = rawMinutes.prefix(120).enumerated().map { MinutePoint(id: $0.offset, intensity: max(0, $0.element.value ?? 0)) }
        let hasRain2h = minutePoints.contains { $0.intensity > 0.03 }
        let rainCountdown = computeRainCountdown(points: minutePoints, isSnow: condition.animation == .snow)
        let dayPhase = computeDayPhase(date: now, sunrise: todaySunrise, sunset: todaySunset, isNightFallback: isNightNow)
        let minDesc = raw.minutely?.precipitation?.description
            ?? raw.minutely?.probability?.probabilityDescV2
            ?? raw.minutely?.probability?.probabilityDesc

        let curSourceMap = raw.sourceMaps?.current ?? [:]
        let tempProvider = mapXiaomiSource(curSourceMap["temperature"])
        let windProvider = mapXiaomiSource(curSourceMap["windSpeed"])
        let uvProvider = mapXiaomiSource(curSourceMap["uvIndex"])

        let heroBadge = SourceBadgeInfo(provider: tempProvider, label: "小米 · \(tempProvider.rawValue)", precision: "区县站点")
        let minutelyBadge = SourceBadgeInfo(provider: .caiyunV26, label: "小米聚合 · 彩云", precision: "短临降水")
        let hourlyBadge = SourceBadgeInfo(provider: .xiaomi, label: "小米 · 气象局/彩云", precision: "区县混合")
        let dailyBadge = SourceBadgeInfo(provider: .xiaomi, label: "小米 · 气象局/彩云", precision: "区县混合")
        let aqiBadge = SourceBadgeInfo(provider: .cnemc, label: raw.aqi?.src ?? "环境监测总站", precision: "国控站点")
        let alertBadge = SourceBadgeInfo(provider: .cma, label: "小米 · 气象局", precision: "官方发布")
        let metricsBadge = SourceBadgeInfo(provider: .xiaomi, label: "小米聚合", precision: "多源融合")

        let fields: [FieldSourceItem] = [
            FieldSourceItem(id: "temp", fieldName: "实时温度", valueSummary: "\(Int(temp.rounded()))°C", provider: tempProvider, detail: curSourceMap["temperature"] ?? "小米天气聚合"),
            FieldSourceItem(id: "skycon", fieldName: "天气现象", valueSummary: condition.name, provider: tempProvider, detail: curSourceMap["weather"] ?? "小米天气聚合"),
            FieldSourceItem(id: "wind", fieldName: "风向 / 风速", valueSummary: WindFormatter.directionText(degrees: current.wind?.direction?.value?.value), provider: windProvider, detail: curSourceMap["windSpeed"] ?? "小米聚合 · 彩云"),
            FieldSourceItem(id: "uv", fieldName: "紫外线指数", valueSummary: current.uvIndex?.value.map { "\($0)" } ?? "--", provider: uvProvider, detail: curSourceMap["uvIndex"] ?? "小米聚合 · 墨迹"),
            FieldSourceItem(id: "minutely", fieldName: "未来 2 小时降水", valueSummary: "\(minutePoints.count) 分钟", provider: .caiyunV26, detail: "小米服务端聚合的彩云分钟降水"),
            FieldSourceItem(id: "aqi", fieldName: "空气质量 (AQI)", valueSummary: raw.aqi?.aqi?.value.map { "\($0)" } ?? "--", provider: .cnemc, detail: raw.aqi?.src ?? "中国环境监测总站"),
            FieldSourceItem(id: "radar", fieldName: "地图动态雷达", valueSummary: "彩云官方雷达动图", provider: .caiyunV26, detail: "彩云天气 wx_share 高清雷达动图（含降雨/空气/台风）")
        ]

        let attribution = DashboardAttribution(
            hero: heroBadge,
            minutely: minutelyBadge,
            hourly: hourlyBadge,
            daily: dailyBadge,
            aqi: aqiBadge,
            alerts: alertBadge,
            metrics: metricsBadge,
            fields: fields,
            summaryText: "主数据源：小米 wtr-v3 聚合（区县气象局 + 彩云 + 墨迹）"
        )

        let alerts = (raw.alerts ?? []).filter { ($0.title?.isEmpty == false) || ($0.detail?.isEmpty == false) }.map { item -> XiaomiAlert in
            var copy = item
            copy.sourceLabel = "小米 · 气象局"
            return copy
        }

        return WeatherDashboard(
            city: city,
            fetchedAt: now,
            pubTime: pubTime,
            temperature: temp,
            feelsLike: current.feelsLike?.value?.value,
            humidity: current.humidity?.value?.value.map { Int($0.rounded()) },
            pressure: current.pressure?.value?.value.map { Int($0.rounded()) },
            uvIndex: current.uvIndex?.value,
            uvDesc: nil,
            visibilityKm: current.visibility?.value?.value,
            cloudCoverPct: nil,
            windSpeed: current.wind?.speed?.value?.value,
            windDirection: current.wind?.direction?.value?.value,
            condition: condition,
            isNight: isNightNow,
            dayPhase: dayPhase,
            forecastKeypoint: minDesc,
            todayMax: dailyPoints.first?.tempMax,
            todayMin: dailyPoints.first?.tempMin,
            todaySunrise: todaySunrise,
            todaySunset: todaySunset,
            yesterdayMax: raw.yesterday?.tempMax?.value,
            yesterdayMin: raw.yesterday?.tempMin?.value,
            minutelyDescription: minDesc,
            rainCountdownHeadline: rainCountdown,
            minutelyDistanceKm: raw.minutely?.precipitation?.kmNum?.value,
            minutelyPoints: minutePoints,
            hasRainInNext2Hours: hasRain2h,
            hourly: hourlyPoints,
            daily: dailyPoints,
            aqi: raw.aqi?.aqi?.value,
            aqiUS: nil,
            aqiSuggest: raw.aqi?.suggest,
            aqiSource: raw.aqi?.src ?? "中国环境监测总站",
            pm25: raw.aqi?.pm25?.value,
            pm10: raw.aqi?.pm10?.value,
            o3: raw.aqi?.o3?.value,
            no2: raw.aqi?.no2?.value,
            so2: raw.aqi?.so2?.value,
            co: raw.aqi?.co?.value,
            alerts: alerts,
            carWashLevel: mapCarWash(raw),
            sportsLevel: mapSports(raw),
            dressingDesc: nil,
            comfortDesc: nil,
            coldRiskDesc: nil,
            sourceNames: ["小米天气", "气象局", "彩云天气"],
            attribution: attribution,
            comparison: nil
        )
    }

    // MARK: - 彩云解析辅助

    private func parseCaiyunHourly(_ hourly: CaiyunHourly?, sunrise: Date?, sunset: Date?, fallbackNow: Date) -> [HourlyPoint] {
        guard let temps = hourly?.temperature, !temps.isEmpty else { return [] }
        let skycons = hourly?.skycon ?? []
        let winds = hourly?.wind ?? []
        let precips = hourly?.precipitation ?? []
        let aqis = hourly?.airQuality?.aqi ?? []

        let currentHourStart = Calendar.current.dateInterval(of: .hour, for: fallbackNow)?.start ?? fallbackNow
        var result: [HourlyPoint] = []
        for idx in 0..<temps.count {
            guard let tVal = temps[idx].value?.value else { continue }
            let hDate = WeatherDateParser.parse(temps[idx].datetime)
                ?? Calendar.current.date(byAdding: .hour, value: idx, to: fallbackNow)
                ?? fallbackNow
            // 过滤已过期小时，保证 24 小时轴永远从当前小时起步
            if hDate < currentHourStart.addingTimeInterval(-300) { continue }
            let sky = idx < skycons.count ? skycons[idx].value : nil
            let cond = WeatherConditionInfo.from(caiyunSkycon: sky)
            let wind = idx < winds.count ? winds[idx] : nil
            let precipProb = idx < precips.count ? precips[idx].probability?.value : nil
            let aqiVal = idx < aqis.count ? aqis[idx].value?.chn?.value : nil

            let isNight: Bool = {
                if let s = sky?.uppercased() {
                    if s.hasSuffix("_NIGHT") { return true }
                    if s.hasSuffix("_DAY") { return false }
                }
                return checkIsNight(date: hDate, sunrise: sunrise, sunset: sunset)
            }()

            result.append(HourlyPoint(
                id: result.count,
                date: hDate,
                temperature: tVal,
                condition: cond,
                precipProbability: precipProb,
                windSpeed: wind?.speed?.value,
                windDirection: wind?.direction?.value,
                aqi: aqiVal,
                isNight: isNight
            ))
            if result.count >= 24 { break }
        }
        return result
    }

    private func parseCaiyunDaily(_ daily: CaiyunDaily?, fallbackNow: Date) -> [DailyPoint] {
        guard let temps = daily?.temperature, !temps.isEmpty else { return [] }
        let skycons = daily?.skycon ?? []
        let daySkycons = daily?.skycon08h20h ?? []
        let nightSkycons = daily?.skycon20h32h ?? []
        let astros = daily?.astro ?? []
        let precips = daily?.precipitation ?? []
        let winds = daily?.wind ?? []
        let aqis = daily?.airQuality?.aqi ?? []

        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: fallbackNow)

        var result: [DailyPoint] = []
        for idx in 0..<temps.count {
            guard let tMax = temps[idx].max?.value, let tMin = temps[idx].min?.value else { continue }
            let dayDate = WeatherDateParser.parse(temps[idx].date)
                ?? cal.date(byAdding: .day, value: idx, to: todayStart)
                ?? fallbackNow

            let daySky = idx < daySkycons.count ? daySkycons[idx].value : (idx < skycons.count ? skycons[idx].value : nil)
            let nightSky = idx < nightSkycons.count ? nightSkycons[idx].value : daySky
            let astro = idx < astros.count ? astros[idx] : nil
            let sunrise = combineDay(dayDate, hhmm: astro?.sunrise?.time)
            let sunset = combineDay(dayDate, hhmm: astro?.sunset?.time)
            let prob = idx < precips.count ? (precips[idx].probability?.value ?? 0) : 0
            let aqiVal = idx < aqis.count ? (aqis[idx].avg?.chn?.value ?? aqis[idx].max?.chn?.value) : nil
            let wind = idx < winds.count ? winds[idx] : nil

            result.append(DailyPoint(
                id: idx,
                date: dayDate,
                tempMax: max(tMax, tMin),
                tempMin: min(tMax, tMin),
                dayCondition: WeatherConditionInfo.from(caiyunSkycon: daySky),
                nightCondition: WeatherConditionInfo.from(caiyunSkycon: nightSky),
                precipProbability: max(0, min(100, prob)),
                aqi: aqiVal,
                sunrise: sunrise,
                sunset: sunset,
                windDirection: wind?.avg?.direction?.value,
                windSpeed: wind?.max?.speed?.value ?? wind?.avg?.speed?.value
            ))
        }
        return result
    }

    private func parseCaiyunAlerts(_ list: [CaiyunAlertItem]?) -> [XiaomiAlert] {
        guard let list, !list.isEmpty else { return [] }
        return list.compactMap { item in
            guard (item.title?.isEmpty == false) || (item.description?.isEmpty == false) else { return nil }
            let code = item.code ?? ""
            let levelCode = code.count >= 4 ? String(code.suffix(2)) : ""
            let levelText: String
            switch levelCode {
            case "01": levelText = "蓝色"
            case "02": levelText = "黄色"
            case "03": levelText = "橙色"
            case "04": levelText = "红色"
            default: levelText = "黄色"
            }
            let pubStr: String? = item.pubtimestamp?.value.map { ts in
                let d = Date(timeIntervalSince1970: TimeInterval(ts))
                return WeatherDateParser.formatHour(d)
            }
            return XiaomiAlert(
                alertId: FlexibleString(item.alertId ?? UUID().uuidString),
                title: item.title,
                type: nil,
                level: levelText,
                detail: item.description,
                pubTime: pubStr,
                sourceLabel: item.source.map { "彩云 · \($0)" } ?? "彩云天气"
            )
        }
    }

    private func combineDay(_ day: Date, hhmm: String?) -> Date? {
        guard let hhmm, !hhmm.isEmpty else { return nil }
        let parts = hhmm.split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2 else { return nil }
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: day)
        comps.hour = parts[0]
        comps.minute = parts[1]
        return Calendar.current.date(from: comps)
    }

    private func checkIsNight(date: Date, sunrise: Date?, sunset: Date?) -> Bool {
        let cal = Calendar.current
        if let sr = sunrise, let ss = sunset {
            let targetMin = cal.component(.hour, from: date) * 60 + cal.component(.minute, from: date)
            let srMin = cal.component(.hour, from: sr) * 60 + cal.component(.minute, from: sr)
            let ssMin = cal.component(.hour, from: ss) * 60 + cal.component(.minute, from: ss)
            return targetMin < srMin || targetMin >= ssMin
        }
        let hour = cal.component(.hour, from: date)
        return hour < 6 || hour >= 19
    }

    private func computeDayPhase(date: Date, sunrise: Date?, sunset: Date?, isNightFallback: Bool) -> DayPhase {
        let cal = Calendar.current
        let nowMin = cal.component(.hour, from: date) * 60 + cal.component(.minute, from: date)
        if let sr = sunrise, let ss = sunset {
            let srMin = cal.component(.hour, from: sr) * 60 + cal.component(.minute, from: sr)
            let ssMin = cal.component(.hour, from: ss) * 60 + cal.component(.minute, from: ss)
            if abs(nowMin - srMin) <= 45 { return .dawn }
            if abs(nowMin - ssMin) <= 45 { return .dusk }
            return (nowMin < srMin || nowMin > ssMin) ? .night : .day
        }
        if isNightFallback { return .night }
        if nowMin >= 330 && nowMin <= 420 { return .dawn }
        if nowMin >= 1020 && nowMin <= 1110 { return .dusk }
        return .day
    }

    /// 分析 120 分钟降水数组，输出精准“几分钟后开始/几分钟后渐停”倒计时提示
    private func computeRainCountdown(points: [MinutePoint], isSnow: Bool) -> String? {
        let threshold = 0.031
        let wetIndices = points.filter { $0.intensity > threshold }.map(\.id)
        guard let firstWet = wetIndices.first else { return nil }

        let peak = points.map(\.intensity).max() ?? 0
        let noun: String = {
            if isSnow {
                return peak >= 0.35 ? "大雪" : (peak >= 0.15 ? "中雪" : "小雪")
            }
            if peak >= 0.48 { return "暴雨" }
            if peak >= 0.35 { return "大雨" }
            if peak >= 0.25 { return "中雨" }
            return "小雨"
        }()

        if firstWet <= 2 {
            // 正在降水：寻找连续停止点（连续 5 分钟无降水）
            var stopMinute: Int?
            var dryStreak = 0
            for pt in points where pt.id > firstWet {
                if pt.intensity <= threshold {
                    dryStreak += 1
                    if dryStreak >= 5 {
                        stopMinute = max(1, pt.id - dryStreak + 1)
                        break
                    }
                } else {
                    dryStreak = 0
                }
            }
            if let stop = stopMinute {
                return "正在下\(noun)，预计约 \(stop) 分钟后渐停"
            }
            return "正在下\(noun)，未来 2 小时仍将持续"
        } else {
            // 即将开始降水：计算持续时长
            let lastWet = wetIndices.last ?? firstWet
            let duration = max(5, lastWet - firstWet + 1)
            if duration >= 100 {
                return "约 \(firstWet) 分钟后开始\(noun)，并将持续至 2 小时后"
            }
            return "约 \(firstWet) 分钟后开始\(noun)，预计持续约 \(duration) 分钟"
        }
    }

    private func mapXiaomiSource(_ raw: String?) -> SourceProviderKind {
        let lower = (raw ?? "").lowercased()
        if lower.contains("caiyun") { return .caiyunV26 }
        if lower.contains("moji") { return .moji }
        if lower.contains("weather") || lower.contains("cma") { return .cma }
        return .xiaomi
    }

    private func mapCarWash(_ mi: XiaomiWeatherResponse?) -> String? {
        guard let val = mi?.indices?.indices?.first(where: { $0.type == "carWash" })?.value?.value,
              let n = Int(val) else { return nil }
        switch n {
        case 0, 1: return "适宜洗车"
        case 2: return "较适宜"
        case 3: return "较不适宜"
        default: return "不宜洗车"
        }
    }

    private func mapSports(_ mi: XiaomiWeatherResponse?) -> String? {
        guard let val = mi?.indices?.indices?.first(where: { $0.type == "sports" })?.value?.value,
              let n = Int(val) else { return nil }
        switch n {
        case 0, 1: return "适宜运动"
        case 2: return "较适宜"
        default: return "室内运动"
        }
    }
}
