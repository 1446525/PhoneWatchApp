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
        // A location relaunch happens in the background before any scene exists, so start the
        // monitor here to keep significant-change monitoring and syncing alive while the app is closed.
        _ = AppModel.shared
        return true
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
