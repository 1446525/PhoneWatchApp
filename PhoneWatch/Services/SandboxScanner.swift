//
//  SandboxScanner.swift
//  PhoneWatch
//
//  Uses the App Group sandbox bridge (worse_query) to look inside other apps' containers on the
//  monitored phone: Messages and other messaging apps, browser history, installed apps and their
//  storage, documents, and the Apple app data that lives in reachable containers (calls, calendar,
//  contacts, notes, reminders, Wi-Fi networks and alarms).
//

import Foundation
import UIKit

final class SandboxScanner {
    static let shared = SandboxScanner()

    private let queue = DispatchQueue(label: "app.phonewatch.sandbox.scan", qos: .utility)

    private var containersByRoot: [String: [String]] = [:]
    private var containersRefreshedAt: Date?
    private var lastResult: SandboxData?
    private var lastScanAt: Date?

    private var messagesSignature: String?
    private var cachedMessages: [SandboxMessage] = []
    private var cachedApps: [SandboxApp] = []
    private var lastAppsScanAt: Date?
    private var cachedAppScreens: [AppScreenSnapshot] = []
    private var lastAppScreensScanAt: Date?

    private static let appRoot = "/private/var/mobile/Containers/Data/Application"
    private static let appGroupRoot = "/private/var/mobile/Containers/Shared/AppGroup"
    private static let daemonRoot = "/private/var/mobile/Containers/Data/InternalDaemon"
    private static let pluginRoot = "/private/var/mobile/Containers/Data/PluginKitPlugin"
    private static let systemGroupRoot = "/private/var/containers/Shared/SystemGroup"
    private static let systemDataRoot = "/private/var/containers/Data/System"

    private static let maxMessages = 90
    private static let maxFiles = 90
    private static let maxFilesPerContainer = 40
    private static let maxEntriesPerDirectory = 120
    private static let maxDepth = 3
    private static let maxBrowserVisits = 60
    private static let maxApps = 80
    private static let maxContacts = 60
    private static let containersRefreshInterval: TimeInterval = 30 * 60
    private static let appsRefreshInterval: TimeInterval = 15 * 60

    private static let watchNames: Set<String> = [
        "sms.db", "history.db", "history", "places.sqlite", "chatstorage.sqlite", "telegram.sqlite",
        "notestore.sqlite", "calendar.sqlitedb", "addressbook.sqlitedb", "callhistory.storedata",
        "dataaccess.sqlite", "reminders.sqlite", "com.apple.mobiletimer.plist",
        "com.apple.wifi.known-networks.plist", "com.apple.wifi.plist"
    ]

    private static let directCandidates: [String] = [
        "Library/SMS/sms.db",
        "Library/Safari/History.db",
        "Library/Notes/NoteStore.sqlite",
        "NoteStore.sqlite",
        "Library/AddressBook/AddressBook.sqlitedb",
        "AddressBook.sqlitedb",
        "Library/CallHistoryDB/CallHistory.storedata",
        "CallHistory.storedata",
        "Library/Telegram/Telegram.sqlite",
        "Telegram.sqlite",
        "Library/db.sqlite",
        "Library/ChatStorage.sqlite",
        "Library/Message/ChatStorage.sqlite",
        "Documents/ChatStorage.sqlite",
        "Library/Application Support/Google/Chrome/Default/History",
        "Library/Application Support/Google/Chrome/History",
        "Calendar.sqlitedb",
        "Library/Calendar/Calendar.sqlitedb",
        "DataAccess.sqlite",
        "Reminders.sqlite",
        "Library/Preferences/com.apple.mobiletimer.plist",
        "Library/Preferences/com.apple.wifi.known-networks.plist",
        "Library/Preferences/com.apple.wifi.plist"
    ]

    private static let skippedDirectories: Set<String> = [
        "caches", "tmp", "logs", "httpstorages", "cookies", "webkit", "snapshots",
        "saved application state", "storekit", "bundle"
    ]

    private struct Container {
        enum Kind { case app, appGroup, daemon, plugin, systemGroup, system }
        let path: String
        let kind: Kind
        var id: String { URL(fileURLWithPath: path).lastPathComponent }
    }

    private struct MessageSource {
        let directory: URL
        let signature: String
    }

