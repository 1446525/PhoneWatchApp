//
//  BrowserController.swift
//  PhoneWatch
//

import Foundation
import WebKit
import UIKit
import Combine

/// A main-frame navigation stopped because the dashboard blocks its domain.
struct BlockedNavigation: Equatable {
    let host: String
    let matchedDomain: String
    let url: URL
}

@MainActor
final class BrowserController: NSObject, ObservableObject {
    @Published var addressText: String = ""
    @Published var isLoading = false
    @Published var currentURL: URL?
    @Published var pageTitle: String = "Browser"
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var errorMessage: String?
    @Published var blockedNavigation: BlockedNavigation?

    let webView: WKWebView
    var onVisit: ((URL, String?) -> Void)?

    private var lastAttemptedURL: URL?
    private var blockedDomains: [String] = []

    override init() {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.allowsInlineMediaPlayback = true
        configuration.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        self.webView = webView
        super.init()

        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
        webView.isOpaque = false
        let background = UIColor(red: 7 / 255, green: 18 / 255, blue: 38 / 255, alpha: 1)
        webView.backgroundColor = background
        webView.scrollView.backgroundColor = background
        webView.scrollView.keyboardDismissMode = .onDrag
        loadStartPage()
    }

    // MARK: - Navigation

    func destination(for input: String) -> URL? {
        let trimmed = input.pwTrimmed
        guard !trimmed.isEmpty else { return nil }

        if let url = URL(string: trimmed),
           let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https",
           url.host != nil {
            return url
        }

        if !trimmed.contains(where: { $0.isWhitespace }), trimmed.contains("."),
           let url = URL(string: "https://\(trimmed)"), url.host != nil {
            return url
        }

        var components = URLComponents(string: "https://www.google.com/search")
        components?.queryItems = [URLQueryItem(name: "q", value: trimmed)]
        return components?.url
    }

    func submitAddress() {
        let trimmed = addressText.pwTrimmed
        if trimmed.isEmpty {
            loadStartPage()
            return
        }
        guard let url = destination(for: trimmed) else { return }
        errorMessage = nil
        blockedNavigation = nil
        lastAttemptedURL = url
        webView.load(URLRequest(url: url))
    }

    func navigate(to url: URL) {
        errorMessage = nil
        blockedNavigation = nil
        lastAttemptedURL = url
        webView.load(URLRequest(url: url))
    }

    func goBack() {
        blockedNavigation = nil
        guard webView.canGoBack else { return }
        webView.goBack()
    }

    func goForward() {
        blockedNavigation = nil
        guard webView.canGoForward else { return }
        webView.goForward()
    }

    func reload() {
        if blockedNavigation != nil {
            retry()
            return
        }
        if webView.isLoading {
            webView.stopLoading()
            isLoading = false
            return
        }
        errorMessage = nil
        if currentURL != nil {
            webView.reload()
        } else {
            loadStartPage()
        }
    }

    func retry() {
        errorMessage = nil
        blockedNavigation = nil
        if let failed = lastAttemptedURL {
            webView.load(URLRequest(url: failed))
        } else if let currentURL {
            webView.load(URLRequest(url: currentURL))
        } else {
            loadStartPage()
        }
    }

    /// Leaves a blocked-page placeholder and returns to the previous page or the start page.
    func leaveBlockedPage() {
        if webView.canGoBack {
            goBack()
        } else {
            loadStartPage()
        }
    }

    /// Keeps the browser in step with the block list synced from the dashboard.
    func updateBlockedDomains(_ domains: [String]) {
        blockedDomains = DomainBlocking.normalizeList(domains)
        if let blocked = blockedNavigation, DomainBlocking.match(for: blocked.host, in: blockedDomains) == nil {
            blockedNavigation = nil
        }
    }

    func loadStartPage() {
        errorMessage = nil
        blockedNavigation = nil
        currentURL = nil
        addressText = ""
        pageTitle = "Browser"
        webView.loadHTMLString(Self.startPageHTML, baseURL: nil)
        refreshNavigationState()
    }

    private func updateFromWebView(recordVisit: Bool) {
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
        isLoading = webView.isLoading

        guard let url = webView.url,
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else {
            currentURL = nil
            return
        }

        currentURL = url
        addressText = url.absoluteString
        pageTitle = webView.title?.pwNilIfEmpty ?? PWFormatter.displayDomain(host)
        if recordVisit {
            onVisit?(url, webView.title)
        }
    }

    private func refreshNavigationState() {
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
        isLoading = webView.isLoading
    }

