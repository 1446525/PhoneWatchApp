//
//  ContentView.swift
//  PhoneWatch
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var isUnlocked = false

    var body: some View {
        ZStack {
            Color.pwBackground.ignoresSafeArea()

            if isUnlocked {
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
                .transition(.opacity)
            } else {
                ServerErrorDecoyView {
                    withAnimation(.easeInOut(duration: 0.32)) {
                        isUnlocked = true
                    }
                }
                .transition(.opacity)
            }
        }
        .preferredColorScheme(isUnlocked ? .dark : .light)
        .animation(.easeInOut(duration: 0.28), value: app.role)
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background, isUnlocked {
                isUnlocked = false
            }
            app.handleScenePhase(newPhase)
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(AppModel.shared)
        .environmentObject(AppModel.shared.monitor)
}
