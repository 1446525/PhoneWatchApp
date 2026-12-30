import SwiftUI
import UIKit

struct ViewerAlertsCard: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.openURL) private var openURL

    let payload: ViewerPayload

    @State private var batteryThreshold: Int
    @State private var staleMinutes: Int
    @State private var isDirty = false

    init(payload: ViewerPayload) {
        self.payload = payload
        let settings = payload.alerts?.settings ?? .defaults
        _batteryThreshold = State(initialValue: settings.batteryThreshold)
        _staleMinutes = State(initialValue: settings.staleMinutes)
    }

    private var alertData: ViewerAlerts {
        payload.alerts ?? .defaults
    }

    private var activeAlerts: [DeviceAlert] {
        alertData.history.filter { $0.resolvedAt == nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PWSectionHeader(
                kicker: "Notifications",
                title: "Smart alerts",
                trailingText: activeAlerts.isEmpty ? "All clear" : "\(activeAlerts.count) active"
            )

            if let alert = activeAlerts.first {
                activeAlertBanner(alert)
            }

            notificationPermission

            HStack(alignment: .top, spacing: 18) {
                settingsSection
                Rectangle()
                    .fill(Color.pwStroke)
                    .frame(width: 1)
                historySection
            }

            Text("Battery alerts are checked as the paired phone syncs. iOS may delay detection while PhoneWatch is closed; sync reminders are scheduled locally on this phone.")
                .font(.system(size: 12))
                .foregroundStyle(Color.pwTertiary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .pwCard()
        .onChange(of: payload.alerts?.settings) { _, settings in
            guard let settings, !isDirty else { return }
            batteryThreshold = settings.batteryThreshold
            staleMinutes = settings.staleMinutes
        }
    }

    private var notificationPermission: some View {
        HStack(spacing: 10) {
            Image(systemName: app.viewerNotificationsAuthorized ? "bell.badge.fill" : "bell.slash")
                .foregroundStyle(app.viewerNotificationsAuthorized ? Color.pwMint : Color.pwAmber)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.viewerNotificationsAuthorized ? "Notifications are on" : "Allow local notifications")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.pwText)
                Text(app.viewerNotificationsAuthorized ? "Alerts appear on this phone." : "PhoneWatch uses this phone’s notification center.")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.pwSecondary)
            }
            Spacer(minLength: 6)
            if !app.viewerNotificationsAuthorized {
                if app.viewerNotificationsDenied {
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    }
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.pwMint)
                    .buttonStyle(.plain)
                } else {
                    Button("Allow") {
                        Task { await app.requestViewerAlertNotifications() }
                    }
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.pwMint)
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.pwCardRaised.opacity(0.7))
        )
    }

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Thresholds")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Color.pwText)

            Stepper(value: $batteryThreshold, in: 1...100) {
                thresholdLabel(title: "Battery below", value: "\(batteryThreshold)%")
            }
            .onChange(of: batteryThreshold) { _, _ in isDirty = true }

            Stepper(value: $staleMinutes, in: 1...1440) {
                thresholdLabel(title: "No sync for", value: durationLabel(staleMinutes))
            }
            .onChange(of: staleMinutes) { _, _ in isDirty = true }

            if let error = app.viewerAlertSettingsError {
                Text(error)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.pwAmber)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                Task {
                    let saved = await app.updateViewerAlertSettings(
                        AlertSettings(batteryThreshold: batteryThreshold, staleMinutes: staleMinutes)
                    )
                    if saved { isDirty = false }
                }
            } label: {
                HStack(spacing: 7) {
                    if app.viewerAlertSettingsSaving {
                        ProgressView().controlSize(.small).tint(Color.pwMintInk)
                    }
                    Text(app.viewerAlertSettingsSaving ? "Saving…" : "Save thresholds")
                }
            }
            .buttonStyle(PWPrimaryButtonStyle())
            .disabled(!isDirty || app.viewerAlertSettingsSaving || app.isDemo)
            .accessibilityHint("Saves battery and stale-sync alert thresholds for both dashboards.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Recent alerts")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color.pwText)
                Spacer(minLength: 4)
                Text("\(alertData.history.count)")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.pwSecondary)
            }

            if alertData.history.isEmpty {
                Text("No alerts yet. New alerts will appear here.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.pwSecondary)
                    .padding(.vertical, 8)
            } else {
                ForEach(alertData.history.prefix(6)) { alert in
                    alertRow(alert)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func activeAlertBanner(_ alert: DeviceAlert) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: alertSymbol(alert))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(alert.type == "battery_low" ? Color.pwRed : Color.pwAmber)
            VStack(alignment: .leading, spacing: 3) {
                Text(alertTitle(alert))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color.pwText)
                Text(alertDetail(alert))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.pwSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill((alert.type == "battery_low" ? Color.pwRed : Color.pwAmber).opacity(0.1))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder((alert.type == "battery_low" ? Color.pwRed : Color.pwAmber).opacity(0.25), lineWidth: 1)
        )
    }

    private func alertRow(_ alert: DeviceAlert) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: alertSymbol(alert))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(alert.type == "battery_low" ? Color.pwRed : Color.pwAmber)
                .frame(width: 20)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(alertTitle(alert))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.pwText)
                Text(alert.resolvedAt.map { "Resolved \(PWFormatter.relative($0))" } ?? "Active · \(PWFormatter.relative(alert.occurredAt))")
                    .font(.system(size: 11.5))
                    .foregroundStyle(alert.resolvedAt == nil ? Color.pwAmber : Color.pwTertiary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 5)
    }

    private func thresholdLabel(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 11.5))
                .foregroundStyle(Color.pwSecondary)
            Text(value)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(Color.pwText)
                .monospacedDigit()
        }
    }

    private func alertSymbol(_ alert: DeviceAlert) -> String {
        alert.type == "battery_low" ? "battery.25percent" : "arrow.triangle.2.circlepath.icloud"
    }

    private func alertTitle(_ alert: DeviceAlert) -> String {
        if alert.type == "battery_low" {
            return "Battery reached \(alert.value ?? 0)%"
        }
        return "Sync overdue"
    }

    private func alertDetail(_ alert: DeviceAlert) -> String {
        if alert.type == "battery_low" {
            return "Below the \(alert.threshold ?? 20)% battery alert level."
        }
        return "No sync for more than \(durationLabel(alert.threshold ?? 30))."
    }

    private func durationLabel(_ minutes: Int) -> String {
        if minutes >= 60, minutes.isMultiple(of: 60) {
            let hours = minutes / 60
            return "\(hours)h"
        }
        return "\(minutes)m"
    }
}
