//
//  OnboardingView.swift
//  PhoneWatch
//

import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        ZStack {
            Color.pwBackground.ignoresSafeArea()
            ambientGlow

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    Spacer(minLength: 44)

                    PWLogoMark(size: 92)
                        .shadow(color: Color.pwBlue.opacity(0.35), radius: 26, x: 0, y: 12)

                    Text("PhoneWatch")
                        .font(.system(size: 40, weight: .heavy))
                        .tracking(-1.2)
                        .foregroundStyle(Color.pwText)
                        .padding(.top, 20)

                    Text("Know what's happening on your other phone, wherever you are.")
                        .font(.system(size: 16.5, weight: .regular))
                        .foregroundStyle(Color.pwSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)
                        .padding(.top, 10)
                        .padding(.horizontal, 28)

                    VStack(spacing: 14) {
                        RoleCard(
                            icon: "antenna.radiowaves.left.and.right",
                            title: "Monitor this phone",
                            subtitle: "Share battery, location, browsing and screen time with your other phone.",
                            accent: .pwMint
                        ) {
                            app.selectRole(.monitor)
                        }

                        RoleCard(
                            icon: "eye.fill",
                            title: "View another phone",
                            subtitle: "Enter the pairing code shown on the phone you want to keep an eye on.",
                            accent: .pwBlue
                        ) {
                            app.selectRole(.viewer)
                        }
                    }
                    .padding(.top, 36)
                    .padding(.horizontal, 20)

                    Button {
                        app.startDemo()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "sparkles")
                            Text("Preview the dashboard")
                        }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.pwText)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.pwCard)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(Color.pwStroke, lineWidth: 1)
                        )
                    }
                    .buttonStyle(PWPressButtonStyle())
                    .padding(.top, 22)

                    HStack(spacing: 8) {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(Color.pwSecondary)
                        Text("Only someone with your pairing code can see your dashboard.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color.pwTertiary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 26)
                    .padding(.horizontal, 30)
                    .padding(.bottom, 28)
                }
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var ambientGlow: some View {
        ZStack {
            Circle()
                .fill(Color.pwBlue.opacity(0.16))
                .frame(width: 360, height: 360)
                .blur(radius: 90)
                .offset(x: 150, y: -300)
            Circle()
                .fill(Color.pwMint.opacity(0.07))
                .frame(width: 280, height: 280)
                .blur(radius: 90)
                .offset(x: -160, y: 360)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

private struct RoleCard: View {
    let icon: String
    let title: String
    let subtitle: String
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 15) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 48, height: 48)
                    .background(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .fill(accent.opacity(0.14))
                    )

                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Color.pwText)
                    Text(subtitle)
                        .font(.system(size: 14))
                        .foregroundStyle(Color.pwSecondary)
                        .lineSpacing(2.5)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.pwSecondary)
                    .padding(.top, 16)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color.pwCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Color.pwStroke, lineWidth: 1)
            )
        }
        .buttonStyle(PWPressButtonStyle())
    }
}

#Preview {
    OnboardingView()
        .environmentObject(AppModel.shared)
        .preferredColorScheme(.dark)
}
