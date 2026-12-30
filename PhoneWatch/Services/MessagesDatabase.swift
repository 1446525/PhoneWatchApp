//
//  MessagesDatabase.swift
//  PhoneWatch
//
//  Reads recent messages out of a copied sms.db. Only public SQLite is used, and every optional
//  column is looked up first so the reader keeps working when Apple changes the schema.
//

import Foundation
import SQLite3

enum MessagesDatabase {
    private static let appleEpoch = 978_307_200.0

    static func recentMessages(databasePath: String, limit: Int) -> [SandboxMessage] {
        var handle: OpaquePointer?
        guard sqlite3_open_v2(databasePath, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
              let db = handle else {
            sqlite3_close(handle)
            return []
        }
        defer { sqlite3_close(db) }

        let tables = queryStrings(db, sql: "SELECT name FROM sqlite_master WHERE type = 'table'")
        guard tables.contains("message") else { return [] }

        let messageColumns = columnNames(db, table: "message")
        guard !messageColumns.isEmpty else { return [] }
        let handleColumns = columnNames(db, table: "handle")
        let chatColumns = columnNames(db, table: "chat")
        let joinColumns = columnNames(db, table: "chat_message_join")

        var fieldSQL: [String] = []
        var names: [String] = []
        var joins: [String] = []

        func add(_ name: String, _ expression: String) {
            names.append(name)
            fieldSQL.append("\(expression) AS \(name)")
        }

        add("rowid", "m.ROWID")
        if messageColumns.contains("guid") { add("guid", "m.guid") }
        if messageColumns.contains("text") { add("text", "m.text") }
        if messageColumns.contains("attributedBody") { add("body", "m.attributedBody") }
        if messageColumns.contains("date") { add("date", "m.date") }
        if messageColumns.contains("is_from_me") { add("from_me", "m.is_from_me") }
        if messageColumns.contains("service") { add("service", "m.service") }
        if messageColumns.contains("cache_has_attachments") { add("has_attachments", "m.cache_has_attachments") }

        if messageColumns.contains("handle_id"), handleColumns.contains("id") {
            joins.append("LEFT JOIN handle h ON h.ROWID = m.handle_id")
            add("sender_handle", "h.id")
        }
        let hasChatJoin = joinColumns.contains("message_id") && joinColumns.contains("chat_id")
            && chatColumns.contains("chat_identifier")
        if hasChatJoin {
            joins.append("LEFT JOIN chat_message_join cmj ON cmj.message_id = m.ROWID")
            joins.append("LEFT JOIN chat c ON c.ROWID = cmj.chat_id")
            add("chat_identifier", "c.chat_identifier")
            if chatColumns.contains("display_name") { add("chat_name", "c.display_name") }
        }

        let orderColumn = messageColumns.contains("date") ? "m.date" : "m.ROWID"
        let sql = "SELECT \(fieldSQL.joined(separator: ", ")) FROM message m "
            + "\(joins.joined(separator: " ")) ORDER BY \(orderColumn) DESC LIMIT ?"

        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let stmt = statement else {
            sqlite3_finalize(statement)
            return []
        }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int(stmt, 1, Int32(max(limit, 1)))

        let index = Dictionary(uniqueKeysWithValues: names.enumerated().map { ($0.element, Int32($0.offset)) })

        func text(_ name: String) -> String? {
            guard let column = index[name], sqlite3_column_type(stmt, column) != SQLITE_NULL,
                  let pointer = sqlite3_column_text(stmt, column) else { return nil }
            return String(cString: pointer)
        }
        func int64(_ name: String) -> Int64? {
            guard let column = index[name], sqlite3_column_type(stmt, column) != SQLITE_NULL else { return nil }
            return sqlite3_column_int64(stmt, column)
        }
        func blob(_ name: String) -> Data? {
            guard let column = index[name], sqlite3_column_type(stmt, column) == SQLITE_BLOB,
                  let bytes = sqlite3_column_blob(stmt, column) else { return nil }
            let count = Int(sqlite3_column_bytes(stmt, column))
            return Data(bytes: bytes, count: count)
        }

        var messages: [SandboxMessage] = []
        var seen = Set<String>()

        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let sentAt = appleDate(int64("date")) else { continue }

            var body = text("text")?.pwTrimmed
            if body == nil, let attributed = blob("body") {
                body = attributedBodyText(attributed)?.pwTrimmed
            }
            if body == nil {
                if (int64("has_attachments") ?? 0) != 0 {
                    body = "Attachment"
                } else {
                    continue
                }
            }
            guard let body, !body.isEmpty else { continue }

            let fromMe = (int64("from_me") ?? 0) != 0
            let handle = text("sender_handle")?.pwTrimmed
            let chatIdentifier = text("chat_identifier")?.pwTrimmed
            let chatName = text("chat_name")?.pwTrimmed
            let conversation = chatName ?? chatIdentifier
            let sender = fromMe ? "" : (handle ?? chatIdentifier ?? "Unknown")
            let identifier = text("guid")?.pwTrimmed ?? "msg-\(int64("rowid") ?? 0)"
            guard !seen.contains(identifier) else { continue }
            seen.insert(identifier)

            let service = serviceLabel(text("service"))
            messages.append(
                SandboxMessage(
                    id: String(identifier.prefix(80)),
                    sender: String(sender.prefix(80)),
                    conversation: conversation.map { String($0.prefix(80)) },
                    text: String(body.prefix(240)),
                    service: service,
                    isFromMe: fromMe,
                    sentAt: sentAt,
                    source: "Messages"
                )
            )
            if messages.count >= limit { break }
        }
        return messages
    }

