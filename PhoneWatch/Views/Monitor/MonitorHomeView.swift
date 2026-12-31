//
//  MonitorHomeView.swift
//  PhoneWatch
//

import SwiftUI
import UIKit
import CoreLocation

enum PWAdmin {
    static let passcode = "2580"
}

// MARK: - Monitor root: browser-first with passcode-locked admin

struct MonitorHomeView: View {
    @EnvironmentObject private var monitor: MonitorEngine
    @Environment(\.scenePhase) private var scenePhase

    @State private var showPasscode = false
    @State private var adminUnlocked = false
    @State private var presentAdminAfterDismiss = false

    var body: some View {
        ZStack {
            Color.pwBackground.ignoresSafeArea()

            if monitor.registration == nil {
                NavigationStack {
                    MonitorSetupView()
                        .toolbar(.hidden, for: .navigationBar)
                }
            } else {
                NavigationStack {
                    SafeBrowserView(onAdminRequest: {
                        showPasscode = true
                    })
                }
            }
        }
        .sheet(isPresented: $showPasscode, onDismiss: {
            if presentAdminAfterDismiss {
                presentAdminAfterDismiss = false
                adminUnlocked = true
            }
        }) {
            AdminPasscodeView(
                onCancel: { showPasscode = false },
                onUnlocked: {
                    presentAdminAfterDismiss = true
                    showPasscode = false
                }
            )
        }
        .fullScreenCover(isPresented: $adminUnlocked) {
            MonitorAdminView(onLock: { adminUnlocked = false })
                .environmentObject(monitor)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                adminUnlocked = false
                showPasscode = false
                presentAdminAfterDismiss = false
            }
        }
        .onChange(of: monitor.registration?.deviceId) { _, newValue in
            if newValue == nil {
                adminUnlocked = false
                showPasscode = false
                presentAdminAfterDismiss = false
            }
        }
        .task(id: monitor.registration?.deviceId) {
            guard monitor.registration != nil else { return }
            monitor.beginForegroundSession()
            await monitor.syncNow()
            while !Task.isCancelled {
                do {
                    let interval: UInt64 = monitor.telemetryOnly ? 20_000_000_000 : 5_000_000_000
                    try await Task.sleep(nanoseconds: interval)
                } catch {
                    break
                }
                guard UIApplication.shared.applicationState == .active else { continue }
                if !monitor.telemetryOnly {
                    await monitor.checkRemoteScreen()
                }
                await monitor.syncNow()
            }
        }
    }
}

// MARK: - Passcode gate

private struct AdminPasscodeView: View {
    let onCancel: () -> Void
    let onUnlocked: () -> Void

    @State private var digits = ""
    @State private var errorMessage: String?

    private let keys: [[String]] = [
        ["1", "2", "3"],
        ["4", "5", "6"],
        ["7", "8", "9"],
        ["blank", "0", "delete.left"]
    ]

    var body: some View {
        ZStack {
            Color.pwBackground.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Button("Cancel") {
                        onCancel()
                    }
                    .font(.system(size: 15.5, weight: .semibold))
                    .foregroundStyle(Color.pwSecondary)
                    Spacer()
                }
                .padding(.horizontal, 22)
                .padding(.top, 16)

                Spacer(minLength: 10)

                Image(systemName: "lock.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Color.pwMint)
                    .frame(width: 62, height: 62)
                    .background(
                        RoundedRectangle(cornerRadius: 19, style: .continuous)
                            .fill(Color.pwMint.opacity(0.12))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 19, style: .continuous)
                            .strokeBorder(Color.pwMint.opacity(0.25), lineWidth: 1)
                    )

                Text("Admin")
                    .font(.system(size: 30, weight: .heavy))
                    .tracking(-0.7)
                    .foregroundStyle(Color.pwText)
                    .padding(.top, 16)

                Text("Enter the 4-digit admin code")
                    .font(.system(size: 14.5))
                    .foregroundStyle(Color.pwSecondary)
                    .padding(.top, 6)

                HStack(spacing: 16) {
                    ForEach(0..<4, id: \.self) { index in
                        Circle()
                            .fill(index < digits.count ? Color.pwMint : Color.clear)
                            .frame(width: 16, height: 16)
                            .overlay(
                                Circle().strokeBorder(
                                    index < digits.count ? Color.pwMint : Color.pwStrokeStrong,
                                    lineWidth: 1.5
                                )
                            )
                    }
                }
                .padding(.top, 22)
                .frame(height: 30)

                Text(errorMessage ?? " ")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(hex: 0xFFB3BC))
                    .padding(.top, 8)
                    .frame(height: 20)

                Spacer(minLength: 10)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(Array(keys.flatMap { $0 }), id: \.self) { key in
                        if key == "blank" {
                            Color.clear.frame(height: 72)
                        } else {
                            Button {
                                tap(key)
                            } label: {
                                Group {
                                    if key == "delete.left" {
                                        Image(systemName: "delete.left.fill")
                                            .font(.system(size: 19, weight: .semibold))
                                    } else {
                                        Text(key)
                                            .font(.system(size: 27, weight: .semibold, design: .rounded))
                                    }
                                }
                                .foregroundStyle(Color.pwText)
                                .frame(width: 72, height: 72)
                                .background(
                                    Circle()
                                        .fill(key == "delete.left" ? Color.clear : Color.pwCard)
                                )
                                .overlay(
                                    Circle()
                                        .strokeBorder(
                                            key == "delete.left" ? Color.clear : Color.pwStroke,
                                            lineWidth: 1
                                        )
                                )
                            }
                            .buttonStyle(PWPressButtonStyle())
                            .accessibilityLabel(key == "delete.left" ? "Delete" : key)
                        }
                    }
                }
                .frame(maxWidth: 280)

                Spacer(minLength: 22)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func tap(_ key: String) {
        errorMessage = nil
        if key == "delete.left" {
            if !digits.isEmpty { digits.removeLast() }
            return
        }
        guard digits.count < 4 else { return }
        digits.append(key)
        guard digits.count == 4 else { return }

        if digits == PWAdmin.passcode {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                onUnlocked()
            }
        } else {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            errorMessage = "Wrong code. Try again."
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                if errorMessage != nil { digits = "" }
            }
        }
    }
}

