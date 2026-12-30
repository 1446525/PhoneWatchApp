//
//  SandboxSQLite.swift
//  PhoneWatch
//
//  A small read-only wrapper around the SQLite databases found in other apps' containers, plus
//  the date conversion shared by the readers (Apple, Unix, millisecond and nanosecond epochs all
//  turn up in the stores these apps keep).
//

import Foundation
import SQLite3

final class SandboxSQLite {
    private var handle: OpaquePointer?

    init?(path: String) {
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        var db: OpaquePointer?
        var result = sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil)
        if result != SQLITE_OK {
            sqlite3_close(db)
            db = nil
            let encoded = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path
            result = sqlite3_open_v2("file:\(encoded)?immutable=1", &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil)
            if result != SQLITE_OK {
                sqlite3_close(db)
                return nil
            }
        }
        handle = db
    }

    deinit {
        if let handle { sqlite3_close(handle) }
    }

    func tableNames() -> Set<String> {
        Set(query("SELECT name AS name FROM sqlite_master WHERE type = 'table'")
            .compactMap { $0["name"] as? String })
    }

    func columnNames(of table: String) -> Set<String> {
        Set(query("PRAGMA table_info(\(Self.quoted(table)))")
            .compactMap { $0["name"] as? String })
    }

    func query(_ sql: String, bind: [Any] = []) -> [[String: Any]] {
        guard let handle else { return [] }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let stmt = statement else {
            sqlite3_finalize(statement)
            return []
        }
        defer { sqlite3_finalize(stmt) }
        for (offset, value) in bind.enumerated() {
            let index = Int32(offset + 1)
            switch value {
            case let text as String:
                sqlite3_bind_text(stmt, index, text, -1, Self.transient)
            case let number as Int:
                sqlite3_bind_int64(stmt, index, Int64(number))
            case let number as Int64:
                sqlite3_bind_int64(stmt, index, number)
            case let number as Double:
                sqlite3_bind_double(stmt, index, number)
            default:
                sqlite3_bind_null(stmt, index)
            }
        }

        let columnCount = sqlite3_column_count(stmt)
        var rows: [[String: Any]] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            var row: [String: Any] = [:]
            for column in 0..<columnCount {
                guard let namePointer = sqlite3_column_name(stmt, column) else { continue }
                let name = String(cString: namePointer)
                switch sqlite3_column_type(stmt, column) {
                case SQLITE_INTEGER:
                    row[name] = sqlite3_column_int64(stmt, column)
                case SQLITE_FLOAT:
                    row[name] = sqlite3_column_double(stmt, column)
                case SQLITE_TEXT:
                    if let pointer = sqlite3_column_text(stmt, column) {
                        row[name] = String(cString: pointer)
                    }
                case SQLITE_BLOB:
                    if let pointer = sqlite3_column_blob(stmt, column) {
                        let size = Int(sqlite3_column_bytes(stmt, column))
                        row[name] = Data(bytes: pointer, count: size)
                    }
                default:
                    break
                }
            }
            rows.append(row)
            if rows.count >= 4000 { break }
        }
        return rows
    }

    // MARK: - Value helpers

    static func string(_ value: Any?) -> String? {
        if let text = value as? String { return text }
        return nil
    }

    static func int64(_ value: Any?) -> Int64? {
        if let number = value as? Int64 { return number }
        if let number = value as? Int { return Int64(number) }
        if let number = value as? Double { return Int64(number) }
        if let number = value as? NSNumber { return number.int64Value }
        if let text = value as? String { return Int64(text) }
        return nil
    }

    static func double(_ value: Any?) -> Double? {
        if let number = value as? Double { return number }
        if let number = value as? Int64 { return Double(number) }
        if let number = value as? Int { return Double(number) }
        if let number = value as? NSNumber { return number.doubleValue }
        return nil
    }

    static func quoted(_ identifier: String) -> String {
        "\"" + identifier.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
}

enum SandboxDate {
    static let appleEpoch = 978_307_200.0

    /// Converts a numeric timestamp without knowing which epoch an app chose.
    static func fromFlexible(_ raw: Double?) -> Date? {
        guard let raw, raw.isFinite, raw > 0 else { return nil }
        var value = raw
        if value > 1e14 {
            value /= 1_000_000_000
        } else if value > 1e10 {
            value /= 1_000
        }
        if value < 1_300_000_000 {
            value += appleEpoch
        }
        return validated(Date(timeIntervalSince1970: value))
    }

    /// Chromium timestamps: microseconds since 1601-01-01 UTC.
    static func fromChromium(_ raw: Double?) -> Date? {
        guard let raw, raw.isFinite, raw > 0 else { return nil }
        return validated(Date(timeIntervalSince1970: raw / 1_000_000 - 11_644_473_600))
    }

    /// Firefox visit dates: microseconds since 1970.
    static func fromUnixMicroseconds(_ raw: Double?) -> Date? {
        guard let raw, raw.isFinite, raw > 0 else { return nil }
        return validated(Date(timeIntervalSince1970: raw / 1_000_000))
    }

    /// Apple/Core Data timestamps: seconds since 2001-01-01.
    static func fromAppleSeconds(_ raw: Double?) -> Date? {
        guard let raw, raw.isFinite, raw > 0 else { return nil }
        return validated(Date(timeIntervalSince1970: raw + appleEpoch))
    }

    private static func validated(_ date: Date) -> Date? {
        let seconds = date.timeIntervalSince1970
        guard seconds > 946_684_800, seconds < 4_102_444_800 else { return nil }
        return date
    }
}
