//
//  AppModel.swift
//  PhoneWatch
//

import Foundation
import SwiftUI
import UserNotifications

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    // MARK: - Published state

    @Published var role: DeviceRole?
    @Published var viewerCode: String?
    @Published var viewerPayload: ViewerPayload?
    @Published var viewerLoading = false
    @Published var viewerRefreshing = false
    @Published var viewerError: String?
    @Published var viewerRefreshError: String?
    @Published var isDemo = false
    @Published var viewerPhotos: [RemotePhoto] = []
    @Published var viewerPhotosLoading = false
    @Published var viewerPhotosError: String?
    @Published var viewerPermaConnect = false
    @Published var viewerConnecting = false
    @Published var viewerConnectError: String?
    @Published var viewerAlertSettingsSaving = false
    @Published var viewerAlertSettingsError: String?
    @Published var viewerNotificationsAuthorized = false
    @Published var viewerNotificationsDenied = false
    @Published var viewerScreen: ScreenFrame?
    @Published var viewerScreenState = RemoteScreenState()
    @Published var viewerScreenLoading = false
    @Published var viewerScreenError: String?

    let monitor: MonitorEngine

    // MARK: - Storage keys

    private let roleKey = "phonewatch.role"
    private let viewerCodeKey = "phonewatch.viewerCode"
    private let viewerPermaKey = "phonewatch.viewerPerma"
    private let viewerCacheName = "viewer.json"
    private let viewerPhotosCacheName = "viewer-photos.json"
    private var photosLoadedForCode: String?
    private var permaToggleInFlight = false
    private var screenPollTask: Task<Void, Never>?

    private init() {
        monitor = MonitorEngine()

        if let rawRole = UserDefaults.standard.string(forKey: roleKey),
           let savedRole = DeviceRole(rawValue: rawRole) {
            role = savedRole
        }

        if let savedCode = UserDefaults.standard.string(forKey: viewerCodeKey), !savedCode.isEmpty {
            viewerCode = savedCode
            if let cached = LocalFiles.shared.read(StoredViewerData.self, from: viewerCacheName),
               APIClient.normalizeCode(cached.code) == savedCode {
                viewerPayload = cached.payload
            }
            if let cachedPhotos = LocalFiles.shared.read(StoredViewerPhotos.self, from: viewerPhotosCacheName),
               APIClient.normalizeCode(cachedPhotos.code) == savedCode {
                viewerPhotos = cachedPhotos.photos
            }
            viewerPermaConnect = UserDefaults.standard.bool(forKey: viewerPermaKey)
        }
    }

    // MARK: - Role

    func selectRole(_ newRole: DeviceRole) {
        role = newRole
        UserDefaults.standard.set(newRole.rawValue, forKey: roleKey)
    }

    func backToRolePicker() {
        role = nil
        isDemo = false
        viewerError = nil
        viewerRefreshError = nil
        UserDefaults.standard.removeObject(forKey: roleKey)
    }

    // MARK: - Viewer

    var formattedViewerCode: String {
        guard let viewerCode else { return "" }
        return PWFormatter.formatCode(viewerCode)
    }

    func webDashboardURL(for code: String) -> URL? {
        APIClient.webDashboardURL(for: code)
    }

    func webDashboardURLForCurrentDevice() -> URL? {
        guard let viewerCode else { return nil }
        return APIClient.webDashboardURL(for: viewerCode)
    }

    func startViewer(rawCode: String, permaConnect: Bool = false) async -> Bool {
        let code = APIClient.normalizeCode(rawCode)
        guard code.count == 8 else {
            viewerError = APIError.invalidCode.localizedDescription
            return false
        }
        guard !viewerLoading else { return false }

        viewerLoading = true
        viewerError = nil
        viewerRefreshError = nil
        defer { viewerLoading = false }

        do {
            let payload = try await APIClient.shared.fetchDashboard(code: code)
            let stored = StoredViewerData(code: code, payload: payload)
            LocalFiles.shared.write(stored, to: viewerCacheName)
            if let oldCode = viewerCode, oldCode != code {
                ViewerAlertNotifications.shared.clearStaleSync(code: oldCode)
            }
            UserDefaults.standard.set(code, forKey: viewerCodeKey)
            viewerCode = code
            viewerPayload = payload
            isDemo = false
            viewerPhotos = []
            viewerPhotosError = nil
            photosLoadedForCode = nil
            LocalFiles.shared.remove(viewerPhotosCacheName)
            stopScreenPolling()
            viewerScreen = nil
            viewerScreenState = RemoteScreenState()
            viewerScreenError = nil
            await updateLocalViewerAlerts(payload, code: code)

            let serverPerma = payload.connection?.permaConnect ?? false
            let wantsPerma = permaConnect || serverPerma
            applyViewerPerma(wantsPerma)
            if wantsPerma, !serverPerma {
                permaToggleInFlight = true
                if let connection = try? await APIClient.shared.setPermaConnect(code: code, enabled: true) {
                    applyViewerPerma(connection.permaConnect)
                }
                permaToggleInFlight = false
            }
            viewerConnectError = nil

            if role != .viewer {
                selectRole(.viewer)
            }
            return true
        } catch {
            viewerError = error.localizedDescription
            return false
        }
    }

    private func applyViewerPerma(_ enabled: Bool) {
        viewerPermaConnect = enabled
        UserDefaults.standard.set(enabled, forKey: viewerPermaKey)
    }

    /// Saves the perma-connect option for this pairing code on the backend.
    func setViewerPermaConnect(_ enabled: Bool) async {
        guard !isDemo, let code = viewerCode else { return }
        viewerConnectError = nil
        let previous = viewerPermaConnect
        applyViewerPerma(enabled)
        permaToggleInFlight = true
        defer { permaToggleInFlight = false }
        do {
            if let connection = try await APIClient.shared.setPermaConnect(code: code, enabled: enabled) {
                if viewerCode == code {
                    applyViewerPerma(connection.permaConnect)
                }
            }
        } catch {
            guard viewerCode == code else { return }
            applyViewerPerma(previous)
            viewerConnectError = error.localizedDescription
        }
    }

    /// Asks the monitored phone to check in now and waits for its next sync.
    func connectToPhone() async {
        guard !isDemo, let code = viewerCode, !viewerConnecting else { return }
        viewerConnecting = true
        viewerConnectError = nil
        defer { viewerConnecting = false }

        let requestedAt = Date()
        do {
            _ = try await APIClient.shared.requestPhoneConnect(code: code)
        } catch {
            if viewerCode == code {
                viewerConnectError = error.localizedDescription
            }
            return
        }

        let deadline = Date().addingTimeInterval(90)
        while Date() < deadline {
            if viewerCode != code { return }
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if viewerCode != code { return }
            await refreshViewer(silent: true)
            if let lastSeen = viewerPayload?.device.lastSeenAt,
               lastSeen >= requestedAt.addingTimeInterval(-2) {
                viewerConnectError = nil
                return
            }
        }
        guard viewerCode == code else { return }
        let name = viewerPayload?.device.name ?? "The phone"
        viewerConnectError = "\(name) hasn't responded yet. It will reconnect as soon as it is back on."
    }

    func refreshViewer(silent: Bool = true) async {
        guard !isDemo, let code = viewerCode, !viewerLoading, !viewerRefreshing else { return }
        viewerRefreshing = true
        defer { viewerRefreshing = false }

        do {
            let payload = try await APIClient.shared.fetchDashboard(code: code)
            guard viewerCode == code else { return }
            viewerPayload = payload
            await updateLocalViewerAlerts(payload, code: code)
            viewerRefreshError = nil
            if !permaToggleInFlight, let serverPerma = payload.connection?.permaConnect {
                applyViewerPerma(serverPerma)
            }
            LocalFiles.shared.write(StoredViewerData(code: code, payload: payload), to: viewerCacheName)
        } catch {
            guard viewerCode == code else { return }
            viewerRefreshError = error.localizedDescription
        }
    }

    // MARK: - Viewer alerts

    @discardableResult
    func updateViewerAlertSettings(_ settings: AlertSettings) async -> Bool {
        guard !isDemo, let code = viewerCode else { return false }
        viewerAlertSettingsSaving = true
        viewerAlertSettingsError = nil
        defer { viewerAlertSettingsSaving = false }

        do {
            let alerts = try await APIClient.shared.updateViewerAlertSettings(code: code, settings: settings)
            guard viewerCode == code, var payload = viewerPayload else { return false }
            payload.alerts = alerts
            viewerPayload = payload
            LocalFiles.shared.write(StoredViewerData(code: code, payload: payload), to: viewerCacheName)
            await updateLocalViewerAlerts(payload, code: code)
            return true
        } catch {
            guard viewerCode == code else { return false }
            viewerAlertSettingsError = error.localizedDescription
            return false
        }
    }

    func requestViewerAlertNotifications() async {
        let status = await ViewerAlertNotifications.shared.requestAuthorization()
        viewerNotificationsAuthorized = status == .authorized || status == .provisional || status == .ephemeral
        viewerNotificationsDenied = status == .denied
        if let code = viewerCode, let payload = viewerPayload {
            await updateLocalViewerAlerts(payload, code: code)
        }
    }

    private func updateLocalViewerAlerts(_ payload: ViewerPayload, code: String) async {
        guard !isDemo, let alerts = payload.alerts else { return }
        let notifications = ViewerAlertNotifications.shared
        let status = await notifications.authorizationStatus()
        viewerNotificationsAuthorized = status == .authorized || status == .provisional || status == .ephemeral
        viewerNotificationsDenied = status == .denied

        await notifications.scheduleStaleSync(
            code: code,
            deviceName: payload.device.name,
            lastSeen: payload.device.lastSeenAt,
            thresholdMinutes: alerts.settings.staleMinutes
        )

        let key = "phonewatch.viewerAlertNotified.\(code)"
        var notified = Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
        for alert in alerts.history where alert.type == "battery_low" && alert.resolvedAt == nil && !notified.contains(alert.id) {
            if await notifications.notifyLowBattery(alert, deviceName: payload.device.name) {
                notified.insert(alert.id)
            }
        }
        UserDefaults.standard.set(Array(notified.suffix(100)), forKey: key)
    }

    // MARK: - Photos

    func loadViewerPhotos(force: Bool = false) async {
        guard !isDemo, let code = viewerCode, !viewerPhotosLoading else { return }
        if !force, photosLoadedForCode == code { return }
        viewerPhotosLoading = true
        viewerPhotosError = nil
        defer { viewerPhotosLoading = false }

        do {
            let photos = try await APIClient.shared.fetchPhotos(code: code)
            guard viewerCode == code, !isDemo else { return }
            viewerPhotos = photos
            photosLoadedForCode = code
            LocalFiles.shared.write(StoredViewerPhotos(code: code, photos: photos), to: viewerPhotosCacheName)
        } catch {
            guard viewerCode == code else { return }
            viewerPhotosError = error.localizedDescription
        }
    }

    // MARK: - Remote screen

    func refreshViewerScreen() async {
        guard !isDemo, let code = viewerCode, !viewerScreenLoading else { return }
        viewerScreenLoading = true
        defer { viewerScreenLoading = false }
        do {
            let payload = try await APIClient.shared.fetchScreen(code: code)
            guard viewerCode == code, !isDemo else { return }
            viewerScreen = payload.screen
            viewerScreenState = payload.screenState
            viewerScreenError = nil
            updateScreenPolling()
        } catch {
            guard viewerCode == code else { return }
            viewerScreenError = error.localizedDescription
        }
    }

    func requestViewerScreenCapture() async {
        guard !isDemo, let code = viewerCode else { return }
        viewerScreenError = nil
        do {
            let state = try await APIClient.shared.setScreenState(code: code, capture: true)
            guard viewerCode == code else { return }
            viewerScreenState = state
            updateScreenPolling()
        } catch {
            guard viewerCode == code else { return }
            viewerScreenError = error.localizedDescription
        }
    }

    func setViewerScreenLive(_ enabled: Bool) async {
        guard !isDemo, let code = viewerCode else { return }
        viewerScreenError = nil
        do {
            let state = try await APIClient.shared.setScreenState(code: code, live: enabled, capture: enabled)
            guard viewerCode == code else { return }
            viewerScreenState = state
            updateScreenPolling()
            if enabled { await refreshViewerScreen() }
        } catch {
            guard viewerCode == code else { return }
            viewerScreenError = error.localizedDescription
        }
    }

    private func updateScreenPolling() {
        if viewerScreenState.pending, let requested = viewerScreenState.requestedAt,
           Date().timeIntervalSince(requested) > 45 {
            viewerScreenState.pending = false
        }
        let state = viewerScreenState
        let pendingExpired: Bool
        if state.pending, let requested = state.requestedAt {
            pendingExpired = Date().timeIntervalSince(requested) > 45
        } else {
            pendingExpired = false
        }
        let needsPolling = !isDemo && viewerCode != nil && (state.live || (state.pending && !pendingExpired))
        guard needsPolling else {
            stopScreenPolling()
            return
        }
        guard screenPollTask == nil else { return }
        screenPollTask = Task { [weak self] in
            var ticks = 0
            while !Task.isCancelled {
                guard let self else { return }
                let current = self.viewerScreenState
                if self.isDemo || self.viewerCode == nil { break }
                if !current.live && !current.pending { break }
                if !current.live, current.pending, let requested = current.requestedAt,
                   Date().timeIntervalSince(requested) > 45 { break }
                let delay: UInt64 = current.live ? 3_500_000_000 : 2_000_000_000
                do {
                    try await Task.sleep(nanoseconds: delay)
                } catch {
                    break
                }
                if Task.isCancelled || self.isDemo || self.viewerCode == nil { break }
                ticks += 1
                if self.viewerScreenState.live, ticks % 4 == 0, let code = self.viewerCode {
                    _ = try? await APIClient.shared.setScreenState(code: code, live: true, keepalive: true)
                }
                await self.refreshViewerScreen()
            }
            await MainActor.run { [weak self] in
                self?.screenPollTask = nil
                if let self, !self.isDemo, self.viewerCode != nil {
                    self.updateScreenPolling()
                }
            }
        }
    }

    private func stopScreenPolling() {
        screenPollTask?.cancel()
        screenPollTask = nil
    }

    // MARK: - Disconnect / demo

    func disconnectViewer() {
        stopScreenPolling()
        if let viewerCode {
            ViewerAlertNotifications.shared.clearStaleSync(code: viewerCode)
        }
        viewerCode = nil
        viewerPayload = nil
        viewerError = nil
        viewerRefreshError = nil
        isDemo = false
        viewerPhotos = []
        viewerPhotosError = nil
        viewerPhotosLoading = false
        photosLoadedForCode = nil
        viewerPermaConnect = false
        viewerConnecting = false
        viewerConnectError = nil
        permaToggleInFlight = false
        viewerScreen = nil
        viewerScreenState = RemoteScreenState()
        viewerScreenError = nil
        UserDefaults.standard.removeObject(forKey: viewerCodeKey)
        UserDefaults.standard.removeObject(forKey: viewerPermaKey)
        LocalFiles.shared.remove(viewerCacheName)
        LocalFiles.shared.remove(viewerPhotosCacheName)
    }

    func startDemo() {
        selectRole(.viewer)
        stopScreenPolling()
        isDemo = true
        viewerError = nil
        viewerRefreshError = nil
        viewerPhotos = []
        viewerPhotosError = nil
        photosLoadedForCode = nil
        viewerPermaConnect = false
        viewerConnecting = false
        viewerConnectError = nil
        viewerScreen = nil
        viewerScreenState = RemoteScreenState()
        viewerScreenError = nil
        viewerPayload = SampleData.payload
    }

    func exitDemo() {
        stopScreenPolling()
        isDemo = false
        viewerRefreshError = nil
        viewerError = nil
        viewerPhotos = []
        viewerPhotosError = nil
        photosLoadedForCode = nil
        viewerConnecting = false
        viewerConnectError = nil
        viewerScreen = nil
        viewerScreenState = RemoteScreenState()
        viewerScreenError = nil
        if let code = viewerCode,
           let cached = LocalFiles.shared.read(StoredViewerData.self, from: viewerCacheName),
           APIClient.normalizeCode(cached.code) == code {
            viewerPayload = cached.payload
            if let cachedPhotos = LocalFiles.shared.read(StoredViewerPhotos.self, from: viewerPhotosCacheName),
               APIClient.normalizeCode(cachedPhotos.code) == code {
                viewerPhotos = cachedPhotos.photos
            }
        } else {
            viewerPayload = nil
        }
    }

    // MARK: - Lifecycle

    func handleScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .active:
            if role == .monitor {
                monitor.beginForegroundSession()
                monitor.refreshForegroundSensors()
                Task { await monitor.syncNow() }
                Task { await monitor.checkRemoteScreen() }
            } else if role == .viewer, !isDemo, viewerCode != nil {
                Task { await refreshViewer(silent: true) }
                Task { await refreshViewerScreen() }
            }
        case .background:
            if role == .monitor {
                monitor.endForegroundSession()
                Task { await monitor.syncNow() }
            }
        default:
            break
        }
    }
}

private struct StoredViewerPhotos: Codable {
    let code: String
    let photos: [RemotePhoto]
}