    private struct FileReadResult {
        var browser: [SandboxBrowserVisit] = []
        var messages: [SandboxMessage] = []
        var calls: [SandboxCall]?
        var events: [SandboxCalendarEvent]?
        var notes: [SandboxNote]?
        var reminders: [SandboxReminder]?
        var contacts: (count: Int, names: [String])?
        var wifiNetworks: [String]?
        var alarms: [String]?
    }

    // MARK: - Entry point

    func collect(minimumInterval: TimeInterval = 90) async -> SandboxData {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: self.collectLocked(minimumInterval: minimumInterval))
            }
        }
    }

    private func collectLocked(minimumInterval: TimeInterval) -> SandboxData {
        if minimumInterval > 0, let lastResult, let lastScanAt,
           Date().timeIntervalSince(lastScanAt) < minimumInterval {
            return lastResult
        }
        lastScanAt = Date()

        guard SandboxBridge.isOperatingSystemSupported else {
            let version = ProcessInfo.processInfo.operatingSystemVersion
            return finish(
                status: "unavailable",
                message: "The sandbox bridge works on iOS 26 and 27. This phone is on iOS \(version.majorVersion).\(version.minorVersion)."
            )
        }
        guard FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SandboxBridge.appGroupIdentifier) != nil else {
            return finish(
                status: "unavailable",
                message: "This build of PhoneWatch has no App Group container. Sign it with a provisioning profile that includes App Groups (an enterprise In-House profile, or AltStore/SideStore/Feather) to read other apps."
            )
        }
        SandboxBridge.prepare()
        guard SandboxBridge.isAvailable else {
            return finish(status: "unavailable", message: "iOS's container manager isn't reachable on this phone.")
        }

        let containers = containersLocked()
        guard !containers.isEmpty else {
            return finish(
                status: "unavailable",
                message: "PhoneWatch couldn't list the app containers on this phone. The sandbox bridge works on iOS 26.0–26.7 and 27.x."
            )
        }

        let scanApps = cachedApps.isEmpty || lastAppsScanAt.map { Date().timeIntervalSince($0) > Self.appsRefreshInterval } ?? true
        var scannedApps: [SandboxApp] = []
        var reached = 0
        var foundMessagesContainer = false
        var pendingMessageSource: MessageSource?
        var messagesFromApps: [SandboxMessage] = []
        var browserVisits: [SandboxBrowserVisit] = []
        var files: [SandboxFile] = []
        var extras = SandboxExtras()
        let ownID = URL(fileURLWithPath: NSHomeDirectory()).lastPathComponent

        for container in containers {
            do {
                try SandboxBridge.withAccess(to: container.path) { root in
                    reached += 1
                    if container.kind == .app && container.id == ownID { return }

                    let bundleID = self.identifier(for: container, root: root)
                    let found = self.probeFiles(in: root)

                    if let smsURL = found.first(where: { $0.lastPathComponent.lowercased() == "sms.db" }) {
                        foundMessagesContainer = true
                        let signature = Self.databaseSignature(of: smsURL)
                        if signature != self.messagesSignature,
                           let directory = self.copyMessagesDatabase(from: smsURL.deletingLastPathComponent()) {
                            pendingMessageSource = MessageSource(directory: directory, signature: signature)
                        }
                    }

                    for url in found {
                        let read = self.read(file: url, bundleID: bundleID)
                        browserVisits.append(contentsOf: read.browser)
                        messagesFromApps.append(contentsOf: read.messages)
                        if let calls = read.calls { extras.calls = (extras.calls ?? []) + calls }
                        if let events = read.events { extras.events = (extras.events ?? []) + events }
                        if let notes = read.notes { extras.notes = (extras.notes ?? []) + notes }
                        if let reminders = read.reminders { extras.reminders = (extras.reminders ?? []) + reminders }
                        if let contacts = read.contacts {
                            extras.contacts = (extras.contacts ?? []) + contacts.names
                            extras.contactCount = max(extras.contactCount ?? 0, contacts.count)
                        }
                        if let wifi = read.wifiNetworks { extras.wifiNetworks = (extras.wifiNetworks ?? []) + wifi }
                        if let alarms = read.alarms { extras.alarms = (extras.alarms ?? []) + alarms }
                    }

                    if container.kind == .app {
                        files.append(contentsOf: self.collectFiles(root: root, containerPath: container.path, bundleID: bundleID))
                        if scanApps, let app = self.appEntry(root: root, container: container, bundleID: bundleID) {
                            scannedApps.append(app)
                        }
                    }
                }
            } catch {
                continue
            }
        }

        if let source = pendingMessageSource {
            let database = source.directory.appendingPathComponent("sms.db").path
            cachedMessages = MessagesDatabase.recentMessages(databasePath: database, limit: 60)
            messagesSignature = source.signature
            try? FileManager.default.removeItem(at: source.directory)
        } else if !foundMessagesContainer {
            cachedMessages = []
            messagesSignature = nil
        }

        var apps = cachedApps
        if scanApps {
            apps = Array(scannedApps.sorted { $0.sizeBytes > $1.sizeBytes }.prefix(Self.maxApps))
            cachedApps = apps
            lastAppsScanAt = Date()
        }

        let allMessages = dedupeMessages(cachedMessages + messagesFromApps)
        let sortedFiles = files.sorted { $0.modifiedAt > $1.modifiedAt }
        let browser = dedupeBrowser(browserVisits)
        let finalExtras = finalizedExtras(extras)

        let data = SandboxData(
            status: "ok",
            message: nil,
            scannedAt: Date(),
            containersTotal: containers.count,
            containersReached: reached,
            messages: allMessages,
            files: Array(sortedFiles.prefix(Self.maxFiles)),
            browser: browser.isEmpty ? nil : browser,
            apps: apps.isEmpty ? nil : apps,
            extras: finalExtras
        )
        lastResult = data
        return data
    }

    private func finish(status: String, message: String?) -> SandboxData {
        let data = SandboxData(
            status: status,
            message: message,
            scannedAt: Date(),
            containersTotal: 0,
            containersReached: 0,
            messages: [],
            files: []
        )
        lastResult = data
        return data
    }

    // MARK: - App switcher snapshots

    /// Reads the most recent app-switcher snapshot each app saved in its container. iOS keeps
    /// these images under Library/SplashBoard (and sometimes Library/Caches/Snapshots), so the
    /// sandbox bridge can reach them the same way it reads other apps' databases.
    func collectAppScreenSnapshots(maxCount: Int = 6, minimumInterval: TimeInterval = 30) async -> [AppScreenSnapshot] {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: self.collectAppScreenSnapshotsLocked(maxCount: maxCount, minimumInterval: minimumInterval))
            }
        }
    }

    private func collectAppScreenSnapshotsLocked(maxCount: Int, minimumInterval: TimeInterval) -> [AppScreenSnapshot] {
        if minimumInterval > 0, let last = lastAppScreensScanAt,
           Date().timeIntervalSince(last) < minimumInterval {
            return cachedAppScreens
        }
        guard SandboxBridge.isOperatingSystemSupported,
              FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SandboxBridge.appGroupIdentifier) != nil else {
            return cachedAppScreens
        }
        SandboxBridge.prepare()
        guard SandboxBridge.isAvailable else { return cachedAppScreens }

        struct Candidate {
            let id: String
            let appName: String
            let bundleID: String?
            let capturedAt: Date
            let data: Data
        }

        let containers = containersLocked().filter { $0.kind == .app }
        let ownID = URL(fileURLWithPath: NSHomeDirectory()).lastPathComponent
        var candidates: [Candidate] = []

        for container in containers {
            if container.id == ownID { continue }
            do {
                try SandboxBridge.withAccess(to: container.path) { root in
                    let bundleID = self.resolveBundleID(root: root)
                    if bundleID == "com.phonewatch.monitor" { return }
                    guard let newest = self.newestSnapshotImage(in: root) else { return }
                    let worstDate = candidates.map { $0.capturedAt }.min() ?? .distantPast
                    if candidates.count >= maxCount, newest.modifiedAt <= worstDate { return }
                    guard let data = try? Data(contentsOf: newest.url),
                          !data.isEmpty,
                          data.count <= Self.maxSnapshotImageBytes else { return }
                    let entry = Candidate(
                        id: String("\(bundleID ?? container.id)".prefix(120)),
                        appName: Self.displayName(for: bundleID, containerPath: container.path),
                        bundleID: bundleID,
                        capturedAt: newest.modifiedAt,
                        data: data
                    )
                    if let bundleID {
                        candidates.removeAll { $0.bundleID == bundleID }
                    }
                    candidates.append(entry)
                    candidates.sort { $0.capturedAt > $1.capturedAt }
                    if candidates.count > maxCount {
                        candidates.removeLast(candidates.count - maxCount)
                    }
                }
            } catch {
                continue
            }
        }

        let screens = candidates.compactMap { candidate -> AppScreenSnapshot? in
            guard let jpeg = ScreenCapture.thumbnailJPEG(from: candidate.data) else { return nil }
            return AppScreenSnapshot(
                id: candidate.id,
                appName: candidate.appName,
                bundleID: candidate.bundleID,
                capturedAt: candidate.capturedAt,
                width: jpeg.width,
                height: jpeg.height,
                dataUrl: jpeg.dataUrl
            )
        }
        cachedAppScreens = screens
        lastAppScreensScanAt = Date()
        return screens
    }

    private struct SnapshotImageCandidate {
        let url: URL
        let modifiedAt: Date
    }

    private static let maxSnapshotImageBytes = 8_000_000
    private static let snapshotExtensions: Set<String> = ["png", "jpg", "jpeg", "webp", "heic", "heif"]

    private func newestSnapshotImage(in root: URL) -> SnapshotImageCandidate? {
        let fm = FileManager.default
        let roots = [
            root.appendingPathComponent("Library/SplashBoard/Snapshots", isDirectory: true),
            root.appendingPathComponent("Library/Caches/Snapshots", isDirectory: true)
        ]
        var best: SnapshotImageCandidate?
        var stack: [(URL, Int)] = roots.map { ($0, 0) }
        var visited = 0
        while let (directory, depth) = stack.popLast() {
            guard depth <= 3, visited < 120 else { continue }
            guard let entries = try? fm.contentsOfDirectory(atPath: directory.path) else { continue }
            for name in entries {
                visited += 1
                if visited > 140 { break }
                if name.hasPrefix(".") { continue }
                let full = directory.appendingPathComponent(name)
                guard let info = Self.fileInfo(at: full.path) else { continue }
                if info.isDirectory {
                    stack.append((full, depth + 1))
                } else if info.isRegular, info.size >= 1024,
                          Self.snapshotExtensions.contains(full.pathExtension.lowercased()) {
                    if best == nil || info.modifiedAt > best!.modifiedAt {
                        best = SnapshotImageCandidate(url: full, modifiedAt: info.modifiedAt)
                    }
                }
            }
        }
        return best
    }

    // MARK: - Containers

    private func containersLocked() -> [Container] {
        let isIOS27 = ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27
        var roots = [Self.appRoot, Self.appGroupRoot, Self.daemonRoot, Self.pluginRoot]
        if isIOS27 {
            roots.append(contentsOf: [Self.systemGroupRoot, Self.systemDataRoot])
        }
        let stale = containersRefreshedAt.map { Date().timeIntervalSince($0) > Self.containersRefreshInterval } ?? true
        if containersByRoot.isEmpty || stale {
            let found = PathLeak.childPaths(of: roots)
            if !found.isEmpty {
                containersByRoot = found
                containersRefreshedAt = Date()
            }
        }
        var containers: [Container] = []
        func append(_ root: String, _ kind: Container.Kind, cap: Int) {
            for path in (containersByRoot[root] ?? []).prefix(cap) {
                containers.append(Container(path: path, kind: kind))
            }
        }
        append(Self.appRoot, .app, cap: 400)
        append(Self.appGroupRoot, .appGroup, cap: 200)
        append(Self.daemonRoot, .daemon, cap: 20)
        append(Self.pluginRoot, .plugin, cap: 50)
        if isIOS27 {
            append(Self.systemGroupRoot, .systemGroup, cap: 100)
            append(Self.systemDataRoot, .system, cap: 60)
        }
        return containers
    }

    private func identifier(for container: Container, root: URL) -> String? {
        switch container.kind {
        case .app:
            return resolveBundleID(root: root)
        case .appGroup, .systemGroup, .daemon:
            return metadataIdentifier(root: root)
        case .plugin, .system:
            return nil
        }
    }

    private func metadataIdentifier(root: URL) -> String? {
        let metadata = root.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
        guard let data = try? Data(contentsOf: metadata),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let identifier = plist["MCMMetadataIdentifier"] as? String,
              !identifier.isEmpty else { return nil }
        return identifier
    }

    // MARK: - File probes

    private static func isRegularFile(_ path: String) -> Bool {
        fileInfo(at: path)?.isRegular ?? false
    }

    private func probeFiles(in root: URL) -> [URL] {
        let fm = FileManager.default
        var found: [URL] = []
        var seen = Set<String>()
        for relative in Self.directCandidates {
            let path = root.appendingPathComponent(relative).path
            if Self.isRegularFile(path), !seen.contains(path) {
                seen.insert(path)
                found.append(URL(fileURLWithPath: path))
            }
        }

        var queue: [(String, Int)] = [(root.path, 0)]
        var visited = 0
        while !queue.isEmpty, visited < 300 {
            let (directory, depth) = queue.removeFirst()
            guard let entries = try? fm.contentsOfDirectory(atPath: directory) else { continue }
            for name in entries {
                visited += 1
                if visited > 340 { break }
                if name.hasPrefix(".") { continue }
                let full = (directory as NSString).appendingPathComponent(name)
                guard let info = Self.fileInfo(at: full) else { continue }
                let lower = name.lowercased()
                if info.isDirectory {
                    if depth < 3, !Self.skippedDirectories.contains(lower) {
                        queue.append((full, depth + 1))
                    }
                } else if info.isRegular, Self.watchNames.contains(lower), !seen.contains(full) {
                    seen.insert(full)
                    found.append(URL(fileURLWithPath: full))
                }
            }
        }
        return found
    }

    private func read(file url: URL, bundleID: String?) -> FileReadResult {
        var result = FileReadResult()
        switch url.lastPathComponent.lowercased() {
        case "sms.db":
            break // copied with its WAL first so recent writes are included
        case "history.db":
            result.browser = AppDataReaders.browserVisits(from: url, browserName: "Safari")
        case "history":
            result.browser = AppDataReaders.browserVisits(from: url, browserName: Self.chromiumName(bundleID: bundleID))
        case "places.sqlite":
            result.browser = AppDataReaders.browserVisits(from: url, browserName: "Firefox")
        case "chatstorage.sqlite":
            result.messages = AppDataReaders.whatsAppMessages(from: url)
        case "telegram.sqlite":
            result.messages = AppDataReaders.thirdPartyMessages(from: url, service: "Telegram")
        case "db.sqlite":
            result.messages = AppDataReaders.thirdPartyMessages(from: url, service: "Signal")
        case "notestore.sqlite":
            result.notes = AppDataReaders.notes(from: url)
        case "calendar.sqlitedb":
            result.events = AppDataReaders.calendarEvents(from: url)
        case "addressbook.sqlitedb":
            result.contacts = AppDataReaders.contacts(from: url)
        case "callhistory.storedata":
            result.calls = AppDataReaders.callHistory(from: url)
        case "dataaccess.sqlite", "reminders.sqlite":
            result.reminders = AppDataReaders.reminders(from: url)
        case "com.apple.wifi.known-networks.plist", "com.apple.wifi.plist":
            result.wifiNetworks = AppDataReaders.wifiNetworks(from: url)
        case "com.apple.mobiletimer.plist":
            result.alarms = AppDataReaders.alarms(from: url)
        default:
            break
        }
        return result
    }

    private static func chromiumName(bundleID: String?) -> String {
        switch bundleID?.lowercased() {
        case "com.google.chrome.ios": return "Chrome"
        case "com.brave.ios.browser": return "Brave"
        case "com.microsoft.msedge": return "Edge"
        case "com.opera.ios.operatouch": return "Opera"
        default: return "Chrome"
        }
    }

    // MARK: - Messages database copy

    private static func databaseSignature(of sms: URL) -> String {
        var parts: [String] = []
        for suffix in ["", "-wal", "-shm"] {
            let path = sms.path + suffix
            var info = stat()
            if lstat(path, &info) == 0 {
                parts.append("\(info.st_size)-\(info.st_mtimespec.tv_sec)")
            } else {
                parts.append("0")
            }
        }
        return parts.joined(separator: "|")
    }

    private func copyMessagesDatabase(from sourceDirectory: URL) -> URL? {
        let fm = FileManager.default
        let destination = fm.temporaryDirectory.appendingPathComponent("phonewatch-sms-\(UUID().uuidString)", isDirectory: true)
        do {
            try fm.createDirectory(at: destination, withIntermediateDirectories: true)
        } catch {
            return nil
        }
        var copiedDatabase = false
        for name in ["sms.db", "sms.db-wal", "sms.db-shm"] {
            let source = sourceDirectory.appendingPathComponent(name)
            guard fm.fileExists(atPath: source.path) else { continue }
            do {
                try fm.copyItem(at: source, to: destination.appendingPathComponent(name))
                if name == "sms.db" { copiedDatabase = true }
            } catch {
                continue
            }
        }
        if !copiedDatabase {
            try? fm.removeItem(at: destination)
            return nil
        }
        return destination
    }

    // MARK: - Files and apps

    private func collectFiles(root: URL, containerPath: String, bundleID: String?) -> [SandboxFile] {
        let fm = FileManager.default
        let documents = root.appendingPathComponent("Documents", isDirectory: true)
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: documents.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return []
        }
        let appName = Self.displayName(for: bundleID, containerPath: containerPath)
        let containerID = URL(fileURLWithPath: containerPath).lastPathComponent
        var results: [SandboxFile] = []
        walk(
            directory: documents.path,
            rootPath: root.path,
            appName: appName,
            bundleID: bundleID,
            containerID: containerID,
            depth: 0,
            results: &results
        )
        return results
    }

    private func walk(
        directory: String,
        rootPath: String,
        appName: String,
        bundleID: String?,
        containerID: String,
        depth: Int,
        results: inout [SandboxFile]
    ) {
        guard depth <= Self.maxDepth, results.count < Self.maxFilesPerContainer else { return }
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(atPath: directory) else { return }
        let visible = entries.filter { !$0.hasPrefix(".") }.sorted()
        for name in visible.prefix(Self.maxEntriesPerDirectory) {
            if results.count >= Self.maxFilesPerContainer { break }
            let fullPath = (directory as NSString).appendingPathComponent(name)
            guard let info = Self.fileInfo(at: fullPath) else { continue }
            if info.isDirectory {
                walk(
                    directory: fullPath,
                    rootPath: rootPath,
                    appName: appName,
                    bundleID: bundleID,
                    containerID: containerID,
                    depth: depth + 1,
                    results: &results
                )
            } else if info.isRegular {
                let relative = Self.relativePath(fullPath, root: rootPath)
                results.append(
                    SandboxFile(
                        id: String("\(containerID)-\(relative)".prefix(140)),
                        appName: appName,
                        bundleID: bundleID,
                        fileName: String(name.prefix(120)),
                        relativePath: String(relative.prefix(160)),
                        sizeBytes: info.size,
                        modifiedAt: info.modifiedAt
                    )
                )
            }
        }
    }

    private func appEntry(root: URL, container: Container, bundleID: String?) -> SandboxApp? {
        let stats = Self.directoryStats(at: root.path, maxEntries: 700)
        guard stats.count > 0 || bundleID != nil else { return nil }
        return SandboxApp(
            id: container.id,
            name: Self.displayName(for: bundleID, containerPath: container.path),
            bundleID: bundleID,
            sizeBytes: stats.size,
            fileCount: stats.count,
            modifiedAt: stats.modifiedAt
        )
    }

    private static func directoryStats(at path: String, maxEntries: Int) -> (size: Int64, count: Int, modifiedAt: Date?) {
        var totalSize: Int64 = 0
        var count = 0
        var newest: Date?
        var visited = 0
        var stack = [path]
        while let directory = stack.popLast(), visited < maxEntries {
            guard let entries = try? FileManager.default.contentsOfDirectory(atPath: directory) else { continue }
            for name in entries {
                visited += 1
                if visited > maxEntries { break }
                let full = (directory as NSString).appendingPathComponent(name)
                guard let info = fileInfo(at: full) else { continue }
                if info.isDirectory {
                    stack.append(full)
                } else if info.isRegular {
                    totalSize += info.size
                    count += 1
                    if let current = newest {
                        if info.modifiedAt > current { newest = info.modifiedAt }
                    } else {
                        newest = info.modifiedAt
                    }
                }
            }
        }
        return (totalSize, count, newest)
    }

    private struct FileInfo {
        let isDirectory: Bool
        let isRegular: Bool
        let size: Int64
        let modifiedAt: Date
    }

    /// stat()/lstat() rather than URL resource values: resource values come back empty under a
    /// sandbox extension, as the worse_query companion projects found.
    private static func fileInfo(at path: String) -> FileInfo? {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        let mode = info.st_mode & S_IFMT
        guard mode != S_IFLNK else { return nil }
        let modified = Date(
            timeIntervalSince1970: TimeInterval(info.st_mtimespec.tv_sec)
                + TimeInterval(info.st_mtimespec.tv_nsec) / 1_000_000_000
        )
        return FileInfo(
            isDirectory: mode == S_IFDIR,
            isRegular: mode == S_IFREG,
            size: Int64(info.st_size),
            modifiedAt: modified
        )
    }

    private static func relativePath(_ path: String, root: String) -> String {
        let prefix = root.hasSuffix("/") ? root : root + "/"
        if path.hasPrefix(prefix) {
            return String(path.dropFirst(prefix.count))
        }
        return (path as NSString).lastPathComponent
    }

    // MARK: - Cleanup

    private func dedupeMessages(_ messages: [SandboxMessage]) -> [SandboxMessage] {
        var seen = Set<String>()
        var unique: [SandboxMessage] = []
        for message in messages.sorted(by: { $0.sentAt > $1.sentAt }) where !seen.contains(message.id) {
            seen.insert(message.id)
            unique.append(message)
            if unique.count >= Self.maxMessages { break }
        }
        return unique
    }

    private func dedupeBrowser(_ visits: [SandboxBrowserVisit]) -> [SandboxBrowserVisit] {
        var seen = Set<String>()
        var unique: [SandboxBrowserVisit] = []
        for visit in visits.sorted(by: { $0.visitedAt > $1.visitedAt }) where !seen.contains(visit.id) {
            seen.insert(visit.id)
            unique.append(visit)
            if unique.count >= Self.maxBrowserVisits { break }
        }
        return unique
    }

    private func finalizedExtras(_ extras: SandboxExtras) -> SandboxExtras? {
        var result = SandboxExtras()
        if let calls = extras.calls, !calls.isEmpty {
            result.calls = Array(calls.sorted { $0.date > $1.date }.prefix(30))
        }
        if let events = extras.events, !events.isEmpty {
            result.events = Array(events.sorted { $0.start < $1.start }.prefix(30))
        }
        if let notes = extras.notes, !notes.isEmpty {
            result.notes = Array(notes.sorted { $0.modifiedAt > $1.modifiedAt }.prefix(30))
        }
        if let reminders = extras.reminders, !reminders.isEmpty {
            result.reminders = Array(reminders.prefix(20))
        }
        if let contacts = extras.contacts, !contacts.isEmpty {
            var seen = Set<String>()
            var names: [String] = []
            for name in contacts where !seen.contains(name) {
                seen.insert(name)
                names.append(name)
                if names.count >= Self.maxContacts { break }
            }
            result.contacts = names
        }
        result.contactCount = extras.contactCount
        if let wifi = extras.wifiNetworks, !wifi.isEmpty {
            var seen = Set<String>()
            var names: [String] = []
            for name in wifi where !seen.contains(name) {
                seen.insert(name)
                names.append(name)
                if names.count >= 20 { break }
            }
            result.wifiNetworks = names
        }
        if let alarms = extras.alarms, !alarms.isEmpty {
            var seen = Set<String>()
            var names: [String] = []
            for alarm in alarms where !seen.contains(alarm) {
                seen.insert(alarm)
                names.append(alarm)
                if names.count >= 10 { break }
            }
            result.alarms = names
        }
        let isEmpty = result.calls == nil && result.events == nil && result.notes == nil
            && result.reminders == nil && result.contacts == nil && result.contactCount == nil
            && result.wifiNetworks == nil && result.alarms == nil
        return isEmpty ? nil : result
    }

    // MARK: - App identification

    private func resolveBundleID(root: URL) -> String? {
        if let identifier = metadataIdentifier(root: root) { return identifier }

        let fm = FileManager.default
        var buffer = [CChar](repeating: 0, count: 512)
        let length = getxattr(root.path, "com.apple.containermanager.identifier", &buffer, 511, 0, 0)
        if length > 0, let identifier = String(cString: buffer).pwNilIfEmpty {
            return identifier
        }

        let preferences = root.appendingPathComponent("Library/Preferences").path
        if let names = try? fm.contentsOfDirectory(atPath: preferences) {
            for name in names.sorted() where name.hasSuffix(".plist") {
                let stem = String(name.dropLast(6))
                if Self.looksLikeBundleID(stem) {
                    return stem
                }
            }
        }

        let signatures: [(path: String, bundleID: String)] = [
            ("Library/SMS/sms.db", "com.apple.MobileSMS"),
            ("Library/Safari/History.db", "com.apple.mobilesafari"),
            ("Library/CallHistoryDB/CallHistory.storedata", "com.apple.mobilephone"),
            ("Library/Notes/Notes.sqlite", "com.apple.mobilenotes"),
            ("Library/Mail", "com.apple.MobileMail")
        ]
        for signature in signatures where fm.fileExists(atPath: root.appendingPathComponent(signature.path).path) {
            return signature.bundleID
        }
        return nil
    }

    private static func looksLikeBundleID(_ candidate: String) -> Bool {
        guard candidate.count >= 3, candidate.count <= 120, candidate.contains(".") else { return false }
        var hasLetter = false
        for scalar in candidate.unicodeScalars {
            guard scalar.isASCII else { return false }
            if CharacterSet.alphanumerics.contains(scalar) {
                if CharacterSet.letters.contains(scalar) { hasLetter = true }
            } else if scalar != "." && scalar != "-" && scalar != "_" {
                return false
            }
        }
        return hasLetter
    }

    private static let appNames: [String: String] = [
        "com.apple.MobileSMS": "Messages",
        "com.apple.mobilesafari": "Safari",
        "com.apple.mobileslideshow": "Photos",
        "com.apple.mobilephone": "Phone",
        "com.apple.mobilenotes": "Notes",
        "com.apple.MobileMail": "Mail",
        "com.apple.mobilecal": "Calendar",
        "com.apple.reminders": "Reminders",
        "com.apple.Maps": "Maps",
        "com.apple.Preferences": "Settings",
        "com.apple.AppStore": "App Store",
        "com.apple.Music": "Music",
        "com.apple.DocumentsApp": "Files",
        "com.apple.shortcuts": "Shortcuts",
        "com.apple.Health": "Health",
        "com.apple.Podcasts": "Podcasts",
        "com.apple.tv": "TV",
        "com.apple.facetime": "FaceTime",
        "com.apple.mobiletimer": "Clock",
        "com.apple.weather": "Weather",
        "com.apple.news": "News",
        "com.apple.iBooks": "Books",
        "com.apple.Passbook": "Wallet",
        "com.apple.Home": "Home",
        "com.apple.MobileAddressBook": "Contacts",
        "com.apple.Translate": "Translate",
        "com.apple.VoiceMemos": "Voice Memos",
        "com.apple.journal": "Journal",
        "net.whatsapp.WhatsApp": "WhatsApp",
        "ph.telegra.Telegraph": "Telegram",
        "org.whispersystems.signal": "Signal",
        "com.google.chrome.ios": "Chrome",
        "org.mozilla.ios.Firefox": "Firefox"
    ]

    private static func displayName(for bundleID: String?, containerPath: String) -> String {
        if let bundleID, let name = appNames[bundleID] {
            return name
        }
        if let bundleID {
            return bundleID
        }
        let short = String(URL(fileURLWithPath: containerPath).lastPathComponent.prefix(8))
        return "App \(short)"
    }
}