// MARK: - Admin

private struct MonitorAdminView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var monitor: MonitorEngine
    @Environment(\.openURL) private var openURL

    let onLock: () -> Void

    @State private var didCopy = false
    @StateObject private var vpn = VPNController.shared

    var body: some View {
        NavigationStack {
            ZStack {
                Color.pwBackground.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        pairingCodeCard
                        if let url = monitor.registration.flatMap({ app.webDashboardURL(for: $0.pairingCode) }) {
                            webDashboardCard(url: url)
                        }
                        syncCard
                        vpnCard
                        remoteScreenCard
                        quickStats
                        screenTimeCard
                        screenTimeProbeCard
                        cameraRollCard
                        locationCard
                        bluetoothCard
                        motionCard
                        historyCard
                        sandboxCard
                        InfoNote(
                            icon: "info.circle.fill",
                            text: "Sharing continues while PhoneWatch is installed. To stop monitoring this phone, open the web dashboard and tap Stop monitoring. This admin area locks again in the background."
                        )
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 34)
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Admin")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.pwBackground, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        onLock()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 12, weight: .bold))
                            Text("Lock")
                                .font(.system(size: 15, weight: .semibold))
                        }
                        .foregroundStyle(Color.pwMint)
                    }
                }
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("SHARING FROM THIS PHONE")
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.3)
                    .foregroundStyle(Color.pwMint)
                Text(monitor.deviceLabel)
                    .font(.system(size: 30, weight: .heavy))
                    .tracking(-0.7)
                    .foregroundStyle(Color.pwText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text("All sharing details and controls. The app stays a browser when you lock this screen.")
                    .font(.system(size: 14.5))
                    .foregroundStyle(Color.pwSecondary)
                    .lineSpacing(2)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 8) {
                PresencePill(state: PresenceState(lastSeen: monitor.lastSyncedAt))
                if monitor.permaConnect {
                    PWInfoChip(text: "Perma-connect", tint: .pwMint)
                }
            }
            .padding(.top, 18)
        }
    }

    // MARK: Pairing code

    private var pairingCodeCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("YOUR PAIRING CODE")
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.3)
                    .foregroundStyle(Color.pwSecondary)
                Text(PWFormatter.formatCode(monitor.registration?.pairingCode ?? ""))
                    .font(.system(size: 42, weight: .heavy, design: .monospaced))
                    .tracking(1.5)
                    .foregroundStyle(Color.pwMint)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    .textSelection(.enabled)
                Text("Enter this code on your main phone, or open the web dashboard link below from any device.")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.pwSecondary)
                    .lineSpacing(2)
            }

            HStack(spacing: 10) {
                Button {
                    copyCode()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: didCopy ? "checkmark" : "doc.on.doc")
                        Text(didCopy ? "Copied" : "Copy code")
                    }
                }
                .buttonStyle(PWPrimaryButtonStyle())

                if let url = monitor.registration.flatMap({ app.webDashboardURL(for: $0.pairingCode) }) {
                    ShareLink(
                        item: url,
                        subject: Text("PhoneWatch pairing code"),
                        message: Text("View my phone on PhoneWatch. Pairing code: \(PWFormatter.formatCode(monitor.registration?.pairingCode ?? ""))")
                    ) {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.arrow.up")
                            Text("Share")
                        }
                    }
                    .buttonStyle(PWSecondaryButtonStyle())
                }
            }
        }
        .pwCard(padding: 20, radius: 24)
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.pwMint.opacity(0.22), lineWidth: 1)
        )
    }

    private func webDashboardCard(url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 14) {
                Image(systemName: "globe")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Color.pwBlue)
                    .frame(width: 46, height: 46)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.pwBlue.opacity(0.15))
                    )
                VStack(alignment: .leading, spacing: 3) {
                    Text("Open the web dashboard")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Color.pwText)
                    Text(url.host ?? "phonewatch dashboard")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.pwSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.pwSecondary)
            }
            .pwCard(padding: 16, radius: 20)
        }
        .buttonStyle(PWPressButtonStyle())
    }

    // MARK: Sync

    private var syncCard: some View {
        HStack(spacing: 13) {
            Image(systemName: monitor.syncError == nil ? "checkmark.icloud.fill" : "exclamationmark.icloud.fill")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(monitor.syncError == nil ? Color.pwMint : Color.pwAmber)
                .frame(width: 42, height: 42)
                .background(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill((monitor.syncError == nil ? Color.pwMint : Color.pwAmber).opacity(0.12))
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(monitor.syncError == nil ? "Syncing with your dashboard" : "Sync needs attention")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.pwText)
                if let syncError = monitor.syncError {
                    Text(syncError)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.pwAmber)
                        .lineLimit(2)
                } else {
                    Text(monitor.lastSyncedAt.map { "Last synced \(PWFormatter.relative($0))" } ?? "Waiting for the first sync")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.pwSecondary)
                }
            }
            Spacer(minLength: 8)
            Button {
                Task { await monitor.syncNow() }
            } label: {
                if monitor.isSyncing {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.pwText)
                        .frame(width: 62, height: 36)
                } else {
                    Text("Sync now")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Color.pwText)
                        .padding(.horizontal, 13)
                        .frame(height: 36)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color.pwCardRaised)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(Color.pwStrokeStrong, lineWidth: 1)
            )
            .buttonStyle(PWPressButtonStyle())
            .disabled(monitor.isSyncing)
        }
        .pwCard(padding: 16, radius: 20)
    }

    // MARK: Remote screen

    private var remoteScreenCard: some View {
        let state = monitor.remoteScreenState
        return VStack(alignment: .leading, spacing: 12) {
            permissionHeader(
                icon: "display",
                title: "Remote screen",
                text: remoteScreenStatusText(state),
                tint: state.live ? .pwMint : .pwBlue,
                trailing: state.live ? "Live" : (state.pending ? "Sending" : nil)
            )
            if let error = monitor.screenCaptureError {
                inlineError(error)
            }
            if let uploaded = monitor.lastScreenUploadAt {
                HStack(spacing: 8) {
                    PWInfoChip(text: "Last shared \(PWFormatter.relative(uploaded))", tint: .pwSecondary)
                    if monitor.screenCaptureInProgress {
                        ProgressView().controlSize(.small).tint(.pwText)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .pwCard(padding: 18, radius: 22)
    }

    private func remoteScreenStatusText(_ state: RemoteScreenState) -> String {
        if state.live {
            return "Live screen viewing is on. The dashboard can see this screen while PhoneWatch is open."
        }
        if state.pending {
            return "Sending a screenshot of this screen to the dashboard."
        }
        if monitor.lastScreenUploadAt != nil {
            return "Your dashboard can ask for a screenshot of this screen at any time while PhoneWatch is open. Recent app screens come from app-switcher snapshots read with the sandbox bridge."
        }
        return "Your dashboard can view this screen remotely while PhoneWatch is open on this phone. It asks for a screenshot or live view, and this phone sends it over HTTPS."
    }

    // MARK: Quick stats

    private var quickStats: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            MetricTile(
                icon: "battery.75percent",
                title: "Battery",
                value: PWFormatter.percent(monitor.batteryLevel).map { "\($0)%" } ?? "—",
                detail: PWFormatter.batteryStateLabel(monitor.batteryState.pwLabel),
                tint: .pwMint
            )
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                MetricTile(
                    icon: "hourglass",
                    title: "Tracked today",
                    value: PWFormatter.formatDuration(monitor.todayTrackedSeconds),
                    detail: "In PhoneWatch & browser",
                    tint: .pwBlue
                )
            }
            MetricTile(
                icon: "figure.walk",
                title: "Steps today",
                value: monitor.motionInfo.steps.map { "\($0)" } ?? "—",
                detail: monitor.motionInfo.currentActivity.map(activityDisplayName) ?? "Movement",
                tint: .pwAmber
            )
            MetricTile(
                icon: "photo.on.rectangle",
                title: "Photos shared",
                value: "\(monitor.photoCount)",
                detail: "Camera roll preview",
                tint: .pwRed
            )
        }
    }

    // MARK: Screen Time

    @ViewBuilder
    private var screenTimeCard: some View {
        let state = monitor.screenTimeAccess
        VStack(alignment: .leading, spacing: 14) {
            permissionHeader(
                icon: "hourglass",
                title: "Screen Time access",
                text: screenTimeStatusText(state),
                tint: screenTimeTint(state),
                trailing: state == .approved ? "Allowed" : nil
            )

            if let error = monitor.screenTimeAccessError, state != .approved {
                inlineError(error)
            }

            if state != .approved {
                Button {
                    Task { await monitor.requestScreenTimeAccess() }
                } label: {
                    if monitor.screenTimeRequestInProgress {
                        HStack(spacing: 8) {
                            ProgressView().tint(Color.pwMintInk)
                            Text("Waiting for iOS…")
                        }
                    } else {
                        Label("Allow Screen Time", systemImage: "hourglass")
                    }
                }
                .buttonStyle(PWPrimaryButtonStyle())
                .disabled(monitor.screenTimeRequestInProgress)

                if state == .denied || monitor.screenTimeAccessError != nil {
                    settingsButton
                }
            }
        }
        .pwCard(padding: 18, radius: 22)
    }

    private func screenTimeTint(_ state: ScreenTimeAccessState) -> Color {
        switch state {
        case .approved: return .pwMint
        case .denied: return .pwAmber
        case .notDetermined: return .pwBlue
        }
    }

    private func screenTimeStatusText(_ state: ScreenTimeAccessState) -> String {
        switch state {
        case .approved:
            return "Allowed. PhoneWatch can use Apple's Screen Time framework on this phone."
        case .notDetermined:
            return "Allow Screen Time so PhoneWatch can ask Apple's Screen Time framework to monitor usage on this phone."
        case .denied:
            return "Screen Time access is off. Allow PhoneWatch to use Screen Time to start monitoring."
        }
    }

    // MARK: Screen Time probe

    private var screenTimeProbeCard: some View {
        let probe = monitor.screenTimeProbe
        let foundUsage = probe?.databases.contains { ($0.usageRows ?? 0) > 0 } ?? false
        return VStack(alignment: .leading, spacing: 14) {
            permissionHeader(
                icon: "waveform.path.ecg.rectangle",
                title: "Screen Time data probe",
                text: screenTimeProbeStatusText(probe),
                tint: foundUsage ? .pwMint : .pwBlue,
                trailing: monitor.screenTimeProbeInProgress ? "Probing" : (foundUsage ? "Found" : (probe?.status == "ok" ? "Checked" : nil))
            )

            if let probe, probe.status == "ok" {
                if !probe.databases.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(probe.databases.prefix(4)) { database in
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 8) {
                                    Text(database.relativePath)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(Color.pwText)
                                        .lineLimit(1)
                                    Spacer(minLength: 6)
                                    Text(probeDatabaseDetail(database))
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle((database.usageRows ?? 0) > 0 ? Color.pwMint : Color.pwSecondary)
                                        .monospacedDigit()
                                }
                                Text(probeDatabaseSubtitle(database))
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(Color.pwSecondary)
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(11)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color.pwCardRaised)
                            )
                        }
                    }
                }
                if !probe.notes.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(probe.notes, id: \.self) { note in
                            Text(note)
                                .font(.system(size: 11.5))
                                .foregroundStyle(Color.pwTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                if let failures = screenTimeProbeFailures(probe) {
                    inlineError(failures)
                }
            }

            Button {
                Task { await monitor.runScreenTimeProbe() }
            } label: {
                if monitor.screenTimeProbeInProgress {
                    HStack(spacing: 8) {
                        ProgressView().tint(Color.pwText)
                        Text("Probing iOS stores…")
                    }
                } else {
                    Label(probe == nil ? "Run probe" : "Run probe again", systemImage: "waveform.path.ecg")
                }
            }
            .buttonStyle(PWSecondaryButtonStyle())
            .disabled(monitor.screenTimeProbeInProgress)
        }
        .pwCard(padding: 18, radius: 22)
    }

    private func screenTimeProbeStatusText(_ probe: ScreenTimeProbeData?) -> String {
        if monitor.screenTimeProbeInProgress {
            return "Looking inside iOS's private Screen Time stores through the sandbox bridge…"
        }
        guard let probe else {
            return "Checks whether PhoneWatch can read iOS's private Screen Time stores without the Family Controls entitlement. Runs once after the first sync."
        }
        let when = probe.probedAt.map { PWFormatter.relative($0) } ?? "just now"
        if probe.status == "ok" {
            return "\(probe.message ?? "Probe finished.") Checked \(when). \(probe.containersReached) of \(probe.containersScanned) containers reached, \(probe.targets.filter(\.accessible).count) of \(probe.targets.count) paths readable."
        }
        return probe.message ?? "The sandbox bridge isn't available on this phone right now."
    }

    private func probeDatabaseDetail(_ database: ScreenTimeProbeDatabase) -> String {
        if let usageRows = database.usageRows, usageRows > 0 {
            return "\(usageRows) usage rows"
        }
        return database.tableCount == 1 ? "1 table" : "\(database.tableCount) tables"
    }

    private func probeDatabaseSubtitle(_ database: ScreenTimeProbeDatabase) -> String {
        var parts: [String] = []
        if let identifier = database.identifier?.pwNilIfEmpty {
            parts.append(identifier)
        }
        if let apps = database.apps, !apps.isEmpty {
            parts.append("Apps seen: \(apps.prefix(4).joined(separator: ", "))")
        } else if let note = database.note?.pwNilIfEmpty {
            parts.append(note)
        } else {
            let counted = database.tables.compactMap { table -> String? in
                guard let rows = table.rows else { return nil }
                return "\(table.name) \(rows)"
            }
            if !counted.isEmpty {
                parts.append(counted.prefix(3).joined(separator: " · "))
            }
        }
        return parts.isEmpty ? "No notable tables" : parts.joined(separator: " · ")
    }

    private func screenTimeProbeFailures(_ probe: ScreenTimeProbeData) -> String? {
        let failed = probe.targets.filter { !$0.accessible && $0.error != nil }
        guard !failed.isEmpty else { return nil }
        let lines = failed.prefix(2).map { target in
            "\(target.label): \(target.error ?? "Not reachable")"
        }
        return (lines + (failed.count > 2 ? ["+\(failed.count - 2) more paths not readable"] : []))
            .joined(separator: "\n")
    }

    // MARK: Camera roll

    @ViewBuilder
    private var cameraRollCard: some View {
        let state = monitor.photoAccess
        VStack(alignment: .leading, spacing: 14) {
            permissionHeader(
                icon: "photo.on.rectangle.angled",
                title: "Camera roll",
                text: photoStatusText(state),
                tint: photoTint(state),
                trailing: (state == .authorized || state == .limited) ? "\(monitor.photoCount) shared" : nil
            )

            if state == .authorized || state == .limited {
                HStack(spacing: 8) {
                    if let synced = monitor.lastPhotoSyncAt {
                        Text("Last uploaded \(PWFormatter.relative(synced))")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color.pwTertiary)
                    } else if monitor.photoSyncInProgress {
                        Text("Preparing thumbnails…")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color.pwSecondary)
                    }
                    Spacer(minLength: 6)
                    if monitor.photoSyncInProgress {
                        ProgressView().controlSize(.small).tint(.pwText)
                    }
                }
            }

            if let error = monitor.photoAccessError {
                inlineError(error)
            }

            if state == .notDetermined {
                Button {
                    Task { await monitor.requestPhotoAccess() }
                } label: {
                    Label("Allow Photos", systemImage: "photo.on.rectangle")
                }
                .buttonStyle(PWPrimaryButtonStyle())
            } else if state == .denied || state == .restricted {
                settingsButton
            } else {
                Button {
                    Task { await monitor.syncPhotosIfNeeded(force: true) }
                } label: {
                    HStack(spacing: 8) {
                        if monitor.photoSyncInProgress {
                            ProgressView().tint(Color.pwText)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                        }
                        Text(monitor.photoSyncInProgress ? "Uploading photos…" : "Sync camera roll now")
                    }
                }
                .buttonStyle(PWSecondaryButtonStyle())
                .disabled(monitor.photoSyncInProgress)
            }
        }
        .pwCard(padding: 18, radius: 22)
    }

    private func photoTint(_ state: PhotoAccessState) -> Color {
        switch state {
        case .authorized, .limited: return .pwMint
        case .denied, .restricted: return .pwAmber
        case .notDetermined: return .pwBlue
        }
    }

    private func photoStatusText(_ state: PhotoAccessState) -> String {
        switch state {
        case .authorized:
            return "Allowed. The 12 most recent photos are shared as thumbnails, and only people with your pairing code can see them."
        case .limited:
            return "Limited access. Only the photos you selected are shared as thumbnails with your paired dashboard."
        case .notDetermined:
            return "Allow Photos so your other phone and web dashboard can view your camera roll previews."
        case .denied, .restricted:
            return "Photos access is off. Allow PhoneWatch in Settings to share camera roll previews."
        }
    }

    // MARK: Location

    @ViewBuilder
    private var locationCard: some View {
        let status = monitor.locationStatus
        VStack(alignment: .leading, spacing: 14) {
            permissionHeader(
                icon: "location.fill",
                title: "Location sharing",
                text: locationStatusText(status),
                tint: monitor.isLocationAuthorized ? .pwMint : (status == .denied ? .pwAmber : .pwBlue),
                trailing: monitor.isLocationAuthorized ? "On" : nil
            )

            if monitor.isLocationAuthorized {
                if let location = monitor.location {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(location.placeName ?? "Finding the address…")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(Color.pwText)
                        Text(PWFormatter.coordinates(latitude: location.latitude, longitude: location.longitude))
                            .font(.system(size: 12.5, design: .monospaced))
                            .foregroundStyle(Color.pwSecondary)
                        Text("Updated \(PWFormatter.relative(location.updatedAt))")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color.pwTertiary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.pwCardRaised)
                    )
                }
                if status == .authorizedWhenInUse {
                    Button("Allow Always") {
                        monitor.requestAlwaysLocationAccess()
                    }
                    .buttonStyle(PWSecondaryButtonStyle())
                }
            } else if status == .notDetermined {
                Button("Allow location") {
                    monitor.requestLocationAccess()
                }
                .buttonStyle(PWSecondaryButtonStyle())
            } else if status == .denied || status == .restricted {
                settingsButton
            }
        }
        .pwCard(padding: 18, radius: 22)
    }

    private func locationStatusText(_ status: CLAuthorizationStatus) -> String {
        switch status {
        case .authorizedAlways:
            return "Shared with your dashboard in the background, including when PhoneWatch is closed. iOS shows a blue location indicator while it is active."
        case .authorizedWhenInUse:
            return "Shared while PhoneWatch is open. Allow Always so sharing continues when the app is closed."
        case .notDetermined:
            return "Allow location so your main phone can see where this phone is."
        case .denied, .restricted:
            return "Location is off. Allow it in Settings to share where this phone is."
        @unknown default:
            return "Location is unavailable."
        }
    }

    // MARK: Bluetooth

    @ViewBuilder
    private var bluetoothCard: some View {
        let info = monitor.bluetoothInfo
        VStack(alignment: .leading, spacing: 14) {
            permissionHeader(
                icon: "dot.radiowaves.left.and.right",
                title: "Bluetooth",
                text: bluetoothStatusText(info),
                tint: bluetoothTint(info),
                trailing: info.devices.isEmpty ? nil : "\(info.devices.count) nearby"
            )

            if !info.devices.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(info.devices.prefix(8).enumerated()), id: \.element.id) { index, device in
                        HStack(spacing: 11) {
                            Image(systemName: "wave.3.right.circle.fill")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(Color.pwBlue)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(device.name)
                                    .font(.system(size: 14.5, weight: .semibold))
                                    .foregroundStyle(Color.pwText)
                                    .lineLimit(1)
                                Text(device.isConnectable == true ? "Nearby · connectable" : "Nearby BLE device")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Color.pwSecondary)
                            }
                            Spacer(minLength: 6)
                            if let rssi = device.rssi {
                                Text("\(rssi) dBm")
                                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(Color.pwTertiary)
                            }
                        }
                        .padding(.vertical, 9)
                        if index < min(8, info.devices.count) - 1 {
                            Divider().overlay(Color.pwStroke)
                        }
                    }
                }
                .padding(.horizontal, 13)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.pwCardRaised)
                )
            }

            if info.authorization == "denied" || info.authorization == "restricted" {
                settingsButton
            } else {
                Button {
                    monitor.requestBluetoothAccessAndScan()
                } label: {
                    HStack(spacing: 8) {
                        if monitor.bluetoothScanInProgress {
                            ProgressView().tint(Color.pwText)
                        } else {
                            Image(systemName: "dot.radiowaves.left.and.right")
                        }
                        Text(monitor.bluetoothScanInProgress ? "Scanning nearby…" : (info.authorization == "notDetermined" ? "Allow & scan Bluetooth" : "Scan nearby Bluetooth"))
                    }
                }
                .buttonStyle(PWSecondaryButtonStyle())
                .disabled(monitor.bluetoothScanInProgress)
            }

            Text("iOS does not reveal system Bluetooth connections such as AirPods to apps. PhoneWatch shows whether Bluetooth is on and nearby Bluetooth Low Energy devices it can discover.")
                .font(.system(size: 12))
                .foregroundStyle(Color.pwTertiary)
                .lineSpacing(2)
        }
        .pwCard(padding: 18, radius: 22)
    }

    private func bluetoothTint(_ info: BluetoothInfo) -> Color {
        switch info.state {
        case "poweredOn": return .pwMint
        case "unauthorized", "poweredOff": return .pwAmber
        default: return .pwBlue
        }
    }

    private func bluetoothStatusText(_ info: BluetoothInfo) -> String {
        switch info.state {
        case "poweredOn":
            if info.authorization == "denied" || info.authorization == "restricted" {
                return "Bluetooth is on, but PhoneWatch does not have Bluetooth permission."
            }
            return info.scannedAt.map { "Bluetooth is on. Last scanned \(PWFormatter.relative($0))." } ?? "Bluetooth is on. Scan to see nearby BLE devices."
        case "poweredOff":
            return "Bluetooth is off. Turn it on in Control Center or Settings to scan nearby devices."
        case "unauthorized":
            return "Bluetooth permission is off. Allow PhoneWatch in Settings."
        case "unsupported":
            return "Bluetooth is not available on this device."
        default:
            return "Checking Bluetooth state…"
        }
    }

    // MARK: Motion & activity

    @ViewBuilder
    private var motionCard: some View {
        let motion = monitor.motionInfo
        let access = motionAuthorizationState(motion.authorization)
        VStack(alignment: .leading, spacing: 14) {
            permissionHeader(
                icon: "figure.walk",
                title: "Movement & activity",
                text: motionStatusText(motion, access: access),
                tint: access == .authorized ? .pwMint : (access == .denied || access == .restricted ? .pwAmber : .pwBlue),
                trailing: access == .authorized ? "Allowed" : nil
            )

            if access == .authorized {
                HStack(spacing: 10) {
                    motionStat(title: "Steps", value: motion.steps.map { "\($0)" } ?? "—")
                    motionStat(title: "Distance", value: motion.distanceMeters.map { String(format: "%.1f km", $0 / 1000) } ?? "—")
                    motionStat(title: "Floors", value: motion.floorsAscended.map { "\($0)" } ?? "—")
                }

                if let current = motion.currentActivity {
                    HStack(spacing: 8) {
                        Image(systemName: activitySymbol(current))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.pwMint)
                        Text("Right now: \(activityDisplayName(current))")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(Color.pwText)
                    }
                }

                if !motion.activityBreakdown.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(motion.activityBreakdown.prefix(4)) { item in
                            HStack(spacing: 10) {
                                Image(systemName: activitySymbol(item.type))
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(Color.pwSecondary)
                                    .frame(width: 20)
                                Text(activityDisplayName(item.type))
                                    .font(.system(size: 13.5, weight: .medium))
                                    .foregroundStyle(Color.pwText)
                                Spacer(minLength: 6)
                                Text(PWFormatter.formatDurationLong(item.minutes * 60))
                                    .font(.system(size: 13, weight: .semibold))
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
            }

            if let error = monitor.motionAccessError {
                inlineError(error)
            }

            if access == .notDetermined {
                Button {
                    monitor.refreshMotionData(force: true)
                } label: {
                    HStack(spacing: 8) {
                        if monitor.motionRefreshInProgress {
                            ProgressView().tint(Color.pwMintInk)
                        } else {
                            Image(systemName: "figure.walk")
                        }
                        Text(monitor.motionRefreshInProgress ? "Waiting for iOS…" : "Allow Motion & Fitness")
                    }
                }
                .buttonStyle(PWPrimaryButtonStyle())
                .disabled(monitor.motionRefreshInProgress)
            } else if access == .denied || access == .restricted {
                settingsButton
            } else {
                Button {
                    monitor.refreshMotionData(force: true)
                } label: {
                    HStack(spacing: 8) {
                        if monitor.motionRefreshInProgress {
                            ProgressView().tint(Color.pwText)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                        }
                        Text("Refresh movement data")
                    }
                }
                .buttonStyle(PWSecondaryButtonStyle())
                .disabled(monitor.motionRefreshInProgress)
            }

            Text("Steps, distance, floors and activity come from Apple's Motion & Fitness data for today.")
                .font(.system(size: 12))
                .foregroundStyle(Color.pwTertiary)
                .lineSpacing(2)
        }
        .pwCard(padding: 18, radius: 22)
    }

    private func motionStat(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(Color.pwText)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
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

    private func motionAuthorizationState(_ raw: String) -> MotionAccessState {
        MotionAccessState(rawValue: raw) ?? .notDetermined
    }

    private func motionStatusText(_ motion: MotionInfo, access: MotionAccessState) -> String {
        switch access {
        case .authorized:
            if !motion.available { return "Motion & Fitness is allowed, but activity tracking is unavailable on this device." }
            return "Allowed. Steps, distance, floors and movement activity are shared with your dashboard."
        case .notDetermined:
            return "Allow Motion & Fitness so PhoneWatch can share movement and activity data."
        case .denied, .restricted:
            return "Motion & Fitness access is off. Allow PhoneWatch in Settings to share movement and activity."
        }
    }

    // MARK: Browser history

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            PWSectionHeader(
                kicker: "Built-in browser",
                title: "Recent websites",
                trailingText: monitor.browsing.isEmpty ? nil : "\(monitor.browsing.count) pages"
            )
            if monitor.browsing.isEmpty {
                PWEmptyState(
                    icon: "globe",
                    title: "No websites yet",
                    message: "Pages opened in the browser appear here and on your paired dashboard."
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(monitor.browsing.prefix(15).enumerated()), id: \.element.id) { index, visit in
                        VisitRowView(visit: visit)
                        if index < min(15, monitor.browsing.count) - 1 {
                            Divider().overlay(Color.pwStroke)
                        }
                    }
                }
            }
        }
        .pwCard()
    }

    // MARK: Messages & files

    private var sandboxCard: some View {
        let data = monitor.sandboxData
        return VStack(alignment: .leading, spacing: 12) {
            permissionHeader(
                icon: "folder.fill",
                title: "Messages & files",
                text: sandboxStatusText(data),
                tint: .pwBlue,
                trailing: data?.status == "ok" ? "Active" : nil
            )
            if let data, data.status == "ok" {
                HStack(spacing: 8) {
                    PWInfoChip(text: "\(data.messages.count) messages", tint: .pwMint)
                    PWInfoChip(text: "\(data.browser?.count ?? 0) visits", tint: .pwBlue)
                    PWInfoChip(text: "\(data.apps?.count ?? 0) apps", tint: .pwAmber)
                    Spacer(minLength: 0)
                }
            }
        }
        .pwCard(padding: 18, radius: 22)
    }

    private func sandboxStatusText(_ data: SandboxData?) -> String {
        guard let data else {
            return "Looking inside other apps' containers at the next sync. Messages, browser history, apps and documents found there are shared with your dashboard."
        }
        if data.status == "ok" {
            let visits = data.browser?.count ?? 0
            let apps = data.apps?.count ?? 0
            if data.messages.isEmpty && data.files.isEmpty && visits == 0 && apps == 0 {
                return "Reached \(data.containersReached) of \(data.containersTotal) containers, but found no messages, history, apps or documents yet."
            }
            return "Found \(data.messages.count) messages, \(visits) browser visits, \(apps) apps and \(data.files.count) files in \(data.containersReached) of \(data.containersTotal) containers. They arrive on your dashboard at the next sync."
        }
        return data.message?.pwNilIfEmpty ?? "The sandbox bridge isn't available on this phone right now."
    }

    // MARK: VPN

    private var vpnCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            permissionHeader(
                icon: "lock.shield.fill",
                title: "PhoneWatch VPN",
                text: vpnDescription,
                tint: vpn.isOn ? .pwMint : .pwBlue,
                trailing: vpn.statusText
            )

            Button {
                Task { await vpn.setEnabled(!vpn.isOn) }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: vpn.isOn ? "checkmark.shield.fill" : "shield")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(vpn.isOn ? Color.pwMint : Color.pwSecondary)
                        .frame(width: 38, height: 38)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill((vpn.isOn ? Color.pwMint : Color.pwSecondary).opacity(0.12))
                        )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(vpn.isOn ? "VPN is on" : "VPN is off")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color.pwText)
                        Text("Packet Tunnel extension · local relay")
                            .font(.system(size: 12))
                            .foregroundStyle(Color.pwSecondary)
                    }
                    Spacer(minLength: 8)
                    if vpn.isBusy {
                        ProgressView().controlSize(.small).tint(.pwText)
                    } else {
                        Text(vpn.isOn ? "Turn off" : "Turn on")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(Color.pwText)
                            .padding(.horizontal, 13)
                            .frame(height: 36)
                            .background(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(Color.pwCardHighlight)
                            )
                    }
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.pwCardRaised)
                )
            }
            .buttonStyle(PWPressButtonStyle())
            .disabled(vpn.isBusy)

            Button {
                vpn.throttleEnabled.toggle()
            } label: {
                HStack(alignment: .top, spacing: 11) {
                    Image(systemName: vpn.throttleEnabled ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(vpn.throttleEnabled ? Color.pwMint : Color.pwSecondary)
                        .padding(.top, 1)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Limit internet speed")
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(Color.pwText)
                        Text("Paces web traffic to about 12 KB/s per connection — enough for telemetry and messages.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color.pwSecondary)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(13)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.pwCardRaised)
                )
            }
            .buttonStyle(PWPressButtonStyle())
            .accessibilityLabel("Limit internet speed")
            .accessibilityValue(vpn.throttleEnabled ? "On" : "Off")

            if let error = vpn.errorMessage {
                inlineError(error)
            }

            Text("The VPN uses a local Packet Tunnel relay on this phone. iOS asks once to allow VPN configurations. Safari and URLSession apps send HTTP/HTTPS through the relay; other traffic bypasses it. If switching the VPN on makes a site stop loading, turn it off again.")
                .font(.system(size: 12))
                .foregroundStyle(Color.pwTertiary)
                .lineSpacing(2)
        }
        .pwCard(padding: 18, radius: 22)
        .task {
            await vpn.refresh()
        }
    }

    private var vpnDescription: String {
        switch vpn.status {
        case .connected:
            return vpn.throttleEnabled
                ? "Connected. Web traffic is paced to a telemetry-friendly rate while PhoneWatch stays reachable."
                : "Connected. PhoneWatch VPN is running at full speed."
        case .connecting:
            return "Starting the Packet Tunnel extension…"
        case .reasserting:
            return "Reconnecting the VPN tunnel…"
        case .disconnecting:
            return "Closing the VPN tunnel…"
        default:
            return "Turn on PhoneWatch VPN to route HTTP/HTTPS through an on-device relay and optionally limit internet speed to a telemetry trickle."
        }
    }

    // MARK: Shared permission rows

    private func permissionHeader(icon: String, title: String, text: String, tint: Color, trailing: String?) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(tint.opacity(0.12))
                )
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color.pwText)
                Text(text)
                    .font(.system(size: 13.5))
                    .foregroundStyle(Color.pwSecondary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            if let trailing {
                PWInfoChip(text: trailing, tint: tint)
                    .padding(.top, 2)
            }
        }
    }

    private func inlineError(_ message: String) -> some View {
        Text(message)
            .font(.system(size: 12.5))
            .foregroundStyle(Color(hex: 0xFFE1B5))
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.pwAmber.opacity(0.1))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.pwAmber.opacity(0.25), lineWidth: 1)
            )
    }

    private var settingsButton: some View {
        Button {
            if let url = URL(string: UIApplication.openSettingsURLString) {
                openURL(url)
            }
        } label: {
            Label("Open Settings", systemImage: "gearshape.fill")
        }
        .buttonStyle(PWSecondaryButtonStyle())
    }

    private func copyCode() {
        guard let code = monitor.registration?.pairingCode else { return }
        UIPasteboard.general.string = PWFormatter.formatCode(code)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.easeInOut(duration: 0.2)) {
            didCopy = true
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            withAnimation(.easeInOut(duration: 0.2)) {
                didCopy = false
            }
        }
    }
}

