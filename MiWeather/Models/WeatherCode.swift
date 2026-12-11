import SwiftUI

/// 天气动画类型
enum WeatherAnimationKind: String, Codable, Equatable {
    case clearDay
    case clearNight
    case cloudy
    case overcast
    case rainLight
    case rainHeavy
    case thunder
    case snow
    case fogHaze
}

/// 昼夜时段（用于晴天清晨/正午/黄昏/星夜色温平滑过渡）
enum DayPhase: String, Codable, Equatable {
    case dawn
    case day
    case dusk
    case night
}

/// 小米天气 0~49 状态码映射
struct WeatherConditionInfo: Codable, Hashable {
    let code: Int
    let name: String
    let daySymbol: String
    let nightSymbol: String
    let animation: WeatherAnimationKind
    let isPrecipitation: Bool

    func symbol(isNight: Bool) -> String {
        isNight ? nightSymbol : daySymbol
    }

    func backgroundColors(isNight: Bool, phase: DayPhase = .day) -> [Color] {
        if isNight || phase == .night {
            switch animation {
            case .clearDay, .clearNight:
                return [Color(red: 0.06, green: 0.11, blue: 0.25), Color(red: 0.11, green: 0.20, blue: 0.40), Color(red: 0.16, green: 0.27, blue: 0.49)]
            case .cloudy, .overcast:
                return [Color(red: 0.12, green: 0.16, blue: 0.24), Color(red: 0.19, green: 0.24, blue: 0.34), Color(red: 0.25, green: 0.31, blue: 0.42)]
            case .rainLight, .rainHeavy, .thunder:
                return [Color(red: 0.08, green: 0.12, blue: 0.20), Color(red: 0.14, green: 0.20, blue: 0.30), Color(red: 0.18, green: 0.26, blue: 0.36)]
            case .snow:
                return [Color(red: 0.14, green: 0.20, blue: 0.32), Color(red: 0.24, green: 0.32, blue: 0.46), Color(red: 0.34, green: 0.42, blue: 0.56)]
            case .fogHaze:
                return [Color(red: 0.20, green: 0.21, blue: 0.24), Color(red: 0.29, green: 0.30, blue: 0.33), Color(red: 0.36, green: 0.37, blue: 0.40)]
            }
        }

        // 清晨朝霞与黄昏晚霞色温（晴天 / 多云时启用）
        if phase == .dawn && (animation == .clearDay || animation == .cloudy) {
            return [Color(red: 0.20, green: 0.36, blue: 0.66), Color(red: 0.49, green: 0.54, blue: 0.72), Color(red: 0.88, green: 0.65, blue: 0.49)]
        }
        if phase == .dusk && (animation == .clearDay || animation == .cloudy) {
            return [Color(red: 0.18, green: 0.27, blue: 0.55), Color(red: 0.56, green: 0.39, blue: 0.56), Color(red: 0.89, green: 0.51, blue: 0.37)]
        }

        switch animation {
        case .clearDay, .clearNight:
            return [Color(red: 0.13, green: 0.47, blue: 0.87), Color(red: 0.24, green: 0.62, blue: 0.94), Color(red: 0.42, green: 0.76, blue: 0.98)]
        case .cloudy:
            return [Color(red: 0.24, green: 0.50, blue: 0.78), Color(red: 0.39, green: 0.63, blue: 0.85), Color(red: 0.54, green: 0.74, blue: 0.90)]
        case .overcast:
            return [Color(red: 0.33, green: 0.42, blue: 0.53), Color(red: 0.46, green: 0.54, blue: 0.64), Color(red: 0.57, green: 0.64, blue: 0.72)]
        case .rainLight:
            return [Color(red: 0.22, green: 0.34, blue: 0.48), Color(red: 0.31, green: 0.44, blue: 0.58), Color(red: 0.40, green: 0.53, blue: 0.66)]
        case .rainHeavy:
            return [Color(red: 0.16, green: 0.24, blue: 0.36), Color(red: 0.24, green: 0.34, blue: 0.46), Color(red: 0.31, green: 0.42, blue: 0.54)]
        case .thunder:
            return [Color(red: 0.13, green: 0.17, blue: 0.29), Color(red: 0.22, green: 0.26, blue: 0.40), Color(red: 0.30, green: 0.35, blue: 0.48)]
        case .snow:
            return [Color(red: 0.37, green: 0.53, blue: 0.71), Color(red: 0.52, green: 0.66, blue: 0.80), Color(red: 0.67, green: 0.77, blue: 0.87)]
        case .fogHaze:
            return [Color(red: 0.47, green: 0.48, blue: 0.45), Color(red: 0.58, green: 0.59, blue: 0.55), Color(red: 0.68, green: 0.68, blue: 0.64)]
        }
    }

