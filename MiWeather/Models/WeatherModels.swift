import Foundation

// MARK: - 城市模型（用于定位与多城市列表）

struct SavedCity: Codable, Identifiable, Hashable {
    let id: String              // 定位城市固定为 "current_location"，普通城市使用 locationKey
    var name: String            // 如 "东城区" / "上海市"
    var affiliation: String     // 如 "北京市, 中国"
    var locationKey: String     // 如 "weathercn:101011600"
    var latitude: Double
    var longitude: Double
    var isCurrentLocation: Bool

    static let defaultBeijing = SavedCity(
        id: "weathercn:101010100",
        name: "北京市",
        affiliation: "中国",
        locationKey: "weathercn:101010100",
        latitude: 39.9042,
        longitude: 116.4074,
        isCurrentLocation: false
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
            isCurrentLocation: isCurrentLocation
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

struct HourlyPoint: Identifiable, Hashable {
    let id: Int
    let date: Date
    let temperature: Double
    let condition: WeatherConditionInfo
    let windSpeed: Double?
    let windDirection: Double?
    let aqi: Int?
    let isNight: Bool
}

struct DailyPoint: Identifiable, Hashable {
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

struct MinutePoint: Identifiable, Hashable {
    let id: Int             // 0...119 分钟偏移
    let intensity: Double   // 彩云降水强度值
}

struct WeatherDashboard {
    let city: SavedCity
    let fetchedAt: Date
    let pubTime: Date?
    let temperature: Double
    let feelsLike: Double?
    let humidity: Int?
    let pressure: Int?
    let uvIndex: Int?
    let visibilityKm: Double?
    let windSpeed: Double?
    let windDirection: Double?
    let condition: WeatherConditionInfo
    let isNight: Bool

    let todayMax: Double?
    let todayMin: Double?
    let todaySunrise: Date?
    let todaySunset: Date?
    let yesterdayMax: Double?
    let yesterdayMin: Double?

    let minutelyDescription: String?
    let minutelyDistanceKm: Double?
    let minutelyPoints: [MinutePoint]
    let hasRainInNext2Hours: Bool

    let hourly: [HourlyPoint]
    let daily: [DailyPoint]

    let aqi: Int?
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
    let sourceNames: [String]
}
