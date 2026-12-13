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
        let cfg = URLSessionConfiguration.ephemeral
        cfg.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        cfg.urlCache = nil
        cfg.timeoutIntervalForRequest = 14
        cfg.timeoutIntervalForResource = 22
        return URLSession(configuration: cfg)
    }()

    private init() {}

    /// 拉取小米原始 wtr-v3 全量聚合响应
    func fetchRawWeather(for city: SavedCity) async throws -> XiaomiWeatherResponse {
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "appKey", value: appKey),
            URLQueryItem(name: "sign", value: sign),
            URLQueryItem(name: "isGlobal", value: "false"),
            URLQueryItem(name: "locale", value: "zh_cn"),
            URLQueryItem(name: "latitude", value: String(format: "%.4f", city.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", city.longitude)),
            URLQueryItem(name: "days", value: "15"),
            URLQueryItem(name: "isLocated", value: city.isCurrentLocation ? "true" : "false"),
            URLQueryItem(name: "ts", value: String(Int(Date().timeIntervalSince1970)))
        ]
        if !city.locationKey.isEmpty {
            queryItems.append(URLQueryItem(name: "locationKey", value: city.locationKey))
        }

        var components = URLComponents(string: "https://weatherapi.market.xiaomi.com/wtr-v3/weather/all")
        components?.queryItems = queryItems

        guard let url = components?.url else { throw WeatherServiceError.invalidURL }
        let data = try await performGET(url: url)
        let raw = try JSONDecoder().decode(XiaomiWeatherResponse.self, from: data)
        guard raw.current?.temperature?.value?.value != nil else {
            throw WeatherServiceError.emptyWeatherData
        }
        return raw
    }

    /// 经纬度反查小米区县与 locationKey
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
        city.latitude = latitude
        city.longitude = longitude
        return city
    }

    /// 城市关键字实时搜索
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

    private func performGET(url: URL) async throws -> Data {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 14)
        request.httpMethod = "GET"
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw WeatherServiceError.badResponse(http.statusCode)
        }
        return data
    }
}
