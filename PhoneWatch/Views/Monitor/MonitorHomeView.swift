//
//  MonitorHomeView.swift
//  PhoneWatch
//

import SwiftUI
import UIKit
import CoreLocation

struct MonitorHomeView: View {
    @EnvironmentObject private var monitor: MonitorEngine
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                MonitorShareView(selectedTab: $selectedTab)
            }
            .tabItem {
                Label("Share", systemImage: "antenna.radiowaves.left.and.right")
            }
            .tag(0)

            NavigationStack {
                SafeBrowserView()
            }
            .tabItem {
                Label("Browser", systemImage: "safari.fill")
            }
            .tag(1)

            NavigationStack {
                MonitorActivityView()
            }
            .tabItem {
                Label("Activity", systemImage: "chart.bar.fill")
            }
            .tag(2)
        }
        .tint(.pwMint)
        .task {
            monitor.beginForegroundSession()
            await monitor.syncNow()
            while !Task.isCancelled {
                do {
                    try await Task.sleep(nanoseconds: 45_000_000_000)
                } catch {
                    break
                }
                if UIApplication.shared.applicationState == .active {
                    await monitor.syncNow()
                }
            }
        }
    }
}

// MARK: - Share tab

struct MonitorShareView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var monitor: MonitorEngine
    @Environment(\.openURL) private var openURL
    @Binding var selectedTab: Int

    @State private var didCopy = false
    @State private var showStopDialog = false

    var body: some View {
        ZStack {
            Color.pwBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    if monitor.registration == nil {
                        MonitorSetupView()
                    } else {
                        registeredContent
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 32)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("Stop sharing this phone?", isPresented: $showStopDialog, titleVisibility: .visible) {
            Button("Stop monitoring", role: .destructive) {
                app.stopMonitoring()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the pairing from this phone. Your main phone will stop receiving updates.")
        }
    }

    private var registeredContent: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            pairingCodeCard
            if let url = monitor.registration.flatMap({ app.webDashboardURL(for: $0.pairingCode) }) {
                webDashboardCard(url: url)
            }
            syncCard
            quickStats
            screenTimeCard
            locationCard
            InfoNote(
                icon: "info.circle.fill",
                text: "PhoneWatch asks for Screen Time access to use Apple's Screen Time framework. Tracked time and websites in this version come from PhoneWatch and its built-in browser; location keeps updating in the background while sharing is on."
            )
            stopButton
        }
    }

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
                Text("Keep PhoneWatch installed here and your other phone stays in the loop.")
                    .font(.system(size: 14.5))
                    .foregroundStyle(Color.pwSecondary)
                    .lineSpacing(2)
            }
            Spacer(minLength: 4)
            PresencePill(state: PresenceState(lastSeen: monitor.lastSyncedAt))
                .padding(.top, 18)
        }
    }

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
                icon: "globe",
                title: "Websites",
                value: "\(monitor.browsing.count)",
                detail: "Pages in history",
                tint: .pwAmber
            )
            MetricTile(
                icon: "mappin.and.ellipse",
                title: "Location",
                value: monitor.location?.placeName?.split(separator: ",").first.map(String.init) ?? (monitor.isLocationAuthorized ? "Locating" : "Off"),
                detail: monitor.isLocationAuthorized ? "Sharing" : "Not shared",
                tint: .pwRed
            )
        }
    }

    @ViewBuilder
    private var screenTimeCard: some View {
        let state = monitor.screenTimeAccess
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "hourglass")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(screenTimeTint(state))
                    .frame(width: 40, height: 40)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(screenTimeTint(state).opacity(0.12))
                    )
                VStack(alignment: .leading, spacing: 3) {
                    Text("Screen Time access")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Color.pwText)
                    Text(screenTimeStatusText(state))
                        .font(.system(size: 13.5))
                        .foregroundStyle(Color.pwSecondary)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                if state == .approved {
                    PWInfoChip(text: "Allowed", tint: .pwMint)
                        .padding(.top, 2)
                }
            }

            if let error = monitor.screenTimeAccessError, state != .approved {
                Text(error)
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

            if state != .approved {
                Button {
                    Task { await monitor.requestScreenTimeAccess() }
                } label: {
                    if monitor.screenTimeRequestInProgress {
                        HStack(spacing: 8) {
                            ProgressView()
                                .tint(Color.pwMintInk)
                            Text("Waiting for iOS…")
                        }
                    } else {
                        Label("Allow Screen Time", systemImage: "hourglass")
                    }
                }
                .buttonStyle(PWPrimaryButtonStyle())
                .disabled(monitor.screenTimeRequestInProgress)

                if state == .denied || monitor.screenTimeAccessError != nil {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    } label: {
                        Label("Open Settings", systemImage: "gearshape.fill")
                    }
                    .buttonStyle(PWSecondaryButtonStyle())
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

    @ViewBuilder
    private var locationCard: some View {
        let status = monitor.locationStatus
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "location.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.pwMint)
                    .frame(width: 40, height: 40)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.pwMint.opacity(0.12))
                    )
                VStack(alignment: .leading, spacing: 3) {
                    Text("Location sharing")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Color.pwText)
                    Text(locationStatusText(status))
                        .font(.system(size: 13.5))
                        .foregroundStyle(Color.pwSecondary)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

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
            } else if status == .notDetermined {
                Button("Allow location") {
                    monitor.requestLocationAccess()
                }
                .buttonStyle(PWSecondaryButtonStyle())
            } else if status == .denied || status == .restricted {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                } label: {
                    Label("Open Settings", systemImage: "gearshape.fill")
                }
                .buttonStyle(PWSecondaryButtonStyle())
            }
        }
        .pwCard(padding: 18, radius: 22)
    }

    private func locationStatusText(_ status: CLAuthorizationStatus) -> String {
        switch status {
        case .authorizedAlways, .authorizedWhenInUse:
            return "Shared with your dashboard, including in the background. iOS shows a blue location indicator while it is active."
        case .notDetermined:
            return "Allow location so your main phone can see where this phone is."
        case .denied, .restricted:
            return "Location is off. Allow it in Settings to share where this phone is."
        @unknown default:
            return "Location is unavailable."
        }
    }

    private var stopButton: some View {
        Button(role: .destructive) {
            showStopDialog = true
        } label: {
            Text("Stop monitoring this phone")
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(Color.pwRed)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
        .padding(.top, 2)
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
                Text("PhoneWatch will create a private pairing code so your main phone can see what's happening here.")
                    .font(.system(size: 15))
                    .foregroundStyle(Color.pwSecondary)
                    .lineSpacing(2.5)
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
                        if canStart {
                            start()
                        }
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
                FeatureRow(icon: "battery.75percent", title: "Battery & charging", detail: "Level, charging state and Low Power Mode.")
                FeatureRow(icon: "location.fill", title: "Location", detail: "Where this phone is, updated in the background.")
                FeatureRow(icon: "hourglass", title: "Screen time", detail: "Apple's Screen Time permission is requested when you start.")
                FeatureRow(icon: "globe", title: "Websites visited", detail: "Pages opened in PhoneWatch's built-in browser.")
                FeatureRow(icon: "iphone.gen3", title: "Device details", detail: "Storage, network, iOS version and device health.")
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
                        ProgressView()
                            .tint(Color.pwMintInk)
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
                text: "Your data is sent over HTTPS and is only visible to someone who has your pairing code. iOS will ask for Screen Time access, then location access next."
            )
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

// MARK: - Activity tab

struct MonitorActivityView: View {
    @EnvironmentObject private var monitor: MonitorEngine

    var body: some View {
        ZStack {
            Color.pwBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    screenTimeCard
                    recentWebsitesCard
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 30)
            }
        }
        .navigationTitle("Activity")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.pwBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    private var screenTimeCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            PWSectionHeader(kicker: "On this phone", title: "Screen time")
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                VStack(alignment: .leading, spacing: 7) {
                    Text(PWFormatter.formatDuration(monitor.todayTrackedSeconds))
                        .font(.system(size: 44, weight: .heavy, design: .rounded))
                        .tracking(-1)
                        .foregroundStyle(Color.pwText)
                        .monospacedDigit()
                    Text("tracked today in PhoneWatch and its browser")
                        .font(.system(size: 13.5))
                        .foregroundStyle(Color.pwSecondary)
                }
            }
            WeeklyBarsView(daily: monitor.dailyUsageSnapshot(), barHeight: 96)
            Text("PhoneWatch counts the time you spend in this app and its browser. Apple keeps other apps' screen time private.")
                .font(.system(size: 12.5))
                .foregroundStyle(Color.pwTertiary)
                .lineSpacing(2)
        }
        .pwCard()
    }

    private var recentWebsitesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            PWSectionHeader(
                kicker: "Browser history",
                title: "Websites visited",
                trailingText: monitor.browsing.isEmpty ? nil : "\(monitor.browsing.count) pages"
            )
            if monitor.browsing.isEmpty {
                PWEmptyState(
                    icon: "globe",
                    title: "No websites yet",
                    message: "Open the Browser tab and visit a site. Pages you browse appear here and on your paired dashboard."
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(monitor.browsing.prefix(40))) { visit in
                        VisitRowView(visit: visit)
                        if visit.id != monitor.browsing.prefix(40).last?.id {
                            Divider().overlay(Color.pwStroke)
                        }
                    }
                }
            }
        }
        .pwCard()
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