    static func from(code: Int?) -> WeatherConditionInfo {
        guard let code else {
            return WeatherConditionInfo(code: -1, name: "未知", daySymbol: "cloud.sun.fill", nightSymbol: "cloud.moon.fill", animation: .cloudy, isPrecipitation: false)
        }
        switch code {
        case 0:
            return WeatherConditionInfo(code: 0, name: "晴", daySymbol: "sun.max.fill", nightSymbol: "moon.stars.fill", animation: .clearDay, isPrecipitation: false)
        case 1:
            return WeatherConditionInfo(code: 1, name: "多云", daySymbol: "cloud.sun.fill", nightSymbol: "cloud.moon.fill", animation: .cloudy, isPrecipitation: false)
        case 2:
            return WeatherConditionInfo(code: 2, name: "阴", daySymbol: "cloud.fill", nightSymbol: "cloud.fill", animation: .overcast, isPrecipitation: false)
        case 3:
            return WeatherConditionInfo(code: 3, name: "阵雨", daySymbol: "cloud.sun.rain.fill", nightSymbol: "cloud.moon.rain.fill", animation: .rainLight, isPrecipitation: true)
        case 4:
            return WeatherConditionInfo(code: 4, name: "雷阵雨", daySymbol: "cloud.bolt.rain.fill", nightSymbol: "cloud.bolt.rain.fill", animation: .thunder, isPrecipitation: true)
        case 5:
            return WeatherConditionInfo(code: 5, name: "雷阵雨伴冰雹", daySymbol: "cloud.hail.fill", nightSymbol: "cloud.hail.fill", animation: .thunder, isPrecipitation: true)
        case 6:
            return WeatherConditionInfo(code: 6, name: "雨夹雪", daySymbol: "cloud.sleet.fill", nightSymbol: "cloud.sleet.fill", animation: .snow, isPrecipitation: true)
        case 7:
            return WeatherConditionInfo(code: 7, name: "小雨", daySymbol: "cloud.drizzle.fill", nightSymbol: "cloud.drizzle.fill", animation: .rainLight, isPrecipitation: true)
        case 8, 21, 40:
            return WeatherConditionInfo(code: code, name: code == 8 ? "中雨" : "小到中雨", daySymbol: "cloud.rain.fill", nightSymbol: "cloud.rain.fill", animation: .rainLight, isPrecipitation: true)
        case 9, 22, 41:
            return WeatherConditionInfo(code: code, name: code == 9 ? "大雨" : "中到大雨", daySymbol: "cloud.heavyrain.fill", nightSymbol: "cloud.heavyrain.fill", animation: .rainHeavy, isPrecipitation: true)
        case 10, 11, 12, 23, 24, 25, 42, 43, 44, 49:
            let label: String = (code == 12 || code == 49) ? "特大暴雨" : (code == 11 ? "大暴雨" : "暴雨")
            return WeatherConditionInfo(code: code, name: label, daySymbol: "cloud.heavyrain.fill", nightSymbol: "cloud.heavyrain.fill", animation: .rainHeavy, isPrecipitation: true)
        case 13, 14:
            return WeatherConditionInfo(code: code, name: code == 13 ? "阵雪" : "小雪", daySymbol: "cloud.snow.fill", nightSymbol: "cloud.snow.fill", animation: .snow, isPrecipitation: true)
        case 15, 26, 45:
            return WeatherConditionInfo(code: code, name: code == 15 ? "中雪" : "小到中雪", daySymbol: "cloud.snow.fill", nightSymbol: "cloud.snow.fill", animation: .snow, isPrecipitation: true)
        case 16, 17, 27, 28, 46, 47:
            return WeatherConditionInfo(code: code, name: code == 17 ? "暴雪" : "大雪", daySymbol: "snowflake", nightSymbol: "snowflake", animation: .snow, isPrecipitation: true)
        case 18, 32, 33, 38, 39:
            return WeatherConditionInfo(code: code, name: code == 18 ? "雾" : "大雾", daySymbol: "cloud.fog.fill", nightSymbol: "cloud.fog.fill", animation: .fogHaze, isPrecipitation: false)
        case 19, 48:
            return WeatherConditionInfo(code: code, name: "冻雨", daySymbol: "cloud.sleet.fill", nightSymbol: "cloud.sleet.fill", animation: .rainLight, isPrecipitation: true)
        case 20, 29, 30, 31:
            let label = (code == 20 || code == 31) ? "沙尘暴" : (code == 29 ? "浮尘" : "扬沙")
            return WeatherConditionInfo(code: code, name: label, daySymbol: "sun.dust.fill", nightSymbol: "moon.dust.fill", animation: .fogHaze, isPrecipitation: false)
        case 34, 35, 36, 37:
            let label = code == 34 ? "霾" : (code == 35 ? "中度霾" : "重度霾")
            return WeatherConditionInfo(code: code, name: label, daySymbol: "sun.haze.fill", nightSymbol: "moon.haze.fill", animation: .fogHaze, isPrecipitation: false)
        default:
            return WeatherConditionInfo(code: code, name: "多云", daySymbol: "cloud.sun.fill", nightSymbol: "cloud.moon.fill", animation: .cloudy, isPrecipitation: false)
        }
    }

