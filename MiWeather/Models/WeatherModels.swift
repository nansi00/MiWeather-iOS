import Foundation
import SwiftUI

// MARK: - 数据源偏好与透明归属模型

enum DataSourceMode: String, Codable, CaseIterable, Identifiable {
    case caiyunFirst = "caiyun_first"
    case caiyunOnly = "caiyun_only"
    case xiaomiOnly = "xiaomi_only"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .caiyunFirst: return "彩云优先（街道级 · 推荐）"
        case .caiyunOnly: return "仅用彩云天气"
        case .xiaomiOnly: return "小米聚合源（区县级）"
        }
    }

    var shortTitle: String {
        switch self {
        case .caiyunFirst: return "彩云优先"
        case .caiyunOnly: return "纯彩云"
        case .xiaomiOnly: return "小米源"
        }
    }

    var description: String {
        switch self {
        case .caiyunFirst:
            return "实况、分钟降水、逐小时、逐日、AQI 全部优先取彩云公里级格点（与彩云 H5 一致），小米补充昨日温差与预警兜底。"
        case .caiyunOnly:
            return "所有模块仅使用彩云天气数据（v2.6 直连 + H5 网关双通道自动切换）。"
        case .xiaomiOnly:
            return "使用小米天气 wtr-v3 服务端聚合源（气象局 + 彩云 + 墨迹）。"
        }
    }
}

enum SourceProviderKind: String, Codable, Hashable {
    case caiyunV26 = "彩云天气"
    case caiyunH5 = "彩云 H5"
    case xiaomi = "小米天气"
    case cma = "气象局"
    case moji = "墨迹天气"
    case cnemc = "环境监测总站"
    case rainViewer = "RainViewer"

    var color: Color {
        switch self {
        case .caiyunV26, .caiyunH5:
            return Color(red: 0.16, green: 0.78, blue: 0.68)
        case .xiaomi:
            return Color(red: 1.0, green: 0.50, blue: 0.16)
        case .cma:
            return Color(red: 0.35, green: 0.65, blue: 1.0)
        case .moji:
            return Color(red: 0.65, green: 0.52, blue: 0.96)
        case .cnemc:
            return Color(red: 0.40, green: 0.80, blue: 0.45)
        case .rainViewer:
            return Color(red: 0.30, green: 0.72, blue: 0.98)
        }
    }
}

struct SourceBadgeInfo: Codable, Hashable {
    let provider: SourceProviderKind
    let label: String           // 例如 "彩云天气 · 街道级" / "小米 · 气象局"
    let precision: String       // 例如 "公里级格点" / "区县站点"
}

struct FieldSourceItem: Codable, Identifiable, Hashable {
    let id: String
    let fieldName: String       // 如 "实时温度"、"未来2小时降水"
    let valueSummary: String    // 如 "-2.2°C"
    let provider: SourceProviderKind
    let detail: String          // 如 "彩云 v2.6 公里级格点 (39.9042, 116.4074)"
}

/// 同屏双源对照快照（彩云公里级 vs 小米区县气象局）
struct ProviderComparisonEntry: Codable, Hashable {
    let providerLabel: String
    let temperature: Double?
    let feelsLike: Double?
    let conditionName: String?
    let humidity: Int?
    let windSpeed: Double?
    let aqi: Int?
}

struct SourceComparisonSnapshot: Codable, Hashable {
    let caiyun: ProviderComparisonEntry
    let xiaomi: ProviderComparisonEntry
}

struct DashboardAttribution: Codable {
    let hero: SourceBadgeInfo
    let minutely: SourceBadgeInfo
    let hourly: SourceBadgeInfo
    let daily: SourceBadgeInfo
    let aqi: SourceBadgeInfo
    let alerts: SourceBadgeInfo
    let metrics: SourceBadgeInfo
    let fields: [FieldSourceItem]
    let summaryText: String
}

// MARK: - 城市 / 街道级地点模型

struct SavedCity: Codable, Identifiable, Hashable {
    let id: String              // 定位地点固定为 "current_location"，手动地点为 locationKey 或经纬度键
    var name: String            // 优先显示街道名/POI名（如 "东华门街道" / "三里屯"），否则区县名
    var affiliation: String     // 行政归属（如 "北京市 · 东城区"）
    var locationKey: String     // 小米 locationKey（如 "weathercn:101011600"，纯地图点可为空）
    var latitude: Double
    var longitude: Double
    var isCurrentLocation: Bool
    var isStreetLevel: Bool?    // true 表示具备街道级精准坐标

    var coordinateLabel: String {
        String(format: "%.4f°N, %.4f°E", latitude, longitude)
    }

