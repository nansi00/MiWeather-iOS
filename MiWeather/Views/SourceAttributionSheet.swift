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

/// 逐字段数据源明细 & 数据源切换弹窗
struct SourceAttributionSheet: View {
    @ObservedObject var viewModel: WeatherViewModel
    let board: WeatherDashboard
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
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

                Section("当前地点与预报精度") {
                    LabeledContent("地点名称", value: board.city.name)
                    if !board.city.affiliation.isEmpty {
                        LabeledContent("所属行政区", value: board.city.affiliation)
                    }
                    LabeledContent("预报精度", value: (board.city.isStreetLevel ?? false) ? "街道 / 公里级网格" : "城市 / 公里级网格")
                    LabeledContent("格点坐标", value: board.city.coordinateLabel)
                    if !board.city.locationKey.isEmpty {
                        LabeledContent("小米站点键", value: board.city.locationKey)
                    }
                }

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
            .navigationTitle("数据来源与精度")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
