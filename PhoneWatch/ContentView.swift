//
//  ContentView.swift
//  PhoneWatch
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Color.pwBackground.ignoresSafeArea()

            Group {
                switch app.role {
                case .some(.monitor):
                    MonitorHomeView()
                        .transition(.opacity)
                case .some(.viewer):
                    if app.isDemo || app.viewerPayload != nil || app.viewerCode != nil {
                        ViewerDashboardView()
                            .transition(.opacity)
                    } else {
                        ViewerPairView()
                            .transition(.opacity)
                    }
                case .none:
                    OnboardingView()
                        .transition(.opacity)
                }
            }
        }
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.28), value: app.role)
        .onChange(of: scenePhase) { _, newPhase in
            app.handleScenePhase(newPhase)
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(AppModel.shared)
        .environmentObject(AppModel.shared.monitor)
        .preferredColorScheme(.dark)
}
