//
//  ServerErrorDecoyView.swift
//  PhoneWatch
//

import SwiftUI

/// A believable "server unreachable" screen shown before the app is unlocked.
/// Tapping the 404 five times quickly asks for the access code.
struct ServerErrorDecoyView: View {
    let onUnlock: () -> Void

    @State private var tapTimes: [Date] = []
    @State private var isShowingCodePrompt = false
    @State private var isRetrying = false
    @State private var retryTask: Task<Void, Never>?

    private let unlockCode = "404"
    private let requiredTaps = 5
    private let tapWindow: TimeInterval = 2.5

    private let ink = Color(hex: 0x202124)
    private let mutedInk = Color(hex: 0x5F6368)
    private let faintInk = Color(hex: 0x9AA0A6)
    private let surface = Color(hex: 0xF1F3F4)
    private let accent = Color(hex: 0x1A73E8)

    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()

            VStack(spacing: 0) {
                wordmark
                    .padding(.top, 18)

                Spacer(minLength: 24)

                if isRetrying {
                    retryState
                } else {
                    errorState
                }

                Spacer(minLength: 24)

                footer
                    .padding(.bottom, 18)
            }
            .padding(.horizontal, 24)
        }
        .overlay {
            if isShowingCodePrompt {
                AccessCodePrompt(
                    onUnlock: {
                        isShowingCodePrompt = false
                        onUnlock()
                    },
                    onCancel: {
                        withAnimation(.easeOut(duration: 0.18)) {
                            isShowingCodePrompt = false
                        }
                    }
                )
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: isShowingCodePrompt)
        .onDisappear {
            retryTask?.cancel()
        }
    }

    private var wordmark: some View {
        (
            Text("g").foregroundStyle(Color(hex: 0x4285F4))
            + Text("o").foregroundStyle(Color(hex: 0xEA4335))
            + Text("o").foregroundStyle(Color(hex: 0xFBBC05))
            + Text("g").foregroundStyle(Color(hex: 0x4285F4))
            + Text("l").foregroundStyle(Color(hex: 0x34A853))
            + Text("e").foregroundStyle(Color(hex: 0xEA4335))
        )
        .font(.system(size: 30, weight: .bold))
        .tracking(-1.2)
        .accessibilityLabel("google")
    }

    private var errorState: some View {
        VStack(spacing: 0) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 38, weight: .medium))
                .foregroundStyle(mutedInk)
                .frame(width: 96, height: 96)
                .background(Circle().fill(surface))

            VStack(spacing: 2) {
                Text("Error connecting to server")
                    .foregroundStyle(ink)
                HStack(spacing: 0) {
                    Text("(")
                        .foregroundStyle(ink)
                    Button(action: registerTap) {
                        Text("404")
                            .foregroundStyle(accent)
                            .padding(.horizontal, 2)
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(DecoyTapButtonStyle())
                    .accessibilityLabel("404")
                    Text(")")
                        .foregroundStyle(ink)
                }
            }
            .font(.system(size: 23, weight: .semibold))
            .multilineTextAlignment(.center)
            .padding(.top, 26)

            Text("The server returned a 404 Not Found response. Check your connection and try again.")
                .font(.system(size: 15))
                .foregroundStyle(mutedInk)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 320)
                .padding(.top, 12)

            Button(action: retry) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 14, weight: .semibold))
                    Text("Try again")
                }
                .font(.system(size: 15.5, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 26)
                .frame(height: 48)
                .background(
                    Capsule(style: .continuous)
                        .fill(accent)
                )
            }
            .buttonStyle(PWPressButtonStyle())
            .padding(.top, 26)

            Text("ERR_HTTP_404 · REF 8F2C-19A4")
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(faintInk)
                .padding(.top, 22)
        }
    }

    private var retryState: some View {
        VStack(spacing: 18) {
            ProgressView()
                .controlSize(.large)
                .tint(accent)
            Text("Connecting…")
                .font(.system(size: 15.5, weight: .medium))
                .foregroundStyle(mutedInk)
        }
        .frame(minHeight: 310)
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(faintInk)
                .frame(width: 5, height: 5)
            Text("Server: edge-04 · 404 Not Found")
                .font(.system(size: 11.5))
                .foregroundStyle(faintInk)
        }
        .accessibilityHidden(true)
    }

    private func registerTap() {
        guard !isShowingCodePrompt, !isRetrying else { return }
        let now = Date()
        tapTimes = tapTimes.filter { now.timeIntervalSince($0) <= tapWindow }
        tapTimes.append(now)

        if tapTimes.count >= requiredTaps {
            tapTimes.removeAll()
            withAnimation(.easeOut(duration: 0.18)) {
                isShowingCodePrompt = true
            }
        }
    }

    private func retry() {
        guard !isRetrying else { return }
        tapTimes.removeAll()
        retryTask?.cancel()
        withAnimation(.easeInOut(duration: 0.2)) {
            isRetrying = true
        }
        retryTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1400))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                isRetrying = false
            }
        }
    }
}

