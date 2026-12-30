//
//  AppDataReaders.swift
//  PhoneWatch
//
//  Readers for the databases and preferences found in other apps' containers: browser history,
//  other messaging apps, and the Apple stores for calls, calendar, contacts, notes and reminders.
//  Every reader checks the tables and columns it needs first and returns nothing when a store has
//  another shape, so a probe that finds no data never breaks the scan.
//

import Foundation

enum AppDataReaders {
    private static let maxBrowserVisits = 40
    private static let maxMessages = 40
    private static let maxNotes = 30
    private static let maxEvents = 30
    private static let maxCalls = 30
    private static let maxReminders = 20
    private static let maxContacts = 60

    // MARK: - Browser history

    static func browserVisits(from url: URL, browserName: String?) -> [SandboxBrowserVisit] {
        guard let db = SandboxSQLite(path: url.path) else { return [] }
        let tables = db.tableNames()
        if tables.contains("history_visits"), tables.contains("history_items") {
            return safariVisits(db)
        }
        if tables.contains("urls"), tables.contains("visits") {
            return chromiumVisits(db, name: browserName ?? "Chrome")
        }
        if tables.contains("moz_places"), tables.contains("moz_historyvisits") {
            return firefoxVisits(db)
        }
        return []
    }

    private static func safariVisits(_ db: SandboxSQLite) -> [SandboxBrowserVisit] {
        let itemColumns = db.columnNames(of: "history_items")
        let visitColumns = db.columnNames(of: "history_visits")
        guard visitColumns.contains("visit_time"), visitColumns.contains("history_item"), itemColumns.contains("url") else {
            return []
        }
        let titleExpression: String
        if visitColumns.contains("title"), itemColumns.contains("title") {
            titleExpression = "COALESCE(v.title, i.title, '')"
        } else if visitColumns.contains("title") {
            titleExpression = "COALESCE(v.title, '')"
        } else if itemColumns.contains("title") {
            titleExpression = "COALESCE(i.title, '')"
        } else {
            titleExpression = "''"
        }
        let rows = db.query(
            "SELECT v.visit_time AS visited, i.url AS url, \(titleExpression) AS title " +
            "FROM history_visits v JOIN history_items i ON i.id = v.history_item " +
            "ORDER BY v.visit_time DESC LIMIT 80"
        )
        return rows.compactMap { row in
            guard let urlString = SandboxSQLite.string(row["url"]),
                  let visitedAt = SandboxDate.fromAppleSeconds(SandboxSQLite.double(row["visited"])) else { return nil }
            return makeVisit(browser: "Safari", url: urlString, title: SandboxSQLite.string(row["title"]), date: visitedAt)
        }
    }

    private static func chromiumVisits(_ db: SandboxSQLite, name: String) -> [SandboxBrowserVisit] {
        let urlColumns = db.columnNames(of: "urls")
        let visitColumns = db.columnNames(of: "visits")
        guard urlColumns.contains("url"), visitColumns.contains("visit_time"), visitColumns.contains("url") else { return [] }
        let titleExpression = urlColumns.contains("title") ? "COALESCE(u.title, '')" : "''"
        let rows = db.query(
            "SELECT v.visit_time AS visited, u.url AS url, \(titleExpression) AS title " +
            "FROM visits v JOIN urls u ON u.id = v.url ORDER BY v.visit_time DESC LIMIT 80"
        )
        return rows.compactMap { row in
            guard let urlString = SandboxSQLite.string(row["url"]),
                  let visitedAt = SandboxDate.fromChromium(SandboxSQLite.double(row["visited"])) else { return nil }
            return makeVisit(browser: name, url: urlString, title: SandboxSQLite.string(row["title"]), date: visitedAt)
        }
    }

