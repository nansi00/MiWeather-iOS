import Foundation

final class RadarService {
    static let shared = RadarService()

    private let endpoint = URL(string: "https://api.rainviewer.com/public/weather-maps.json")!

    private init() {}

    func fetchFrames() async throws -> (host: String, frames: [RainViewerFrame]) {
        var request = URLRequest(url: endpoint)
        request.timeoutInterval = 12
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw WeatherServiceError.badResponse(http.statusCode)
        }
        let decoded = try JSONDecoder().decode(RainViewerResponse.self, from: data)
        let past = decoded.radar?.past ?? []
        let nowcast = decoded.radar?.nowcast ?? []
        let combined = (past + nowcast).sorted { $0.time < $1.time }
        return (decoded.host, combined)
    }
}
