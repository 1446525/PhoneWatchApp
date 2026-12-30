//
//  ScreenCard.swift
//  PhoneWatch
//
//  Remote screen viewing: the monitored phone's PhoneWatch screen plus recent app-switcher
//  snapshots from other apps on that phone.
//

import SwiftUI
import UIKit

private enum ScreenViewerRoute: Identifiable {
    case live
    case app(AppScreenSnapshot)

    var id: String {
        switch self {
        case .live: return "live"
        case .app(let snapshot): return "app-\(snapshot.id)"
        }
    }
}

struct ScreenCard: View {
    @EnvironmentObject private var app: AppModel
    @State private var route: ScreenViewerRoute?

    private var deviceName: String {
        app.viewerPayload?.device.name ?? "the monitored phone"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            Button {
                guard !app.isDemo else { return }
                route = .live
            } label: {
                screenPreview
            }
            .buttonStyle(PWPressButtonStyle())
            .disabled(app.isDemo)

            if app.isDemo {
                Text("Remote screen works with a paired phone. The monitored phone captures its screen while PhoneWatch is open on it.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color.pwTertiary)
                    .lineSpacing(2)
            } else {
                ScreenControls()
                ScreenStatusLine(deviceName: deviceName)
                appScreensSection
            }
        }
        .pwCard()
        .task(id: app.viewerCode) {
            if !app.isDemo {
                await app.refreshViewerScreen()
            }
        }
        .fullScreenCover(item: $route) { destination in
            switch destination {
            case .live:
                ScreenViewerSheet()
            case .app(let snapshot):
                AppScreenDetailView(snapshot: snapshot)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("REMOTE VIEW")
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.25)
                    .foregroundStyle(Color.pwSecondary)
                Text("Live screen")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color.pwText)
            }
            Spacer(minLength: 8)
            ScreenStatusChip()
        }
    }

    @ViewBuilder
    private var screenPreview: some View {
        ZStack {
            if let frame = app.viewerScreen, frame.dataUrl.hasPrefix("data:image/") {
                ScreenSnapshotImage(dataUrl: frame.dataUrl, contentMode: .fit)
                    .padding(8)
            } else if app.isDemo {
                placeholder(icon: "display", title: "No screen in demo", detail: "Pair a phone to view its screen here.")
            } else if app.viewerScreenLoading && app.viewerScreen == nil {
                ProgressView()
                    .controlSize(.large)
                    .tint(Color.pwMint)
            } else {
                placeholder(
                    icon: "display",
                    title: "No screen shared yet",
                    detail: "Tap Capture screen. The monitored phone sends a screenshot while PhoneWatch is open on it."
                )
            }
            if app.viewerScreen != nil, !app.isDemo {
                VStack {
                    Spacer()
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 10, weight: .bold))
                        Text("Tap to enlarge")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(Color.pwText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.black.opacity(0.55)))
                    .padding(10)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 250)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.pwCardRaised)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.pwStroke, lineWidth: 1)
        )
    }

    private func placeholder(icon: String, title: String, detail: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Color.pwSecondary)
                .frame(width: 52, height: 52)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.pwCardHighlight)
                )
            Text(title)
                .font(.system(size: 15.5, weight: .bold))
                .foregroundStyle(Color.pwText)
            Text(detail)
                .font(.system(size: 12.5))
                .foregroundStyle(Color.pwSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .padding(.horizontal, 22)
        }
    }

    @ViewBuilder
    private var appScreensSection: some View {
        if let snapshots = app.viewerScreen?.appScreens, !snapshots.isEmpty {
            VStack(alignment: .leading, spacing: 9) {
                Text("RECENT APP SCREENS")
                    .font(.system(size: 10.5, weight: .bold))
                    .tracking(1.1)
                    .foregroundStyle(Color.pwSecondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(snapshots) { snapshot in
                            Button {
                                route = .app(snapshot)
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    ScreenSnapshotImage(dataUrl: snapshot.dataUrl, contentMode: .fill)
                                        .frame(width: 92, height: 164)
                                        .clipped()
                                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                                .strokeBorder(Color.pwStroke, lineWidth: 1)
                                        )
                                    Text(snapshot.appName)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(Color.pwText)
                                        .lineLimit(1)
                                    Text(PWFormatter.relative(snapshot.capturedAt))
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(Color.pwTertiary)
                                        .lineLimit(1)
                                }
                                .frame(width: 96, alignment: .leading)
                            }
                            .buttonStyle(PWPressButtonStyle())
                        }
                    }
                    .padding(.vertical, 1)
                }
                Text("App-switcher snapshots from other apps on the phone, read with the sandbox bridge.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.pwTertiary)
                    .lineSpacing(1.5)
            }
        }
    }
}

