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

    let monitor: MonitorEngine

    // MARK: - Storage keys

    private let roleKey = "phonewatch.role"
    private let viewerCodeKey = "phonewatch.viewerCode"
    private let viewerCacheName = "viewer.json"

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

    func stopMonitoring() {
        monitor.resetMonitoring()
        role = nil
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

    func startViewer(rawCode: String) async -> Bool {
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
            if role != .viewer {
                selectRole(.viewer)
            }
            return true
        } catch {
            viewerError = error.localizedDescription
            return false
        }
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
            LocalFiles.shared.write(StoredViewerData(code: code, payload: payload), to: viewerCacheName)
        } catch {
            guard viewerCode == code else { return }
            viewerRefreshError = error.localizedDescription
        }
    }

    func disconnectViewer() {
        viewerCode = nil
        viewerPayload = nil
        viewerError = nil
        viewerRefreshError = nil
        isDemo = false
        UserDefaults.standard.removeObject(forKey: viewerCodeKey)
        LocalFiles.shared.remove(viewerCacheName)
    }

    // MARK: - Demo

    func startDemo() {
        selectRole(.viewer)
        isDemo = true
        viewerError = nil
        viewerRefreshError = nil
        viewerPayload = SampleData.payload
    }

    func exitDemo() {
        isDemo = false
        viewerRefreshError = nil
        viewerError = nil
        if let code = viewerCode,
           let cached = LocalFiles.shared.read(StoredViewerData.self, from: viewerCacheName),
           APIClient.normalizeCode(cached.code) == code {
            viewerPayload = cached.payload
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
