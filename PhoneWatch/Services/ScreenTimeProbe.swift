//
//  ScreenTimeProbe.swift
//  PhoneWatch
//
//  Probes the iPhone's private Screen Time / usage stores through the App Group sandbox bridge
//  (worse_query) to check whether real system-wide Screen Time data can be read without Apple's
//  Family Controls entitlement. Runs off the main thread, reads copies of candidate SQLite files,
//  and reports what it could reach.
//

import Foundation
import SQLite3

final class ScreenTimeProbe {
    static let shared = ScreenTimeProbe()

    private let queue = DispatchQueue(label: "app.phonewatch.screentime.probe", qos: .utility)

    private static let maxEntriesPerDirectory = 140
    private static let maxFilesPerRoot = 400
    private static let maxDepth = 3
    private static let maxContainersPerRoot = 240
    private static let maxDatabases = 10
    private static let maxDatabaseBytes: Int64 = 48_000_000
    private static let maxTargets = 30
    private static let maxTables = 24
    private static let maxNotes = 10

    private static let directTargets: [(path: String, label: String, kind: String)] = [
        ("/private/var/mobile/Library/CoreDuet/Knowledge/knowledgeC.db", "CoreDuet knowledge database", "system path"),
        ("/private/var/mobile/Library/Application Support/com.apple.ScreenTimeAgent", "Screen Time agent data", "system path"),
        ("/private/var/mobile/Library/Application Support/com.apple.ScreenTimeAgent/Store", "Screen Time agent store", "system path"),
        ("/private/var/mobile/Library/Application Support/com.apple.UsageTrackingAgent", "Usage tracking agent data", "system path"),
        ("/private/var/mobile/Library/DeviceActivity", "DeviceActivity data", "system path"),
        ("/private/var/mobile/Library/Application Support/com.apple.deviceactivityd", "DeviceActivity daemon data", "system path")
    ]

    private static let containerRoots: [(path: String, label: String, kind: String)] = [
        ("/private/var/mobile/Containers/Data/InternalDaemon", "Daemon containers", "daemon container"),
        ("/private/var/mobile/Containers/Shared/AppGroup", "App group containers", "app group"),
        ("/private/var/containers/Shared/SystemGroup", "System group containers", "system group"),
        ("/private/var/containers/Data/System", "System containers", "system container")
    ]

    private static let relevantTokens = [
        "screentime", "screen.time", "usagetracking", "usage", "deviceactivity",
        "family", "familycontrols", "familycircle", "rmadmin", "restrictions"
    ]

    private static let interestingFileTokens = [
        "screentime", "screen.time", "knowledge", "usage", "usagetracking",
        "deviceactivity", "rmadmin", "family", "restrictions", "activity"
    ]

    // MARK: - Entry point

