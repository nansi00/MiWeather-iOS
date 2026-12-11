import SwiftUI

struct AlertDetailSheet: View {
    let alerts: [XiaomiAlert]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(alerts) { alert in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(alert.title ?? "\(alert.type ?? "气象")\(alert.level ?? "")预警")
                            .font(.headline)
                        Spacer()
                        if let level = alert.level, !level.isEmpty {
                            Text(level)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(levelColor(level).opacity(0.25)))
                                .foregroundStyle(levelColor(level))
                        }
                    }

                    HStack(spacing: 10) {
                        if let src = alert.sourceLabel, !src.isEmpty {
                            Text("来源：\(src)")
                                .font(.caption)
                                .foregroundStyle(.teal)
                        }
                        if let pub = alert.pubTime, !pub.isEmpty {
                            Text("发布：\(pub)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if let detail = alert.detail, !detail.isEmpty {
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                            .padding(.top, 2)
                    }
                }
                .padding(.vertical, 6)
            }
            .navigationTitle("气象预警")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func levelColor(_ level: String) -> Color {
        switch level {
        case "红色": return .red
        case "橙色": return .orange
        case "黄色": return .yellow
        case "蓝色": return .blue
        default: return .orange
        }
    }
}
