//
//  MonitorEngine.swift
//  PhoneWatch
//

import Foundation
import UIKit
import CoreLocation
import CoreBluetooth
import CoreMotion
import Photos
import Network
import NetworkExtension
import Combine
import FamilyControls

@MainActor
final class MonitorEngine: NSObject, ObservableObject {

    // MARK: - Published state

    @Published private(set) var registration: DeviceRegistration?
    @Published var deviceLabel: String = "My iPhone"
    @Published private(set) var browsing: [BrowsingVisit] = []
    @Published private(set) var sessions: [ActivitySession] = []
    @Published private(set) var heartbeats: [Heartbeat] = []
    @Published private(set) var location: LocationInfo?
    @Published private(set) var batteryLevel: Double?
    @Published private(set) var batteryState: UIDevice.BatteryState = .unknown
    @Published private(set) var lowPowerMode = false
    @Published private(set) var thermalState: ProcessInfo.ThermalState = .nominal
    @Published private(set) var networkInfo = NetworkInfo(interface: "none", isConnected: false, isExpensive: false, isConstrained: false)
    @Published private(set) var locationStatus: CLAuthorizationStatus = .notDetermined
    @Published private(set) var screenTimeAccess: ScreenTimeAccessState = .notDetermined
    @Published private(set) var screenTimeRequestInProgress = false
    @Published var screenTimeAccessError: String?
    @Published private(set) var photoAccess: PhotoAccessState = .notDetermined
    @Published private(set) var photoSyncInProgress = false
    @Published private(set) var photoCount = 0
    @Published private(set) var lastPhotoSyncAt: Date?
    @Published var photoAccessError: String?
    @Published private(set) var bluetoothInfo = BluetoothInfo(state: "unknown", authorization: "notDetermined", devices: [], scannedAt: nil)
    @Published private(set) var bluetoothScanInProgress = false
    @Published private(set) var motionInfo = MotionInfo(
        steps: nil,
        distanceMeters: nil,
        floorsAscended: nil,
        floorsDescended: nil,
        currentActivity: nil,
        activityBreakdown: [],
        authorization: "notDetermined",
        available: false,
        updatedAt: nil
    )
    @Published private(set) var motionRefreshInProgress = false
    @Published var motionAccessError: String?
    @Published private(set) var wasStoppedRemotely = false
    @Published private(set) var permaConnect = false
    @Published private(set) var telemetryOnly = false
    @Published private(set) var sandboxData: SandboxData?
    @Published private(set) var blockedDomains: [String] = []
    @Published private(set) var systemFilterActive = false
    @Published private(set) var screenTimeProbe: ScreenTimeProbeData?
    @Published private(set) var screenTimeProbeInProgress = false
    @Published private(set) var lastSyncedAt: Date?
    @Published private(set) var lastSnapshot: Snapshot?
    @Published private(set) var isRegistering = false
    @Published private(set) var isSyncing = false
    @Published var setupError: String?
    @Published var syncError: String?
    @Published private(set) var activeSessionStart: Date?
    @Published private(set) var storageTotalBytes: Int64?
    @Published private(set) var storageFreeBytes: Int64?
    @Published private(set) var remoteScreenState = RemoteScreenState()
    @Published private(set) var lastScreenUploadAt: Date?
    @Published private(set) var screenCaptureInProgress = false
    @Published var screenCaptureError: String?

    // MARK: - Private state

    private let locationManager = CLLocationManager()
    private let networkMonitor = NWPathMonitor()
    private let networkQueue = DispatchQueue(label: "app.phonewatch.network")
    private var networkMonitorStarted = false
    private let monitorFileName = "monitor.json"
    private let pendingCommandAcksFileName = "command-acks.json"

    private var geocodeTask: Task<Void, Never>?
    private var lastGeocodeAttemptAt: Date?
    private var lastGeocodedLocation: CLLocation?
    private var lastLocationSyncAt = Date.distantPast

    private var centralManager: CBCentralManager?
    private var bluetoothScanTask: Task<Void, Never>?
    private var discoveredPeripherals: [String: BluetoothPeripheral] = [:]
    private var wantsBluetoothScan = false

    private let motionActivityManager = CMMotionActivityManager()
    private let pedometer = CMPedometer()
    private var lastMotionRefreshAt = Date.distantPast

    private var lastWifiLookupAt = Date.distantPast
    private var lastPhotoCheckAt = Date.distantPast
    private var lastUploadedPhotoSignature: String?
    private var sandboxScanInProgress = false
    private var syncBackgroundTask: UIBackgroundTaskIdentifier = .invalid
    private var appScreenSnapshots: [AppScreenSnapshot] = []
    private var lastAppScreenScanAt: Date?
    private var appScreenScanInProgress = false
    private var lastOwnScreenFrame: CapturedScreen?
    private var lastOwnScreenCapturedAt: Date?

    private static let relaunchRegionPrefix = "phonewatch.wake."
    private static let relaunchRegionRadii: [CLLocationDistance] = [150, 400, 1000, 3000]
    private var relaunchRegionCenter: CLLocation?
    private var lastRelaunchRegionAt: Date?

    // MARK: - Init

    override init() {
        super.init()

        let loaded = LocalFiles.shared.read(StoredMonitorData.self, from: monitorFileName)
        if let loaded {
            registration = loaded.registration
            deviceLabel = loaded.deviceLabel?.pwNilIfEmpty ?? defaultDeviceLabel
            browsing = loaded.browsing
            sessions = loaded.sessions
            heartbeats = loaded.heartbeats
            location = loaded.location
            sandboxData = loaded.sandbox
            screenTimeProbe = loaded.screenTimeProbe
            permaConnect = loaded.permaConnect ?? false
            telemetryOnly = loaded.telemetryOnly ?? false
            blockedDomains = DomainBlocking.normalizeList(loaded.blockedDomains ?? [])
        } else {
            deviceLabel = defaultDeviceLabel
        }

        UIDevice.current.isBatteryMonitoringEnabled = true
        configureLocationManager()
        sampleMetrics()
        startNetworkMonitor()

        locationStatus = locationManager.authorizationStatus
        screenTimeAccess = currentScreenTimeAccess()
        photoAccess = currentPhotoAccess()
        if registration != nil {
            applyCurrentBlockListToSystemFilter()
            startLocationUpdatesIfPermitted()
            BackgroundRefresh.shared.schedule()
            if permaConnect {
                Task { await self.syncNow() }
            }
        } else {
            DomainBlocker.shared.clear()
            systemFilterActive = false
        }
    }

    // MARK: - Screen Time access