    // MARK: - Helpers

    private static func serviceLabel(_ raw: String?) -> String {
        switch raw?.lowercased() {
        case "imessage": return "iMessage"
        case "sms": return "SMS"
        case "rcs": return "RCS"
        case let other? where !other.isEmpty: return other.capitalized
        default: return "SMS"
        }
    }

    private static func appleDate(_ value: Int64?) -> Date? {
        guard let value, value > 0 else { return nil }
        let raw = Double(value)
        let seconds = raw > 1_000_000_000_000 ? raw / 1_000_000_000 : raw
        let date = Date(timeIntervalSince1970: seconds + appleEpoch)
        guard date.timeIntervalSince1970 > 946_684_800 else { return nil } // before 2000, not a real date
        return date
    }

    private static func queryStrings(_ db: OpaquePointer, sql: String) -> Set<String> {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let stmt = statement else {
            sqlite3_finalize(statement)
            return []
        }
        defer { sqlite3_finalize(stmt) }
        var values = Set<String>()
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let pointer = sqlite3_column_text(stmt, 0) {
                values.insert(String(cString: pointer))
            }
        }
        return values
    }

    private static func columnNames(_ db: OpaquePointer, table: String) -> Set<String> {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "PRAGMA table_info(\(table))", -1, &statement, nil) == SQLITE_OK,
              let stmt = statement else {
            sqlite3_finalize(statement)
            return []
        }
        defer { sqlite3_finalize(stmt) }
        var names = Set<String>()
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let pointer = sqlite3_column_text(stmt, 1) {
                names.insert(String(cString: pointer))
            }
        }
        return names
    }

    /// Best-effort decode of the typedstream in attributedBody, used when `text` is empty.
    /// Layout: class chain ends in "NSString", then a 0x2B marker and a typedstream length prefix.
    private static func attributedBodyText(_ data: Data) -> String? {
        guard let marker = data.range(of: Data("NSString".utf8)) else { return nil }
        let searchStart = marker.upperBound
        let searchEnd = min(data.count, searchStart + 24)
        guard searchStart < searchEnd,
              let plusIndex = data[searchStart..<searchEnd].firstIndex(of: 0x2B) else { return nil }
        var index = plusIndex + 1
        guard index < data.count else { return nil }
        var length = 0
        let first = Int(data[index])
        index += 1
        if first == 0x81 {
            guard index + 1 < data.count else { return nil }
            length = Int(data[index]) | (Int(data[index + 1]) << 8)
            index += 2
        } else if first == 0x82 {
            guard index + 3 < data.count else { return nil }
            length = Int(data[index]) | (Int(data[index + 1]) << 8)
                | (Int(data[index + 2]) << 16) | (Int(data[index + 3]) << 24)
            index += 4
        } else {
            length = first
        }
        guard length > 0, index + length <= data.count else { return nil }
        return String(data: data[index..<(index + length)], encoding: .utf8)
    }
}
