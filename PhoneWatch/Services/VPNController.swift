//
//  VPNController.swift
//  PhoneWatch
//
//  Manages the PhoneWatch VPN packet-tunnel extension from the main app.
//

import Foundation
import NetworkExtension
import Combine

@MainActor
final class VPNController: NSObject, ObservableObject {
    static let shared = VPNController()

    @Published private(set) var status: NEVPNStatus = .invalid
    @Published private(set) var installed = false
    @Published var throttleEnabled: Bool {
        didSet {
            guard oldValue != throttleEnabled else { return }
            UserDefaults.standard.set(throttleEnabled, forKey: throttleKey)
            Task { await applyThrottleChange() }
        }
    }
    @Published var errorMessage: String?

    private let providerBundleID = "com.phonewatch.monitor.vpn"
    private let proxyPort = 18080
    private let telemetryBytesPerSecond = 12_000
    private let throttleKey = "phonewatch.vpn.throttle"
    private var manager: NETunnelProviderManager?
    private var statusObserver: NSObjectProtocol?
    private var isLoadingManager = false

    private override init() {
        throttleEnabled = UserDefaults.standard.object(forKey: "phonewatch.vpn.throttle") as? Bool ?? true
        super.init()
        statusObserver = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.syncStatus()
            }
        }
    }

    var isOn: Bool {
        status == .connected || status == .connecting || status == .reasserting
    }

    var isBusy: Bool {
        status == .connecting || status == .disconnecting || status == .reasserting
    }

    var statusText: String {
        switch status {
        case .connected: return "Connected"
        case .connecting: return "Connecting…"
        case .disconnecting: return "Disconnecting…"
        case .reasserting: return "Reconnecting…"
        case .disconnected: return "Off"
        case .invalid: return "Not set up yet"
        @unknown default: return "Unknown"
        }
    }

    // MARK: - Manager

    func refresh() async {
        guard !isLoadingManager else { return }
        isLoadingManager = true
        defer { isLoadingManager = false }
        do {
            let managers = try await NETunnelProviderManager.loadAllFromPreferences()
            if let existing = managers.first(where: { isOurManager($0) }) {
                manager = existing
                installed = true
                syncStatus()
            } else {
                installed = false
                syncStatus()
            }
        } catch {
            errorMessage = friendly(error)
        }
    }

    private func isOurManager(_ candidate: NETunnelProviderManager) -> Bool {
        guard let proto = candidate.protocolConfiguration as? NETunnelProviderProtocol else { return false }
        return proto.providerBundleIdentifier == providerBundleID
    }

    private func ensureManager() async throws -> NETunnelProviderManager {
        let managers = try await NETunnelProviderManager.loadAllFromPreferences()
        if let existing = managers.first(where: { isOurManager($0) }) {
            manager = existing
            installed = true
            applyConfiguration(to: existing)
            return existing
        }

        let created = NETunnelProviderManager()
        let proto = NETunnelProviderProtocol()
        proto.providerBundleIdentifier = providerBundleID
        proto.serverAddress = "PhoneWatch local relay"
        proto.disconnectOnSleep = false
        created.protocolConfiguration = proto
        created.localizedDescription = "PhoneWatch VPN"
        created.isEnabled = true
        applyConfiguration(to: created)
        manager = created
        installed = true
        return created
    }

    private func applyConfiguration(to target: NETunnelProviderManager) {
        guard let proto = target.protocolConfiguration as? NETunnelProviderProtocol else { return }
        proto.providerBundleIdentifier = providerBundleID
        proto.serverAddress = "PhoneWatch local relay"
        proto.disconnectOnSleep = false
        proto.providerConfiguration = [
            "proxyPort": proxyPort,
            "throttleBytesPerSecond": throttleEnabled ? telemetryBytesPerSecond : 0,
        ]
        target.protocolConfiguration = proto
        target.isEnabled = true
        target.localizedDescription = "PhoneWatch VPN"
    }

    private func saveAndReload(_ target: NETunnelProviderManager) async throws {
        try await target.saveToPreferences()
        try await target.loadFromPreferences()
        manager = target
    }

    // MARK: - Actions

    func setEnabled(_ enabled: Bool) async {
        guard !isBusy else { return }
        errorMessage = nil
        do {
            if enabled {
                let target = try await ensureManager()
                try await saveAndReload(target)
                try target.connection.startVPNTunnel()
            } else {
                if manager == nil {
                    await refresh()
                }
                manager?.connection.stopVPNTunnel()
            }
            syncStatus()
        } catch {
            errorMessage = friendly(error)
            syncStatus()
        }
    }

    private func applyThrottleChange() async {
        guard let target = manager else { return }
        let wasActive = status == .connected || status == .connecting || status == .reasserting
        errorMessage = nil
        do {
            applyConfiguration(to: target)
            try await saveAndReload(target)
            if wasActive {
                target.connection.stopVPNTunnel()
                try? await Task.sleep(nanoseconds: 600_000_000)
                try target.connection.startVPNTunnel()
            }
        } catch {
            errorMessage = friendly(error)
        }
    }

    private func syncStatus() {
        if let connection = manager?.connection {
            status = connection.status
        } else {
            status = .invalid
        }
    }

    private func friendly(_ error: Error) -> String {
        let nsError = error as NSError
        if nsError.domain == NEVPNErrorDomain {
            switch nsError.code {
            case NEVPNError.configurationReadWriteFailed.rawValue:
                return "iOS couldn't save the VPN configuration. Make sure the app is signed with the Network Extensions and Personal VPN entitlements."
            case NEVPNError.configurationInvalid.rawValue:
                return "The VPN configuration isn't valid. Make sure PhoneWatchVPN.appex is embedded in this build."
            case NEVPNError.configurationDisabled.rawValue:
                return "The VPN configuration is disabled in Settings."
            default:
                break
            }
        }
        return error.localizedDescription
    }
}
