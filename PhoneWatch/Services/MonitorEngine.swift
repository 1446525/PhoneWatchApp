//
//  MonitorEngine.swift
//  PhoneWatch
//

import Foundation
import UIKit
import CoreLocation
import Network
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
    @Published private(set) var lastSyncedAt: Date?
    @Published private(set) var lastSnapshot: Snapshot?
    @Published private(set) var isRegistering = false
    @Published private(set) var isSyncing = false
    @Published var setupError: String?
    @Published var syncError: String?
    @Published private(set) var activeSessionStart: Date?
    @Published private(set) var storageTotalBytes: Int64?
    @Published private(set) var storageFreeBytes: Int64?

    // MARK: - Private state

    private let locationManager = CLLocationManager()
    private let networkMonitor = NWPathMonitor()
    private let networkQueue = DispatchQueue(label: "app.phonewatch.network")
    private var networkMonitorStarted = false
    private let monitorFileName = "monitor.json"

    private var geocodeTask: Task<Void, Never>?
    private var lastGeocodeAttemptAt: Date?
    private var lastGeocodedLocation: CLLocation?
    private var lastLocationSyncAt = Date.distantPast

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
        } else {
            deviceLabel = defaultDeviceLabel
        }

        UIDevice.current.isBatteryMonitoringEnabled = true
        configureLocationManager()
        sampleMetrics()
        startNetworkMonitor()

        locationStatus = locationManager.authorizationStatus
        screenTimeAccess = currentScreenTimeAccess()
        if registration != nil {
            startLocationUpdatesIfPermitted()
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

    /// Asks iOS for Screen Time (Family Controls) access for this individual device.
    func requestScreenTimeAccess() async {
        let current = currentScreenTimeAccess()
        screenTimeAccess = current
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
                self?.networkInfo = info
            }
        }
        networkMonitor.start(queue: networkQueue)
    }

    var isLocationAuthorized: Bool {
        locationStatus == .authorizedWhenInUse || locationStatus == .authorizedAlways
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
            await requestScreenTimeAccess()
            requestLocationAccess()
            await syncNow()
            BackgroundRefresh.shared.schedule()
        } catch {
            setupError = error.localizedDescription
        }
    }

    func resetMonitoring() {
        geocodeTask?.cancel()
        locationManager.stopUpdatingLocation()
        registration = nil
        browsing = []
        sessions = []
        heartbeats = []
        location = nil
        lastSnapshot = nil
        lastSyncedAt = nil
        lastGeocodeAttemptAt = nil
        lastGeocodedLocation = nil
        activeSessionStart = nil
        setupError = nil
        syncError = nil
        save()
    }

    // MARK: - Persistence

    private func save() {
        let stored = StoredMonitorData(
            registration: registration,
            deviceLabel: deviceLabel,
            browsing: browsing,
            sessions: sessions,
            heartbeats: heartbeats,
            location: location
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
        let screenTime = ScreenTimeData(
            todaySeconds: todayTrackedSeconds,
            daily: dailyUsageSnapshot(),
            sessions: Array(sessions.suffix(60))
        )
        return Snapshot(
            capturedAt: Date(),
            device: device,
            battery: battery,
            network: networkInfo,
            screenTime: screenTime,
            browsing: Array(browsing.prefix(80)),
            location: location,
            heartbeats: Array(heartbeats.suffix(48))
        )
    }

    // MARK: - Syncing

    func syncNow() async {
        guard let registration, !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }

        sampleMetrics()
        recordHeartbeatIfNeeded()
        let snapshot = makeSnapshot()
        do {
            try await APIClient.shared.pushSnapshot(
                deviceId: registration.deviceId,
                secret: registration.deviceSecret,
                snapshot: snapshot
            )
            lastSnapshot = snapshot
            lastSyncedAt = Date()
            syncError = nil
            save()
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

    private func startLocationUpdatesIfPermitted() {
        guard registration != nil else { return }
        let status = locationManager.authorizationStatus
        guard status == .authorizedWhenInUse || status == .authorizedAlways else { return }
        locationManager.allowsBackgroundLocationUpdates = true
        locationManager.startUpdatingLocation()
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

        if updated.placeName == nil || movedFar {
            geocodeIfNeeded(updated, force: movedFar)
        }

        if now.timeIntervalSince(lastLocationSyncAt) > 15 {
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
}

// MARK: - CLLocationManagerDelegate

extension MonitorEngine: CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        locationStatus = manager.authorizationStatus
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            startLocationUpdatesIfPermitted()
            if location == nil {
                manager.requestLocation()
            }
        case .denied, .restricted:
            manager.stopUpdatingLocation()
        default:
            break
        }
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
