//
//  RemoteControlManager.swift
//  PhoneWatch
//
//  Executes dashboard commands on the monitored phone. iOS has no public API to toggle Wi-Fi or
//  Bluetooth, so this tries the system's private MobileWiFi and BluetoothManager frameworks first,
//  then falls back to opening the matching Settings pane on the phone.
//

import Foundation
import UIKit
import CoreFoundation
import ObjectiveC
import Darwin

struct RemoteCommandResult {
    let status: String
    let result: String
}

private typealias WiFiCreateFn = @convention(c) (CFAllocator?, UInt32) -> UnsafeMutableRawPointer?
private typealias WiFiSetPowerFn = @convention(c) (UnsafeMutableRawPointer?, Bool) -> Bool
private typealias WiFiGetPowerFn = @convention(c) (UnsafeMutableRawPointer?) -> Bool
private typealias ObjCBoolGetterFn = @convention(c) (AnyObject, Selector) -> Bool
private typealias ObjCBoolSetterFn = @convention(c) (AnyObject, Selector, Bool) -> Bool
private typealias ObjCVoidSetterFn = @convention(c) (AnyObject, Selector, Bool) -> Void
private typealias ObjCClassGetterFn = @convention(c) (AnyObject, Selector) -> Unmanaged<AnyObject>?

@MainActor
final class RemoteControlManager {
    static let shared = RemoteControlManager()

    private var wifiClient: UnsafeMutableRawPointer?
    private var wifiSetPower: WiFiSetPowerFn?
    private var wifiGetPower: WiFiGetPowerFn?
    private var bluetoothManager: NSObject?

    private init() {}

    func execute(_ command: DeviceCommand) async -> RemoteCommandResult {
        let kind = command.kind.lowercased()
        let enabled = command.action.lowercased() == "on"
        switch kind {
        case "wifi":
            return await setWiFi(enabled)
        case "bluetooth":
            return await setBluetooth(enabled)
        default:
            return RemoteCommandResult(status: "failed", result: "Unknown control: \(command.kind)")
        }
    }

    // MARK: - Wi-Fi

    private func setWiFi(_ enabled: Bool) async -> RemoteCommandResult {
        if let changed = await setWiFiWithPrivateFramework(enabled), changed {
            return RemoteCommandResult(status: "done", result: enabled ? "Wi-Fi turned on" : "Wi-Fi turned off")
        }
        if await openSettingsPane("App-prefs:root=WIFI") {
            return RemoteCommandResult(
                status: "fallback",
                result: "Opened Wi-Fi settings on the phone. Tap the switch to \(enabled ? "turn Wi-Fi on" : "turn Wi-Fi off")."
            )
        }
        return RemoteCommandResult(status: "failed", result: "Couldn't change Wi-Fi on the phone.")
    }

    private func loadMobileWiFi() {
        guard wifiClient == nil else { return }
        guard let handle = dlopen("/System/Library/PrivateFrameworks/MobileWiFi.framework/MobileWiFi", RTLD_LAZY) else { return }
        guard let createPtr = dlsym(handle, "WiFiManagerClientCreate"),
              let setPowerPtr = dlsym(handle, "WiFiManagerClientSetPower") else {
            return
        }
        let createFn = unsafeBitCast(createPtr, to: WiFiCreateFn.self)
        for flags: UInt32 in [0, 1, 2] {
            if let client = createFn(kCFAllocatorDefault, flags) {
                wifiClient = client
                wifiSetPower = unsafeBitCast(setPowerPtr, to: WiFiSetPowerFn.self)
                if let getPowerPtr = dlsym(handle, "WiFiManagerClientGetPower") {
                    wifiGetPower = unsafeBitCast(getPowerPtr, to: WiFiGetPowerFn.self)
                }
                return
            }
        }
    }

    private func setWiFiWithPrivateFramework(_ enabled: Bool) async -> Bool? {
        loadMobileWiFi()
        guard let client = wifiClient, let setPower = wifiSetPower else { return nil }

        let accepted = setPower(client, enabled)
        if let getPower = wifiGetPower {
            for _ in 0..<8 {
                if getPower(client) == enabled { return true }
                try? await Task.sleep(nanoseconds: 180_000_000)
            }
            return false
        }
        return accepted
    }