    static let defaultBeijing = SavedCity(
        id: "weathercn:101010100",
        name: "北京市",
        affiliation: "中国",
        locationKey: "weathercn:101010100",
        latitude: 39.9042,
        longitude: 116.4074,
        isCurrentLocation: false,
        isStreetLevel: false
    )
}

/// 小米城市搜索 / 经纬度反查 API 返回项
struct XiaomiCityItem: Codable, Identifiable, Hashable {
    var id: String { locationKey ?? key ?? UUID().uuidString }
    let name: String?
    let affiliation: String?
    let key: String?
    let locationKey: String?
    let latitude: FlexibleDouble?
    let longitude: FlexibleDouble?
    let timeZoneShift: FlexibleInt?

    func toSavedCity(isCurrentLocation: Bool = false) -> SavedCity? {
        guard let locKey = locationKey ?? key,
              let lat = latitude?.value,
              let lon = longitude?.value else {
            return nil
        }
        return SavedCity(
            id: isCurrentLocation ? "current_location" : locKey,
            name: name ?? "未知地点",
            affiliation: affiliation ?? "",
            locationKey: locKey,
            latitude: lat,
            longitude: lon,
            isCurrentLocation: isCurrentLocation,
            isStreetLevel: isCurrentLocation
        )
    }
}

// MARK: - 小米 wtr-v3/weather/all 原始响应模型

struct XiaomiWeatherResponse: Codable {
    let current: XiaomiCurrent?
    let forecastHourly: XiaomiForecastHourly?
    let forecastDaily: XiaomiForecastDaily?
    let minutely: XiaomiMinutely?
    let aqi: XiaomiAQI?
    let alerts: [XiaomiAlert]?
    let indices: XiaomiIndicesWrapper?
    let yesterday: XiaomiYesterday?
    let brandInfo: XiaomiBrandInfo?
    let sourceMaps: XiaomiSourceMaps?
    let updateTime: FlexibleInt?
}

struct XiaomiUnitValue: Codable {
    let unit: String?
    let value: FlexibleDouble?
}

struct XiaomiWindCurrent: Codable {
    let direction: XiaomiUnitValue?
    let speed: XiaomiUnitValue?
}

struct XiaomiCurrent: Codable {
    let temperature: XiaomiUnitValue?
    let feelsLike: XiaomiUnitValue?
    let humidity: XiaomiUnitValue?
    let pressure: XiaomiUnitValue?
    let visibility: XiaomiUnitValue?
    let uvIndex: FlexibleInt?
    let weather: FlexibleInt?
    let pubTime: String?
    let wind: XiaomiWindCurrent?
}

struct XiaomiForecastHourly: Codable {
    let desc: String?
    let temperature: XiaomiDoubleSeries?
    let weather: XiaomiIntSeries?
    let wind: XiaomiHourlyWindSeries?
    let aqi: XiaomiIntSeries?
    let precipitationProbability: XiaomiIntSeries?
}

struct XiaomiDoubleSeries: Codable {
    let pubTime: String?
    let value: [FlexibleDouble]?
}

struct XiaomiIntSeries: Codable {
    let pubTime: String?
    let value: [FlexibleInt]?
}

struct XiaomiHourlyWindItem: Codable {
    let datetime: String?
    let direction: FlexibleDouble?
    let speed: FlexibleDouble?
}

struct XiaomiHourlyWindSeries: Codable {
    let value: [XiaomiHourlyWindItem]?
}

struct XiaomiFromToString: Codable {
    let from: String?
    let to: String?
}

struct XiaomiFromToDouble: Codable {
    let from: FlexibleDouble?
    let to: FlexibleDouble?
}

struct XiaomiFromToInt: Codable {
    let from: FlexibleInt?
    let to: FlexibleInt?
}

struct XiaomiDailyTempSeries: Codable {
    let value: [XiaomiFromToDouble]?
}

struct XiaomiDailyWeatherSeries: Codable {
    let value: [XiaomiFromToInt]?
}

struct XiaomiDailySunSeries: Codable {
    let value: [XiaomiFromToString]?
}

struct XiaomiDailyWindSeries: Codable {
    let direction: XiaomiDailyTempSeries?
    let speed: XiaomiDailyTempSeries?
}

struct XiaomiForecastDaily: Codable {
    let temperature: XiaomiDailyTempSeries?
    let weather: XiaomiDailyWeatherSeries?
    let sunRiseSet: XiaomiDailySunSeries?
    let precipitationProbability: XiaomiIntSeries?
    let aqi: XiaomiIntSeries?
    let wind: XiaomiDailyWindSeries?
}