// MARK: - Status

struct ScreenStatusChip: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        let state = app.viewerScreenState
        if state.live {
            chip("Live", tint: .pwMint)
        } else if state.pending {
            chip("Capturing…", tint: .pwAmber)
        } else if let frame = app.viewerScreen {
            chip("Updated \(PWFormatter.relative(frame.capturedAt))", tint: .pwSecondary)
        } else {
            chip(app.viewerScreenError == nil ? "Waiting" : "Unavailable", tint: .pwSecondary)
        }
    }

    private func chip(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule(style: .continuous).fill(tint.opacity(0.1)))
            .overlay(Capsule(style: .continuous).strokeBorder(tint.opacity(0.22), lineWidth: 1))
            .lineLimit(1)
    }
}

struct ScreenStatusLine: View {
    @EnvironmentObject private var app: AppModel
    let deviceName: String

    var body: some View {
        let state = app.viewerScreenState
        let text: String
        let tone: Color
        if let error = app.viewerScreenError {
            text = error
            tone = .pwAmber
        } else if state.live {
            text = "Live view — refreshes every few seconds while PhoneWatch is open on \(deviceName)."
            tone = .pwMint
        } else if state.pending {
            text = "Asking \(deviceName) for its screen. It arrives while PhoneWatch is open and in the foreground there."
            tone = .pwSecondary
        } else if let frame = app.viewerScreen {
            text = "Last captured \(PWFormatter.relative(frame.capturedAt)) · \(PWFormatter.clockTime(frame.capturedAt))."
            tone = .pwSecondary
        } else {
            text = "Tap Capture screen to see what's on \(deviceName). It works while PhoneWatch is open on that phone."
            tone = .pwSecondary
        }
        return Text(text)
            .font(.system(size: 12.5))
            .foregroundStyle(tone)
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Controls

struct ScreenControls: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        let state = app.viewerScreenState
        let live = state.live
        let pending = state.pending
        HStack(spacing: 10) {
            Button {
                Task { await app.requestViewerScreenCapture() }
            } label: {
                HStack(spacing: 7) {
                    if pending {
                        ProgressView().controlSize(.small).tint(Color.pwText)
                    } else {
                        Image(systemName: "camera.viewfinder")
                    }
                    Text(pending ? "Capturing…" : "Capture screen")
                }
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(Color.pwText)
                .frame(maxWidth: .infinity)
                .frame(height: 42)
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
            .disabled(pending || app.isDemo)

            Button {
                Task { await app.setViewerScreenLive(!live) }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: live ? "stop.fill" : "play.fill")
                    Text(live ? "Stop live" : "Live view")
                }
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(live ? Color.pwMintInk : Color.pwText)
                .frame(maxWidth: .infinity)
                .frame(height: 42)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(live ? Color.pwMint : Color.pwCardRaised)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(live ? Color.clear : Color.pwStrokeStrong, lineWidth: 1)
                )
            }
            .buttonStyle(PWPressButtonStyle())
            .disabled(app.isDemo)
        }
    }
}

// MARK: - Full-screen viewer

