//
//  OverviewTab.swift
//  PhoneWatch
//

import SwiftUI

struct OverviewTab: View {
    @EnvironmentObject private var app: AppModel
    let payload: ViewerPayload
    let snapshot: Snapshot
    let onShowWeb: () -> Void
    let onShowDevice: () -> Void

    private var lastSeen: Date? {
        payload.device.lastSeenAt ?? snapshot.capturedAt
    }

    private var sortedVisits: [BrowsingVisit] {
        snapshot.browsing.sorted { $0.visitedAt > $1.visitedAt }
    }

    private var weekTotal: Double {
        snapshot.screenTime.daily.reduce(0) { $0 + $1.seconds }
    }

    private var usedFraction: Double {
        guard let total = snapshot.device.storageTotalBytes, total > 0,
              let free = snapshot.device.storageFreeBytes else { return 0 }
        return max(0, min(1, Double(total - free) / Double(total)))
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                if app.isDemo {
                    demoBanner
                }
                header
                ViewerAlertsCard(payload: payload)
                ScreenCard()
                batteryCard
                screenTimeCard
                movementCard
                locationCard
                websitesCard
                deviceSummaryButton
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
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

    // MARK: - Header

    private var demoBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.pwMint)
            VStack(alignment: .leading, spacing: 1) {
                Text("Demo dashboard")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.pwText)
                Text("Sample data to show how PhoneWatch looks.")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.pwSecondary)
            }
            Spacer(minLength: 6)
            Button("Exit") {
                app.exitDemo()
            }
            .font(.system(size: 12.5, weight: .bold))
            .foregroundStyle(Color.pwMint)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.pwMint.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.pwMint.opacity(0.2), lineWidth: 1)
        )
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                PresencePill(state: PresenceState(lastSeen: lastSeen))
                if snapshot.battery.isLowPowerMode {
                    PWInfoChip(text: "Low Power Mode", tint: .pwAmber)
                }
                if snapshot.telemetryOnly == true {
                    PWInfoChip(text: "Telemetry only", tint: .pwBlue)
                }
                if snapshot.device.thermalState != "nominal" {
                    PWInfoChip(text: snapshot.device.thermalState.capitalized, tint: .pwAmber)
                }
                Spacer(minLength: 0)
            }

            Text(payload.device.name)
                .font(.system(size: 32, weight: .heavy))
                .tracking(-0.8)
                .foregroundStyle(Color.pwText)
                .lineLimit(2)
                .minimumScaleFactor(0.75)

            Text("\(snapshot.device.model) · \(snapshot.device.systemName) \(snapshot.device.systemVersion)")
                .font(.system(size: 14.5, weight: .medium))
                .foregroundStyle(Color.pwSecondary)

            Text("Last seen \(PWFormatter.relative(lastSeen)) · captured \(PWFormatter.clockTime(snapshot.capturedAt))")
                .font(.system(size: 12.5))
                .foregroundStyle(Color.pwTertiary)
        }
        .padding(.top, 4)
    }

    // MARK: - Battery

    private var batteryHeadline: String {
        if let percent = PWFormatter.percent(snapshot.battery.level) {
            let charging = snapshot.battery.state == "charging"
            if charging { return "Charging at \(percent)%" }
            if snapshot.battery.state == "full" { return "Fully charged" }
            if percent <= 20 { return "Battery is low" }
            if percent <= 35 { return "Battery is getting low" }
            return "Battery looks healthy"
        }
        return PWFormatter.batteryStateLabel(snapshot.battery.state)
    }

    private var batteryNote: String {
        let charging = snapshot.battery.state == "charging" || snapshot.battery.state == "full"
        if snapshot.battery.isLowPowerMode {
            return "Low Power Mode is on to stretch the charge."
        }
        if charging {
            return "The phone is plugged in and charging."
        }
        return "Low Power Mode is off. Battery level is sampled at each sync."
    }

    private var batteryCard: some View {
        HStack(spacing: 18) {
            BatteryRingView(level: snapshot.battery.level, state: snapshot.battery.state, size: 128)

            VStack(alignment: .leading, spacing: 8) {
                Text("BATTERY")
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.25)
                    .foregroundStyle(Color.pwSecondary)
                Text(batteryHeadline)
                    .font(.system(size: 21, weight: .bold))
                    .tracking(-0.3)
                    .foregroundStyle(Color.pwText)
                    .fixedSize(horizontal: false, vertical: true)
                Text(batteryNote)
                    .font(.system(size: 13))
                    .foregroundStyle(Color.pwSecondary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 7) {
                    PWInfoChip(
                        text: snapshot.battery.state.pwIsChargingDisplay,
                        tint: snapshot.battery.state.pwIsChargingColor
                    )
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .pwCard(padding: 18, radius: 24)
    }

    // MARK: - Screen time

    private var screenTimeCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            PWSectionHeader(
                kicker: "Activity",
                title: "Screen time",
                trailingText: weekTotal > 0 ? "\(PWFormatter.formatDuration(weekTotal)) this week" : nil
            )

            VStack(alignment: .leading, spacing: 5) {
                Text(PWFormatter.formatDuration(snapshot.screenTime.todaySeconds))
                    .font(.system(size: 46, weight: .heavy, design: .rounded))
                    .tracking(-1.2)
                    .foregroundStyle(Color.pwText)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text("tracked today on PhoneWatch")
                    .font(.system(size: 13.5))
                    .foregroundStyle(Color.pwSecondary)
            }

            WeeklyBarsView(daily: snapshot.screenTime.daily, barHeight: 92)

            Text("Counts time in PhoneWatch and its browser. iPhones keep other apps' screen time private.")
                .font(.system(size: 12.5))
                .foregroundStyle(Color.pwTertiary)
                .lineSpacing(2)
        }
        .pwCard()
    }

    // MARK: - Movement

    @ViewBuilder
    private var movementCard: some View {
        if let motion = snapshot.motion, motion.authorization == "authorized", motion.available {
            VStack(alignment: .leading, spacing: 14) {
                PWSectionHeader(
                    kicker: "Movement",
                    title: "Activity today",
                    trailingText: motion.currentActivity.map(activityDisplayName)
                )
                HStack(spacing: 10) {
                    movementStat(title: "Steps", value: motion.steps.map { "\($0)" } ?? "—")
                    movementStat(title: "Distance", value: motion.distanceMeters.map { String(format: "%.1f km", $0 / 1000) } ?? "—")
                    movementStat(title: "Floors", value: motion.floorsAscended.map { "\($0)" } ?? "—")
                }
                if !motion.activityBreakdown.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(motion.activityBreakdown.prefix(4)) { item in
                                HStack(spacing: 6) {
                                    Image(systemName: activitySymbol(item.type))
                                        .font(.system(size: 11.5, weight: .semibold))
                                    Text("\(activityDisplayName(item.type)) · \(PWFormatter.formatDuration(item.minutes * 60))")
                                        .font(.system(size: 12, weight: .semibold))
                                }
                                .foregroundStyle(Color.pwSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(Color.pwCardRaised)
                                )
                            }
                        }
                    }
                }
            }
            .pwCard()
        }
    }

    private func movementStat(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(size: 21, weight: .heavy, design: .rounded))
                .foregroundStyle(Color.pwText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(title.uppercased())
                .font(.system(size: 10, weight: .bold))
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
                    height: 168
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text(location.placeName ?? "Location shared")
                        .font(.system(size: 19, weight: .bold))
                        .tracking(-0.2)
                        .foregroundStyle(Color.pwText)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(PWFormatter.coordinates(latitude: location.latitude, longitude: location.longitude))
                        .font(.system(size: 12.5, design: .monospaced))
                        .foregroundStyle(Color.pwSecondary)
                }

                HStack(spacing: 10) {
                    if let accuracy = location.accuracy {
                        PWInfoChip(text: "±\(Int(accuracy.rounded())) m", tint: .pwSecondary)
                    }
                    Spacer(minLength: 6)
                    if let url = PWFormatter.mapsURL(
                        latitude: location.latitude,
                        longitude: location.longitude,
                        label: location.placeName ?? payload.device.name
                    ) {
                        Link(destination: url) {
                            HStack(spacing: 7) {
                                Image(systemName: "map.fill")
                                Text("Open in Maps")
                            }
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(Color.pwText)
                            .padding(.horizontal, 13)
                            .frame(height: 38)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color.pwCardRaised)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(Color.pwStrokeStrong, lineWidth: 1)
                            )
                        }
                        .buttonStyle(PWPressButtonStyle())
                    }
                }
            }
            .pwCard()
        } else {
            VStack(alignment: .leading, spacing: 12) {
                PWSectionHeader(kicker: "Whereabouts", title: "Location", trailingText: "Waiting")
                PWEmptyState(
                    icon: "location.slash",
                    title: "No location yet",
                    message: "Allow location access in PhoneWatch on the monitored phone to see where it is."
                )
            }
            .pwCard()
        }
    }

    // MARK: - Websites preview

    private var websitesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("BROWSING")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(1.25)
                        .foregroundStyle(Color.pwSecondary)
                    Text("Websites visited")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Color.pwText)
                }
                Spacer(minLength: 8)
                if !sortedVisits.isEmpty {
                    Button {
                        onShowWeb()
                    } label: {
                        HStack(spacing: 4) {
                            Text("See all")
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.pwMint)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.pwMint.opacity(0.1))
                        )
                    }
                    .buttonStyle(PWPressButtonStyle())
                }
            }

            if sortedVisits.isEmpty {
                PWEmptyState(
                    icon: "globe",
                    title: "No websites yet",
                    message: "Pages opened in PhoneWatch's browser on the monitored phone will appear here."
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(sortedVisits.prefix(4).enumerated()), id: \.element.id) { index, visit in
                        VisitRowView(visit: visit)
                        if index < min(4, sortedVisits.count) - 1 {
                            Divider().overlay(Color.pwStroke)
                        }
                    }
                }
            }
        }
        .pwCard()
    }

    // MARK: - Device summary

    private var deviceSummaryButton: some View {
        Button {
            onShowDevice()
        } label: {
            HStack(spacing: 13) {
                Image(systemName: "iphone.gen3")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.pwBlue)
                    .frame(width: 44, height: 44)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.pwBlue.opacity(0.15))
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text("Device details")
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundStyle(Color.pwText)
                    Text(deviceSummaryDetail)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.pwSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.pwTertiary)
            }
            .pwCard(padding: 15, radius: 20)
        }
        .buttonStyle(PWPressButtonStyle())
    }

    private var deviceSummaryDetail: String {
        if let total = snapshot.device.storageTotalBytes, total > 0 {
            let usedPct = Int((usedFraction * 100).rounded())
            return "Storage \(usedPct)% used · \(PWFormatter.networkLabel(snapshot.network.interface))"
        }
        return "\(PWFormatter.networkLabel(snapshot.network.interface)) · iOS \(snapshot.device.systemVersion)"
    }
}

private extension String {
    var pwIsChargingDisplay: String {
        switch lowercased() {
        case "charging": return "Charging"
        case "full": return "Fully charged"
        default: return "On battery"
        }
    }

    var pwIsChargingColor: Color {
        switch lowercased() {
        case "charging": return .pwBlue
        case "full": return .pwMint
        default: return .pwSecondary
        }
    }
}