    /// 彩云天气 skycon 映射到统一 WeatherConditionInfo
    static func from(caiyunSkycon raw: String?) -> WeatherConditionInfo {
        switch (raw ?? "").uppercased() {
        case "CLEAR_DAY", "CLEAR_NIGHT":
            return WeatherConditionInfo(code: 0, name: "晴", daySymbol: "sun.max.fill", nightSymbol: "moon.stars.fill", animation: .clearDay, isPrecipitation: false)
        case "PARTLY_CLOUDY_DAY", "PARTLY_CLOUDY_NIGHT":
            return WeatherConditionInfo(code: 1, name: "多云", daySymbol: "cloud.sun.fill", nightSymbol: "cloud.moon.fill", animation: .cloudy, isPrecipitation: false)
        case "CLOUDY":
            return WeatherConditionInfo(code: 2, name: "阴", daySymbol: "cloud.fill", nightSymbol: "cloud.fill", animation: .overcast, isPrecipitation: false)
        case "LIGHT_HAZE":
            return WeatherConditionInfo(code: 34, name: "轻度雾霾", daySymbol: "sun.haze.fill", nightSymbol: "moon.haze.fill", animation: .fogHaze, isPrecipitation: false)
        case "MODERATE_HAZE":
            return WeatherConditionInfo(code: 35, name: "中度雾霾", daySymbol: "sun.haze.fill", nightSymbol: "moon.haze.fill", animation: .fogHaze, isPrecipitation: false)
        case "HEAVY_HAZE":
            return WeatherConditionInfo(code: 36, name: "重度雾霾", daySymbol: "sun.haze.fill", nightSymbol: "moon.haze.fill", animation: .fogHaze, isPrecipitation: false)
        case "LIGHT_RAIN":
            return WeatherConditionInfo(code: 7, name: "小雨", daySymbol: "cloud.drizzle.fill", nightSymbol: "cloud.drizzle.fill", animation: .rainLight, isPrecipitation: true)
        case "MODERATE_RAIN":
            return WeatherConditionInfo(code: 8, name: "中雨", daySymbol: "cloud.rain.fill", nightSymbol: "cloud.rain.fill", animation: .rainLight, isPrecipitation: true)
        case "HEAVY_RAIN":
            return WeatherConditionInfo(code: 9, name: "大雨", daySymbol: "cloud.heavyrain.fill", nightSymbol: "cloud.heavyrain.fill", animation: .rainHeavy, isPrecipitation: true)
        case "STORM_RAIN":
            return WeatherConditionInfo(code: 10, name: "暴雨", daySymbol: "cloud.heavyrain.fill", nightSymbol: "cloud.heavyrain.fill", animation: .rainHeavy, isPrecipitation: true)
        case "FOG":
            return WeatherConditionInfo(code: 18, name: "雾", daySymbol: "cloud.fog.fill", nightSymbol: "cloud.fog.fill", animation: .fogHaze, isPrecipitation: false)
        case "LIGHT_SNOW":
            return WeatherConditionInfo(code: 14, name: "小雪", daySymbol: "cloud.snow.fill", nightSymbol: "cloud.snow.fill", animation: .snow, isPrecipitation: true)
        case "MODERATE_SNOW":
            return WeatherConditionInfo(code: 15, name: "中雪", daySymbol: "cloud.snow.fill", nightSymbol: "cloud.snow.fill", animation: .snow, isPrecipitation: true)
        case "HEAVY_SNOW":
            return WeatherConditionInfo(code: 16, name: "大雪", daySymbol: "snowflake", nightSymbol: "snowflake", animation: .snow, isPrecipitation: true)
        case "STORM_SNOW":
            return WeatherConditionInfo(code: 17, name: "暴雪", daySymbol: "snowflake", nightSymbol: "snowflake", animation: .snow, isPrecipitation: true)
        case "DUST":
            return WeatherConditionInfo(code: 29, name: "浮尘", daySymbol: "sun.dust.fill", nightSymbol: "moon.dust.fill", animation: .fogHaze, isPrecipitation: false)
        case "SAND":
            return WeatherConditionInfo(code: 30, name: "沙尘", daySymbol: "sun.dust.fill", nightSymbol: "moon.dust.fill", animation: .fogHaze, isPrecipitation: false)
        case "WIND":
            return WeatherConditionInfo(code: 1, name: "大风", daySymbol: "wind", nightSymbol: "wind", animation: .cloudy, isPrecipitation: false)
        default:
            return WeatherConditionInfo(code: 1, name: "多云", daySymbol: "cloud.sun.fill", nightSymbol: "cloud.moon.fill", animation: .cloudy, isPrecipitation: false)
        }
    }
}

