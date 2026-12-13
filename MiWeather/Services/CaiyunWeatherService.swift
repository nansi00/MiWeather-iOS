import Foundation

// MARK: - 彩云天气原始 JSON 模型（兼容 v2.6 直连与 H5 v2.5 网关）

struct CaiyunWeatherResponse: Codable {
    let status: String?
    let apiVersion: String?
    let serverTime: FlexibleInt?
    let result: CaiyunResult?

    enum CodingKeys: String, CodingKey {
        case status
        case apiVersion = "api_version"
        case serverTime = "server_time"
        case result
    }
}

struct CaiyunResult: Codable {
    let alert: CaiyunAlertSection?
    let realtime: CaiyunRealtime?
    let minutely: CaiyunMinutely?
    let hourly: CaiyunHourly?
    let daily: CaiyunDaily?
    let forecastKeypoint: String?

    enum CodingKeys: String, CodingKey {
        case alert, realtime, minutely, hourly, daily
        case forecastKeypoint = "forecast_keypoint"
    }
}

struct CaiyunAlertSection: Codable {
    let status: String?
    let content: [CaiyunAlertItem]?
}

struct CaiyunAlertItem: Codable {
    let alertId: String?
    let title: String?
    let description: String?
    let code: String?
    let source: String?
    let pubtimestamp: FlexibleInt?
}

struct CaiyunRealtime: Codable {
    let temperature: FlexibleDouble?
    let apparentTemperature: FlexibleDouble?
    let humidity: FlexibleDouble?
    let cloudrate: FlexibleDouble?
    let skycon: String?
    let visibility: FlexibleDouble?
    let pressure: FlexibleDouble?
    let wind: CaiyunWind?
    let precipitation: CaiyunRealtimePrecipitation?
    let airQuality: CaiyunAirQuality?
    let lifeIndex: CaiyunRealtimeLifeIndex?

    enum CodingKeys: String, CodingKey {
        case temperature, humidity, cloudrate, skycon, visibility, pressure, wind, precipitation
        case apparentTemperature = "apparent_temperature"
        case airQuality = "air_quality"
        case lifeIndex = "life_index"
    }
}

struct CaiyunWind: Codable {
    let speed: FlexibleDouble?
    let direction: FlexibleDouble?
}

struct CaiyunRealtimePrecipitation: Codable {
    let local: CaiyunPrecipLocal?
    let nearest: CaiyunPrecipNearest?
}

struct CaiyunPrecipLocal: Codable {
    let intensity: FlexibleDouble?
}

struct CaiyunPrecipNearest: Codable {
    let distance: FlexibleDouble?
    let intensity: FlexibleDouble?
}

struct CaiyunAirQuality: Codable {
    let pm25: FlexibleDouble?
    let pm10: FlexibleDouble?
    let o3: FlexibleDouble?
    let so2: FlexibleDouble?
    let no2: FlexibleDouble?
    let co: FlexibleDouble?
    let aqi: CaiyunAQIValues?
    let description: CaiyunAQIDesc?
}

struct CaiyunAQIValues: Codable {
    let chn: FlexibleInt?
    let usa: FlexibleInt?
}

struct CaiyunAQIDesc: Codable {
    let chn: String?
    let usa: String?
}

struct CaiyunRealtimeLifeIndex: Codable {
    let ultraviolet: CaiyunIndexPair?
    let comfort: CaiyunIndexPair?
}

struct CaiyunIndexPair: Codable {
    let index: FlexibleInt?
    let desc: String?
}

struct CaiyunMinutely: Codable {
    let description: String?
    let probability: [FlexibleDouble]?
    let precipitation2h: [FlexibleDouble]?

    enum CodingKeys: String, CodingKey {
        case description, probability
        case precipitation2h = "precipitation_2h"
    }
}

struct CaiyunHourly: Codable {
    let description: String?
    let temperature: [CaiyunTimedDouble]?
    let skycon: [CaiyunTimedString]?
    let wind: [CaiyunTimedWind]?
    let precipitation: [CaiyunTimedPrecip]?
    let airQuality: CaiyunHourlyAQI?

    enum CodingKeys: String, CodingKey {
        case description, temperature, skycon, wind, precipitation
        case airQuality = "air_quality"
    }
}

struct CaiyunTimedDouble: Codable {
    let datetime: String?
    let value: FlexibleDouble?
}