struct XiaomiMinutely: Codable {
    let probability: XiaomiMinutelyProbability?
    let precipitation: XiaomiMinutelyPrecipitation?
}

struct XiaomiMinutelyProbability: Codable {
    let maxProbability: String?
    let probabilityDesc: String?
    let probabilityDescV2: String?
}

struct XiaomiMinutelyPrecipitation: Codable {
    let description: String?
    let headDescription: String?
    let kmNum: FlexibleDouble?
    let isShow: Bool?
    let probability: [FlexibleDouble]?
    let pubTime: String?
    let value: [FlexibleDouble]?
}

struct XiaomiAQI: Codable {
    let aqi: FlexibleInt?
    let pm25: FlexibleDouble?
    let pm10: FlexibleDouble?
    let o3: FlexibleDouble?
    let no2: FlexibleDouble?
    let so2: FlexibleDouble?
    let co: FlexibleDouble?
    let primary: String?
    let suggest: String?
    let src: String?
    let pubTime: String?
}

struct XiaomiAlert: Codable, Identifiable {
    var id: String { alertId?.value ?? (title ?? UUID().uuidString) }
    let alertId: FlexibleString?
    let title: String?
    let type: String?
    let level: String?
    let detail: String?
    let pubTime: String?
    var sourceLabel: String?
}

struct XiaomiIndicesWrapper: Codable {
    let indices: [XiaomiIndexItem]?
}

struct XiaomiIndexItem: Codable, Identifiable {
    var id: String { type ?? UUID().uuidString }
    let type: String?
    let value: FlexibleString?
}

struct XiaomiYesterday: Codable {
    let tempMax: FlexibleDouble?
    let tempMin: FlexibleDouble?
    let aqi: FlexibleInt?
}

struct XiaomiBrandInfo: Codable {
    let brands: [XiaomiBrand]?
}

struct XiaomiBrand: Codable {
    let brandId: String?
    let names: [String: String]?
}

struct XiaomiSourceMaps: Codable {
    let current: [String: String]?
    let daily: [String: String]?
    let hourly: [String: String]?
}

// MARK: - 视图层清洗后的数据看板模型

struct HourlyPoint: Codable, Identifiable, Hashable {
    let id: Int
    let date: Date
    let temperature: Double
    let condition: WeatherConditionInfo
    let precipProbability: Int?
    let windSpeed: Double?
    let windDirection: Double?
    let aqi: Int?
    let isNight: Bool
}

struct DailyPoint: Codable, Identifiable, Hashable {
    let id: Int
    let date: Date
    let tempMax: Double
    let tempMin: Double
    let dayCondition: WeatherConditionInfo
    let nightCondition: WeatherConditionInfo
    let precipProbability: Int
    let aqi: Int?
    let sunrise: Date?
    let sunset: Date?
    let windDirection: Double?
    let windSpeed: Double?
}

struct MinutePoint: Codable, Identifiable, Hashable {
    let id: Int             // 0...119 分钟偏移
    let intensity: Double   // 降水强度值
}

struct WeatherDashboard: Codable {
    let city: SavedCity
    let fetchedAt: Date
    let pubTime: Date?
    let temperature: Double
    let feelsLike: Double?
    let humidity: Int?
    let pressure: Int?
    let uvIndex: Int?
    let uvDesc: String?
    let visibilityKm: Double?
    let cloudCoverPct: Int?
    let windSpeed: Double?
    let windDirection: Double?
    let condition: WeatherConditionInfo
    let isNight: Bool
    let dayPhase: DayPhase

    let forecastKeypoint: String?
    let todayMax: Double?
    let todayMin: Double?
    let todaySunrise: Date?
    let todaySunset: Date?
    let yesterdayMax: Double?
    let yesterdayMin: Double?

    let minutelyDescription: String?
    let rainCountdownHeadline: String?
    let minutelyDistanceKm: Double?
    let minutelyPoints: [MinutePoint]
    let hasRainInNext2Hours: Bool

    let hourly: [HourlyPoint]
    let daily: [DailyPoint]

    let aqi: Int?
    let aqiUS: Int?
    let aqiSuggest: String?
    let aqiSource: String?
    let pm25: Double?
    let pm10: Double?
    let o3: Double?
    let no2: Double?
    let so2: Double?
    let co: Double?

    let alerts: [XiaomiAlert]
    let carWashLevel: String?
    let sportsLevel: String?
    let dressingDesc: String?
    let comfortDesc: String?
    let coldRiskDesc: String?
    let sourceNames: [String]
    let attribution: DashboardAttribution
    let comparison: SourceComparisonSnapshot?
}