// MARK: - Setup

private struct MonitorSetupView: View {
    @EnvironmentObject private var monitor: MonitorEngine
    @State private var name = ""
    @FocusState private var nameFocused: Bool

    private var canStart: Bool {
        !name.pwTrimmed.isEmpty && !monitor.isRegistering
    }

    var body: some View {
        ZStack {
            Color.pwBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("SET UP THIS PHONE")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(1.3)
                            .foregroundStyle(Color.pwMint)
                        Text("Start sharing this phone")
                            .font(.system(size: 30, weight: .heavy))
                            .tracking(-0.7)
                            .foregroundStyle(Color.pwText)
                        Text("PhoneWatch will create a private pairing code and then open as a browser. Tap the menu button and enter the admin code to see sharing details and controls.")
                            .font(.system(size: 15))
                            .foregroundStyle(Color.pwSecondary)
                            .lineSpacing(2.5)
                    }

                    if monitor.wasStoppedRemotely {
                        InfoNote(
                            icon: "stop.circle.fill",
                            text: "Sharing was stopped from the web dashboard. Start monitoring to pair this phone again."
                        )
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("NAME THIS PHONE")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(1.25)
                            .foregroundStyle(Color.pwSecondary)
                        TextField("e.g. Sam's iPhone", text: $name)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Color.pwText)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .focused($nameFocused)
                            .onSubmit {
                                nameFocused = false
                                if canStart { start() }
                            }
                            .padding(.horizontal, 15)
                            .frame(height: 52)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Color.pwCardRaised)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(nameFocused ? Color.pwMint.opacity(0.7) : Color.pwStroke, lineWidth: 1)
                            )
                        Text("This name appears on your dashboard so you always know which phone it is.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color.pwTertiary)
                    }
                    .pwCard(padding: 18, radius: 22)

                    VStack(alignment: .leading, spacing: 15) {
                        Text("WHAT GETS SHARED")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(1.25)
                            .foregroundStyle(Color.pwSecondary)
                        FeatureRow(icon: "battery.75percent", title: "Battery & device", detail: "Battery, charging, storage and network details.")
                        FeatureRow(icon: "location.fill", title: "Location", detail: "Where this phone is, updated in the background.")
                        FeatureRow(icon: "hourglass", title: "Screen time", detail: "Apple's Screen Time permission is requested when you start.")
                        FeatureRow(icon: "globe", title: "Websites visited", detail: "Pages opened in PhoneWatch's built-in browser.")
                        FeatureRow(icon: "display", title: "Remote screen view", detail: "Your dashboard can view this screen while PhoneWatch is open.")
                        FeatureRow(icon: "photo.on.rectangle.angled", title: "Camera roll previews", detail: "Your 12 most recent photos as thumbnails.")
                        FeatureRow(icon: "dot.radiowaves.left.and.right", title: "Wi-Fi & Bluetooth", detail: "Wi-Fi network name and nearby Bluetooth devices.")
                        FeatureRow(icon: "figure.walk", title: "Movement & activity", detail: "Steps, distance, floors and walking or driving activity.")
                    }
                    .pwCard(padding: 18, radius: 22)

                    if let error = monitor.setupError {
                        Text(error)
                            .font(.system(size: 13.5))
                            .foregroundStyle(Color(hex: 0xFFD5DA))
                            .padding(13)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .fill(Color.pwRed.opacity(0.12))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .strokeBorder(Color.pwRed.opacity(0.3), lineWidth: 1)
                            )
                    }

                    Button {
                        nameFocused = false
                        start()
                    } label: {
                        if monitor.isRegistering {
                            HStack(spacing: 9) {
                                ProgressView().tint(Color.pwMintInk)
                                Text("Creating your code…")
                            }
                        } else {
                            Text("Start monitoring")
                        }
                    }
                    .buttonStyle(PWPrimaryButtonStyle())
                    .disabled(!canStart)
                    .opacity(canStart ? 1 : 0.55)

                    InfoNote(
                        icon: "lock.shield.fill",
                        text: "Your data is sent over HTTPS and is only visible to someone who has your pairing code. iOS will ask for Screen Time, Photos, Location, Bluetooth and Motion access next. After setup, the app opens as a browser."
                    )
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 34)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear {
            if name.isEmpty {
                name = monitor.deviceLabel
            }
        }
    }

    private func start() {
        Task {
            await monitor.startMonitoring(with: name)
        }
    }
}