struct CaiyunTimedString: Codable {
    let datetime: String?
    let value: String?
}

struct CaiyunTimedWind: Codable {
    let datetime: String?
    let speed: FlexibleDouble?
    let direction: FlexibleDouble?
}

struct CaiyunTimedPrecip: Codable {
    let datetime: String?
    let value: FlexibleDouble?
    let probability: FlexibleInt?
}

struct CaiyunHourlyAQI: Codable {
    let aqi: [CaiyunTimedAQI]?
}

struct CaiyunTimedAQI: Codable {
    let datetime: String?
    let value: CaiyunAQIValues?
}

struct CaiyunDaily: Codable {
    let astro: [CaiyunDailyAstro]?
    let temperature: [CaiyunDailyRange]?
    let skycon: [CaiyunDailyString]?
    let skycon08h20h: [CaiyunDailyString]?
    let skycon20h32h: [CaiyunDailyString]?
    let precipitation: [CaiyunDailyPrecip]?
    let wind: [CaiyunDailyWind]?
    let airQuality: CaiyunDailyAQI?
    let lifeIndex: CaiyunDailyLifeIndex?

    enum CodingKeys: String, CodingKey {
        case astro, temperature, skycon, precipitation, wind
        case skycon08h20h = "skycon_08h_20h"
        case skycon20h32h = "skycon_20h_32h"
        case airQuality = "air_quality"
        case lifeIndex = "life_index"
    }
}

struct CaiyunDailyAstro: Codable {
    let date: String?
    let sunrise: CaiyunAstroTime?
    let sunset: CaiyunAstroTime?
}

struct CaiyunAstroTime: Codable {
    let time: String?
}

struct CaiyunDailyRange: Codable {
    let date: String?
    let max: FlexibleDouble?
    let min: FlexibleDouble?
    let avg: FlexibleDouble?
}

struct CaiyunDailyString: Codable {
    let date: String?
    let value: String?
}

struct CaiyunDailyPrecip: Codable {
    let date: String?
    let max: FlexibleDouble?
    let avg: FlexibleDouble?
    let probability: FlexibleInt?
}

struct CaiyunDailyWind: Codable {
    let date: String?
    let avg: CaiyunWind?
    let max: CaiyunWind?
}

struct CaiyunDailyAQI: Codable {
    let aqi: [CaiyunDailyAQIItem]?
}

struct CaiyunDailyAQIItem: Codable {
    let date: String?
    let avg: CaiyunAQIValues?
    let max: CaiyunAQIValues?
}

struct CaiyunDailyLifeIndex: Codable {
    let ultraviolet: [CaiyunDailyLifeItem]?
    let carWashing: [CaiyunDailyLifeItem]?
    let dressing: [CaiyunDailyLifeItem]?
    let comfort: [CaiyunDailyLifeItem]?
    let coldRisk: [CaiyunDailyLifeItem]?
}

struct CaiyunDailyLifeItem: Codable {
    let date: String?
    let index: FlexibleString?
    let desc: String?
}

// MARK: - 彩云双通道服务（v2.6 直连为主，H5 网关自动容灾）

struct CaiyunFetchResult {
    let response: CaiyunWeatherResponse
    let channel: SourceProviderKind   // .caiyunV26 或 .caiyunH5
}

final class CaiyunWeatherService {
    static let shared = CaiyunWeatherService()