    private func currentScreenTimeAccess() -> ScreenTimeAccessState {
        switch AuthorizationCenter.shared.authorizationStatus {
        case .approved:
            return .approved
        case .denied:
            return .denied
        case .notDetermined:
            return .notDetermined
        @unknown default:
            return .notDetermined
        }
    }

    /// Applies the locally stored block list through Screen Time when permission allows it.
    private func applyCurrentBlockListToSystemFilter() {
        let access = currentScreenTimeAccess()
        screenTimeAccess = access
        if access == .approved {
            systemFilterActive = DomainBlocker.shared.apply(blockedDomains)
        } else {
            systemFilterActive = false
        }
    }

    /// Takes the dashboard's block list and applies it on this phone.
    private func applyServerBlockedDomains(_ rawDomains: [String]) {
        let domains = DomainBlocking.normalizeList(rawDomains)
        let access = currentScreenTimeAccess()
        let wasActive = systemFilterActive
        let changed = domains != blockedDomains || access != screenTimeAccess

        blockedDomains = domains
        screenTimeAccess = access
        if access == .approved {
            systemFilterActive = DomainBlocker.shared.apply(domains)
        } else {
            systemFilterActive = false
        }
        if changed || wasActive != systemFilterActive {
            save()
        }
    }

    /// Asks iOS for Screen Time (Family Controls) access for this individual device.
    func requestScreenTimeAccess() async {
        let current = currentScreenTimeAccess()
        screenTimeAccess = current
        if current == .approved {
            applyCurrentBlockListToSystemFilter()
        }
        guard current != .approved, !screenTimeRequestInProgress else { return }

        screenTimeRequestInProgress = true
        screenTimeAccessError = nil
        defer { screenTimeRequestInProgress = false }

        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            screenTimeAccess = currentScreenTimeAccess()
        } catch {
            screenTimeAccess = currentScreenTimeAccess()
            if screenTimeAccess != .approved {
                screenTimeAccessError = "Screen Time access wasn't granted. Tap Allow Screen Time to try again, or check PhoneWatch in Settings."
            }
        }
        applyCurrentBlockListToSystemFilter()
        if registration != nil {
            save()
        }
    }

    private var defaultDeviceLabel: String {
        let name = UIDevice.current.name.pwTrimmed
        if name.isEmpty || name.lowercased() == "iphone" || name.lowercased() == "ipad" {
            return "My iPhone"
        }
        return String(name.prefix(60))
    }

    // MARK: - Setup

    private func configureLocationManager() {
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        locationManager.distanceFilter = 40
        locationManager.activityType = .other
        locationManager.pausesLocationUpdatesAutomatically = false
        locationManager.allowsBackgroundLocationUpdates = true
        locationManager.showsBackgroundLocationIndicator = true
    }

    private func startNetworkMonitor() {
        guard !networkMonitorStarted else { return }
        networkMonitorStarted = true
        networkMonitor.pathUpdateHandler = { [weak self] path in
            let interface: String
            if path.status != .satisfied {
                interface = "none"
            } else if path.usesInterfaceType(.wifi) {
                interface = "wifi"
            } else if path.usesInterfaceType(.cellular) {
                interface = "cellular"
            } else if path.usesInterfaceType(.wiredEthernet) {
                interface = "wired"
            } else {
                interface = "other"
            }
            let info = NetworkInfo(
                interface: interface,
                isConnected: path.status == .satisfied,
                isExpensive: path.isExpensive,
                isConstrained: path.isConstrained
            )
            Task { @MainActor [weak self] in
                guard let self else { return }
                var updated = info
                if interface == "wifi" {
                    updated.wifiSSID = self.networkInfo.wifiSSID
                    self.networkInfo = updated
                    self.refreshWiFiSSID(force: true)
                } else {
                    self.networkInfo = updated
                }
            }
        }
        networkMonitor.start(queue: networkQueue)
    }

    var isLocationAuthorized: Bool {
        locationStatus == .authorizedWhenInUse || locationStatus == .authorizedAlways
    }

    var isLocationAlwaysAuthorized: Bool {
        locationStatus == .authorizedAlways
    }

    // MARK: - Registration

    func startMonitoring(with label: String) async {
        let trimmed = String(label.pwTrimmed.prefix(60))
        guard !trimmed.isEmpty else {
            setupError = "Give this phone a name first."
            return
        }
        guard !isRegistering else { return }

        isRegistering = true
        setupError = nil
        defer { isRegistering = false }

        let version = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0"
        let build = (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String) ?? "1"
        do {
            let result = try await APIClient.shared.register(
                name: trimmed,
                model: UIDevice.current.model,
                platform: "iOS",
                appVersion: "\(version) (\(build))"
            )
            registration = result
            deviceLabel = trimmed
            sampleMetrics()
            beginForegroundSession()
            save()
            wasStoppedRemotely = false
            await requestScreenTimeAccess()
            await requestPhotoAccess()
            requestLocationAccess()
            requestBluetoothAccessAndScan()
            refreshMotionData(force: true)
            refreshWiFiSSID(force: true)
            await syncNow()
            BackgroundRefresh.shared.schedule()
        } catch {
            setupError = error.localizedDescription
        }
    }

    func resetMonitoring() {
        geocodeTask?.cancel()
        locationManager.stopUpdatingLocation()
        locationManager.stopMonitoringSignificantLocationChanges()
        locationManager.stopMonitoringVisits()
        stopRelaunchRegions()
        stopBluetoothScan()
        DomainBlocker.shared.clear()
        blockedDomains = []
        systemFilterActive = false
        registration = nil
        browsing = []
        sessions = []
        heartbeats = []
        location = nil
        sandboxData = nil
        screenTimeProbe = nil
        permaConnect = false
        telemetryOnly = false
        lastSnapshot = nil
        lastSyncedAt = nil
        lastGeocodeAttemptAt = nil
        lastGeocodedLocation = nil
        activeSessionStart = nil
        setupError = nil
        syncError = nil
        photoCount = 0
        lastPhotoSyncAt = nil
        lastPhotoCheckAt = .distantPast
        lastUploadedPhotoSignature = nil
        photoAccessError = nil
        remoteScreenState = RemoteScreenState()
        lastScreenUploadAt = nil
        screenCaptureInProgress = false
        screenCaptureError = nil
        appScreenSnapshots = []
        lastAppScreenScanAt = nil
        appScreenScanInProgress = false
        lastOwnScreenFrame = nil
        lastOwnScreenCapturedAt = nil
        LocalFiles.shared.remove(pendingCommandAcksFileName)
        save()
    }

    private func handleDeviceStopped() {
        guard registration != nil else { return }
        wasStoppedRemotely = true
        resetMonitoring()
    }

    // MARK: - Persistence

    private func save() {
        let stored = StoredMonitorData(
            registration: registration,
            deviceLabel: deviceLabel,
            browsing: browsing,
            sessions: sessions,
            heartbeats: heartbeats,
            location: location,
            sandbox: sandboxData,
            permaConnect: permaConnect,
            screenTimeProbe: screenTimeProbe,
            blockedDomains: blockedDomains,
            telemetryOnly: telemetryOnly
        )
        LocalFiles.shared.write(stored, to: monitorFileName)
    }

    // MARK: - Metrics

    func sampleMetrics() {
        batteryLevel = UIDevice.current.batteryLevel >= 0 ? Double(UIDevice.current.batteryLevel) : nil
        batteryState = UIDevice.current.batteryState
        lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        thermalState = ProcessInfo.processInfo.thermalState

        let home = URL(fileURLWithPath: NSHomeDirectory())
        if let values = try? home.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]) {
            if let total = values.volumeTotalCapacity {
                storageTotalBytes = Int64(total)
            }
            if let free = values.volumeAvailableCapacityForImportantUsage {
                storageFreeBytes = free
            }
        }
    }

    private func recordHeartbeatIfNeeded() {
        let charging = batteryState.pwIsCharging
        if let last = heartbeats.last {
            let elapsed = Date().timeIntervalSince(last.timestamp)
            let previousLevel = last.batteryLevel
            let currentLevel = batteryLevel
            let levelChanged: Bool
            if let previousLevel, let currentLevel {
                levelChanged = abs(previousLevel - currentLevel) >= 0.05
            } else {
                levelChanged = (previousLevel == nil) != (currentLevel == nil)
            }
            if !levelChanged && last.isCharging == charging && elapsed < 15 * 60 {
                return
            }
        }
        heartbeats.append(Heartbeat(timestamp: Date(), batteryLevel: batteryLevel, isCharging: charging))
        if heartbeats.count > 96 {
            heartbeats.removeFirst(heartbeats.count - 96)
        }
    }

    func makeSnapshot() -> Snapshot {
        let device = DeviceMetrics(
            name: deviceLabel,
            model: UIDevice.current.model,
            systemName: UIDevice.current.systemName,
            systemVersion: UIDevice.current.systemVersion,
            storageTotalBytes: storageTotalBytes,
            storageFreeBytes: storageFreeBytes,
            lowPowerMode: lowPowerMode,
            thermalState: thermalState.pwLabel,
            timeZone: TimeZone.current.identifier,
            locale: Locale.current.identifier
        )
        let battery = BatteryInfo(
            level: batteryLevel,
            state: batteryState.pwLabel,
            isLowPowerMode: lowPowerMode
        )
        let trimmed = telemetryOnly
        let screenTime = ScreenTimeData(
            todaySeconds: todayTrackedSeconds,
            daily: dailyUsageSnapshot(),
            sessions: trimmed ? [] : Array(sessions.suffix(60))
        )
        var snapshotBluetooth = bluetoothInfo
        if trimmed {
            snapshotBluetooth.devices = Array(bluetoothInfo.devices.prefix(4))
        }
        var snapshotMotion = motionInfo
        if trimmed {
            snapshotMotion.activityBreakdown = []
        }
        return Snapshot(
            capturedAt: Date(),
            device: device,
            battery: battery,
            network: networkInfo,
            screenTime: screenTime,
            browsing: Array(browsing.prefix(trimmed ? 12 : 80)),
            location: location,
            heartbeats: Array(heartbeats.suffix(trimmed ? 12 : 48)),
            bluetooth: snapshotBluetooth,
            motion: snapshotMotion,
            sandbox: trimmed ? nil : sandboxData,
            blocking: trimmed ? nil : DomainBlockingStatus(
                screenTimeAccess: screenTimeAccess.rawValue,
                systemFilterActive: systemFilterActive,
                appliedDomains: blockedDomains
            ),
            screenTimeProbe: trimmed ? nil : screenTimeProbe,
            telemetryOnly: telemetryOnly
        )
    }

    // MARK: - Syncing

    func syncNow() async {
        guard let registration, !isSyncing else { return }
        isSyncing = true
        beginSyncBackgroundTask()
        defer {
            isSyncing = false
            endSyncBackgroundTask()
        }

        sampleMetrics()
        recordHeartbeatIfNeeded()
        refreshWiFiSSID()
        await flushPendingCommandAcks()
        if !telemetryOnly {
            refreshMotionData()
            await refreshSandboxData()
            if let domains = try? await APIClient.shared.fetchBlockedDomains(
                deviceId: registration.deviceId,
                secret: registration.deviceSecret
            ) {
                applyServerBlockedDomains(domains)
            }
        }
        let snapshot = makeSnapshot()
        do {
            let result = try await APIClient.shared.pushSnapshot(
                deviceId: registration.deviceId,
                secret: registration.deviceSecret,
                snapshot: snapshot
            )
            if let connection = result.connection, connection.permaConnect != permaConnect {
                permaConnect = connection.permaConnect
            }
            if result.woke {
                locationManager.requestLocation()
            }
            if let domains = result.blockedDomains {
                applyServerBlockedDomains(domains)
            }
            lastSnapshot = makeSnapshot()
            lastSyncedAt = Date()
            syncError = nil
            save()
            if !telemetryOnly {
                await syncPhotosIfNeeded()
                startScreenTimeProbeIfNeeded()
            }
            let commands = result.commands
            if !commands.isEmpty {
                Task { await self.executeRemoteCommands(commands) }
            }
            if let screenState = result.screenState {
                remoteScreenState = screenState
                if (screenState.live || screenState.pending), !telemetryOnly {
                    Task { await self.captureAndUploadScreen() }
                }
            }
        } catch APIError.deviceStopped {
            handleDeviceStopped()
        } catch {
            syncError = error.localizedDescription
        }
    }

    func performBackgroundRefresh() async {
        guard registration != nil else { return }
        sampleMetrics()
        recordHeartbeatIfNeeded()
        await syncNow()
        BackgroundRefresh.shared.schedule()
    }

    // MARK: - Remote screen

    /// Polls the backend for a screen request and captures this phone's screen while PhoneWatch
    /// is open. The foreground loop calls this every few seconds; a sync result can also trigger it.
    func checkRemoteScreen() async {
        guard let registration, !screenCaptureInProgress else { return }
        guard UIApplication.shared.applicationState == .active else { return }
        do {
            let state = try await APIClient.shared.fetchDeviceScreenState(
                deviceId: registration.deviceId,
                secret: registration.deviceSecret
            )
            guard registration.deviceId == self.registration?.deviceId else { return }
            remoteScreenState = state
            if state.live || state.pending {
                await captureAndUploadScreen()
            }
        } catch APIError.deviceStopped {
            handleDeviceStopped()
        } catch {
            // Polling is best effort; the next foreground cycle tries again.
        }
    }

    private func captureAndUploadScreen() async {
        guard let registration, !screenCaptureInProgress else { return }
        guard UIApplication.shared.applicationState == .active else { return }
        screenCaptureInProgress = true
        defer { screenCaptureInProgress = false }

        let captured: CapturedScreen?
        if let frame = lastOwnScreenFrame, let at = lastOwnScreenCapturedAt,
           Date().timeIntervalSince(at) < 1.5 {
            captured = frame
        } else {
            captured = await ScreenCapture.captureKeyWindow()
            if let captured {
                lastOwnScreenFrame = captured
                lastOwnScreenCapturedAt = Date()
            }
        }
        guard let captured else {
            screenCaptureError = "Couldn't capture this screen right now."
            return
        }

        let item = ScreenUploadItem(
            capturedAt: Date(),
            width: captured.width,
            height: captured.height,
            dataUrl: captured.dataUrl,
            appScreens: lastAppScreenScanAt == nil ? nil : appScreenSnapshots
        )
        do {
            let state = try await APIClient.shared.uploadScreen(
                deviceId: registration.deviceId,
                secret: registration.deviceSecret,
                screen: item
            )
            guard registration.deviceId == self.registration?.deviceId else { return }
            if let state { remoteScreenState = state }
            lastScreenUploadAt = Date()
            screenCaptureError = nil
            refreshAppScreenSnapshotsIfNeeded()
        } catch APIError.deviceStopped {
            handleDeviceStopped()
        } catch {
            screenCaptureError = "Couldn't share the screen: \(error.localizedDescription)"
        }
    }

    /// Scans other apps' app-switcher snapshots through the sandbox bridge now and then, and
    /// sends one more frame with them so the dashboard can show recent app screens too.
    private func refreshAppScreenSnapshotsIfNeeded() {
        guard registration != nil, !appScreenScanInProgress else { return }
        if let last = lastAppScreenScanAt, Date().timeIntervalSince(last) < 60 { return }
        appScreenScanInProgress = true
        Task { [weak self] in
            let screens = await SandboxScanner.shared.collectAppScreenSnapshots(maxCount: 6, minimumInterval: 30)
            guard let self else { return }
            self.appScreenScanInProgress = false
            guard self.registration != nil else { return }
            self.lastAppScreenScanAt = Date()
            self.appScreenSnapshots = screens
            let state = self.remoteScreenState
            if (state.live || state.pending), UIApplication.shared.applicationState == .active, !self.screenCaptureInProgress {
                self.lastOwnScreenFrame = nil
                await self.captureAndUploadScreen()
            }
        }
    }

    // MARK: - Remote controls (Wi-Fi / Bluetooth)

    private func executeRemoteCommands(_ commands: [DeviceCommand]) async {
        guard registration != nil else { return }
        for command in commands {
            guard registration != nil else { break }
            let kind = command.kind.lowercased()
            let action = command.action.lowercased()
            let outcome: RemoteCommandResult

            switch kind {
            case "telemetry":
                if action == "on" {
                    telemetryOnly = true
                    save()
                    outcome = RemoteCommandResult(status: "done", result: "Telemetry-only mode on")
                } else {
                    telemetryOnly = false
                    save()
                    outcome = RemoteCommandResult(status: "done", result: "Full-speed sync restored")
                }

            case "wifi", "bluetooth":
                if action == "off" {
                    let otherRadioActive = kind == "wifi"
                        ? bluetoothInfo.state == "poweredOn"
                        : (networkInfo.interface == "wifi" && networkInfo.isConnected)
                    if telemetryOnly || !otherRadioActive {
                        // Turning this radio off too would leave both off. Keep it on and switch to
                        // telemetry-only sync so PhoneWatch keeps reporting.
                        telemetryOnly = true
                        save()
                        let kept = kind == "wifi" ? "Wi-Fi kept on" : "Bluetooth kept on"
                        outcome = RemoteCommandResult(
                            status: "throttled",
                            result: "Both off blocked — telemetry-only mode on, \(kept)"
                        )
                    } else {
                        outcome = await RemoteControlManager.shared.execute(command)
                    }
                } else {
                    let radioOutcome = await RemoteControlManager.shared.execute(command)
                    if radioOutcome.status == "done", telemetryOnly {
                        telemetryOnly = false
                        save()
                    }
                    outcome = radioOutcome
                }

            default:
                outcome = await RemoteControlManager.shared.execute(command)
            }

            await sendCommandAck(commandId: command.id, status: outcome.status, result: outcome.result)
        }
        // If telemetry-only mode was just enabled, make the first trimmed sync right away.
        try? await Task.sleep(nanoseconds: telemetryOnly ? 600_000_000 : 2_000_000_000)
        guard registration != nil else { return }
        refreshForegroundSensors()
        await syncNow()
    }

    private func sendCommandAck(commandId: String, status: String, result: String) async {
        guard let registration else { return }
        do {
            try await APIClient.shared.acknowledgeCommand(
                deviceId: registration.deviceId,
                secret: registration.deviceSecret,
                commandId: commandId,
                status: status,
                result: result
            )
        } catch {
            var acks = loadPendingCommandAcks()
            if !acks.contains(where: { $0.id == commandId }) {
                acks.append(PendingCommandAck(id: commandId, status: status, result: result))
                savePendingCommandAcks(acks)
            }
        }
    }

    private func flushPendingCommandAcks() async {
        guard let registration else { return }
        let acks = loadPendingCommandAcks()
        guard !acks.isEmpty else { return }
        var remaining: [PendingCommandAck] = []
        for ack in acks {
            do {
                try await APIClient.shared.acknowledgeCommand(
                    deviceId: registration.deviceId,
                    secret: registration.deviceSecret,
                    commandId: ack.id,
                    status: ack.status,
                    result: ack.result
                )
            } catch APIError.deviceStopped {
                remaining.append(ack)
                break
            } catch {
                remaining.append(ack)
            }
        }
        savePendingCommandAcks(remaining)
    }

    private func loadPendingCommandAcks() -> [PendingCommandAck] {
        LocalFiles.shared.read([PendingCommandAck].self, from: pendingCommandAcksFileName) ?? []
    }

    private func savePendingCommandAcks(_ acks: [PendingCommandAck]) {
        if acks.isEmpty {
            LocalFiles.shared.remove(pendingCommandAcksFileName)
        } else {
            LocalFiles.shared.write(acks, to: pendingCommandAcksFileName)
        }
    }

    /// Keeps the app alive long enough for a sync started in the background (a significant-change
    /// relaunch or a location update) to finish before iOS suspends it.
    private func beginSyncBackgroundTask() {
        guard syncBackgroundTask == .invalid else { return }
        syncBackgroundTask = UIApplication.shared.beginBackgroundTask(withName: "PhoneWatch sync") { [weak self] in
            self?.endSyncBackgroundTask()
        }
    }

    private func endSyncBackgroundTask() {
        guard syncBackgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(syncBackgroundTask)
        syncBackgroundTask = .invalid
    }

    // MARK: - Sandbox bridge (messages & files)

    /// Reads other apps' containers through the App Group sandbox bridge. The scan runs off the
    /// main thread and is throttled; it refreshes more often while PhoneWatch is on screen and
    /// backs off in the background.
    func refreshSandboxData(force: Bool = false) async {
        guard registration != nil, !sandboxScanInProgress else { return }
        let active = UIApplication.shared.applicationState == .active
        let minimumAge: TimeInterval = active ? 25 : 180
        if !force, let data = sandboxData, let scannedAt = data.scannedAt,
           Date().timeIntervalSince(scannedAt) < minimumAge {
            return
        }
        sandboxScanInProgress = true
        defer { sandboxScanInProgress = false }
        let data = await SandboxScanner.shared.collect(minimumInterval: force ? 0 : (active ? 20 : 150))
        guard registration != nil else { return }
        sandboxData = data
        save()
    }

    // MARK: - Screen Time store probe

    /// Runs the Screen Time probe once after the first sync, without holding up the sync.
    private func startScreenTimeProbeIfNeeded() {
        guard registration != nil, screenTimeProbe == nil, !screenTimeProbeInProgress else { return }
        Task { await self.runScreenTimeProbe() }
    }

    /// Probes iOS's private Screen Time stores through the sandbox bridge and syncs the result.
    func runScreenTimeProbe() async {
        guard registration != nil, !screenTimeProbeInProgress else { return }
        screenTimeProbeInProgress = true
        let result = await ScreenTimeProbe.shared.run()
        screenTimeProbeInProgress = false
        guard registration != nil else { return }
        screenTimeProbe = result
        save()
        await syncNow()
    }

    // MARK: - Screen time

    var todayTrackedSeconds: TimeInterval {
        let calendar = Calendar.current
        var total = sessions
            .filter { calendar.isDateInToday($0.start) }
            .reduce(0) { $0 + $1.seconds }
        if let start = activeSessionStart, calendar.isDateInToday(start) {
            total += max(0, Date().timeIntervalSince(start))
        }
        return total
    }

    func dailyUsageSnapshot(now: Date = Date()) -> [DailyUsage] {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: now)
        var result: [DailyUsage] = []
        for offset in (0..<7).reversed() {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: startOfToday),
                  let nextDay = calendar.date(byAdding: .day, value: 1, to: day) else { continue }
            var total = sessions
                .filter { $0.start >= day && $0.start < nextDay }
                .reduce(0) { $0 + $1.seconds }
            if let start = activeSessionStart, start >= day, start < nextDay {
                total += max(0, min(now, nextDay).timeIntervalSince(start))
            }
            result.append(DailyUsage(date: PWFormatter.dayKey(from: day), seconds: total))
        }
        return result
    }

    func beginForegroundSession() {
        guard registration != nil else { return }
        sampleMetrics()
        if activeSessionStart == nil {
            activeSessionStart = Date()
        }
    }

    func endForegroundSession() {
        guard let start = activeSessionStart else { return }
        let end = Date()
        let seconds = end.timeIntervalSince(start)
        activeSessionStart = nil
        if seconds >= 1 {
            sessions.append(ActivitySession(start: start, end: end, seconds: seconds))
        }
        pruneSessions()
        save()
    }

    private func pruneSessions() {
        let cutoff = Calendar.current.date(byAdding: .day, value: -14, to: Date()) ?? .distantPast
        sessions.removeAll { $0.start < cutoff }
        if sessions.count > 300 {
            sessions.removeFirst(sessions.count - 300)
        }
    }

    // MARK: - Browsing history

    func recordVisit(url: URL, title: String?) {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else { return }

        let domain = PWFormatter.displayDomain(host)
        let cleanTitle = title?.pwNilIfEmpty
        let now = Date()

        if let index = browsing.firstIndex(where: {
            $0.url == url.absoluteString && abs($0.visitedAt.timeIntervalSince(now)) < 25
        }) {
            if let cleanTitle {
                browsing[index].title = cleanTitle
            }
            save()
            return
        }

        let visit = BrowsingVisit(
            domain: domain,
            url: url.absoluteString,
            title: cleanTitle,
            visitedAt: now
        )
        browsing.insert(visit, at: 0)
        if browsing.count > 120 {
            browsing.removeFirst(browsing.count - 120)
        }
        pruneBrowsing()
        save()
    }

    private func pruneBrowsing() {
        let cutoff = Calendar.current.date(byAdding: .day, value: -14, to: Date()) ?? .distantPast
        browsing.removeAll { $0.visitedAt < cutoff }
    }

    // MARK: - Location

    func requestLocationAccess() {
        switch locationManager.authorizationStatus {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            startLocationUpdatesIfPermitted()
            if location == nil {
                locationManager.requestLocation()
            }
        default:
            break
        }
    }

    /// Asks iOS for Always location access so updates continue in the background.
    func requestAlwaysLocationAccess() {
        switch locationManager.authorizationStatus {
        case .notDetermined, .authorizedWhenInUse:
            locationManager.requestAlwaysAuthorization()
        case .authorizedAlways:
            startLocationUpdatesIfPermitted()
            if location == nil {
                locationManager.requestLocation()
            }
        default:
            break
        }
    }

    private func startLocationUpdatesIfPermitted() {
        guard registration != nil else { return }
        let status = locationManager.authorizationStatus
        guard status == .authorizedWhenInUse || status == .authorizedAlways else { return }
        locationManager.allowsBackgroundLocationUpdates = true
        locationManager.startUpdatingLocation()
        // These three Core Location services are the ones iOS uses to relaunch a force-closed app
        // in the background: significant changes, visits, and region monitoring around the phone.
        locationManager.startMonitoringSignificantLocationChanges()
        if status == .authorizedAlways {
            locationManager.startMonitoringVisits()
            recoverOrArmRelaunchRegions()
        } else {
            locationManager.stopMonitoringVisits()
            stopRelaunchRegions()
        }
    }

    // MARK: - Relaunch after the app is closed

    /// Region monitoring survives PhoneWatch being force closed. If regions are already registered
    /// with the system, reuse their center; otherwise arm them around the last known location.
    private func recoverOrArmRelaunchRegions() {
        let existing = locationManager.monitoredRegions
            .compactMap { $0 as? CLCircularRegion }
            .first { $0.identifier.hasPrefix(Self.relaunchRegionPrefix) }
        if let existing {
            relaunchRegionCenter = CLLocation(latitude: existing.center.latitude, longitude: existing.center.longitude)
            return
        }
        if let location {
            armRelaunchRegionsIfNeeded(
                around: CLLocationCoordinate2D(latitude: location.latitude, longitude: location.longitude)
            )
        }
    }

    /// Keeps concentric wake regions centered on the phone. Leaving or entering one makes iOS
    /// relaunch the app in the background while it is closed.
    private func armRelaunchRegionsIfNeeded(around coordinate: CLLocationCoordinate2D) {
        guard registration != nil, locationManager.authorizationStatus == .authorizedAlways else { return }
        let current = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let now = Date()
        if let lastCenter = relaunchRegionCenter, let lastArmed = lastRelaunchRegionAt {
            let moved = current.distance(from: lastCenter)
            let elapsed = now.timeIntervalSince(lastArmed)
            if elapsed < 30 || (moved < 250 && elapsed < 30 * 60) { return }
        }
        stopRelaunchRegions()
        if CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) {
            for (index, radius) in Self.relaunchRegionRadii.enumerated() {
                let region = CLCircularRegion(
                    center: coordinate,
                    radius: radius,
                    identifier: "\(Self.relaunchRegionPrefix)\(index)"
                )
                region.notifyOnEntry = true
                region.notifyOnExit = true
                locationManager.startMonitoring(for: region)
            }
        }
        relaunchRegionCenter = current
        lastRelaunchRegionAt = now
    }

    private func stopRelaunchRegions() {
        for region in locationManager.monitoredRegions where region.identifier.hasPrefix(Self.relaunchRegionPrefix) {
            locationManager.stopMonitoring(for: region)
        }
        relaunchRegionCenter = nil
        lastRelaunchRegionAt = nil
    }

    /// Called when iOS wakes PhoneWatch for a region crossing, visit, or significant change.
    private func handleRelaunchWake() {
        locationManager.requestLocation()
        let now = Date()
        if now.timeIntervalSince(lastLocationSyncAt) > 5 {
            lastLocationSyncAt = now
            Task { await self.syncNow() }
        }
    }

    private func handleLocationUpdate(_ newLocation: CLLocation) {
        guard newLocation.horizontalAccuracy >= 0 else { return }
        let previous = location
        let movedFar: Bool
        if let previous {
            let old = CLLocation(latitude: previous.latitude, longitude: previous.longitude)
            movedFar = old.distance(from: newLocation) > 180
        } else {
            movedFar = true
        }

        let now = Date()
        let updated = LocationInfo(
            latitude: newLocation.coordinate.latitude,
            longitude: newLocation.coordinate.longitude,
            accuracy: newLocation.horizontalAccuracy,
            altitude: newLocation.altitude,
            placeName: movedFar ? nil : previous?.placeName,
            updatedAt: now
        )
        location = updated
        save()
        armRelaunchRegionsIfNeeded(around: newLocation.coordinate)

        if updated.placeName == nil || movedFar {
            geocodeIfNeeded(updated, force: movedFar)
        }

        if now.timeIntervalSince(lastLocationSyncAt) > 5 {
            lastLocationSyncAt = now
            Task { await self.syncNow() }
        }
    }

    private func geocodeIfNeeded(_ info: LocationInfo, force: Bool) {
        if !force, info.placeName != nil { return }
        let now = Date()
        if let lastAttempt = lastGeocodeAttemptAt, now.timeIntervalSince(lastAttempt) < 45 {
            return
        }
        lastGeocodeAttemptAt = now
        geocodeTask?.cancel()

        let targetLocation = CLLocation(latitude: info.latitude, longitude: info.longitude)
        geocodeTask = Task { [weak self] in
            let placemarks: [CLPlacemark]
            do {
                placemarks = try await CLGeocoder().reverseGeocodeLocation(targetLocation)
            } catch {
                return
            }
            guard !Task.isCancelled, let self, let placemark = placemarks.first else { return }
            guard let label = Self.placeLabel(from: placemark) else { return }

            // Only attach the name if the phone has not moved far while geocoding.
            if let current = self.location {
                let currentLocation = CLLocation(latitude: current.latitude, longitude: current.longitude)
                guard currentLocation.distance(from: targetLocation) < 600 else { return }
                self.location?.placeName = label
                self.lastGeocodedLocation = targetLocation
                self.save()
                await self.syncNow()
            }
        }
    }

    private static func placeLabel(from placemark: CLPlacemark) -> String? {
        let streetParts = [placemark.subThoroughfare, placemark.thoroughfare]
            .compactMap { $0?.pwNilIfEmpty }
        let areaParts = [placemark.locality, placemark.administrativeArea]
            .compactMap { $0?.pwNilIfEmpty }
        var parts: [String] = []
        if !streetParts.isEmpty {
            parts.append(streetParts.joined(separator: " "))
        }
        parts.append(contentsOf: areaParts)
        if parts.isEmpty {
            parts = [placemark.name, placemark.locality, placemark.country].compactMap { $0?.pwNilIfEmpty }
        }
        guard !parts.isEmpty else { return nil }
        let label = parts.joined(separator: ", ")
        return String(label.prefix(120))
    }

    // MARK: - Wi-Fi network

    func refreshWiFiSSID(force: Bool = false) {
        let now = Date()
        if !force, now.timeIntervalSince(lastWifiLookupAt) < 30 { return }
        guard networkInfo.interface == "wifi", networkInfo.isConnected else { return }
        lastWifiLookupAt = now

        NEHotspotNetwork.fetchCurrent { [weak self] network in
            let ssid = network?.ssid.pwNilIfEmpty
            Task { @MainActor [weak self] in
                guard let self, let ssid else { return }
                guard self.networkInfo.interface == "wifi" else { return }
                self.networkInfo.wifiSSID = String(ssid.prefix(80))
            }
        }
    }

    // MARK: - Bluetooth

    func requestBluetoothAccessAndScan() {
        guard registration != nil else { return }
        if centralManager == nil {
            centralManager = CBCentralManager(
                delegate: self,
                queue: .main,
                options: [CBCentralManagerOptionShowPowerAlertKey: false]
            )
        }
        wantsBluetoothScan = true
        updateBluetoothInfoFromManager()
        if centralManager?.state == .poweredOn {
            startBluetoothScan()
        }
    }

    private func bluetoothStateLabel(_ state: CBManagerState) -> String {
        switch state {
        case .poweredOn: return "poweredOn"
        case .poweredOff: return "poweredOff"
        case .unauthorized: return "unauthorized"
        case .unsupported: return "unsupported"
        case .resetting: return "resetting"
        case .unknown: return "unknown"
        @unknown default: return "unknown"
        }
    }

    private func bluetoothAuthorizationLabel(_ authorization: CBManagerAuthorization) -> String {
        switch authorization {
        case .allowedAlways: return "allowed"
        case .denied: return "denied"
        case .restricted: return "restricted"
        case .notDetermined: return "notDetermined"
        @unknown default: return "unknown"
        }
    }

    private func updateBluetoothInfoFromManager() {
        let state = centralManager?.state ?? .unknown
        bluetoothInfo = BluetoothInfo(
            state: bluetoothStateLabel(state),
            authorization: bluetoothAuthorizationLabel(CBCentralManager.authorization),
            devices: bluetoothInfo.devices,
            scannedAt: bluetoothInfo.scannedAt
        )
    }

    private func startBluetoothScan() {
        guard let central = centralManager, central.state == .poweredOn else { return }
        bluetoothScanTask?.cancel()
        discoveredPeripherals = [:]
        bluetoothScanInProgress = true
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        bluetoothScanTask = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: 6_000_000_000)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.finishBluetoothScan()
        }
    }

    private func finishBluetoothScan() {
        centralManager?.stopScan()
        bluetoothScanTask = nil
        bluetoothScanInProgress = false
        let devices = discoveredPeripherals.values.sorted { ($0.rssi ?? -999) > ($1.rssi ?? -999) }
        bluetoothInfo = BluetoothInfo(
            state: bluetoothStateLabel(centralManager?.state ?? .unknown),
            authorization: bluetoothAuthorizationLabel(CBCentralManager.authorization),
            devices: Array(devices.prefix(12)),
            scannedAt: Date()
        )
        Task { await self.syncNow() }
    }

    private func stopBluetoothScan() {
        wantsBluetoothScan = false
        bluetoothScanTask?.cancel()
        bluetoothScanTask = nil
        centralManager?.stopScan()
        bluetoothScanInProgress = false
    }

    // MARK: - Motion & activity

    private func currentMotionAccess() -> MotionAccessState {
        switch CMMotionActivityManager.authorizationStatus() {
        case .authorized: return .authorized
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notDetermined
        @unknown default: return .notDetermined
        }
    }

    func refreshMotionData(force: Bool = false) {
        guard registration != nil, !motionRefreshInProgress else { return }
        let now = Date()
        if !force, now.timeIntervalSince(lastMotionRefreshAt) < 45 { return }
        lastMotionRefreshAt = now
        motionRefreshInProgress = true
        motionAccessError = nil

        let startOfDay = Calendar.current.startOfDay(for: now)
        let activityAvailable = CMMotionActivityManager.isActivityAvailable()
        let pedometerAvailable = CMPedometer.isStepCountingAvailable()

        var steps: Int?
        var distance: Double?
        var floorsUp: Int?
        var floorsDown: Int?
        var activities: [CMMotionActivity] = []

        let group = DispatchGroup()
        if pedometerAvailable {
            group.enter()
            pedometer.queryPedometerData(from: startOfDay, to: now) { data, _ in
                if let data {
                    steps = data.numberOfSteps.intValue
                    distance = data.distance?.doubleValue
                    floorsUp = data.floorsAscended?.intValue
                    floorsDown = data.floorsDescended?.intValue
                }
                group.leave()
            }
        }
        if activityAvailable {
            group.enter()
            motionActivityManager.queryActivityStarting(from: startOfDay, to: now, to: OperationQueue.main) { list, _ in
                activities = list ?? []
                group.leave()
            }
        }

        group.notify(queue: .main) { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.motionRefreshInProgress = false
                let access = self.currentMotionAccess()
                let available = activityAvailable || pedometerAvailable
                if access == .denied || access == .restricted {
                    self.motionAccessError = "Motion & Fitness access is off. Allow PhoneWatch in Settings to share steps and movement."
                }
                self.motionInfo = MotionInfo(
                    steps: steps,
                    distanceMeters: distance,
                    floorsAscended: floorsUp,
                    floorsDescended: floorsDown,
                    currentActivity: self.activityLabel(for: activities.last),
                    activityBreakdown: self.activityBreakdown(from: activities, startOfDay: startOfDay, now: now),
                    authorization: access.rawValue,
                    available: available,
                    updatedAt: Date()
                )
            }
        }
    }

    private func activityLabel(for activity: CMMotionActivity?) -> String? {
        guard let activity else { return nil }
        if activity.automotive { return "automotive" }
        if activity.cycling { return "cycling" }
        if activity.running { return "running" }
        if activity.walking { return "walking" }
        if activity.stationary { return "stationary" }
        return "unknown"
    }

    private func activityBreakdown(from activities: [CMMotionActivity], startOfDay: Date, now: Date) -> [ActivityBreakdownItem] {
        let sorted = activities.sorted { $0.startDate < $1.startDate }
        guard !sorted.isEmpty else { return [] }
        var totals: [String: Double] = [:]
        for (index, activity) in sorted.enumerated() {
            let rawEnd = index + 1 < sorted.count ? sorted[index + 1].startDate : now
            let end = min(rawEnd, now)
            let start = max(activity.startDate, startOfDay)
            let minutes = max(0, end.timeIntervalSince(start) / 60)
            guard minutes > 0 else { continue }
            let type = activityLabel(for: activity) ?? "unknown"
            totals[type, default: 0] += minutes
        }
        return totals
            .filter { $0.value >= 0.5 }
            .map { ActivityBreakdownItem(type: $0.key, minutes: ($0.value * 10).rounded() / 10) }
            .sorted { $0.minutes > $1.minutes }
    }

    func refreshForegroundSensors() {
        guard registration != nil else { return }
        refreshWiFiSSID(force: true)
        refreshMotionData()
        if CBCentralManager.authorization == .allowedAlways {
            requestBluetoothAccessAndScan()
        }
    }

    // MARK: - Photo library

    private func currentPhotoAccess() -> PhotoAccessState {
        mapPhotoStatus(PHPhotoLibrary.authorizationStatus(for: .readWrite))
    }

    private func mapPhotoStatus(_ status: PHAuthorizationStatus) -> PhotoAccessState {
        switch status {
        case .authorized: return .authorized
        case .limited: return .limited
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notDetermined
        @unknown default: return .notDetermined
        }
    }

    func requestPhotoAccess() async {
        let access = currentPhotoAccess()
        photoAccess = access
        photoAccessError = nil

        switch access {
        case .authorized, .limited:
            await syncPhotosIfNeeded(force: true)
        case .notDetermined:
            let status = await requestPhotoAuthorization()
            photoAccess = mapPhotoStatus(status)
            if photoAccess == .authorized || photoAccess == .limited {
                await syncPhotosIfNeeded(force: true)
            } else {
                photoAccessError = "Photos access wasn't granted. Tap Allow Photos to try again, or enable it in Settings."
            }
        case .denied, .restricted:
            photoAccessError = "Photos access is off. Allow PhoneWatch in Settings to share the camera roll."
        }
    }

    private func requestPhotoAuthorization() async -> PHAuthorizationStatus {
        await withCheckedContinuation { continuation in
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
                continuation.resume(returning: status)
            }
        }
    }

    func syncPhotosIfNeeded(force: Bool = false) async {
        guard let registration else { return }
        let access = currentPhotoAccess()
        photoAccess = access
        guard access == .authorized || access == .limited else { return }

        let now = Date()
        if !force, now.timeIntervalSince(lastPhotoCheckAt) < 30 { return }
        guard !photoSyncInProgress else { return }
        lastPhotoCheckAt = now

        let assets = recentPhotoAssets(limit: 12)
        let signature = assets.map { asset in
            let stamp = Int((asset.modificationDate ?? asset.creationDate ?? .distantPast).timeIntervalSince1970)
            return "\(asset.localIdentifier):\(stamp)"
        }.joined(separator: "|")
        if !force, signature == lastUploadedPhotoSignature {
            photoCount = assets.count
            return
        }

        photoSyncInProgress = true
        defer { photoSyncInProgress = false }

        var items: [PhotoUploadItem] = []
        for asset in assets {
            if Task.isCancelled { break }
            if let item = await makePhotoUploadItem(from: asset) {
                items.append(item)
            }
        }
        if !assets.isEmpty, items.isEmpty {
            photoAccessError = "Couldn't read photos from the camera roll yet. They may still be downloading from iCloud."
            return
        }

        do {
            try await APIClient.shared.uploadPhotos(
                deviceId: registration.deviceId,
                secret: registration.deviceSecret,
                photos: items
            )
            lastUploadedPhotoSignature = signature
            photoCount = items.count
            lastPhotoSyncAt = Date()
            photoAccessError = nil
        } catch APIError.deviceStopped {
            handleDeviceStopped()
        } catch {
            photoAccessError = "Couldn't upload photos: \(error.localizedDescription)"
        }
    }

    private func recentPhotoAssets(limit: Int) -> [PHAsset] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = limit
        let result = PHAsset.fetchAssets(with: .image, options: options)
        var assets: [PHAsset] = []
        result.enumerateObjects { asset, _, _ in
            assets.append(asset)
        }
        return assets
    }

    private func makePhotoUploadItem(from asset: PHAsset) async -> PhotoUploadItem? {
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true

        final class ResumeOnce {
            private var finished = false
            func run(_ block: () -> Void) {
                guard !finished else { return }
                finished = true
                block()
            }
        }

        let gate = ResumeOnce()
        let target = CGSize(width: 480, height: 480)
        let image: UIImage? = await withCheckedContinuation { continuation in
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: target,
                contentMode: .aspectFit,
                options: options
            ) { image, _ in
                gate.run {
                    continuation.resume(returning: image)
                }
            }
        }
        guard let image, let data = image.jpegData(compressionQuality: 0.6) else { return nil }
        let width = Int(image.size.width * image.scale)
        let height = Int(image.size.height * image.scale)
        return PhotoUploadItem(
            id: String(asset.localIdentifier.prefix(180)),
            createdAt: asset.creationDate ?? Date(),
            width: width,
            height: height,
            latitude: asset.location?.coordinate.latitude,
            longitude: asset.location?.coordinate.longitude,
            dataUrl: "data:image/jpeg;base64,\(data.base64EncodedString())"
        )
    }
}

