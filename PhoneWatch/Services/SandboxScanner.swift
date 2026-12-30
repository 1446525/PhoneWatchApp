//
//  SandboxScanner.swift
//  PhoneWatch
//
//  Uses the App Group sandbox bridge (worse_query) to look inside other apps' data containers on
//  the monitored phone: recent Messages and the documents apps keep in their Documents folders.
//

import Foundation

final class SandboxScanner {
    static let shared = SandboxScanner()

    private let queue = DispatchQueue(label: "app.phonewatch.sandbox.scan", qos: .utility)

    private var containerPaths: [String] = []
    private var containersRefreshedAt: Date?
    private var lastResult: SandboxData?
    private var lastScanAt: Date?

    private var messagesSignature: String?
    private var cachedMessages: [SandboxMessage] = []

    private static let appContainersRoot = "/private/var/mobile/Containers/Data/Application"
    private static let maxContainers = 400
    private static let maxMessages = 60
    private static let maxFiles = 90
    private static let maxFilesPerContainer = 40
    private static let maxEntriesPerDirectory = 120
    private static let maxDepth = 3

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
                message: "This build of PhoneWatch has no App Group container. Sign the IPA with the App Groups entitlement (for example with AltStore, SideStore or Feather creating an App Group) to read messages and files."
            )
        }
        SandboxBridge.prepare()
        guard SandboxBridge.isAvailable else {
            return finish(status: "unavailable", message: "iOS's container manager isn't reachable on this phone.")
        }

        let roots = containerPathsLocked()
        guard !roots.isEmpty else {
            return finish(
                status: "unavailable",
                message: "PhoneWatch couldn't list the app containers on this phone. The sandbox bridge works on iOS 26.0–26.7 and 27.x."
            )
        }
        var reached = 0
        var foundMessagesContainer = false
        var pendingMessageSource: MessageSource?
        var files: [SandboxFile] = []

        for path in roots.prefix(Self.maxContainers) {
            do {
                try SandboxBridge.withAccess(to: path) { root in
                    reached += 1
                    if let check = self.checkMessages(root: root) {
                        foundMessagesContainer = true
                        if case .copied(let source) = check {
                            pendingMessageSource = source
                        }
                    }
                    files.append(contentsOf: self.collectFiles(root: root, containerPath: path))
                }
            } catch {
                continue
            }
        }

        if let source = pendingMessageSource {
            let database = source.directory.appendingPathComponent("sms.db").path
            cachedMessages = MessagesDatabase.recentMessages(databasePath: database, limit: Self.maxMessages)
            messagesSignature = source.signature
            try? FileManager.default.removeItem(at: source.directory)
        } else if !foundMessagesContainer {
            cachedMessages = []
            messagesSignature = nil
        }

        let sortedFiles = files.sorted { $0.modifiedAt > $1.modifiedAt }
        let data = SandboxData(
            status: "ok",
            message: nil,
            scannedAt: Date(),
            containersTotal: roots.count,
            containersReached: reached,
            messages: cachedMessages,
            files: Array(sortedFiles.prefix(Self.maxFiles))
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

    // MARK: - Containers

    private func containerPathsLocked() -> [String] {
        let stale = containersRefreshedAt.map { Date().timeIntervalSince($0) > 30 * 60 } ?? true
        if containerPaths.isEmpty || stale {
            let found = PathLeak.childPaths(of: Self.appContainersRoot)
            if !found.isEmpty {
                containerPaths = found
                containersRefreshedAt = Date()
            }
        }
        return containerPaths
    }

    // MARK: - Messages

    private enum MessageCheck {
        case copied(MessageSource)
        case unchanged
    }

    private struct MessageSource {
        let directory: URL
        let signature: String
    }

    private func checkMessages(root: URL) -> MessageCheck? {
        let fm = FileManager.default
        let sms = root.appendingPathComponent("Library/SMS/sms.db")
        guard fm.fileExists(atPath: sms.path) else { return nil }

        let signature = Self.databaseSignature(of: sms)
        if signature == messagesSignature {
            return .unchanged
        }
        guard let directory = copyMessagesDatabase(from: root.appendingPathComponent("Library/SMS")) else {
            return nil
        }
        return .copied(MessageSource(directory: directory, signature: signature))
    }

    private static func databaseSignature(of sms: URL) -> String {
        let fm = FileManager.default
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

    // MARK: - Files

    private func collectFiles(root: URL, containerPath: String) -> [SandboxFile] {
        let fm = FileManager.default
        let documents = root.appendingPathComponent("Documents", isDirectory: true)
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: documents.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return []
        }

        let bundleID = resolveBundleID(root: root)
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

    // MARK: - App identification

    private func resolveBundleID(root: URL) -> String? {
        let fm = FileManager.default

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
        "com.apple.journal": "Journal"
    ]

    private static func displayName(for bundleID: String?, containerPath: String) -> String {
        if let bundleID {
            return appNames[bundleID] ?? bundleID
        }
        let short = String(URL(fileURLWithPath: containerPath).lastPathComponent.prefix(8))
        return "App \(short)"
    }
}
