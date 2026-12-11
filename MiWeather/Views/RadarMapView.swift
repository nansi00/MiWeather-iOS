import SwiftUI
import MapKit
import Combine

/// 动态降雨雷达地图页（原生 MapKit + RainViewer 雷达瓦片动画回放）
struct RadarMapView: View {
    let city: SavedCity

    @Environment(\.dismiss) private var dismiss
    @State private var host: String = ""
    @State private var frames: [RainViewerFrame] = []
    @State private var currentIndex: Int = 0
    @State private var isPlaying: Bool = true
    @State private var isLoading: Bool = true
    @State private var errorMessage: String?

    private let timer = Timer.publish(every: 0.75, on: .main, in: .common).autoconnect()

    private var currentTileURL: String? {
        guard !host.isEmpty, frames.indices.contains(currentIndex) else { return nil }
        return frames[currentIndex].tileURLTemplate(host: host)
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                RadarMKMapRepresentable(
                    center: CLLocationCoordinate2D(latitude: city.latitude, longitude: city.longitude),
                    tileURLTemplate: currentTileURL
                )
                .ignoresSafeArea(edges: .bottom)

                VStack(spacing: 12) {
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Color.red.opacity(0.75)))
                    }

                    // 底部播放控制条
                    VStack(spacing: 10) {
                        HStack {
                            Button {
                                isPlaying.toggle()
                            } label: {
                                Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 34))
                                    .foregroundStyle(.white)
                            }
                            .disabled(frames.isEmpty)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(currentFrameLabel)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                Text("RainViewer 实时降水雷达回波 · 每 10 分钟一帧")
                                    .font(.caption2)
                                    .foregroundStyle(.white.opacity(0.72))
                            }
                            Spacer()

                            if isLoading {
                                ProgressView()
                                    .tint(.white)
                            }
                        }

                        if frames.count > 1 {
                            Slider(
                                value: Binding(
                                    get: { Double(currentIndex) },
                                    set: { newVal in
                                        isPlaying = false
                                        currentIndex = min(max(Int(newVal.rounded()), 0), frames.count - 1)
                                    }
                                ),
                                in: 0...Double(frames.count - 1),
                                step: 1
                            )
                            .tint(.cyan)
                        }

                        // 色阶图例
                        HStack(spacing: 8) {
                            Text("小雨")
                            LinearGradient(
                                colors: [.cyan.opacity(0.6), .blue, .green, .yellow, .orange, .red, .purple],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .frame(height: 6)
                            .clipShape(Capsule())
                            Text("暴雨")
                        }
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.8))
                    }
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(.ultraThinMaterial)
                    )
                    .padding(.horizontal, 14)
                    .padding(.bottom, 16)
                }
            }
            .navigationTitle("\(city.name) · 降水雷达")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await loadRadar() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .task {
                await loadRadar()
            }
            .onReceive(timer) { _ in
                guard isPlaying, frames.count > 1 else { return }
                currentIndex = (currentIndex + 1) % frames.count
            }
        }
    }

    private var currentFrameLabel: String {
        guard frames.indices.contains(currentIndex) else {
            return isLoading ? "正在加载雷达帧..." : "暂无雷达帧"
        }
        let f = frames[currentIndex]
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "zh_CN")
        fmt.dateFormat = "HH:mm"
        let isLatest = currentIndex == frames.count - 1
        return "\(fmt.string(from: f.date))" + (isLatest ? "（最新实况）" : "（回放）")
    }

    private func loadRadar() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let res = try await RadarService.shared.fetchFrames()
            host = res.host
            frames = res.frames
            currentIndex = max(0, res.frames.count - 1)
        } catch {
            errorMessage = "雷达加载失败：\(error.localizedDescription)"
        }
    }
}

/// UIKit MKMapView 桥接：支持叠加标准 XYZ 雷达瓦片图层
struct RadarMKMapRepresentable: UIViewRepresentable {
    let center: CLLocationCoordinate2D
    let tileURLTemplate: String?

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.showsUserLocation = true
        map.showsCompass = true
        map.showsScale = true
        map.overrideUserInterfaceStyle = .dark

        let region = MKCoordinateRegion(
            center: center,
            span: MKCoordinateSpan(latitudeDelta: 3.5, longitudeDelta: 3.5)
        )
        map.setRegion(region, animated: false)

        let pin = MKPointAnnotation()
        pin.coordinate = center
        map.addAnnotation(pin)
        return map
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        guard context.coordinator.lastTemplate != tileURLTemplate else { return }
        context.coordinator.lastTemplate = tileURLTemplate

        let existing = mapView.overlays.filter { $0 is MKTileOverlay }
        if let template = tileURLTemplate {
            let overlay = MKTileOverlay(urlTemplate: template)
            overlay.canReplaceMapContent = false
            // RainViewer 免费瓦片最高支持 Zoom 7，设置上限后放大地图仍会自动拉伸显示不白屏
            overlay.maximumZ = 7
            mapView.addOverlay(overlay, level: .aboveLabels)
        }
        if !existing.isEmpty {
            mapView.removeOverlays(existing)
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var lastTemplate: String?

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let tile = overlay as? MKTileOverlay {
                let renderer = MKTileOverlayRenderer(tileOverlay: tile)
                renderer.alpha = 0.72
                return renderer
            }
            return MKOverlayRenderer(overlay: overlay)
        }
    }
}
