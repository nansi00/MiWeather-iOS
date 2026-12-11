import SwiftUI

/// 卡片右上角的小型数据源徽标
struct SourceBadgePill: View {
    let badge: SourceBadgeInfo
    var onTap: (() -> Void)? = nil

    var body: some View {
        Group {
            if let onTap {
                Button(action: onTap) {
                    pillContent
                }
                .buttonStyle(.plain)
            } else {
                pillContent
            }
        }
    }

    private var pillContent: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(badge.provider.color)
                .frame(width: 6, height: 6)
            Text(badge.label)
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(.white.opacity(0.92))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(Color.white.opacity(0.14))
                .overlay(
                    Capsule()
                        .stroke(badge.provider.color.opacity(0.45), lineWidth: 0.7)
                )
        )
    }
}

/// 逐字段数据源明细 + 双源同屏对照 + 数据源切换 + 自定义彩云 Token 设置弹窗
struct SourceAttributionSheet: View {
    @ObservedObject var viewModel: WeatherViewModel
    let board: WeatherDashboard
    @Environment(\.dismiss) private var dismiss

    @State private var tokenInput: String = ""
    @State private var tokenSavedTip: Bool = false

    var body: some View {
        NavigationStack {
            List {
                // 1. 彩云 vs 小米 同屏数值对照
                if let comp = board.comparison {
                    Section {
                        comparisonRow(title: "实时温度", left: comp.caiyun.temperature.map { String(format: "%.1f°C", $0) } ?? "--", right: comp.xiaomi.temperature.map { String(format: "%.1f°C", $0) } ?? "--")
                        comparisonRow(title: "体感温度", left: comp.caiyun.feelsLike.map { String(format: "%.1f°C", $0) } ?? "--", right: comp.xiaomi.feelsLike.map { String(format: "%.1f°C", $0) } ?? "--")
                        comparisonRow(title: "天气现象", left: comp.caiyun.conditionName ?? "--", right: comp.xiaomi.conditionName ?? "--")
                        comparisonRow(title: "相对湿度", left: comp.caiyun.humidity.map { "\($0)%" } ?? "--", right: comp.xiaomi.humidity.map { "\($0)%" } ?? "--")
                        comparisonRow(title: "风速", left: comp.caiyun.windSpeed.map { String(format: "%.1f km/h", $0) } ?? "--", right: comp.xiaomi.windSpeed.map { String(format: "%.1f km/h", $0) } ?? "--")
                        comparisonRow(title: "国标 AQI", left: comp.caiyun.aqi.map { "\($0)" } ?? "--", right: comp.xiaomi.aqi.map { "\($0)" } ?? "--")
                    } header: {
                        HStack {
                            Text("同屏双源实况对照")
                            Spacer()
                            Text("彩云格点 vs 小米气象局")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                // 2. 数据源偏好切换
                Section {
                    ForEach(DataSourceMode.allCases) { mode in
                        Button {
                            Task {
                                await viewModel.setSourceMode(mode)
                            }
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: viewModel.sourceMode == mode ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(viewModel.sourceMode == mode ? Color.teal : Color.secondary)
                                    .font(.title3)
                                    .padding(.top, 1)

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(mode.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(mode.description)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                } header: {
                    Text("数据源偏好（切换后立即刷新）")
                }

                // 3. 自定义彩云 Token（可选抗失效保险）
                Section {
                    HStack(spacing: 8) {
                        TextField("留空则使用内置 Token + H5 自动容灾", text: $tokenInput)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                            .font(.subheadline)
                        if !tokenInput.isEmpty {
                            Button {
                                tokenInput = ""
                                Task {
                                    await viewModel.updateCustomCaiyunToken("")
                                    tokenSavedTip = true
                                }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Button {
                        Task {
                            await viewModel.updateCustomCaiyunToken(tokenInput)
                            tokenSavedTip = true
                        }
                    } label: {
                        HStack {
                            Text("保存自定义彩云 Token 并刷新")
                            Spacer()
                            if tokenSavedTip {
                                Text("已生效")
                                    .font(.caption)
                                    .foregroundStyle(.teal)
                            }
                        }
                    }
                } header: {
                    Text("自定义彩云 API Token（可选）")
                } footer: {
                    Text("平时留空即可免费稳定使用。如果你有自己的彩云开发者 Token，填在这里会优先使用你的私有配额。")
                }

                // 4. 当前地点与预报精度
                Section("当前地点与预报精度") {
                    LabeledContent("地点名称", value: board.city.name)
                    if !board.city.affiliation.isEmpty {
                        LabeledContent("所属行政区", value: board.city.affiliation)
                    }
                    LabeledContent("预报精度", value: (board.city.isStreetLevel ?? false) ? "街道 / 公里级网格" : "城市 / 公里级网格")
                    LabeledContent("格点坐标 (WGS-84)", value: board.city.coordinateLabel)
                    let gcj = CoordinateConverter.wgs84ToGCJ02(latitude: board.city.latitude, longitude: board.city.longitude)
                    LabeledContent("雷达纠偏 (GCJ-02)", value: String(format: "%.4f°N, %.4f°E", gcj.latitude, gcj.longitude))
                    if !board.city.locationKey.isEmpty {
                        LabeledContent("小米站点键", value: board.city.locationKey)
                    }
                }

                // 5. 各字段实时数据来源明细
                Section("各字段实时数据来源明细") {
                    ForEach(board.attribution.fields) { item in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(item.fieldName)
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(item.provider.color)
                                        .frame(width: 7, height: 7)
                                    Text(item.provider.rawValue)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(item.provider.color)
                                }
                            }
                            HStack {
                                Text(item.detail)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(item.valueSummary)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.primary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .navigationTitle("数据来源与设置")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                tokenInput = viewModel.customCaiyunToken
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func comparisonRow(title: String, left: String, right: String) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: 72, alignment: .leading)
            Spacer()
            Text(left)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.teal)
                .frame(minWidth: 74, alignment: .trailing)
            Text("|")
                .font(.caption)
                .foregroundStyle(.quaternary)
            Text(right)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.orange)
                .frame(minWidth: 74, alignment: .trailing)
        }
    }
}