struct ScreenViewerSheet: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    private var deviceName: String {
        app.viewerPayload?.device.name ?? "the monitored phone"
    }

    var body: some View {
        ZStack {
            Color.pwBackground.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("REMOTE SCREEN")
                                .font(.system(size: 11, weight: .bold))
                                .tracking(1.25)
                                .foregroundStyle(Color.pwSecondary)
                            Text(deviceName)
                                .font(.system(size: 22, weight: .heavy))
                                .tracking(-0.4)
                                .foregroundStyle(Color.pwText)
                                .lineLimit(2)
                        }
                        Spacer(minLength: 8)
                        ScreenStatusChip()
                    }

                    ZStack {
                        if let frame = app.viewerScreen, frame.dataUrl.hasPrefix("data:image/") {
                            ScreenSnapshotImage(dataUrl: frame.dataUrl, contentMode: .fit)
                                .padding(8)
                        } else {
                            VStack(spacing: 10) {
                                if app.viewerScreenLoading {
                                    ProgressView().tint(Color.pwMint)
                                } else {
                                    Image(systemName: "display")
                                        .font(.system(size: 28, weight: .semibold))
                                        .foregroundStyle(Color.pwSecondary)
                                }
                                Text("No screen shared yet")
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(Color.pwText)
                                Text("Tap Capture screen below while PhoneWatch is open on \(deviceName).")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Color.pwSecondary)
                                    .multilineTextAlignment(.center)
                                    .lineSpacing(2)
                            }
                            .padding(24)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 320)
                    .frame(maxHeight: 560)
                    .background(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(Color.pwCard)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(Color.pwStroke, lineWidth: 1)
                    )

                    ScreenControls()
                    ScreenStatusLine(deviceName: deviceName)

                    if let snapshots = app.viewerScreen?.appScreens, !snapshots.isEmpty {
                        VStack(alignment: .leading, spacing: 9) {
                            Text("RECENT APP SCREENS")
                                .font(.system(size: 10.5, weight: .bold))
                                .tracking(1.1)
                                .foregroundStyle(Color.pwSecondary)
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 12) {
                                ForEach(snapshots) { snapshot in
                                    VStack(alignment: .leading, spacing: 5) {
                                        ScreenSnapshotImage(dataUrl: snapshot.dataUrl, contentMode: .fill)
                                            .frame(height: 250)
                                            .frame(maxWidth: .infinity)
                                            .clipped()
                                            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                                    .strokeBorder(Color.pwStroke, lineWidth: 1)
                                            )
                                        Text(snapshot.appName)
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(Color.pwText)
                                            .lineLimit(1)
                                        Text(PWFormatter.relative(snapshot.capturedAt))
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(Color.pwTertiary)
                                    }
                                }
                            }
                            Text("App-switcher snapshots from other apps on the phone, read with the sandbox bridge.")
                                .font(.system(size: 12))
                                .foregroundStyle(Color.pwTertiary)
                                .lineSpacing(2)
                        }
                    }

                    Text("The monitored phone captures its PhoneWatch screen while the app is open. App snapshots are the latest images each app saved in its app switcher.")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.pwTertiary)
                        .lineSpacing(2)
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, 34)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }

            VStack {
                HStack {
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color.pwText)
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(Color.pwCardRaised.opacity(0.92)))
                            .overlay(Circle().strokeBorder(Color.pwStrokeStrong, lineWidth: 1))
                    }
                    .accessibilityLabel("Close screen viewer")
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                Spacer()
            }
        }
        .preferredColorScheme(.dark)
        .task(id: app.viewerCode) {
            if !app.isDemo {
                await app.refreshViewerScreen()
            }
        }
    }
}

struct AppScreenDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let snapshot: AppScreenSnapshot

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            ScreenSnapshotImage(dataUrl: snapshot.dataUrl, contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack {
                HStack {
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(Color.white.opacity(0.16)))
                    }
                    .accessibilityLabel("Close app screen")
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)

                Spacer()

                VStack(alignment: .leading, spacing: 3) {
                    Text(snapshot.appName)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                    Text("Captured \(PWFormatter.dateTime(snapshot.capturedAt))")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.white.opacity(0.68))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .background(Color.black.opacity(0.45))
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Image

struct ScreenSnapshotImage: View {
    let dataUrl: String
    var contentMode: ContentMode = .fit

    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            Color.pwCardRaised
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else if failed {
                Image(systemName: "display")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.pwSecondary)
            } else {
                ProgressView()
                    .controlSize(.small)
                    .tint(Color.pwSecondary)
            }
        }
        .task(id: dataUrl) {
            failed = false
            let decoded = await Task.detached(priority: .userInitiated) {
                PhotoDecoder.image(from: dataUrl)
            }.value
            guard !Task.isCancelled else { return }
            if let decoded {
                image = decoded
                failed = false
            } else if image == nil {
                failed = true
            }
        }
    }
}