    private static func firefoxVisits(_ db: SandboxSQLite) -> [SandboxBrowserVisit] {
        let placeColumns = db.columnNames(of: "moz_places")
        let visitColumns = db.columnNames(of: "moz_historyvisits")
        guard placeColumns.contains("url"), visitColumns.contains("visit_date"), visitColumns.contains("place_id") else { return [] }
        let titleExpression = placeColumns.contains("title") ? "COALESCE(p.title, '')" : "''"
        let rows = db.query(
            "SELECT v.visit_date AS visited, p.url AS url, \(titleExpression) AS title " +
            "FROM moz_historyvisits v JOIN moz_places p ON p.id = v.place_id ORDER BY v.visit_date DESC LIMIT 80"
        )
        return rows.compactMap { row in
            guard let urlString = SandboxSQLite.string(row["url"]),
                  let visitedAt = SandboxDate.fromUnixMicroseconds(SandboxSQLite.double(row["visited"])) else { return nil }
            return makeVisit(browser: "Firefox", url: urlString, title: SandboxSQLite.string(row["title"]), date: visitedAt)
        }
    }

    private static func makeVisit(browser: String, url: String, title: String?, date: Date) -> SandboxBrowserVisit? {
        let trimmed = url.pwTrimmed
        guard trimmed.count > 3, let parsed = URL(string: trimmed),
              let scheme = parsed.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        let host = (parsed.host ?? "").lowercased()
        let domain = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        guard !domain.isEmpty else { return nil }
        return SandboxBrowserVisit(
            id: String("\(browser)-\(Int(date.timeIntervalSince1970))-\(trimmed)".prefix(160)),
            browser: browser,
            domain: domain,
            url: String(trimmed.prefix(400)),
            title: title?.pwNilIfEmpty.map { String($0.prefix(160)) },
            visitedAt: date
        )
    }

    // MARK: - Other messaging apps

    static func whatsAppMessages(from url: URL) -> [SandboxMessage] {
        guard let db = SandboxSQLite(path: url.path) else { return [] }
        let tables = db.tableNames()
        guard tables.contains("ZWAMESSAGE") else { return [] }
        let messageColumns = db.columnNames(of: "ZWAMESSAGE")
        guard messageColumns.contains("ZTEXT"), messageColumns.contains("ZMESSAGEDATE") else { return [] }

        var select = ["m.Z_PK AS rowid", "m.ZTEXT AS text", "m.ZMESSAGEDATE AS date"]
        var joins = ""
        if tables.contains("ZWACHATSESSION"), messageColumns.contains("ZCHATSESSION") {
            let sessionColumns = db.columnNames(of: "ZWACHATSESSION")
            joins = "LEFT JOIN ZWACHATSESSION s ON s.Z_PK = m.ZCHATSESSION"
            if sessionColumns.contains("ZPARTNERNAME") {
                select.append("COALESCE(s.ZPARTNERNAME, '') AS session_name")
            }
            if sessionColumns.contains("ZCONTACTJID") {
                select.append("COALESCE(s.ZCONTACTJID, '') AS session_jid")
            }
        }
        if messageColumns.contains("ZISFROMME") {
            select.append("COALESCE(m.ZISFROMME, 0) AS from_me")
        }
        if messageColumns.contains("ZFROMJID") {
            select.append("COALESCE(m.ZFROMJID, '') AS from_jid")
        }

        let rows = db.query("SELECT \(select.joined(separator: ", ")) FROM ZWAMESSAGE m \(joins) ORDER BY m.ZMESSAGEDATE DESC LIMIT 60")
        var messages: [SandboxMessage] = []
        for row in rows {
            guard let text = SandboxSQLite.string(row["text"])?.pwTrimmed, !text.isEmpty,
                  let sentAt = SandboxDate.fromFlexible(SandboxSQLite.double(row["date"])) else { continue }
            let fromMe = (SandboxSQLite.int64(row["from_me"]) ?? 0) != 0
            let sessionName = SandboxSQLite.string(row["session_name"])?.pwNilIfEmpty
            let sessionJID = cleanWhatsAppID(SandboxSQLite.string(row["session_jid"]))
            let fromJID = cleanWhatsAppID(SandboxSQLite.string(row["from_jid"]))
            let conversation = sessionName ?? sessionJID
            let sender = fromMe ? "" : (fromJID ?? sessionJID ?? "Unknown")
            let rowID = SandboxSQLite.int64(row["rowid"]) ?? 0
            messages.append(SandboxMessage(
                id: "wa-\(rowID)",
                sender: String(sender.prefix(80)),
                conversation: conversation.map { String($0.prefix(80)) },
                text: String(text.prefix(240)),
                service: "WhatsApp",
                isFromMe: fromMe,
                sentAt: sentAt,
                source: "WhatsApp"
            ))
            if messages.count >= maxMessages { break }
        }
        return messages
    }

