//
//  ViewerPairView.swift
//  PhoneWatch
//

import SwiftUI
import UIKit

struct ViewerPairView: View {
    @EnvironmentObject private var app: AppModel
    @State private var code = ""
    @State private var permaConnect = false
    @State private var localError: String?
    @FocusState private var codeFocused: Bool

    private var errorText: String? {
        localError ?? app.viewerError
    }

    var body: some View {
        ZStack {
            Color.pwBackground.ignoresSafeArea()
            glow

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        app.backToRolePicker()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 14, weight: .bold))
                            Text("Back")
                                .font(.system(size: 15, weight: .semibold))
                        }
                        .foregroundStyle(Color.pwSecondary)
                        .padding(.vertical, 8)
                        .padding(.trailing, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)

                    VStack(alignment: .leading, spacing: 0) {
                        Image(systemName: "key.horizontal.fill")
                            .font(.system(size: 25, weight: .semibold))
                            .foregroundStyle(Color.pwMint)
                            .frame(width: 64, height: 64)
                            .background(
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .fill(Color.pwMint.opacity(0.12))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .strokeBorder(Color.pwMint.opacity(0.25), lineWidth: 1)
                            )
                            .padding(.top, 28)
                    }

                    Text("View another phone")
                        .font(.system(size: 36, weight: .heavy))
                        .tracking(-1)
                        .foregroundStyle(Color.pwText)
                        .padding(.top, 22)

                    Text("Enter the 8-character pairing code from PhoneWatch on your other phone.")
                        .font(.system(size: 16))
                        .foregroundStyle(Color.pwSecondary)
                        .lineSpacing(3)
                        .padding(.top, 10)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("PAIRING CODE")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(1.25)
                            .foregroundStyle(Color.pwSecondary)
                        TextField("ABCD-2345", text: $code)
                            .font(.system(size: 30, weight: .heavy, design: .monospaced))
                            .tracking(2)
                            .foregroundStyle(Color.pwText)
                            .tint(Color.pwMint)
                            .multilineTextAlignment(.center)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .keyboardType(.asciiCapable)
                            .submitLabel(.go)
                            .focused($codeFocused)
                            .onSubmit {
                                connect()
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 72)
                            .background(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(Color.pwCardRaised)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(codeFocused ? Color.pwMint.opacity(0.75) : Color.pwStrokeStrong, lineWidth: 1.5)
                            )
                            .onChange(of: code) { _, newValue in
                                let raw = APIClient.normalizeCode(newValue)
                                let formatted: String
                                if raw.count > 4 {
                                    formatted = String(raw.prefix(4)) + "-" + String(raw.dropFirst(4))
                                } else {
                                    formatted = raw
                                }
                                if formatted != newValue {
                                    code = formatted
                                }
                                if localError != nil {
                                    localError = nil
                                }
                                if app.viewerError != nil {
                                    app.viewerError = nil
                                }
                            }
                        Text("On the other phone, choose Monitor this phone to get a code.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color.pwTertiary)
                            .lineSpacing(2)
                    }
                    .padding(.top, 28)

                    if let errorText {
                        HStack(alignment: .top, spacing: 9) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.pwAmber)
                                .padding(.top, 1)
                            Text(errorText)
                                .font(.system(size: 13.5))
                                .foregroundStyle(Color(hex: 0xFFE1B5))
                                .lineSpacing(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(13)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.pwAmber.opacity(0.1))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(Color.pwAmber.opacity(0.28), lineWidth: 1)
                        )
                        .padding(.top, 16)
                    }

                    Button {
                        permaConnect.toggle()
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: permaConnect ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 21, weight: .semibold))
                                .foregroundStyle(permaConnect ? Color.pwMint : Color.pwSecondary)
                                .padding(.top, 1)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Perma-connect")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Color.pwText)
                                Text("Keep this phone permanently connected. Even if it powers off or restarts, tap Connect to phone and it reconnects.")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(Color.pwSecondary)
                                    .lineSpacing(2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.pwCard)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(permaConnect ? Color.pwMint.opacity(0.45) : Color.pwStroke, lineWidth: 1)
                        )
                    }
                    .buttonStyle(PWPressButtonStyle())
                    .padding(.top, 16)
                    .accessibilityLabel("Perma-connect")
                    .accessibilityValue(permaConnect ? "On" : "Off")

                    Button {
                        connect()
                    } label: {
                        if app.viewerLoading {
                            HStack(spacing: 9) {
                                ProgressView()
                                    .tint(Color.pwMintInk)
                                Text("Looking up phone…")
                            }
                        } else {
                            Text("View dashboard")
                        }
                    }
                    .buttonStyle(PWPrimaryButtonStyle())
                    .disabled(app.viewerLoading)
                    .padding(.top, 20)

                    HStack(spacing: 12) {
                        Rectangle()
                            .fill(Color.pwStroke)
                            .frame(height: 1)
                        Text("OR")
                            .font(.system(size: 10.5, weight: .bold))
                            .tracking(1.2)
                            .foregroundStyle(Color.pwTertiary)
                        Rectangle()
                            .fill(Color.pwStroke)
                            .frame(height: 1)
                    }
                    .padding(.vertical, 18)

                    Button {
                        app.startDemo()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "sparkles")
                            Text("Preview with demo data")
                        }
                    }
                    .buttonStyle(PWSecondaryButtonStyle())

                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "globe")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.pwSecondary)
                            .padding(.top, 1)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Prefer a bigger screen?")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.pwSecondary)
                            Link(destination: APIClient.baseURL) {
                                Text("Open the web dashboard in any browser")
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(Color.pwMint)
                            }
                        }
                    }
                    .padding(.top, 24)
                    .padding(.bottom, 28)
                }
                .padding(.horizontal, 22)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear {
            if let saved = app.viewerCode, code.isEmpty {
                code = PWFormatter.formatCode(saved)
            }
            permaConnect = app.viewerPermaConnect
        }
    }

    private var glow: some View {
        ZStack {
            Circle()
                .fill(Color.pwBlue.opacity(0.16))
                .frame(width: 340, height: 340)
                .blur(radius: 90)
                .offset(x: 150, y: -280)
            Circle()
                .fill(Color.pwMint.opacity(0.07))
                .frame(width: 260, height: 260)
                .blur(radius: 90)
                .offset(x: -150, y: 380)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private func connect() {
        codeFocused = false
        let raw = APIClient.normalizeCode(code)
        guard raw.count == 8 else {
            localError = "Enter the full 8-character code from the monitored phone."
            return
        }
        localError = nil
        Task {
            _ = await app.startViewer(rawCode: raw, permaConnect: permaConnect)
        }
    }
}

#Preview {
    ViewerPairView()
        .environmentObject(AppModel.shared)
        .preferredColorScheme(.dark)
}
