//
//  Utilities.swift
//  PhoneWatch
//

import Foundation
import UIKit

// MARK: - JSON coding

enum APIJSON {
    private static let fractionalFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let standardFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            if let date = fractionalFormatter.date(from: string) ?? standardFormatter.date(from: string) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid ISO 8601 date: \(string)")
        }
        return decoder
    }

    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}

// MARK: - Formatters

enum PWFormatter {
    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter
    }()

    private static let dayLabelFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE, MMM d"
        return formatter
    }()

    private static let weekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEEE"
        return formatter
    }()

    private static let dateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    static func dayKey(from date: Date) -> String {
        dayFormatter.string(from: date)
    }

    static func date(fromDayKey key: String) -> Date? {
        dayFormatter.date(from: key)
    }

    static func shortWeekday(fromDayKey key: String) -> String {
        guard let date = date(fromDayKey: key) else { return "·" }
        return weekdayFormatter.string(from: date)
    }

    static func weekdayName(fromDayKey key: String) -> String {
        guard let date = date(fromDayKey: key) else { return key }
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE"
        return formatter.string(from: date)
    }

    static func formatDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        if total < 60 {
            if total == 0 { return "0m" }
            return "<1m"
        }
        let minutes = Int((Double(total) / 60).rounded())
        let hours = minutes / 60
        let remainder = minutes % 60
        if hours > 0 {
            return "\(hours)h \(remainder)m"
        }
        return "\(remainder)m"
    }

    static func formatDurationLong(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        if total < 60 { return total == 0 ? "0 minutes" : "less than a minute" }
        let minutes = Int((Double(total) / 60).rounded())
        let hours = minutes / 60
        let remainder = minutes % 60
        if hours > 0 {
            return remainder > 0 ? "\(hours) hr \(remainder) min" : "\(hours) hr"
        }
        return "\(minutes) min"
    }

    static func formatBytes(_ bytes: Int64?) -> String {
        guard let bytes, bytes > 0 else { return "—" }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useGB, .useMB]
        formatter.countStyle = .decimal
        formatter.includesUnit = true
        formatter.isAdaptive = true
        return formatter.string(fromByteCount: bytes)
    }

    static func clockTime(_ date: Date) -> String {
        timeFormatter.string(from: date)
    }

    static func dateTime(_ date: Date) -> String {
        dateTimeFormatter.string(from: date)
    }

    static func relative(_ date: Date?, now: Date = Date()) -> String {
        guard let date else { return "Never" }
        let seconds = Int(max(0, now.timeIntervalSince(date)))
        if seconds < 10 { return "Just now" }
        if seconds < 60 { return "\(seconds)s ago" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes) min ago" }
        let hours = minutes / 60
        if hours < 24 { return hours == 1 ? "1 hr ago" : "\(hours) hr ago" }
        let days = hours / 24
        if days == 1 { return "Yesterday" }
        if days < 7 { return "\(days) days ago" }
        return dayLabelFormatter.string(from: date)
    }

    static func dayHeading(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        return dayLabelFormatter.string(from: date)
    }

    static func formatCode(_ raw: String) -> String {
        let code = APIClient.normalizeCode(raw)
        guard code.count > 4 else { return code }
        let first = code.prefix(4)
        let second = code.dropFirst(4)
        return "\(first)-\(second)"
    }

    static func coordinates(latitude: Double, longitude: Double) -> String {
        let latDirection = latitude >= 0 ? "N" : "S"
        let lonDirection = longitude >= 0 ? "E" : "W"
        return String(format: "%.5f° %@ · %.5f° %@", abs(latitude), latDirection, abs(longitude), lonDirection)
    }

    static func percent(_ level: Double?) -> Int? {
        guard let level, level.isFinite else { return nil }
        return max(0, min(100, Int((level * 100).rounded())))
    }

    static func batteryStateLabel(_ state: String) -> String {
        switch state.lowercased() {
        case "charging": return "Charging"
        case "full": return "Fully charged"
        case "unplugged": return "On battery"
        default: return "Battery state unknown"
        }
    }

    static func networkLabel(_ interface: String) -> String {
        switch interface.lowercased() {
        case "wifi": return "Wi-Fi"
        case "cellular": return "Cellular"
        case "wired": return "Wired"
        case "other": return "Connected"
        default: return "Offline"
        }
    }

    static func safeWebURL(_ string: String) -> URL? {
        guard let url = URL(string: string),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              url.host != nil else { return nil }
        return url
    }

    static func mapsURL(latitude: Double, longitude: Double, label: String) -> URL? {
        var components = URLComponents(string: "https://maps.apple.com/")
        components?.queryItems = [
            URLQueryItem(name: "ll", value: String(format: "%.6f,%.6f", latitude, longitude)),
            URLQueryItem(name: "q", value: label)
        ]
        return components?.url
    }

    static func displayDomain(_ raw: String) -> String {
        var domain = raw.lowercased()
        if domain.hasPrefix("www.") { domain.removeFirst(4) }
        return domain
    }

    static func pathSuffix(for urlString: String) -> String {
        guard let url = URL(string: urlString) else { return "" }
        let path = url.path
        guard !path.isEmpty, path != "/" else { return "" }
        let trimmed = path.count > 36 ? String(path.prefix(36)) + "…" : path
        return trimmed
    }
}

// MARK: - Device helpers

extension UIDevice.BatteryState {
    var pwLabel: String {
        switch self {
        case .charging: return "charging"
        case .full: return "full"
        case .unplugged: return "unplugged"
        default: return "unknown"
        }
    }

    var pwIsCharging: Bool {
        self == .charging || self == .full
    }
}

extension ProcessInfo.ThermalState {
    var pwLabel: String {
        switch self {
        case .nominal: return "nominal"
        case .fair: return "fair"
        case .serious: return "serious"
        case .critical: return "critical"
        @unknown default: return "unknown"
        }
    }
}

extension String {
    var pwTrimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var pwNilIfEmpty: String? {
        let value = pwTrimmed
        return value.isEmpty ? nil : value
    }
}

@MainActor
final class LocalFiles {
    static let shared = LocalFiles()

    private let folderURL: URL

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folderURL = base.appendingPathComponent("PhoneWatch", isDirectory: true)
        try? FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
    }

    func url(for name: String) -> URL {
        folderURL.appendingPathComponent(name)
    }

    func read<T: Decodable>(_ type: T.Type, from name: String) -> T? {
        guard let data = try? Data(contentsOf: url(for: name)) else { return nil }
        return try? APIJSON.decoder().decode(type, from: data)
    }

    func write<T: Encodable>(_ value: T, to name: String) {
        guard let data = try? APIJSON.encoder().encode(value) else { return }
        try? data.write(to: url(for: name), options: .atomic)
    }

    func remove(_ name: String) {
        try? FileManager.default.removeItem(at: url(for: name))
    }
}