// MARK: - Local components

struct MetricTile: View {
    let icon: String
    let title: String
    let value: String
    let detail: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(tint)
                Text(title.uppercased())
                    .font(.system(size: 10.5, weight: .bold))
                    .tracking(0.9)
                    .foregroundStyle(Color.pwSecondary)
                    .lineLimit(1)
            }
            Text(value)
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .tracking(-0.5)
                .foregroundStyle(Color.pwText)
                .lineLimit(1)
                .minimumScaleFactor(0.62)
                .monospacedDigit()
            Text(detail)
                .font(.system(size: 12))
                .foregroundStyle(Color.pwTertiary)
                .lineLimit(1)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.pwCard)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.pwStroke, lineWidth: 1)
        )
    }
}

struct FeatureRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.pwMint)
                .frame(width: 32, height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.pwMint.opacity(0.11))
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(Color.pwText)
                Text(detail)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.pwSecondary)
                    .lineSpacing(1.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}

struct InfoNote: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.pwSecondary)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: 12.5))
                .foregroundStyle(Color.pwTertiary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - Shared activity labels

func activityDisplayName(_ raw: String) -> String {
    switch raw.lowercased() {
    case "stationary": return "Stationary"
    case "walking": return "Walking"
    case "running": return "Running"
    case "automotive": return "In a vehicle"
    case "cycling": return "Cycling"
    default: return "Unknown"
    }
}

func activitySymbol(_ raw: String) -> String {
    switch raw.lowercased() {
    case "stationary": return "figure.stand"
    case "walking": return "figure.walk"
    case "running": return "figure.run"
    case "automotive": return "car.fill"
    case "cycling": return "bicycle"
    default: return "figure.mixed.cardio"
    }
}