    func run() async -> ScreenTimeProbeData {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: self.runLocked())
            }
        }
    }

    private func runLocked() -> ScreenTimeProbeData {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let osVersion = "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"

        guard SandboxBridge.isOperatingSystemSupported else {
            return unavailable(
                "The sandbox bridge works on iOS 26 and 27. This phone is on iOS \(osVersion).",
                osVersion: osVersion
            )
        }
        guard FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SandboxBridge.appGroupIdentifier) != nil else {
            return unavailable(
                "This build of PhoneWatch has no App Group container. Sign it with a provisioning profile that includes App Groups (an enterprise In-House profile, or AltStore/SideStore/Feather) to probe Screen Time data.",
                osVersion: osVersion
            )
        }
        SandboxBridge.prepare()
        guard SandboxBridge.isAvailable else {
            return unavailable(
                "iOS's container manager isn't reachable on this phone.",
                osVersion: osVersion
            )
        }

        var notes: [String] = []
        var targets: [ScreenTimeProbeTarget] = []
        var databases: [ScreenTimeProbeDatabase] = []
        var databasePaths = Set<String>()
        var containersScanned = 0
        var containersReached = 0

        // System paths outside any container.
        for direct in Self.directTargets {
            let result = scanTarget(
                path: direct.path,
                label: direct.label,
                kind: direct.kind,
                identifier: nil,
                maxDepth: Self.maxDepth,
                interestingOnly: false,
                databases: &databases,
                databasePaths: &databasePaths
            )
            if targets.count < Self.maxTargets {
                targets.append(result.target)
            }
        }

        // Containers owned by system daemons and shared groups.
        for root in Self.containerRoots {
            let children = PathLeak.childPaths(of: root.path)
            var rootReached = 0
            var rootRelated = 0

            for child in children.prefix(Self.maxContainersPerRoot) {
                containersScanned += 1
                var identifier: String?
                var accessible = false
                do {
                    try SandboxBridge.withAccess(to: child) { url in
                        accessible = true
                        identifier = Self.containerIdentifier(root: url)
                    }
                } catch {
                    continue
                }
                guard accessible else { continue }
                containersReached += 1
                rootReached += 1

                let related = Self.isRelevantIdentifier(identifier)
                if related { rootRelated += 1 }

                let shouldScan = related || root.kind != "app group"
                guard shouldScan else { continue }
                let before = databases.count
                let result = scanTarget(
                    path: child,
                    label: identifier ?? (child as NSString).lastPathComponent,
                    kind: root.kind,
                    identifier: identifier,
                    maxDepth: related ? Self.maxDepth : 2,
                    interestingOnly: !related,
                    databases: &databases,
                    databasePaths: &databasePaths
                )
                if (related || databases.count > before), targets.count < Self.maxTargets {
                    targets.append(result.target)
                }
            }

            guard notes.count < Self.maxNotes else { continue }
            if children.isEmpty {
                notes.append("\(root.label): none listed at \(root.path)")
            } else {
                var line = "\(root.label): \(children.count) listed, \(rootReached) reached"
                if rootRelated > 0 { line += ", \(rootRelated) Screen Time related" }
                notes.append(line)
            }
        }

        let usageDatabases = databases.filter { ($0.usageRows ?? 0) > 0 }
        let message: String
        if !usageDatabases.isEmpty {
            message = "Found Screen Time usage data in \(usageDatabases.count) database\(usageDatabases.count == 1 ? "" : "s")."
        } else if !databases.isEmpty {
            message = "Reached \(containersReached) containers and found \(databases.count) database\(databases.count == 1 ? "" : "s"), but no app-usage table yet."
        } else {
            message = "The sandbox bridge works, but no Screen Time database was reachable on this phone."
        }

        return ScreenTimeProbeData(
            status: "ok",
            message: message,
            probedAt: Date(),
            osVersion: osVersion,
            bridgeAvailable: true,
            containersScanned: containersScanned,
            containersReached: containersReached,
            notes: notes,
            targets: Array(targets.prefix(Self.maxTargets)),
            databases: Array(databases.prefix(Self.maxDatabases))
        )
    }

    private func unavailable(_ message: String, osVersion: String) -> ScreenTimeProbeData {
        ScreenTimeProbeData(
            status: "unavailable",
            message: message,
            probedAt: Date(),
            osVersion: osVersion,
            bridgeAvailable: false,
            containersScanned: 0,
            containersReached: 0,
            notes: [],
            targets: [],
            databases: []
        )
    }

    // MARK: - Target scanning

    private func scanTarget(
        path: String,
        label: String,
        kind: String,
        identifier: String?,
        maxDepth: Int,
        interestingOnly: Bool,
        databases: inout [ScreenTimeProbeDatabase],
        databasePaths: inout Set<String>
    ) -> (target: ScreenTimeProbeTarget, databasesFound: Int) {
        var info = stat()
        guard lstat(path, &info) == 0 else {
            let code = errno
            let reason = "Not visible from PhoneWatch's sandbox (\(Self.errnoText(code)))"
            return (
                ScreenTimeProbeTarget(
                    path: path,
                    label: label,
                    kind: kind,
                    identifier: identifier,
                    accessible: false,
                    error: reason,
                    fileCount: 0,
                    note: nil
                ),
                0
            )
        }

        var accessible = false
        var errorMessage: String?
        var fileCount = 0
        var skippedNote: String?
        let before = databases.count

        do {
            try SandboxBridge.withAccess(to: path) { root in
                accessible = true
                let files = Self.collectFiles(root: root, maxDepth: maxDepth)
                fileCount = files.count
                for file in files {
                    if databases.count >= Self.maxDatabases { break }
                    if databasePaths.contains(file.path) { continue }
                    if file.name.hasSuffix("-wal") || file.name.hasSuffix("-shm") || file.name.hasSuffix("-journal") {
                        continue
                    }
                    if interestingOnly,
                       !Self.matchesTokens(file.name, Self.interestingFileTokens),
                       !Self.matchesTokens(file.relativePath, Self.interestingFileTokens) {
                        continue
                    }
                    guard Self.isSQLiteFile(file.path) else { continue }
                    guard file.sizeBytes > 0, file.sizeBytes <= Self.maxDatabaseBytes else {
                        skippedNote = "\(file.name) is too large to inspect (\(PWFormatter.formatBytes(file.sizeBytes)))"
                        continue
                    }
                    if let inspected = Self.inspectDatabase(
                        sourcePath: file.path,
                        originalPath: file.path,
                        relativePath: file.relativePath,
                        identifier: identifier,
                        sizeBytes: file.sizeBytes
                    ) {
                        databases.append(inspected)
                        databasePaths.insert(file.path)
                    }
                }
            }
        } catch {
            errorMessage = Self.describe(error)
        }

        return (
            ScreenTimeProbeTarget(
                path: path,
                label: label,
                kind: kind,
                identifier: identifier,
                accessible: accessible,
                error: accessible ? nil : errorMessage,
                fileCount: fileCount,
                note: skippedNote
            ),
            databases.count - before
        )
    }

    // MARK: - Directories

    private struct FoundFile {
        let name: String
        let path: String
        let relativePath: String
        let sizeBytes: Int64
    }

    private static func collectFiles(root: URL, maxDepth: Int) -> [FoundFile] {
        let rootPath = root.path
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: rootPath, isDirectory: &isDirectory), !isDirectory.boolValue {
            var info = stat()
            guard lstat(rootPath, &info) == 0 else { return [] }
            return [
                FoundFile(
                    name: root.lastPathComponent,
                    path: rootPath,
                    relativePath: root.lastPathComponent,
                    sizeBytes: Int64(info.st_size)
                )
            ]
        }

        var results: [FoundFile] = []
        walk(directory: rootPath, rootPath: rootPath, depth: 0, maxDepth: maxDepth, results: &results)
        return results
    }

    private static func walk(directory: String, rootPath: String, depth: Int, maxDepth: Int, results: inout [FoundFile]) {
        guard depth <= maxDepth, results.count < maxFilesPerRoot else { return }
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(atPath: directory) else { return }
        let visible = entries.filter { !$0.hasPrefix(".") }.sorted()
        for name in visible.prefix(maxEntriesPerDirectory) {
            if results.count >= maxFilesPerRoot { break }
            let fullPath = (directory as NSString).appendingPathComponent(name)
            var info = stat()
            guard lstat(fullPath, &info) == 0 else { continue }
            let mode = info.st_mode & S_IFMT
            if mode == S_IFDIR {
                walk(directory: fullPath, rootPath: rootPath, depth: depth + 1, maxDepth: maxDepth, results: &results)
            } else if mode == S_IFREG {
                let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
                let relative = fullPath.hasPrefix(prefix) ? String(fullPath.dropFirst(prefix.count)) : name
                results.append(
                    FoundFile(
                        name: name,
                        path: fullPath,
                        relativePath: relative,
                        sizeBytes: Int64(info.st_size)
                    )
                )
            }
        }
    }

    private static func containerIdentifier(root: URL) -> String? {
        let metadata = root.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
        if let data = try? Data(contentsOf: metadata),
           let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
           let identifier = plist["MCMMetadataIdentifier"] as? String,
           !identifier.isEmpty {
            return identifier
        }
        var buffer = [CChar](repeating: 0, count: 512)
        let length = getxattr(root.path, "com.apple.containermanager.identifier", &buffer, 511, 0, 0)
        if length > 0, let identifier = String(cString: buffer).pwNilIfEmpty {
            return identifier
        }
        return nil
    }

    private static func isRelevantIdentifier(_ identifier: String?) -> Bool {
        guard let identifier else { return false }
        return matchesTokens(identifier, relevantTokens)
    }

    private static func matchesTokens(_ text: String, _ tokens: [String]) -> Bool {
        let lower = text.lowercased()
        return tokens.contains { lower.contains($0) }
    }

    // MARK: - SQLite inspection

    private static func isSQLiteFile(_ path: String) -> Bool {
        guard let handle = FileHandle(forReadingAtPath: path) else { return false }
        defer { try? handle.close() }
        guard let header = try? handle.read(upToCount: 16), header.count >= 16 else { return false }
        return header.starts(with: Data("SQLite format 3\0".utf8))
    }

    private static func inspectDatabase(
        sourcePath: String,
        originalPath: String,
        relativePath: String,
        identifier: String?,
        sizeBytes: Int64
    ) -> ScreenTimeProbeDatabase? {
        let fm = FileManager.default
        let destination = fm.temporaryDirectory.appendingPathComponent("phonewatch-probe-\(UUID().uuidString)", isDirectory: true)
        do {
            try fm.createDirectory(at: destination, withIntermediateDirectories: true)
        } catch {
            return nil
        }
        defer { try? fm.removeItem(at: destination) }

        let copyName = "probe.sqlite"
        let copyURL = destination.appendingPathComponent(copyName)
        do {
            try fm.copyItem(atPath: sourcePath, toPath: copyURL.path)
        } catch {
            return nil
        }
        for suffix in ["-wal", "-shm"] {
            let extra = sourcePath + suffix
            if fm.fileExists(atPath: extra) {
                try? fm.copyItem(atPath: extra, toPath: destination.appendingPathComponent(copyName + suffix).path)
            }
        }

        return inspectCopy(
            at: copyURL.path,
            originalPath: originalPath,
            relativePath: relativePath,
            identifier: identifier,
            sizeBytes: sizeBytes
        )
    }

    private static func inspectCopy(
        at databasePath: String,
        originalPath: String,
        relativePath: String,
        identifier: String?,
        sizeBytes: Int64
    ) -> ScreenTimeProbeDatabase? {
        var handle: OpaquePointer?
        guard sqlite3_open_v2(databasePath, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db = handle else {
            sqlite3_close(handle)
            return nil
        }
        defer { sqlite3_close(db) }

        let tableNames = queryStrings(
            db,
            sql: "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name"
        )
        guard !tableNames.isEmpty else {
            return ScreenTimeProbeDatabase(
                path: originalPath,
                relativePath: relativePath,
                identifier: identifier,
                sizeBytes: sizeBytes,
                tableCount: 0,
                tables: [],
                usageRows: nil,
                apps: nil,
                note: "No tables"
            )
        }

        var tables: [ScreenTimeProbeTable] = []
        var usageRows = 0
        var foundUsage = false
        var apps: [String] = []

        for name in tableNames {
            let notable = isNotableTableName(name)
            if tables.count >= maxTables && !notable { continue }
            let quoted = sqlIdentifier(name)
            let columns = columnNames(db, table: name)
            var rows: Int?
            if columns.contains("ZSTREAMNAME") {
                let usage = queryInt(
                    db,
                    sql: "SELECT COUNT(*) FROM \(quoted) WHERE ZSTREAMNAME IN ('/app/usage','/app/inFocus','/app/webUsage','/app/activity','/app/mediaUsage','/app/intents')"
                ) ?? 0
                if usage > 0 {
                    usageRows += usage
                    foundUsage = true
                    let values = queryStrings(
                        db,
                        sql: "SELECT DISTINCT ZVALUESTRING FROM \(quoted) WHERE ZSTREAMNAME LIKE '/app/%' AND ZVALUESTRING IS NOT NULL LIMIT 12"
                    )
                    for value in values where !apps.contains(value) && apps.count < 8 {
                        apps.append(value)
                    }
                    rows = usage
                }
            }
            if rows == nil, notable, columns.contains(where: { $0.hasPrefix("Z") || $0.contains("bundle") || $0.contains("usage") || $0.contains("start") }) {
                rows = queryInt(db, sql: "SELECT COUNT(*) FROM \(quoted)")
            }
            if tables.count < maxTables || notable {
                tables.append(ScreenTimeProbeTable(name: name, rows: rows))
            }
            if tables.count >= maxTables + 6 { break }
        }

        let note: String?
        if foundUsage {
            note = "Looks like Screen Time usage data"
        } else if tables.contains(where: { isNotableTableName($0.name) }) {
            note = "Screen Time style tables found, no app-usage stream detected"
        } else {
            note = nil
        }

        return ScreenTimeProbeDatabase(
            path: originalPath,
            relativePath: relativePath,
            identifier: identifier,
            sizeBytes: sizeBytes,
            tableCount: tableNames.count,
            tables: Array(tables.prefix(maxTables)),
            usageRows: foundUsage ? usageRows : nil,
            apps: apps.isEmpty ? nil : apps,
            note: note
        )
    }

    private static func isNotableTableName(_ name: String) -> Bool {
        let upper = name.uppercased()
        let tokens = ["OBJECT", "USAGE", "DEVICEACTIVITY", "ACTIVITY", "SCREEN", "FAMILY", "RMADMIN", "RMOBJECT", "USAGETRACKING"]
        return tokens.contains { upper.contains($0) }
    }

    private static func sqlIdentifier(_ name: String) -> String {
        "\"\(name.replacingOccurrences(of: "\"", with: "\"\""))\""
    }

    private static func queryStrings(_ db: OpaquePointer, sql: String, column: Int32 = 0) -> [String] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let stmt = statement else {
            sqlite3_finalize(statement)
            return []
        }
        defer { sqlite3_finalize(stmt) }
        var values: [String] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let pointer = sqlite3_column_text(stmt, column) {
                values.append(String(cString: pointer))
            }
        }
        return values
    }

    private static func queryInt(_ db: OpaquePointer, sql: String) -> Int? {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let stmt = statement else {
            sqlite3_finalize(statement)
            return nil
        }
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
        return Int(sqlite3_column_int64(stmt, 0))
    }

    private static func columnNames(_ db: OpaquePointer, table: String) -> [String] {
        queryStrings(db, sql: "PRAGMA table_info(\(sqlIdentifier(table)))", column: 1)
    }

    private static func describe(_ error: Error) -> String {
        if let bridge = error as? SandboxBridgeError {
            return bridge.message
        }
        return error.localizedDescription
    }

    private static func errnoText(_ code: Int32) -> String {
        guard let pointer = strerror(code) else { return "errno \(code)" }
        return String(cString: pointer)
    }
}
