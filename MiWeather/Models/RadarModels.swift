import Foundation

/// RainViewer 公开雷达图元数据响应（https://api.rainviewer.com/public/weather-maps.json）
struct RainViewerResponse: Codable {
    let version: String?
    let generated: Int?
    let host: String
    let radar: RainViewerRadar?
}

struct RainViewerRadar: Codable {
    let past: [RainViewerFrame]?
    let nowcast: [RainViewerFrame]?
}

struct RainViewerFrame: Codable, Identifiable, Hashable {
    var id: Int { time }
    let time: Int
    let path: String

    var date: Date {
        Date(timeIntervalSince1970: TimeInterval(time))
    }

    func tileURLTemplate(host: String) -> String {
        // 256px 瓦片，色阶 6 (NEXRAD/Rainbow 高辨识度降水色阶)，smooth=1, snow=1
        "\(host)\(path)/256/{z}/{x}/{y}/6/1_1.png"
    }
}