    private static func cleanWhatsAppID(_ raw: String?) -> String? {
        guard let raw = raw?.pwTrimmed, !raw.isEmpty else { return nil }
        let base = raw.split(separator: "@").first.map(String.init) ?? raw
        let digits = base.filter { $0.isNumber || $0 == "+" }
        return digits.isEmpty ? String(base.prefix(60)) : String(digits.prefix(60))
    }

    /// Best-effort reader for Telegram and Signal stores: looks for a message table and the usual
    /// text/date/outgoing columns. Returns nothing when the store is encrypted or shaped differently.
    static func thirdPartyMessages(from url: URL, service: String) -> [SandboxMessage] {
        guard let db = SandboxSQLite(path: url.path) else { return [] }
        let tables = db.tableNames()
        let candidates = tables.filter { table in
            let lower = table.lowercased()
            return lower == "message" || lower == "messages" || lower == "tgmessage" || lower == "ts_message"
        }.sorted()
        for table in candidates {
            let columns = db.columnNames(of: table)
            let lowerMap = Dictionary(uniqueKeysWithValues: columns.map { ($0.lowercased(), $0) })
            guard let textColumn = ["text", "zttext", "body", "content", "message"].compactMap({ lowerMap[$0] }).first,
                  let dateColumn = ["date", "messagedate", "timestamp", "created_at", "zdate", "ztimestamp", "sentat"]
                    .compactMap({ lowerMap[$0] }).first else { continue }
            var select = ["\(SandboxSQLite.quoted(textColumn)) AS text", "\(SandboxSQLite.quoted(dateColumn)) AS date"]
            if let column = ["isfromme", "is_from_me", "out", "is_outgoing", "outgoing"].compactMap({ lowerMap[$0] }).first {
                select.append("\(SandboxSQLite.quoted(column)) AS from_me")
            }
            if let column = ["sender", "from_id", "fromjid", "from_jid", "address", "author"].compactMap({ lowerMap[$0] }).first {
                select.append("\(SandboxSQLite.quoted(column)) AS sender")
            }
            let rows = db.query(
                "SELECT \(select.joined(separator: ", ")) FROM \(SandboxSQLite.quoted(table)) " +
                "ORDER BY \(SandboxSQLite.quoted(dateColumn)) DESC LIMIT 60"
            )
            var messages: [SandboxMessage] = []
            for row in rows {
                guard let text = SandboxSQLite.string(row["text"])?.pwTrimmed, !text.isEmpty,
                      let sentAt = SandboxDate.fromFlexible(SandboxSQLite.double(row["date"])) else { continue }
                let fromMe = (SandboxSQLite.int64(row["from_me"]) ?? 0) != 0
                let sender = SandboxSQLite.string(row["sender"])?.pwNilIfEmpty ?? ""
                messages.append(SandboxMessage(
                    id: String("\(service.lowercased())-\(Int(sentAt.timeIntervalSince1970))-\(messages.count)".prefix(80)),
                    sender: String(sender.prefix(80)),
                    conversation: nil,
                    text: String(text.prefix(240)),
                    service: service,
                    isFromMe: fromMe,
                    sentAt: sentAt,
                    source: service
                ))
                if messages.count >= maxMessages { break }
            }
            if !messages.isEmpty { return messages }
        }
        return []
    }

    // MARK: - Notes