    private let defaultToken = "Y2FpeXVuX25vdGlmeQ=="
    private let h5UA = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
    private var cachedH5Ticket: String?

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        cfg.urlCache = nil
        cfg.timeoutIntervalForRequest = 14
        cfg.timeoutIntervalForResource = 24
        return URLSession(configuration: cfg)
    }()

    private init() {}

    func fetchWeather(latitude: Double, longitude: Double, customToken: String? = nil) async throws -> CaiyunFetchResult {
        let userToken = customToken?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !userToken.isEmpty {
            if let customResp = try? await fetchViaV26(latitude: latitude, longitude: longitude, token: userToken) {
                return CaiyunFetchResult(response: customResp, channel: .caiyunV26)
            }
        }
        do {
            let v26 = try await fetchViaV26(latitude: latitude, longitude: longitude, token: defaultToken)
            return CaiyunFetchResult(response: v26, channel: .caiyunV26)
        } catch {
            // v2.6 异常或限流时，自动切换彩云 H5 网关兜底（保证与彩云 H5 网页一致）
            let h5 = try await fetchViaH5Gateway(latitude: latitude, longitude: longitude)
            return CaiyunFetchResult(response: h5, channel: .caiyunH5)
        }
    }

    private func fetchViaV26(latitude: Double, longitude: Double, token: String) async throws -> CaiyunWeatherResponse {
        let lonStr = String(format: "%.4f", longitude)
        let latStr = String(format: "%.4f", latitude)
        let ts = Int(Date().timeIntervalSince1970)
        let urlStr = "https://api.caiyunapp.com/v2.6/\(token)/\(lonStr),\(latStr)/weather?alert=true&dailysteps=15&hourlysteps=72&unit=metric:v2&lang=zh_CN&_t=\(ts)"
        guard let url = URL(string: urlStr) else { throw WeatherServiceError.invalidURL }

        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 14)
        req.httpMethod = "GET"
        req.setValue("https://caiyunapp.com/", forHTTPHeaderField: "Referer")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

        let (data, resp) = try await session.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw WeatherServiceError.badResponse(http.statusCode)
        }
        let decoded = try JSONDecoder().decode(CaiyunWeatherResponse.self, from: data)
        guard decoded.status == "ok", decoded.result?.realtime != nil else {
            throw WeatherServiceError.emptyWeatherData
        }
        return decoded
    }

    private func fetchViaH5Gateway(latitude: Double, longitude: Double) async throws -> CaiyunWeatherResponse {
        let lonStr = String(format: "%.4f", longitude)
        let latStr = String(format: "%.4f", latitude)
        let targetURL = "https://api.caiyunapp.com/v2.5/<t2.5>/\(lonStr),\(latStr)/weather?dailysteps=15&hourlysteps=72&alert=true"

        for attempt in 0..<2 {
            let ticket = try await fetchH5Ticket(forceRefresh: attempt > 0)
            guard let gatewayURL = URL(string: "https://h5.caiyunapp.com/api/") else {
                throw WeatherServiceError.invalidURL
            }
            var req = URLRequest(url: gatewayURL, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 14)
            req.httpMethod = "POST"
            req.setValue(h5UA, forHTTPHeaderField: "User-Agent")
            req.setValue("application/json;charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.setValue("https://h5.caiyunapp.com", forHTTPHeaderField: "Origin")
            req.setValue("https://h5.caiyunapp.com/h5", forHTTPHeaderField: "Referer")
            req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
            req.setValue(ticket, forHTTPHeaderField: "Cookie")

            let payload: [String: String] = ["url": targetURL, "method": "GET"]
            req.httpBody = try JSONSerialization.data(withJSONObject: payload)

            let (data, resp) = try await session.data(for: req)
            if let http = resp as? HTTPURLResponse, http.statusCode == 401 && attempt == 0 {
                cachedH5Ticket = nil
                continue
            }
            if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw WeatherServiceError.badResponse(http.statusCode)
            }
            let decoded = try JSONDecoder().decode(CaiyunWeatherResponse.self, from: data)
            if decoded.status == "ok", decoded.result?.realtime != nil {
                return decoded
            }
            if attempt == 0 {
                cachedH5Ticket = nil
                continue
            }
        }
        throw WeatherServiceError.emptyWeatherData
    }

    private func fetchH5Ticket(forceRefresh: Bool) async throws -> String {
        if !forceRefresh, let cached = cachedH5Ticket {
            return cached
        }
        guard let url = URL(string: "https://h5.caiyunapp.com/h5") else {
            throw WeatherServiceError.invalidURL
        }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue(h5UA, forHTTPHeaderField: "User-Agent")

        let (_, resp) = try await session.data(for: req)
        if let http = resp as? HTTPURLResponse {
            let headerFields = http.allHeaderFields
            for (k, v) in headerFields {
                if String(describing: k).lowercased() == "set-cookie" {
                    let cookieStr = String(describing: v)
                    if let range = cookieStr.range(of: "ticket=[^;]+", options: .regularExpression) {
                        let ticket = String(cookieStr[range])
                        cachedH5Ticket = ticket
                        return ticket
                    }
                }
            }
        }
        throw WeatherServiceError.badResponse(401)
    }
}