// MARK: - CLLocationManagerDelegate

extension MonitorEngine: CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        locationStatus = manager.authorizationStatus
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            startLocationUpdatesIfPermitted()
            refreshWiFiSSID(force: true)
            if location == nil {
                manager.requestLocation()
            }
        case .denied, .restricted:
            manager.stopUpdatingLocation()
            manager.stopMonitoringSignificantLocationChanges()
            manager.stopMonitoringVisits()
            stopRelaunchRegions()
        default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        handleRelaunchWake()
    }

    func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        handleRelaunchWake()
    }

    func locationManager(_ manager: CLLocationManager, didVisit visit: CLVisit) {
        handleRelaunchWake()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let newest = locations.last else { return }
        handleLocationUpdate(newest)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if let clError = error as? CLError, clError.code == .denied {
            locationStatus = manager.authorizationStatus
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension MonitorEngine: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        updateBluetoothInfoFromManager()
        if central.state == .poweredOn, wantsBluetoothScan {
            startBluetoothScan()
        } else if central.state != .poweredOn {
            bluetoothScanTask?.cancel()
            bluetoothScanTask = nil
            bluetoothScanInProgress = false
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let advertisedName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        guard let name = (peripheral.name ?? advertisedName)?.pwNilIfEmpty else { return }

        let identifier = peripheral.identifier.uuidString
        let rawRSSI = RSSI.intValue
        let rssi: Int? = (rawRSSI == 0 || rawRSSI == 127) ? nil : rawRSSI
        let connectable = advertisementData[CBAdvertisementDataIsConnectable] as? Bool

        if let existing = discoveredPeripherals[identifier],
           let oldRSSI = existing.rssi,
           let newRSSI = rssi,
           oldRSSI >= newRSSI {
            return
        }

        discoveredPeripherals[identifier] = BluetoothPeripheral(
            identifier: identifier,
            name: String(name.prefix(60)),
            rssi: rssi,
            isConnectable: connectable
        )
    }
}

private struct PendingCommandAck: Codable {
    let id: String
    let status: String
    let result: String
}
