//
//  AppModel.swift
//  PhoneWatch
//

import Foundation
import SwiftUI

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

    let monitor: MonitorEngine

    // MARK: - Storage keys

    private let roleKey = "phonewatch.role"
    private let viewerCodeKey = "phonewatch.viewerCode"
    private let viewerPermaKey = "phonewatch.viewerPerma"
    private let viewerCacheName = "viewer.json"
    private let viewerPhotosCacheName = "viewer-photos.json"
    private var photosLoadedForCode: String?
    private var permaToggleInFlight = false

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
            UserDefaults.standard.set(code, forKey: viewerCodeKey)
            viewerCode = code
            viewerPayload = payload
            isDemo = false
            viewerPhotos = []
            viewerPhotosError = nil
            photosLoadedForCode = nil
            LocalFiles.shared.remove(viewerPhotosCacheName)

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

    // MARK: - Disconnect / demo

    func disconnectViewer() {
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
        UserDefaults.standard.removeObject(forKey: viewerCodeKey)
        UserDefaults.standard.removeObject(forKey: viewerPermaKey)
        LocalFiles.shared.remove(viewerCacheName)
        LocalFiles.shared.remove(viewerPhotosCacheName)
    }

    func startDemo() {
        selectRole(.viewer)
        isDemo = true
        viewerError = nil
        viewerRefreshError = nil
        viewerPhotos = []
        viewerPhotosError = nil
        photosLoadedForCode = nil
        viewerPermaConnect = false
        viewerConnecting = false
        viewerConnectError = nil
        viewerPayload = SampleData.payload
    }

    func exitDemo() {
        isDemo = false
        viewerRefreshError = nil
        viewerError = nil
        viewerPhotos = []
        viewerPhotosError = nil
        photosLoadedForCode = nil
        viewerConnecting = false
        viewerConnectError = nil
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
            } else if role == .viewer, !isDemo, viewerCode != nil {
                Task { await refreshViewer(silent: true) }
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