/// 风向角度转中文方位 + 风速(km/h)转蒲福风级
enum WindFormatter {
    static func directionText(degrees: Double?) -> String {
        guard let deg = degrees, deg.isFinite else { return "微风" }
        let normalized = ((deg.truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360)
        let dirs = ["北风", "东北风", "东风", "东南风", "南风", "西南风", "西风", "西北风"]
        let idx = Int((normalized + 22.5) / 45.0) % 8
        return dirs[idx]
    }

    static func scaleText(kmh: Double?) -> String {
        guard let speed = kmh, speed.isFinite else { return "--" }
        switch speed {
        case ..<1: return "0级"
        case ..<6: return "1级"
        case ..<12: return "2级"
        case ..<20: return "3级"
        case ..<29: return "4级"
        case ..<39: return "5级"
        case ..<50: return "6级"
        case ..<62: return "7级"
        case ..<75: return "8级"
        case ..<89: return "9级"
        case ..<103: return "10级"
        case ..<118: return "11级"
        default: return "12级+"
        }
    }
}

/// 中国国标 AQI (HJ 633-2012) 等级配色
enum AQILevel {
    static func info(for aqi: Int) -> (label: String, color: Color) {
        switch aqi {
        case ..<51:
            return ("优", Color(red: 0.22, green: 0.78, blue: 0.45))
        case 51...100:
            return ("良", Color(red: 0.88, green: 0.74, blue: 0.18))
        case 101...150:
            return ("轻度污染", Color(red: 0.95, green: 0.55, blue: 0.18))
        case 151...200:
            return ("中度污染", Color(red: 0.90, green: 0.27, blue: 0.25))
        case 201...300:
            return ("重度污染", Color(red: 0.62, green: 0.22, blue: 0.68))
        default:
            return ("严重污染", Color(red: 0.48, green: 0.10, blue: 0.18))
        }
    }
}