// MARK: - Access code prompt

private struct AccessCodePrompt: View {
    let onUnlock: () -> Void
    let onCancel: () -> Void

    @State private var code = ""
    @State private var showsError = false
    @FocusState private var isCodeFocused: Bool

    private let expectedCode = "404"
    private let ink = Color(hex: 0x202124)
    private let mutedInk = Color(hex: 0x5F6368)
    private let surface = Color(hex: 0xF1F3F4)
    private let accent = Color(hex: 0x1A73E8)
    private let danger = Color(hex: 0xD93025)

    var body: some View {
        ZStack {
            Color.black.opacity(0.38)
                .ignoresSafeArea()
                .onTapGesture(perform: onCancel)

            VStack(spacing: 0) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(accent.opacity(0.1)))

                Text("Enter access code")
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(ink)
                    .padding(.top, 16)

                Text("Enter the code to continue.")
                    .font(.system(size: 14))
                    .foregroundStyle(mutedInk)
                    .padding(.top, 5)

                TextField("Code", text: $code)
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .foregroundStyle(ink)
                    .tint(accent)
                    .multilineTextAlignment(.center)
                    .keyboardType(.numberPad)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($isCodeFocused)
                    .padding(.horizontal, 18)
                    .frame(height: 60)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(
                                showsError ? danger.opacity(0.75) : (isCodeFocused ? accent : Color.clear),
                                lineWidth: 1.5
                            )
                    )
                    .padding(.top, 22)
                    .onChange(of: code) { _, newValue in
                        let filtered = String(newValue.filter(\.isNumber).prefix(6))
                        if filtered != newValue {
                            code = filtered
                        }
                        if showsError, !filtered.isEmpty {
                            showsError = false
                        }
                    }
                    .onSubmit(attemptUnlock)
                    .accessibilityIdentifier("accessCodeField")

                Text(showsError ? "Incorrect code. Try again." : " ")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(danger)
                    .opacity(showsError ? 1 : 0)
                    .padding(.top, 8)

                HStack(spacing: 10) {
                    Button(action: onCancel) {
                        Text("Cancel")
                            .font(.system(size: 15.5, weight: .semibold))
                            .foregroundStyle(mutedInk)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .fill(surface)
                            )
                    }
                    .buttonStyle(PWPressButtonStyle())

                    Button(action: attemptUnlock) {
                        Text("Unlock")
                            .font(.system(size: 15.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .fill(code.isEmpty ? accent.opacity(0.45) : accent)
                            )
                    }
                    .buttonStyle(PWPressButtonStyle())
                    .disabled(code.isEmpty)
                    .accessibilityIdentifier("unlockButton")
                }
                .padding(.top, 8)
            }
            .padding(24)
            .frame(maxWidth: 350)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Color.white)
            )
            .shadow(color: .black.opacity(0.18), radius: 30, x: 0, y: 14)
            .padding(.horizontal, 24)
        }
        .task {
            try? await Task.sleep(for: .milliseconds(180))
            isCodeFocused = true
        }
    }

    private func attemptUnlock() {
        let entered = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if entered == expectedCode {
            isCodeFocused = false
            onUnlock()
        } else {
            showsError = true
            code = ""
            isCodeFocused = true
        }
    }
}

private struct DecoyTapButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .opacity(configuration.isPressed ? 0.55 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

#Preview {
    ServerErrorDecoyView(onUnlock: {})
}
