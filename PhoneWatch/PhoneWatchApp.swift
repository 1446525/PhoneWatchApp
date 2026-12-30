//
//  PhoneWatchApp.swift
//  PhoneWatch
//

import SwiftUI
import UIKit

@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        BackgroundRefresh.shared.register()
        _ = ViewerAlertNotifications.shared
        // A location relaunch happens in the background before any scene exists, so start the
        // monitor here to keep significant-change monitoring and syncing alive while the app is closed.
        _ = AppModel.shared
        if launchOptions?[.location] != nil, AppModel.shared.monitor.registration != nil {
            reopenOnScreenAfterRelaunch()
        }
        return true
    }

    /// iOS relaunched PhoneWatch in the background because the phone moved. Ask the system to open
    /// the app itself so it comes back on screen after being force closed.
    private func reopenOnScreenAfterRelaunch() {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard let url = URL(string: "phonewatch://reopen") else { return }
            _ = await UIApplication.shared.open(url)
        }
    }
}

@main
struct PhoneWatchApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var app = AppModel.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(app)
                .environmentObject(app.monitor)
                .tint(.pwMint)
        }
    }
}
