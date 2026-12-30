//
//  ViewerDashboardView.swift
//  PhoneWatch
//

import SwiftUI
import UIKit

enum ViewerTab: Hashable {
    case overview
    case web
    case data
    case photos
    case device
}

struct ViewerDashboardView: View {
    @EnvironmentObject private var app: AppModel
    @State private var tab: ViewerTab = .overview

    var body: some View {
        NavigationStack {
            ZStack {
                Color.pwBackground.ignoresSafeArea()
                content
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.pwBackground, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                toolbarContent
            }
        }
        .task(id: "\(app.viewerCode ?? "none")-\(app.isDemo)") {
            await autoRefreshLoop()
        }
    }

    private var navigationTitle: String {
        switch tab {
        case .overview: return "Overview"
        case .web: return "Websites"
        case .data: return "Phone data"
        case .photos: return "Photos"
        case .device: return "Device"
        }
    }

    @ViewBuilder
    private var content: some View {
        if let payload = app.viewerPayload {
            if let snapshot = payload.snapshot {
                VStack(spacing: 0) {
                    if app.viewerConnecting {
                        ConnectPhoneBanner(
                            message: "Asking \(payload.device.name) to connect…",
                            buttonTitle: nil
                        ) {}
                    } else if app.viewerPermaConnect, let error = app.viewerConnectError {
                        ConnectPhoneBanner(message: error, buttonTitle: "Connect to phone") {
                            Task { await app.connectToPhone() }
                        }
                    } else if app.viewerPermaConnect, !isLive(payload.device.lastSeenAt) {
                        ConnectPhoneBanner(
                            message: "Perma-connect is on and \(payload.device.name) is offline.",
                            buttonTitle: "Connect to phone"
                        ) {
                            Task { await app.connectToPhone() }
                        }
                    }
                    if let error = app.viewerRefreshError {
                        RefreshErrorBanner(message: error) {
                            Task { await app.refreshViewer(silent: false) }
                        }
                    }
                    TabView(selection: $tab) {
                        OverviewTab(
                            payload: payload,
                            snapshot: snapshot,
                            onShowWeb: { tab = .web },
                            onShowDevice: { tab = .device }
                        )
                        .tag(ViewerTab.overview)
                        .tabItem {
                            Label("Overview", systemImage: "square.grid.2x2.fill")
                        }

                        WebTab(snapshot: snapshot)
                            .tag(ViewerTab.web)
                            .tabItem {
                                Label("Web", systemImage: "safari.fill")
                            }

                        PhoneDataTab(snapshot: snapshot)
                            .tag(ViewerTab.data)
                            .tabItem {
                                Label("Data", systemImage: "tray.full.fill")
                            }

                        PhotosTab()
                            .tag(ViewerTab.photos)
                            .tabItem {
                                Label("Photos", systemImage: "photo.on.rectangle")
                            }

                        DeviceTab(payload: payload, snapshot: snapshot)
                            .tag(ViewerTab.device)
                            .tabItem {
                                Label("Device", systemImage: "iphone.gen3")
                            }
                    }
                    .tint(.pwMint)
                }
            } else {
                WaitingForSyncView(payload: payload)
            }
        } else if app.viewerCode != nil {
            LoadingPhoneView()
        } else {
            PWEmptyState(
                icon: "iphone",
                title: "No phone connected",
                message: "Enter a pairing code to view the other phone."
            )
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            HStack(spacing: 14) {
                if !app.isDemo {
                    Button {
                        Task { await refreshEverything() }
                    } label: {
                        if app.viewerRefreshing || app.viewerPhotosLoading {
                            ProgressView()
                                .controlSize(.small)
                                .tint(Color.pwText)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Color.pwText)
                        }
                    }
                    .disabled(app.viewerRefreshing)
                    .accessibilityLabel("Refresh dashboard")
                }

                Menu {
                    if app.isDemo {
                        Button {
                            app.exitDemo()
                        } label: {
                            Label("Exit demo", systemImage: "xmark.circle")
                        }
                    } else {
                        Button {
                            Task { await refreshEverything() }
                        } label: {
                            Label("Refresh now", systemImage: "arrow.clockwise")
                        }
                        Button {
                            Task { await app.setViewerPermaConnect(!app.viewerPermaConnect) }
                        } label: {
                            Label(
                                app.viewerPermaConnect ? "Turn off perma-connect" : "Turn on perma-connect",
                                systemImage: app.viewerPermaConnect ? "link.badge.plus" : "link"
                            )
                        }
                        if app.viewerPermaConnect {
                            Button {
                                Task { await app.connectToPhone() }
                            } label: {
                                Label(
                                    app.viewerConnecting ? "Connecting to phone…" : "Connect to phone",
                                    systemImage: "antenna.radiowaves.left.and.right"
                                )
                            }
                            .disabled(app.viewerConnecting)
                        }
                        if let url = app.webDashboardURLForCurrentDevice() {
                            Link(destination: url) {
                                Label("Open web dashboard", systemImage: "globe")
                            }
                        }
                        Button {
                            app.disconnectViewer()
                        } label: {
                            Label("Change pairing code", systemImage: "key.fill")
                        }
                        Divider()
                        Button(role: .destructive) {
                            app.disconnectViewer()
                        } label: {
                            Label("Disconnect phone", systemImage: "iphone.slash")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.pwText)
                }
                .accessibilityLabel("Dashboard options")
            }
        }
    }