    // MARK: - Bluetooth

    private func setBluetooth(_ enabled: Bool) async -> RemoteCommandResult {
        if let changed = await setBluetoothWithPrivateFramework(enabled), changed {
            return RemoteCommandResult(status: "done", result: enabled ? "Bluetooth turned on" : "Bluetooth turned off")
        }
        if await openSettingsPane("App-prefs:root=Bluetooth") {
            return RemoteCommandResult(
                status: "fallback",
                result: "Opened Bluetooth settings on the phone. Tap the switch to \(enabled ? "turn Bluetooth on" : "turn Bluetooth off")."
            )
        }
        return RemoteCommandResult(status: "failed", result: "Couldn't change Bluetooth on the phone.")
    }

    private func loadBluetoothManager() -> NSObject? {
        if let existing = bluetoothManager { return existing }
        if NSClassFromString("BluetoothManager") == nil {
            dlopen("/System/Library/PrivateFrameworks/BluetoothManager.framework/BluetoothManager", RTLD_LAZY)
        }
        guard let cls: AnyClass = NSClassFromString("BluetoothManager") else { return nil }
        let selector = NSSelectorFromString("sharedInstance")
        guard let method = class_getClassMethod(cls, selector) else { return nil }
        let imp = method_getImplementation(method)
        let getter = unsafeBitCast(imp, to: ObjCClassGetterFn.self)
        guard let manager = getter(cls, selector)?.takeUnretainedValue() as? NSObject else { return nil }
        bluetoothManager = manager
        return manager
    }

    private func readBluetoothPowered(_ manager: NSObject) -> Bool? {
        for name in ["powered", "enabled", "isPowered"] {
            let selector = NSSelectorFromString(name)
            guard manager.responds(to: selector),
                  let method = class_getInstanceMethod(type(of: manager), selector) else { continue }
            let getter = unsafeBitCast(method_getImplementation(method), to: ObjCBoolGetterFn.self)
            return getter(manager, selector)
        }
        return nil
    }

    private func setBluetoothWithPrivateFramework(_ enabled: Bool) async -> Bool? {
        guard let manager = loadBluetoothManager() else { return nil }

        let wasPowered = readBluetoothPowered(manager)
        let setters = ["setPowered:", "setEnabled:", "setBluetoothEnabled:"]
        for name in setters {
            let selector = NSSelectorFromString(name)
            guard manager.responds(to: selector),
                  let method = class_getInstanceMethod(type(of: manager), selector) else { continue }

            let imp = method_getImplementation(method)
            if name == "setBluetoothEnabled:" {
                let setter = unsafeBitCast(imp, to: ObjCVoidSetterFn.self)
                setter(manager, selector, enabled)
            } else {
                let setter = unsafeBitCast(imp, to: ObjCBoolSetterFn.self)
                _ = setter(manager, selector, enabled)
            }

            if readBluetoothPowered(manager) == nil {
                return wasPowered != enabled || wasPowered == nil
            }
            for _ in 0..<10 {
                try? await Task.sleep(nanoseconds: 160_000_000)
                if let current = readBluetoothPowered(manager), current == enabled {
                    return true
                }
            }
        }
        return false
    }

    // MARK: - Settings fallback

    private func openSettingsPane(_ preferred: String) async -> Bool {
        let fallbackRoot = preferred.contains("WIFI") ? "App-Prefs:root=WIFI" : "App-Prefs:root=Bluetooth"
        let candidates = [preferred, fallbackRoot, UIApplication.openSettingsURLString]
        for raw in candidates {
            guard let url = URL(string: raw) else { continue }
            let opened: Bool = await withCheckedContinuation { continuation in
                UIApplication.shared.open(url, options: [:]) { success in
                    continuation.resume(returning: success)
                }
            }
            if opened { return true }
        }
        return false
    }
}