    static func notes(from url: URL) -> [SandboxNote] {
        guard let db = SandboxSQLite(path: url.path) else { return [] }
        let tables = db.tableNames()
        guard tables.contains("ZNOTE") else { return [] }
        let columns = db.columnNames(of: "ZNOTE")
        let titleColumns = ["ZTITLE1", "ZTITLE2", "ZTITLE"].filter { columns.contains($0) }
        guard !titleColumns.isEmpty else { return [] }
        let titleExpression = "COALESCE(\(titleColumns.map { SandboxSQLite.quoted($0) }.joined(separator: ", ")), '')"
        let dateColumn = ["ZMODIFICATIONDATE1", "ZCREATIONDATE1", "ZMODIFICATIONDATE"].first { columns.contains($0) }
        var select = ["Z_PK AS rowid", "\(titleExpression) AS title"]
        if let dateColumn { select.append("\(SandboxSQLite.quoted(dateColumn)) AS date") }
        let orderColumn = dateColumn ?? "Z_PK"
        let rows = db.query(
            "SELECT \(select.joined(separator: ", ")) FROM ZNOTE ORDER BY \(SandboxSQLite.quoted(orderColumn)) DESC LIMIT 60"
        )
        var notes: [SandboxNote] = []
        for row in rows {
            let title = SandboxSQLite.string(row["title"])?.pwTrimmed
            let date = SandboxDate.fromFlexible(SandboxSQLite.double(row["date"])) ?? Date(timeIntervalSince1970: 0)
            notes.append(SandboxNote(
                id: "note-\(SandboxSQLite.int64(row["rowid"]) ?? Int64(notes.count))",
                title: String((title?.isEmpty == false ? title! : "Untitled note").prefix(160)),
                modifiedAt: date
            ))
            if notes.count >= maxNotes { break }
        }
        return notes
    }

    // MARK: - Calendar

    static func calendarEvents(from url: URL, now: Date = Date()) -> [SandboxCalendarEvent] {
        guard let db = SandboxSQLite(path: url.path) else { return [] }
        let tables = db.tableNames()
        guard tables.contains("CalendarItem") else { return [] }
        let columns = db.columnNames(of: "CalendarItem")
        guard let startColumn = ["start_date", "startDate", "ZSTARTDATE"].first(where: { columns.contains($0) }) else { return [] }
        var select = ["ROWID AS rowid", "\(SandboxSQLite.quoted(startColumn)) AS start"]
        if let column = ["summary", "title", "ZTITLE"].first(where: { columns.contains($0) }) {
            select.append("\(SandboxSQLite.quoted(column)) AS title")
        }
        if let column = ["end_date", "endDate"].first(where: { columns.contains($0) }) {
            select.append("\(SandboxSQLite.quoted(column)) AS end")
        }
        if let column = ["all_day", "allDay"].first(where: { columns.contains($0) }) {
            select.append("\(SandboxSQLite.quoted(column)) AS all_day")
        }
        if let column = ["location", "ZLOCATION"].first(where: { columns.contains($0) }) {
            select.append("\(SandboxSQLite.quoted(column)) AS location")
        }
        let rows = db.query(
            "SELECT \(select.joined(separator: ", ")) FROM CalendarItem ORDER BY \(SandboxSQLite.quoted(startColumn)) DESC LIMIT 400"
        )
        let earliest = now.addingTimeInterval(-3 * 86_400)
        let latest = now.addingTimeInterval(14 * 86_400)
        var events: [SandboxCalendarEvent] = []
        for row in rows {
            guard let title = SandboxSQLite.string(row["title"])?.pwTrimmed, !title.isEmpty,
                  let start = SandboxDate.fromFlexible(SandboxSQLite.double(row["start"])),
                  start >= earliest, start <= latest else { continue }
            let end = SandboxDate.fromFlexible(SandboxSQLite.double(row["end"]))
            events.append(SandboxCalendarEvent(
                id: "event-\(SandboxSQLite.int64(row["rowid"]) ?? Int64(events.count))",
                title: String(title.prefix(160)),
                start: start,
                end: end,
                allDay: (SandboxSQLite.int64(row["all_day"]) ?? 0) != 0,
                location: SandboxSQLite.string(row["location"])?.pwNilIfEmpty.map { String($0.prefix(120)) }
            ))
            if events.count >= 120 { break }
        }
        events.sort { $0.start < $1.start }
        let upcoming = events.filter { event in
            if let end = event.end { return end >= now }
            return event.start >= now
        }
        return Array((upcoming.isEmpty ? events : upcoming).prefix(maxEvents))
    }

    // MARK: - Contacts

