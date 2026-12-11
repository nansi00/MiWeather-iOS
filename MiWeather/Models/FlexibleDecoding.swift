import Foundation

/// 容错 Double：兼容 JSON 中数字、数字字符串及空字符串
struct FlexibleDouble: Codable, Hashable {
    let value: Double?

    init(_ value: Double?) {
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self.value = nil
        } else if let d = try? container.decode(Double.self) {
            self.value = d.isFinite ? d : nil
        } else if let i = try? container.decode(Int.self) {
            self.value = Double(i)
        } else if let s = try? container.decode(String.self) {
            let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                self.value = nil
            } else if let d = Double(trimmed), d.isFinite {
                self.value = d
            } else {
                self.value = nil
            }
        } else {
            self.value = nil
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

/// 容错 Int：兼容整数、浮点、数字字符串及空字符串
struct FlexibleInt: Codable, Hashable {
    let value: Int?

    init(_ value: Int?) {
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self.value = nil
        } else if let i = try? container.decode(Int.self) {
            self.value = i
        } else if let d = try? container.decode(Double.self), d.isFinite {
            self.value = Int(d.rounded())
        } else if let s = try? container.decode(String.self) {
            let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                self.value = nil
            } else if let i = Int(trimmed) {
                self.value = i
            } else if let d = Double(trimmed), d.isFinite {
                self.value = Int(d.rounded())
            } else {
                self.value = nil
            }
        } else {
            self.value = nil
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

/// 容错 String：兼容字符串、数字及 null
struct FlexibleString: Codable, Hashable {
    let value: String?

    init(_ value: String?) {
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self.value = nil
        } else if let s = try? container.decode(String.self) {
            self.value = s
        } else if let i = try? container.decode(Int.self) {
            self.value = String(i)
        } else if let d = try? container.decode(Double.self) {
            self.value = String(d)
        } else if let b = try? container.decode(Bool.self) {
            self.value = b ? "true" : "false"
        } else {
            self.value = nil
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

/// 小米天气时间解析（同时兼容带毫秒 .000 与不带毫秒的 ISO8601 格式）
enum WeatherDateParser {
    private static let withFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let standard: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// 彩云逐小时常见格式：2026-12-11T14:00+08:00（无秒位，ISO8601DateFormatter 无法直接解析）
    private static let noSecondsISO: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd'T'HH:mmXXXXX"
        return f
    }()

    private static let fallbackDateOnly: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func parse(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        if let d = withFractional.date(from: raw) { return d }
        if let d = standard.date(from: raw) { return d }
        if let d = noSecondsISO.date(from: raw) { return d }
        if raw.count >= 10, let d = fallbackDateOnly.date(from: String(raw.prefix(10))) { return d }
        return nil
    }

    static func formatHour(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    static func formatTimeShort(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "H:mm"
        return f.string(from: date)
    }

    static func formatWeekdayAndDate(_ date: Date, index: Int) -> (dayLabel: String, dateLabel: String) {
        let cal = Calendar.current
        let dateFmt = DateFormatter()
        dateFmt.locale = Locale(identifier: "zh_CN")
        dateFmt.dateFormat = "M/d"
        let dateStr = dateFmt.string(from: date)

        if index == 0 || cal.isDateInToday(date) {
            return ("今天", dateStr)
        }
        if cal.isDateInTomorrow(date) {
            return ("明天", dateStr)
        }
        let weekdayFmt = DateFormatter()
        weekdayFmt.locale = Locale(identifier: "zh_CN")
        weekdayFmt.dateFormat = "EEE"
        return (weekdayFmt.string(from: date), dateStr)
    }
}