    private func autoRefreshLoop() async {
        guard !app.isDemo, app.viewerCode != nil else { return }
        await app.refreshViewer(silent: true)
        while !Task.isCancelled {
            do {
                try await Task.sleep(nanoseconds: 5_000_000_000)
            } catch {
                break
            }
            if UIApplication.shared.applicationState == .active {
                await app.refreshViewer(silent: true)
            }
        }
    }

    private func refreshEverything() async {
        await app.refreshViewer(silent: false)
        if !app.isDemo {
            await app.loadViewerPhotos(force: true)
            await app.refreshViewerScreen()
        }
    }

    private func isLive(_ lastSeen: Date?) -> Bool {
        guard let lastSeen else { return false }
        return Date().timeIntervalSince(lastSeen) <= 5 * 60
    }
}

// MARK: - Perma-connect banner

private struct ConnectPhoneBanner: View {
    let message: String
    let buttonTitle: String?
    let onConnect: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: buttonTitle == nil ? "antenna.radiowaves.left.and.right" : "link.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.pwMint)
            Text(message)
                .font(.system(size: 12.5))
                .foregroundStyle(Color.pwSecondary)
                .lineLimit(3)
            Spacer(minLength: 6)
            if let buttonTitle {
                Button(buttonTitle) {
                    onConnect()
                }
                .font(.system(size: 12.5, weight: .bold))
                .foregroundStyle(Color.pwMint)
                .buttonStyle(.plain)
            } else {
                ProgressView()
                    .controlSize(.small)
                    .tint(Color.pwMint)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.pwMint.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.pwMint.opacity(0.22), lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }
}

// MARK: - Waiting states

private struct WaitingForSyncView: View {
    @EnvironmentObject private var app: AppModel
    let payload: ViewerPayload

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 10) {
                    PresencePill(state: .waiting)
                    Spacer()
                }
                Text(payload.device.name)
                    .font(.system(size: 32, weight: .heavy))
                    .tracking(-0.8)
                    .foregroundStyle(Color.pwText)
                Text("Paired \(PWFormatter.relative(payload.device.createdAt)). Waiting for the first sync.")
                    .font(.system(size: 15))
                    .foregroundStyle(Color.pwSecondary)
                    .lineSpacing(2.5)

                ViewerAlertsCard(payload: payload)

                VStack(spacing: 14) {
                    Image(systemName: "arrow.triangle.2.circlepath.icloud.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(Color.pwMint)
                        .frame(width: 66, height: 66)
                        .background(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(Color.pwMint.opacity(0.12))
                        )
                    Text("Almost there")
                        .font(.system(size: 21, weight: .bold))
                        .foregroundStyle(Color.pwText)
                    Text("Open PhoneWatch on \(payload.device.name), finish setting it up, and keep it nearby. This page checks for new data automatically.")
                        .font(.system(size: 14.5))
                        .foregroundStyle(Color.pwSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(2.5)
                    if let error = app.viewerRefreshError {
                        Text(error)
                            .font(.system(size: 13))
                            .foregroundStyle(Color.pwAmber)
                            .multilineTextAlignment(.center)
                    }
                    Button {
                        Task { await app.refreshViewer(silent: false) }
                    } label: {
                        if app.viewerRefreshing {
                            HStack(spacing: 8) {
                                ProgressView().tint(Color.pwMintInk)
                                Text("Checking…")
                            }
                        } else {
                            Text("Check again")
                        }
                    }
                    .buttonStyle(PWPrimaryButtonStyle())
                    .disabled(app.viewerRefreshing)
                    .padding(.top, 4)

                    if app.viewerPermaConnect {
                        Button {
                            Task { await app.connectToPhone() }
                        } label: {
                            if app.viewerConnecting {
                                HStack(spacing: 8) {
                                    ProgressView().tint(Color.pwText)
                                    Text("Connecting to phone…")
                                }
                            } else {
                                Label("Connect to phone", systemImage: "antenna.radiowaves.left.and.right")
                            }
                        }
                        .buttonStyle(PWSecondaryButtonStyle())
                        .disabled(app.viewerConnecting || app.viewerRefreshing)
                    }
                }
                .pwCard(padding: 24, radius: 24)

                Button {
                    app.disconnectViewer()
                } label: {
                    Text("Change pairing code")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(Color.pwSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 30)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .refreshable {
            await app.refreshViewer(silent: false)
        }
    }
}

private struct LoadingPhoneView: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let error = app.viewerRefreshError {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(Color.pwAmber)
                        .frame(width: 64, height: 64)
                        .background(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(Color.pwAmber.opacity(0.12))
                        )
                    Text("Couldn't load this phone")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Color.pwText)
                    Text(error)
                        .font(.system(size: 14.5))
                        .foregroundStyle(Color.pwSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(2.5)
                    Button {
                        Task { await app.refreshViewer(silent: false) }
                    } label: {
                        Text("Try again")
                    }
                    .buttonStyle(PWPrimaryButtonStyle())
                    .disabled(app.viewerRefreshing)

                    Button {
                        app.disconnectViewer()
                    } label: {
                        Text("Change pairing code")
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(Color.pwSecondary)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                } else {
                    ProgressView()
                        .controlSize(.large)
                        .tint(Color.pwMint)
                    Text("Loading \(PWFormatter.formatCode(app.viewerCode ?? ""))…")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.pwSecondary)
                }
            }
            .padding(28)
            .frame(maxWidth: 460)
            .frame(maxWidth: .infinity)
        }
    }
}