    static func contacts(from url: URL) -> (count: Int, names: [String])? {
        guard let db = SandboxSQLite(path: url.path) else { return nil }
        let tables = db.tableNames()
        guard tables.contains("ABPerson") else { return nil }
        let columns = db.columnNames(of: "ABPerson")
        var select = ["ROWID AS rowid"]
        if columns.contains("First") { select.append("First AS first") }
        if columns.contains("Last") { select.append("Last AS last") }
        if columns.contains("Organization") { select.append("Organization AS org") }
        guard select.count > 1 else { return nil }
        let rows = db.query("SELECT \(select.joined(separator: ", ")) FROM ABPerson ORDER BY ROWID LIMIT 500")
        var names: [String] = []
        var seen = Set<String>()
        for row in rows {
            let first = SandboxSQLite.string(row["first"])?.pwTrimmed ?? ""
            let last = SandboxSQLite.string(row["last"])?.pwTrimmed ?? ""
            let org = SandboxSQLite.string(row["org"])?.pwTrimmed ?? ""
            let combined = [first, last].filter { !$0.isEmpty }.joined(separator: " ")
            guard let name = combined.pwNilIfEmpty ?? org.pwNilIfEmpty, !seen.contains(name) else { continue }
            seen.insert(name)
            names.append(String(name.prefix(80)))
            if names.count >= maxContacts { break }
        }
        let countRows = db.query("SELECT COUNT(*) AS total FROM ABPerson")
        let total = Int(SandboxSQLite.int64(countRows.first?["total"]) ?? Int64(names.count))
        guard total > 0 else { return nil }
        return (total, names)
    }

    // MARK: - Call history

    static func callHistory(from url: URL) -> [SandboxCall] {
        guard let db = SandboxSQLite(path: url.path) else { return [] }
        let tables = db.tableNames()
        guard tables.contains("ZCALLRECORD") else { return [] }
        let columns = db.columnNames(of: "ZCALLRECORD")
        guard let addressColumn = ["ZADDRESS", "ZADDRESS_NORMALIZED"].first(where: { columns.contains($0) }),
              columns.contains("ZDATE") else { return [] }
        var select = ["Z_PK AS rowid", "\(SandboxSQLite.quoted(addressColumn)) AS address", "ZDATE AS date"]
        if columns.contains("ZDURATION") { select.append("ZDURATION AS duration") }
        if columns.contains("ZORIGINATED") { select.append("ZORIGINATED AS originated") }
        if columns.contains("ZANSWERED") { select.append("ZANSWERED AS answered") }
        let rows = db.query("SELECT \(select.joined(separator: ", ")) FROM ZCALLRECORD ORDER BY ZDATE DESC LIMIT 60")
        var calls: [SandboxCall] = []
        for row in rows {
            guard let number = SandboxSQLite.string(row["address"])?.pwTrimmed, !number.isEmpty,
                  let date = SandboxDate.fromFlexible(SandboxSQLite.double(row["date"])) else { continue }
            let outgoing = (SandboxSQLite.int64(row["originated"]) ?? 0) != 0
            let answered = SandboxSQLite.int64(row["answered"])
            let missed = !outgoing && (answered ?? 1) == 0
            let duration = max(0, Int(SandboxSQLite.double(row["duration"]) ?? 0))
            calls.append(SandboxCall(
                id: "call-\(SandboxSQLite.int64(row["rowid"]) ?? Int64(calls.count))",
                number: String(number.prefix(80)),
                durationSeconds: duration,
                date: date,
                outgoing: outgoing,
                missed: missed
            ))
            if calls.count >= maxCalls { break }
        }
        return calls
    }

    // MARK: - Reminders