    private func friendlyMessage(for error: Error) -> String {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            switch nsError.code {
            case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost:
                return "You're offline. Check your connection and try again."
            case NSURLErrorTimedOut:
                return "The site took too long to respond."
            case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost, NSURLErrorDNSLookupFailed:
                return "That website couldn't be found."
            default:
                break
            }
        }
        return "The page couldn't be loaded. Check the address and try again."
    }

    // MARK: - Start page

    private static let startPageHTML = #"""
    <!doctype html>
    <html>
    <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
    <style>
      :root { color-scheme: dark; }
      * { box-sizing: border-box; -webkit-tap-highlight-color: transparent; }
      body {
        margin: 0; min-height: 100vh; background: #071226; color: #f4f8ff;
        font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "Segoe UI", sans-serif;
        display: flex; align-items: center; justify-content: center; padding: 26px 20px;
      }
      .wrap { width: 100%; max-width: 430px; }
      .badge {
        display: inline-flex; align-items: center; gap: 7px; padding: 7px 11px; border-radius: 999px;
        background: rgba(46,230,166,.1); border: 1px solid rgba(46,230,166,.24);
        color: #2ee6a6; font-size: 10.5px; font-weight: 700; letter-spacing: .13em;
      }
      .badge::before { content: ""; width: 6px; height: 6px; border-radius: 50%; background: #2ee6a6; }
      h1 { margin: 20px 0 8px; font-size: 36px; line-height: 1.02; letter-spacing: -.045em; font-weight: 780; }
      p.lede { margin: 0 0 24px; color: #93a7c8; font-size: 15px; line-height: 1.55; }
      form { display: flex; gap: 8px; margin-bottom: 14px; }
      input {
        flex: 1; min-width: 0; height: 50px; border-radius: 15px; border: 1px solid rgba(170,198,255,.18);
        background: #0e1f3a; color: #f4f8ff; padding: 0 15px; font-size: 16px; outline: none;
      }
      input::placeholder { color: #6f84a6; }
      input:focus { border-color: #2ee6a6; box-shadow: 0 0 0 3px rgba(46,230,166,.12); }
      button {
        height: 50px; padding: 0 18px; border: 0; border-radius: 15px; background: #2ee6a6; color: #04271d;
        font-size: 15px; font-weight: 700; font-family: inherit;
      }
      .links { display: grid; grid-template-columns: 1fr 1fr; gap: 10px; margin-top: 8px; }
      .links a {
        display: flex; align-items: center; gap: 10px; padding: 13px 14px; border-radius: 16px;
        background: #0e1f3a; border: 1px solid rgba(170,198,255,.1); color: #e8f0fe;
        text-decoration: none; font-size: 14px; font-weight: 600;
      }
      .links a span.mark {
        width: 28px; height: 28px; border-radius: 9px; display: grid; place-items: center;
        background: rgba(59,130,246,.2); color: #9ec2ff; font-weight: 800; font-size: 12px; flex: none;
      }
      .note {
        margin: 22px 0 0; padding: 13px 14px; border-radius: 15px; background: #0e1f3a;
        border: 1px solid rgba(170,198,255,.1); color: #93a7c8; font-size: 12.5px; line-height: 1.5;
      }
      .note strong { color: #f4f8ff; font-weight: 650; }
    </style>
    </head>
    <body>
      <div class="wrap">
        <div class="badge">PHONEWATCH BROWSER</div>
        <h1>Where to?</h1>
        <p class="lede">Search or type a web address in the bar above. Pages you open here show up on your paired dashboard.</p>
        <form action="https://www.google.com/search" method="get">
          <input name="q" type="search" placeholder="Search the web" autocomplete="off" autocapitalize="off" spellcheck="false">
          <button type="submit">Search</button>
        </form>
        <div class="links">
          <a href="https://en.wikipedia.org/"><span class="mark">W</span>Wikipedia</a>
          <a href="https://github.com/"><span class="mark">G</span>GitHub</a>
          <a href="https://www.apple.com/"><span class="mark">A</span>Apple</a>
          <a href="https://www.reddit.com/"><span class="mark">R</span>Reddit</a>
          <a href="https://www.bbc.com/news"><span class="mark">B</span>BBC News</a>
          <a href="https://news.ycombinator.com/"><span class="mark">Y</span>Hacker News</a>
        </div>
        <p class="note"><strong>Private by design.</strong> Only pages visited in this browser are logged, and they are visible only with your pairing code.</p>
      </div>
    </body>
    </html>
    """#
}

// MARK: - WKNavigationDelegate

extension BrowserController: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = navigationAction.request.url, let scheme = url.scheme?.lowercased() {
            if scheme == "http" || scheme == "https" {
                let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
                if isMainFrame, let host = url.host,
                   let matched = DomainBlocking.match(for: host, in: blockedDomains) {
                    lastAttemptedURL = url
                    errorMessage = nil
                    isLoading = false
                    blockedNavigation = BlockedNavigation(
                        host: host.lowercased(),
                        matchedDomain: matched,
                        url: url
                    )
                    currentURL = url
                    addressText = url.absoluteString
                    pageTitle = PWFormatter.displayDomain(host)
                    refreshNavigationState()
                    decisionHandler(.cancel)
                    return
                }
                blockedNavigation = nil
                lastAttemptedURL = url
            } else if scheme != "about" && scheme != "data" && scheme != "blob" {
                if scheme == "mailto" || scheme == "tel" {
                    UIApplication.shared.open(url)
                }
                decisionHandler(.cancel)
                return
            }
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        errorMessage = nil
        isLoading = true
        refreshNavigationState()
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        isLoading = true
        updateFromWebView(recordVisit: false)
        refreshNavigationState()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
        errorMessage = nil
        updateFromWebView(recordVisit: true)
        refreshNavigationState()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handleFailure(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleFailure(error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        isLoading = false
        errorMessage = "The page stopped responding. Try loading it again."
    }

    private func handleFailure(_ error: Error) {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && (nsError.code == NSURLErrorCancelled || nsError.code == 102) {
            return
        }
        isLoading = false
        errorMessage = friendlyMessage(for: error)
        refreshNavigationState()
    }
}

// MARK: - WKUIDelegate

extension BrowserController: WKUIDelegate {
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
            webView.load(URLRequest(url: url))
        }
        return nil
    }
}
