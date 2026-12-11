import Foundation

enum WeatherServiceError: LocalizedError {
    case invalidURL
    case badResponse(Int)
    case emptyWeatherData
    case locationNotFound

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "请求地址构建失败"
        case .badResponse(let code):
            return "天气服务返回异常状态码（\(code)）"
        case .emptyWeatherData:
            return "返回数据中缺少实况天气信息"
        case .locationNotFound:
            return "无法将当前坐标匹配到对应城市"
        }
    }
}

final class XiaomiWeatherService {
    static let shared = XiaomiWeatherService()

    private let appKey = "weather20151024"
    private let sign = "zUFJoAR2ZVrDy1vF3D07"
    private let userAgent = "Mozilla/5.0 (Linux; Android 14; Xiaomi 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36"

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 15
        cfg.timeoutIntervalForResource = 25
        return URLSession(configuration: cfg)
    }()

    private init() {}

    // MARK: - 1. 获取指定城市全量天气（含分钟级降水、24h、15天、AQI、预警、数据源归属）

    func fetchWeather(for city: SavedCity) async throws -> WeatherDashboard {
        var components = URLComponents(string: "https://weatherapi.market.xiaomi.com/wtr-v3/weather/all")
        components?.queryItems = [
            URLQueryItem(name: "appKey", value: appKey),
            URLQueryItem(name: "sign", value: sign),
            URLQueryItem(name: "isGlobal", value: "false"),
            URLQueryItem(name: "locale", value: "zh_cn"),
            URLQueryItem(name: "latitude", value: String(format: "%.4f", city.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", city.longitude)),
            URLQueryItem(name: "locationKey", value: city.locationKey),
            URLQueryItem(name: "days", value: "15"),
            URLQueryItem(name: "isLocated", value: city.isCurrentLocation ? "true" : "false"),
            URLQueryItem(name: "ts", value: String(Int(Date().timeIntervalSince1970)))
        ]

        guard let url = components?.url else { throw WeatherServiceError.invalidURL }
        let data = try await performGET(url: url)
        let raw = try JSONDecoder().decode(XiaomiWeatherResponse.self, from: data)
        return try buildDashboard(from: raw, city: city)
    }

    // MARK: - 2. 经纬度反查精准区县与 locationKey

    func resolveLocation(latitude: Double, longitude: Double) async throws -> SavedCity {
        var components = URLComponents(string: "https://weatherapi.market.xiaomi.com/wtr-v3/location/city/geo")
        components?.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", longitude)),
            URLQueryItem(name: "locale", value: "zh_cn"),
            URLQueryItem(name: "appKey", value: appKey),
            URLQueryItem(name: "sign", value: sign)
        ]

        guard let url = components?.url else { throw WeatherServiceError.invalidURL }
        let data = try await performGET(url: url)
        let items = try JSONDecoder().decode([XiaomiCityItem].self, from: data)

        guard let first = items.first,
              var city = first.toSavedCity(isCurrentLocation: true) else {
            throw WeatherServiceError.locationNotFound
        }
        // 保留用户实际高精度 GPS 坐标，用于彩云格点级降水与地图雷达定位
        city.latitude = latitude
        city.longitude = longitude
        return city
    }

    // MARK: - 3. 城市关键字实时搜索

    func searchCities(query: String) async throws -> [XiaomiCityItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var components = URLComponents(string: "https://weatherapi.market.xiaomi.com/wtr-v3/location/city/search")
        components?.queryItems = [
            URLQueryItem(name: "name", value: trimmed),
            URLQueryItem(name: "locale", value: "zh_cn"),
            URLQueryItem(name: "appKey", value: appKey),
            URLQueryItem(name: "sign", value: sign)
        ]

        guard let url = components?.url else { throw WeatherServiceError.invalidURL }
        let data = try await performGET(url: url)
        let items = try JSONDecoder().decode([XiaomiCityItem].self, from: data)
        return items.filter { ($0.locationKey ?? $0.key) != nil && $0.latitude?.value != nil && $0.longitude?.value != nil }
    }

    // MARK: - HTTP Helper

    private func performGET(url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw WeatherServiceError.badResponse(http.statusCode)
        }
        return data
    }

    // MARK: - 数据清洗与组装

    private func buildDashboard(from raw: XiaomiWeatherResponse, city: SavedCity) throws -> WeatherDashboard {
        guard let current = raw.current,
              let temp = current.temperature?.value?.value else {
            throw WeatherServiceError.emptyWeatherData
        }

        let now = Date()
        let pubTime = WeatherDateParser.parse(current.pubTime)
        let condition = WeatherConditionInfo.from(code: current.weather?.value)

        // 1. 解析 15 天逐日预报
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
            let tMax = max(tFrom, tTo)
            let tMin = min(tFrom, tTo)

            let sunItem = idx < dailySunList.count ? dailySunList[idx] : nil
            let sunrise = WeatherDateParser.parse(sunItem?.from)
            let sunset = WeatherDateParser.parse(sunItem?.to)
            let dayDate = sunrise ?? cal.date(byAdding: .day, value: idx, to: todayStart) ?? now

            let wItem = idx < dailyWeatherList.count ? dailyWeatherList[idx] : nil
            let dayCond = WeatherConditionInfo.from(code: wItem?.from?.value)
            let nightCond = WeatherConditionInfo.from(code: wItem?.to?.value ?? wItem?.from?.value)

            let precipProb = idx < dailyPrecipList.count ? (dailyPrecipList[idx].value ?? 0) : 0
            let dayAQI = idx < dailyAQIList.count ? dailyAQIList[idx].value : nil
            let wDir = idx < dailyWindDirList.count ? dailyWindDirList[idx].from?.value : nil
            let wSpd = idx < dailyWindSpdList.count ? dailyWindSpdList[idx].from?.value : nil

            dailyPoints.append(DailyPoint(
                id: idx,
                date: dayDate,
                tempMax: tMax,
                tempMin: tMin,
                dayCondition: dayCond,
                nightCondition: nightCond,
                precipProbability: max(0, min(100, precipProb)),
                aqi: dayAQI,
                sunrise: sunrise,
                sunset: sunset,
                windDirection: wDir,
                windSpeed: wSpd
            ))
        }

        let todaySunrise = dailyPoints.first?.sunrise
        let todaySunset = dailyPoints.first?.sunset
        let isNightNow = checkIsNight(date: now, sunrise: todaySunrise, sunset: todaySunset)

        // 2. 解析 24 小时逐小时预报
        let hourlyTempList = raw.forecastHourly?.temperature?.value ?? []
        let hourlyWeatherList = raw.forecastHourly?.weather?.value ?? []
        let hourlyWindList = raw.forecastHourly?.wind?.value ?? []
        let hourlyAQIList = raw.forecastHourly?.aqi?.value ?? []
        let hourlyBaseDate = WeatherDateParser.parse(raw.forecastHourly?.temperature?.pubTime) ?? now

        var hourlyPoints: [HourlyPoint] = []
        for idx in 0..<hourlyTempList.count {
            guard let hTemp = hourlyTempList[idx].value else { continue }
            let windItem = idx < hourlyWindList.count ? hourlyWindList[idx] : nil
            let hDate = WeatherDateParser.parse(windItem?.datetime)
                ?? cal.date(byAdding: .hour, value: idx, to: hourlyBaseDate)
                ?? now

            let hCondCode = idx < hourlyWeatherList.count ? hourlyWeatherList[idx].value : current.weather?.value
            let hCond = WeatherConditionInfo.from(code: hCondCode)
            let hAQI = idx < hourlyAQIList.count ? hourlyAQIList[idx].value : nil

            hourlyPoints.append(HourlyPoint(
                id: idx,
                date: hDate,
                temperature: hTemp,
                condition: hCond,
                windSpeed: windItem?.speed?.value,
                windDirection: windItem?.direction?.value,
                aqi: hAQI,
                isNight: checkIsNight(date: hDate, sunrise: todaySunrise, sunset: todaySunset)
            ))
        }

        // 3. 解析未来 2 小时 120 分钟降水
        let rawMinutes = raw.minutely?.precipitation?.value ?? []
        let minutePoints: [MinutePoint] = rawMinutes.prefix(120).enumerated().map { idx, item in
            MinutePoint(id: idx, intensity: max(0, item.value ?? 0))
        }
        let hasRain2h = minutePoints.contains { $0.intensity > 0.03 }
        let minDesc = raw.minutely?.precipitation?.description
            ?? raw.minutely?.probability?.probabilityDescV2
            ?? raw.minutely?.probability?.probabilityDesc

        // 4. 生活指数
        let indicesMap: [String: String] = Dictionary(
            uniqueKeysWithValues: (raw.indices?.indices ?? []).compactMap { item in
                guard let key = item.type, let val = item.value?.value else { return nil }
                return (key, val)
            }
        )

        // 5. 数据源归属提取（展示聚合透明性）
        let sourceNames = extractSourceNames(brandInfo: raw.brandInfo, sourceMaps: raw.sourceMaps, aqiSource: raw.aqi?.src)

        return WeatherDashboard(
            city: city,
            fetchedAt: now,
            pubTime: pubTime,
            temperature: temp,
            feelsLike: current.feelsLike?.value?.value,
            humidity: current.humidity?.value?.value.map { Int($0.rounded()) },
            pressure: current.pressure?.value?.value.map { Int($0.rounded()) },
            uvIndex: current.uvIndex?.value,
            visibilityKm: current.visibility?.value?.value,
            windSpeed: current.wind?.speed?.value?.value,
            windDirection: current.wind?.direction?.value?.value,
            condition: condition,
            isNight: isNightNow,
            todayMax: dailyPoints.first?.tempMax,
            todayMin: dailyPoints.first?.tempMin,
            todaySunrise: todaySunrise,
            todaySunset: todaySunset,
            yesterdayMax: raw.yesterday?.tempMax?.value,
            yesterdayMin: raw.yesterday?.tempMin?.value,
            minutelyDescription: minDesc,
            minutelyDistanceKm: raw.minutely?.precipitation?.kmNum?.value,
            minutelyPoints: minutePoints,
            hasRainInNext2Hours: hasRain2h,
            hourly: hourlyPoints,
            daily: dailyPoints,
            aqi: raw.aqi?.aqi?.value,
            aqiSuggest: raw.aqi?.suggest,
            aqiSource: raw.aqi?.src,
            pm25: raw.aqi?.pm25?.value,
            pm10: raw.aqi?.pm10?.value,
            o3: raw.aqi?.o3?.value,
            no2: raw.aqi?.no2?.value,
            so2: raw.aqi?.so2?.value,
            co: raw.aqi?.co?.value,
            alerts: (raw.alerts ?? []).filter { ($0.title?.isEmpty == false) || ($0.detail?.isEmpty == false) },
            carWashLevel: mapCarWash(indicesMap["carWash"]),
            sportsLevel: mapSports(indicesMap["sports"]),
            sourceNames: sourceNames
        )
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

    private func mapCarWash(_ raw: String?) -> String? {
        guard let raw, let n = Int(raw) else { return nil }
        switch n {
        case 0, 1: return "适宜洗车"
        case 2: return "较适宜"
        case 3: return "较不适宜"
        default: return "不宜洗车"
        }
    }

    private func mapSports(_ raw: String?) -> String? {
        guard let raw, let n = Int(raw) else { return nil }
        switch n {
        case 0, 1: return "适宜运动"
        case 2: return "较适宜"
        default: return "室内运动"
        }
    }

    private func extractSourceNames(brandInfo: XiaomiBrandInfo?, sourceMaps: XiaomiSourceMaps?, aqiSource: String?) -> [String] {
        var names: [String] = []
        if let brands = brandInfo?.brands {
            for b in brands {
                if let zh = b.names?["zh_CN"], !zh.isEmpty, !names.contains(zh) {
                    names.append(zh)
                }
            }
        }
        let allValues = [sourceMaps?.current, sourceMaps?.hourly, sourceMaps?.daily]
            .compactMap { $0?.values }
            .flatMap { $0 }
            .joined(separator: " ")
            .lowercased()

        if allValues.contains("caiyun") && !names.contains("彩云天气") {
            names.append("彩云天气")
        }
        if allValues.contains("moji") && !names.contains("墨迹天气") {
            names.append("墨迹天气")
        }
        if let aqiSource, !aqiSource.isEmpty, !names.contains(aqiSource) {
            names.append(aqiSource)
        }
        return names.isEmpty ? ["小米天气聚合源"] : names
    }
}
