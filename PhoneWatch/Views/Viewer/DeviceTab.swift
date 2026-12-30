//
//  DeviceTab.swift
//  PhoneWatch
//

import SwiftUI
import UIKit

struct DeviceTab: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.openURL) private var openURL

    let payload: ViewerPayload
    let snapshot: Snapshot

    private var lastSeen: Date? {
        payload.device.lastSeenAt ?? snapshot.capturedAt
    }

    private var validHeartbeatCount: Int {
        snapshot.heartbeats.filter { $0.batteryLevel != nil }.count
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                locationCard
                movementCard
                detailsCard
                statusCard
                bluetoothCard
                rhythmCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 30)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .refreshable {
            if !app.isDemo {
                await app.refreshViewer(silent: false)
            }
        }
    }

    // MARK: - Location

    @ViewBuilder
    private var locationCard: some View {
        if let location = snapshot.location {
            VStack(alignment: .leading, spacing: 14) {
                PWSectionHeader(
                    kicker: "Whereabouts",
                    title: "Location",
                    trailingText: PWFormatter.relative(location.updatedAt)
                )

                PlaceMapView(
                    latitude: location.latitude,
                    longitude: location.longitude,
                    title: location.placeName ?? payload.device.name,
                    height: 230
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text(location.placeName ?? "Location shared")
                        .font(.system(size: 21, weight: .bold))
                        .tracking(-0.3)
                        .foregroundStyle(Color.pwText)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(PWFormatter.coordinates(latitude: location.latitude, longitude: location.longitude))
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(Color.pwSecondary)
                    Text("Updated \(PWFormatter.relative(location.updatedAt))\(location.accuracy.map { " · accuracy ±\(Int($0.rounded())) m" } ?? "")")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.pwTertiary)
                        .padding(.top, 2)
                }

                if let url = PWFormatter.mapsURL(
                    latitude: location.latitude,
                    longitude: location.longitude,
                    label: location.placeName ?? payload.device.name
                ) {
                    Button {
                        openURL(url)
                    } label: {
                        Label("Open in Maps", systemImage: "map.fill")
                    }
                    .buttonStyle(PWSecondaryButtonStyle())
                }
            }
            .pwCard()
        } else {
            VStack(alignment: .leading, spacing: 12) {
                PWSectionHeader(kicker: "Whereabouts", title: "Location", trailingText: "Waiting")
                PWEmptyState(
                    icon: "location.slash",
                    title: "No location yet",
                    message: "Allow location access in PhoneWatch on the monitored phone and keep the app installed. The location appears here after the next sync."
                )
            }
            .pwCard()
        }
    }

    // MARK: - Device details

    private var detailsCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            PWSectionHeader(kicker: "Hardware", title: "Device details")
                .padding(.bottom, 8)

            PWDetailRow(label: "Name", value: payload.device.name)
            rowDivider
            PWDetailRow(label: "Model", value: snapshot.device.model)
            rowDivider
            PWDetailRow(label: "Software", value: "\(snapshot.device.systemName) \(snapshot.device.systemVersion)")
            rowDivider
            PWDetailRow(label: "App version", value: payload.device.appVersion ?? "—")
            rowDivider
            PWDetailRow(label: "Time zone", value: snapshot.device.timeZone)
            rowDivider
            storageRow
        }
        .pwCard()
    }

    private var rowDivider: some View {
        Divider().overlay(Color.pwStroke)
    }

    @ViewBuilder
    private var storageRow: some View {
        if let total = snapshot.device.storageTotalBytes, total > 0,
           let free = snapshot.device.storageFreeBytes {
            let used = max(0, total - free)
            let fraction = max(0, min(1, Double(used) / Double(total)))
            let usedPercent = Int((fraction * 100).rounded())
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Storage")
                        .font(.system(size: 14.5))
                        .foregroundStyle(Color.pwSecondary)
                    Spacer()
                    Text("\(PWFormatter.formatBytes(free)) free")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(Color.pwText)
                }
                UsageMeter(fraction: fraction)
                HStack {
                    Text("\(usedPercent)% used")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.pwSecondary)
                    Spacer()
                    Text("\(PWFormatter.formatBytes(used)) of \(PWFormatter.formatBytes(total))")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.pwTertiary)
                }
            }
            .padding(.vertical, 12)
        } else {
            PWDetailRow(label: "Storage", value: "—")
        }
    }

    // MARK: - Status

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            PWSectionHeader(kicker: "Connection", title: "Network & status")
                .padding(.bottom, 8)

            networkRow
            rowDivider
            PWDetailRow(label: "Wi-Fi network", value: wifiNameLabel)
            rowDivider
            PWDetailRow(label: "Data mode", value: snapshot.telemetryOnly == true ? "Telemetry only" : "Full speed")
            rowDivider
            PWDetailRow(label: "Low Power Mode", value: snapshot.battery.isLowPowerMode ? "On" : "Off")
            rowDivider
            PWDetailRow(label: "Device state", value: thermalLabel)
            rowDivider
            PWDetailRow(label: "Battery state", value: PWFormatter.batteryStateLabel(snapshot.battery.state))
            rowDivider
            PWDetailRow(label: "Last seen", value: PWFormatter.relative(lastSeen))
            rowDivider
            PWDetailRow(label: "Snapshot captured", value: PWFormatter.dateTime(snapshot.capturedAt))
        }
        .pwCard()
    }

    private var thermalLabel: String {
        switch snapshot.device.thermalState.lowercased() {
        case "nominal": return "Normal"
        case "fair": return "Fair"
        case "serious": return "Serious"
        case "critical": return "Critical"
        default: return snapshot.device.thermalState.capitalized
        }
    }

    private var networkRow: some View {
        HStack(alignment: .center, spacing: 13) {
            Image(systemName: networkSymbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(networkColor)
                .frame(width: 40, height: 40)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(networkColor.opacity(0.12))
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(PWFormatter.networkLabel(snapshot.network.interface))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.pwText)
                Text(networkDetail)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.pwSecondary)
            }
            Spacer(minLength: 8)
            PWInfoChip(text: snapshot.network.isConnected ? "Online" : "Offline", tint: snapshot.network.isConnected ? .pwMint : .pwRed)
        }
        .padding(.vertical, 8)
    }

    private var networkSymbol: String {
        switch snapshot.network.interface.lowercased() {
        case "wifi": return "wifi"
        case "cellular": return "antenna.radiowaves.left.and.right"
        case "wired": return "cable.connector"
        case "other": return "network"
        default: return "wifi.slash"
        }
    }

    private var networkColor: Color {
        if !snapshot.network.isConnected { return .pwRed }
        if snapshot.network.isExpensive || snapshot.network.isConstrained { return .pwAmber }
        return .pwMint
    }

    private var networkDetail: String {
        if !snapshot.network.isConnected { return "No active internet connection." }
        if snapshot.network.isConstrained { return "Low Data Mode may be on." }
        if snapshot.network.isExpensive { return "Metered connection." }
        return "Connected with a fast, unmetered link."
    }

    private var wifiNameLabel: String {
        if let ssid = snapshot.network.wifiSSID?.pwNilIfEmpty {
            return ssid
        }
        return snapshot.network.interface == "wifi" ? "Unavailable" : "—"
    }

    // MARK: - Movement & activity

    @ViewBuilder
    private var movementCard: some View {
        if let motion = snapshot.motion {
            VStack(alignment: .leading, spacing: 14) {
                PWSectionHeader(
                    kicker: "Movement",
                    title: "Activity today",
                    trailingText: motion.updatedAt.map { PWFormatter.relative($0) }
                )
                if motion.authorization == "authorized", motion.available {
                    HStack(spacing: 10) {
                        motionStat(title: "Steps", value: motion.steps.map { "\($0)" } ?? "—", icon: "figure.walk")
                        motionStat(title: "Distance", value: motion.distanceMeters.map { String(format: "%.1f km", $0 / 1000) } ?? "—", icon: "point.topleft.down.to.point.bottomright.curvepath")
                        motionStat(title: "Floors", value: motion.floorsAscended.map { "\($0)" } ?? "—", icon: "stairs")
                    }
                    if let current = motion.currentActivity {
                        HStack(spacing: 10) {
                            Image(systemName: activitySymbol(current))
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Color.pwMint)
                                .frame(width: 38, height: 38)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(Color.pwMint.opacity(0.12))
                                )
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Right now")
                                    .font(.system(size: 11, weight: .bold))
                                    .tracking(0.9)
                                    .foregroundStyle(Color.pwSecondary)
                                Text(activityDisplayName(current))
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(Color.pwText)
                            }
                            Spacer()
                        }
                        .padding(13)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.pwCardRaised)
                        )
                    }
                    if !motion.activityBreakdown.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("TIME BY ACTIVITY")
                                .font(.system(size: 10.5, weight: .bold))
                                .tracking(1.0)
                                .foregroundStyle(Color.pwSecondary)
                            ForEach(motion.activityBreakdown.prefix(5)) { item in
                                HStack(spacing: 10) {
                                    Image(systemName: activitySymbol(item.type))
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(Color.pwSecondary)
                                        .frame(width: 22)
                                    Text(activityDisplayName(item.type))
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundStyle(Color.pwText)
                                    Spacer(minLength: 8)
                                    Text(PWFormatter.formatDurationLong(item.minutes * 60))
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(Color.pwSecondary)
                                        .monospacedDigit()
                                }
                            }
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.pwCardRaised)
                        )
                    }
                } else {
                    PWEmptyState(
                        icon: "figure.walk",
                        title: motion.authorization == "denied" || motion.authorization == "restricted" ? "Motion access is off" : "No movement data yet",
                        message: motion.authorization == "denied" || motion.authorization == "restricted"
                            ? "Allow Motion & Fitness in PhoneWatch on the monitored phone to share steps and activity."
                            : "Steps, distance, floors and activity appear here after the monitored phone shares Motion & Fitness data."
                    )
                }
            }
            .pwCard()
        } else {
            VStack(alignment: .leading, spacing: 12) {
                PWSectionHeader(kicker: "Movement", title: "Activity today", trailingText: "Waiting")
                PWEmptyState(
                    icon: "figure.walk",
                    title: "No movement data yet",
                    message: "Open the admin area on the monitored phone and allow Motion & Fitness."
                )
            }
            .pwCard()
        }
    }

    private func motionStat(title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Color.pwSecondary)
            Text(value)
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(Color.pwText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(title.uppercased())
                .font(.system(size: 9.5, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(Color.pwSecondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Color.pwCardRaised)
        )
    }

    // MARK: - Bluetooth

    @ViewBuilder
    private var bluetoothCard: some View {
        if let bluetooth = snapshot.bluetooth {
            VStack(alignment: .leading, spacing: 14) {
                PWSectionHeader(
                    kicker: "Wireless",
                    title: "Bluetooth",
                    trailingText: bluetoothLabel(bluetooth)
                )
                if bluetooth.devices.isEmpty {
                    PWEmptyState(
                        icon: "dot.radiowaves.left.and.right",
                        title: "No nearby devices seen",
                        message: bluetoothMessage(bluetooth)
                    )
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(bluetooth.devices.prefix(10).enumerated()), id: \.element.id) { index, device in
                            HStack(spacing: 12) {
                                Image(systemName: "wave.3.right.circle.fill")
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundStyle(Color.pwBlue)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(device.name)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(Color.pwText)
                                        .lineLimit(1)
                                    Text(device.isConnectable == true ? "Nearby · connectable" : "Nearby Bluetooth device")
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(Color.pwSecondary)
                                }
                                Spacer(minLength: 8)
                                if let rssi = device.rssi {
                                    Text("\(rssi) dBm")
                                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                                        .foregroundStyle(Color.pwTertiary)
                                }
                            }
                            .padding(.vertical, 10)
                            if index < min(10, bluetooth.devices.count) - 1 {
                                Divider().overlay(Color.pwStroke)
                            }
                        }
                    }
                }
                Text("iOS hides system Bluetooth connections from apps. PhoneWatch lists nearby Bluetooth Low Energy devices it can discover while scanning.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.pwTertiary)
                    .lineSpacing(2)
            }
            .pwCard()
        } else {
            VStack(alignment: .leading, spacing: 12) {
                PWSectionHeader(kicker: "Wireless", title: "Bluetooth", trailingText: "Waiting")
                PWEmptyState(
                    icon: "dot.radiowaves.left.and.right",
                    title: "No Bluetooth data yet",
                    message: "Open the admin area on the monitored phone and allow Bluetooth, then scan nearby devices."
                )
            }
            .pwCard()
        }
    }

    private func bluetoothLabel(_ info: BluetoothInfo) -> String {
        switch info.state {
        case "poweredOn": return "On"
        case "poweredOff": return "Off"
        case "unauthorized": return "Not allowed"
        default: return "Unknown"
        }
    }

    private func bluetoothMessage(_ info: BluetoothInfo) -> String {
        switch info.state {
        case "poweredOn":
            if info.authorization == "denied" || info.authorization == "restricted" {
                return "Bluetooth is on, but PhoneWatch doesn't have permission to scan."
            }
            return "No nearby discoverable BLE devices were seen during the last scan."
        case "poweredOff":
            return "Bluetooth is turned off on the monitored phone."
        case "unauthorized":
            return "Bluetooth permission is off on the monitored phone."
        default:
            return "Bluetooth state hasn't been reported yet."
        }
    }

    // MARK: - Battery rhythm

    private var rhythmCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            PWSectionHeader(
                kicker: "History",
                title: "Battery rhythm",
                trailingText: validHeartbeatCount > 0 ? "\(validHeartbeatCount) samples" : nil
            )
            BatterySparklineView(heartbeats: snapshot.heartbeats)
            Text("Battery samples are spaced out automatically to save power, so the line shows the trend rather than every percent.")
                .font(.system(size: 12.5))
                .foregroundStyle(Color.pwTertiary)
                .lineSpacing(2)
        }
        .pwCard()
    }
}