    static func reminders(from url: URL) -> [SandboxReminder] {
        guard let db = SandboxSQLite(path: url.path) else { return [] }
        let tables = db.tableNames()
        let candidates = tables.filter { $0.uppercased().contains("REMINDER") }.sorted()
        for table in candidates {
            let columns = db.columnNames(of: table)
            let lowerMap = Dictionary(uniqueKeysWithValues: columns.map { ($0.lowercased(), $0) })
            guard let titleColumn = ["ztitle", "ztitle1", "zname", "zsummary", "title"].compactMap({ lowerMap[$0] }).first else {
                continue
            }
            var select = ["\(SandboxSQLite.quoted(titleColumn)) AS title"]
            var orderColumn: String?
            for key in ["zduedate", "zdate", "zmodificationdate", "zcreationdate", "zduedatecomponents"] {
                if let column = lowerMap[key] {
                    select.append("\(SandboxSQLite.quoted(column)) AS date")
                    orderColumn = column
                    break
                }
            }
            let orderClause = orderColumn.map { " ORDER BY \(SandboxSQLite.quoted($0)) DESC" } ?? ""
            let rows = db.query(
                "SELECT \(select.joined(separator: ", ")) FROM \(SandboxSQLite.quoted(table))\(orderClause) LIMIT 80"
            )
            var result: [SandboxReminder] = []
            for (index, row) in rows.enumerated() {
                guard let title = SandboxSQLite.string(row["title"])?.pwTrimmed, !title.isEmpty else { continue }
                result.append(SandboxReminder(
                    id: "reminder-\(index)",
                    title: String(title.prefix(160)),
                    dueDate: SandboxDate.fromFlexible(SandboxSQLite.double(row["date"]))
                ))
                if result.count >= maxReminders { break }
            }
            if !result.isEmpty { return result }
        }
        return []
    }

    // MARK: - Wi-Fi networks and alarms

    static func wifiNetworks(from url: URL) -> [String] {
        guard let plist = loadPlist(url) else { return [] }
        var names: [String] = []
        func add(_ value: Any?) {
            var text: String?
            if let string = value as? String {
                text = string
            } else if let data = value as? Data {
                text = String(data: data, encoding: .utf8)
            }
            guard let trimmed = text?.pwTrimmed, !trimmed.isEmpty, trimmed.count <= 60, !names.contains(trimmed) else { return }
            names.append(trimmed)
        }
        func collect(_ value: Any, depth: Int) {
            guard depth < 5, names.count < 40 else { return }
            if let dictionary = value as? [String: Any] {
                for (key, child) in dictionary {
                    let lower = key.lowercased()
                    if lower.contains("ssid") {
                        if child is String || child is Data { add(child) } else { collect(child, depth: depth + 1) }
                    } else if lower.contains("network") || lower.contains("known") || lower == "wifi_networks" {
                        collect(child, depth: depth + 1)
                    }
                }
            } else if let array = value as? [Any] {
                for item in array { collect(item, depth: depth + 1) }
            }
        }
        collect(plist, depth: 0)
        return Array(names.prefix(20))
    }

    static func alarms(from url: URL) -> [String] {
        guard let plist = loadPlist(url) else { return [] }
        var items: [Any] = []
        if let dictionary = plist as? [String: Any] {
            for (key, value) in dictionary where key.lowercased().contains("alarm") {
                if let array = value as? [Any] {
                    items.append(contentsOf: array)
                } else if let single = value as? [String: Any] {
                    items.append(single)
                }
            }
        } else if let array = plist as? [Any] {
            items = array
        }
        let timeFormatter = DateFormatter()
        timeFormatter.timeStyle = .short
        timeFormatter.dateStyle = .none
        var results: [String] = []
        for item in items {
            guard let dictionary = item as? [String: Any] else { continue }
            let lower = Dictionary(uniqueKeysWithValues: dictionary.map { ($0.key.lowercased(), $0.value) })
            if let enabled = lower["alarmenabled"] as? Bool, !enabled { continue }
            if let enabled = lower["enabled"] as? Bool, !enabled { continue }
            var date: Date?
            for key in ["alarmdate", "date", "alarmtime", "time", "firetime", "nextfiredate"] {
                if let value = lower[key] as? Date { date = value; break }
            }
            var label = ""
            for key in ["alarmdescription", "label", "title", "name"] {
                if let value = lower[key] as? String, let trimmed = value.pwNilIfEmpty {
                    label = trimmed
                    break
                }
            }
            guard date != nil || !label.isEmpty else { continue }
            let timeText = date.map { timeFormatter.string(from: $0) } ?? "Alarm"
            let text = label.isEmpty ? timeText : "\(timeText) · \(label)"
            if !results.contains(text) { results.append(text) }
            if results.count >= 10 { break }
        }
        return results
    }

    private static func loadPlist(_ url: URL) -> Any? {
        guard let data = try? Data(contentsOf: url), !data.isEmpty else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)
    }
}
