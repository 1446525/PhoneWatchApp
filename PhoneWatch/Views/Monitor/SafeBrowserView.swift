//
//  SafeBrowserView.swift
//  PhoneWatch
//

import SwiftUI
import WebKit

struct SafeBrowserView: View {
    @EnvironmentObject private var monitor: MonitorEngine
    @StateObject private var browser = BrowserController()
    @FocusState private var addressFocused: Bool

    /// When set, an ellipsis menu button appears in the navigation bar and calls this closure.
    var onAdminRequest: (() -> Void)? = nil

    var body: some View {
        ZStack {
            Color.pwBackground.ignoresSafeArea()

            VStack(spacing: 0) {
                addressBar
                progressLine

                ZStack {
                    WebViewContainer(webView: browser.webView)
                        .opacity(browser.errorMessage == nil && browser.blockedNavigation == nil ? 1 : 0.12)

                    if let blocked = browser.blockedNavigation {
                        blockedOverlay(blocked)
                    } else if let message = browser.errorMessage {
                        errorOverlay(message)
                    }
                }
            }
        }
        .navigationTitle(browser.currentURL == nil ? "Browser" : browser.pageTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.pwBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            if let onAdminRequest {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        onAdminRequest()
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color.pwText)
                    }
                    .accessibilityLabel("Browser menu")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    browser.reload()
                } label: {
                    Image(systemName: browser.isLoading ? "xmark" : "arrow.clockwise")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.pwText)
                }
                .accessibilityLabel(browser.isLoading ? "Stop loading" : "Reload page")
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Go") {
                    submit()
                }
                .fontWeight(.semibold)
            }
        }
        .onAppear {
            browser.updateBlockedDomains(monitor.blockedDomains)
            browser.onVisit = { url, title in
                monitor.recordVisit(url: url, title: title)
            }
        }
        .onChange(of: monitor.blockedDomains) { _, domains in
            browser.updateBlockedDomains(domains)
        }
    }

    private var addressBar: some View {
        HStack(spacing: 6) {
            Button {
                browser.goBack()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.pwText)
                    .frame(width: 28, height: 38)
                    .contentShape(Rectangle())
            }
            .disabled(!browser.canGoBack)
            .opacity(browser.canGoBack ? 1 : 0.3)

            Button {
                browser.goForward()
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.pwText)
                    .frame(width: 28, height: 38)
                    .contentShape(Rectangle())
            }
            .disabled(!browser.canGoForward)
            .opacity(browser.canGoForward ? 1 : 0.3)

            HStack(spacing: 8) {
                Image(systemName: browser.currentURL == nil ? "magnifyingglass" : "lock.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.pwSecondary)

                TextField("Search or enter website", text: $browser.addressText)
                    .font(.system(size: 14.5))
                    .foregroundStyle(Color.pwText)
                    .tint(Color.pwMint)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.webSearch)
                    .submitLabel(.go)
                    .focused($addressFocused)
                    .onSubmit {
                        submit()
                    }

                if addressFocused && !browser.addressText.isEmpty {
                    Button {
                        browser.addressText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(Color.pwSecondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear address")
                }
            }
            .padding(.horizontal, 11)
            .frame(height: 40)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Color.pwCard)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(addressFocused ? Color.pwMint.opacity(0.65) : Color.pwStroke, lineWidth: 1)
            )

            Button {
                submit()
            } label: {
                Image(systemName: "arrow.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color.pwMintInk)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.pwMint))
            }
            .buttonStyle(PWPressButtonStyle())
            .accessibilityLabel("Go")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.pwBackground)
    }

    @ViewBuilder
    private var progressLine: some View {
        if browser.isLoading {
            ProgressView()
                .progressViewStyle(.linear)
                .tint(Color.pwMint)
                .frame(height: 2)
        } else {
            Rectangle()
                .fill(Color.pwStroke)
                .frame(height: 1)
        }
    }

    private func blockedOverlay(_ blocked: BlockedNavigation) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Color.pwAmber)
                .frame(width: 54, height: 54)
                .background(
                    RoundedRectangle(cornerRadius: 17, style: .continuous)
                        .fill(Color.pwAmber.opacity(0.12))
                )
            Text("Website blocked")
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(Color.pwText)
            Text(blocked.host)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.pwText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.pwCardRaised)
                )
            Text(blocked.matchedDomain == blocked.host
                 ? "This domain is on the block list from your paired dashboard."
                 : "This site matches \(blocked.matchedDomain), which is on the block list from your paired dashboard.")
                .font(.system(size: 14))
                .foregroundStyle(Color.pwSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            Button("Back to browsing") {
                browser.leaveBlockedPage()
            }
            .buttonStyle(PWPrimaryButtonStyle())
            .frame(maxWidth: 200)
            .padding(.top, 4)
        }
        .pwCard(padding: 24, radius: 24)
        .padding(.horizontal, 28)
        .padding(.top, 40)
    }

    private func errorOverlay(_ message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Color.pwAmber)
                .frame(width: 54, height: 54)
                .background(
                    RoundedRectangle(cornerRadius: 17, style: .continuous)
                        .fill(Color.pwAmber.opacity(0.12))
                )
            Text("Couldn't load that page")
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(Color.pwText)
            Text(message)
                .font(.system(size: 14))
                .foregroundStyle(Color.pwSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(2)
            Button("Try again") {
                browser.retry()
            }
            .buttonStyle(PWPrimaryButtonStyle())
            .frame(maxWidth: 180)
            .padding(.top, 4)
        }
        .pwCard(padding: 24, radius: 24)
        .padding(.horizontal, 28)
        .padding(.top, 40)
    }

    private func submit() {
        addressFocused = false
        browser.submitAddress()
    }
}

struct WebViewContainer: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView {
        webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
