//
//  ScreenCapture.swift
//  PhoneWatch
//
//  Captures the screen PhoneWatch is showing, including the built-in browser's page content,
//  so the paired dashboard can view it remotely.
//

import UIKit
import WebKit

struct CapturedScreen {
    let dataUrl: String
    let width: Int
    let height: Int
}

enum ScreenCapture {
    private static let maxWidth: CGFloat = 480
    private static let jpegQuality: CGFloat = 0.55

    /// Renders the key window into a JPEG data URL, small enough to upload with each capture.
    @MainActor
    static func captureKeyWindow() async -> CapturedScreen? {
        guard let window = activeWindow() else { return nil }
        let bounds = window.bounds
        guard bounds.width > 1, bounds.height > 1 else { return nil }

        let format = UIGraphicsImageRendererFormat()
        format.scale = min(window.screen.scale, 2)
        format.opaque = true
        var image = UIGraphicsImageRenderer(bounds: bounds, format: format).image { _ in
            window.drawHierarchy(in: bounds, afterScreenUpdates: true)
        }

        // WKWebView renders its page out of process, so its content can be missing from
        // drawHierarchy. Ask each visible web view for its own snapshot and paint it in place.
        let webViews = descendants(of: WKWebView.self, in: window).filter { webView in
            webView.window != nil && !webView.isHidden && webView.alpha > 0.01
        }
        for webView in webViews {
            guard let snapshot = await snapshot(of: webView) else { continue }
            let rect = webView.convert(webView.bounds, to: window)
            guard rect.width > 1, rect.height > 1, rect.intersects(bounds) else { continue }
            image = UIGraphicsImageRenderer(bounds: bounds, format: format).image { _ in
                image.draw(in: bounds)
                snapshot.draw(in: rect)
            }
        }

        let size = downscaledSize(for: image.size)
        guard let data = downscaledJPEG(from: image) else { return nil }
        return CapturedScreen(
            dataUrl: "data:image/jpeg;base64,\(data.base64EncodedString())",
            width: Int(size.width.rounded()),
            height: Int(size.height.rounded())
        )
    }

    @MainActor
    private static func activeWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for scene in scenes {
            if let key = scene.windows.first(where: { $0.isKeyWindow && !$0.isHidden }) {
                return key
            }
        }
        return scenes.flatMap(\.windows).first { !$0.isHidden }
    }

    @MainActor
    private static func snapshot(of webView: WKWebView) async -> UIImage? {
        await withCheckedContinuation { continuation in
            webView.takeSnapshot(with: nil) { image, _ in
                continuation.resume(returning: image)
            }
        }
    }

    @MainActor
    private static func descendants<T: UIView>(of type: T.Type, in root: UIView) -> [T] {
        var found: [T] = []
        if let match = root as? T {
            found.append(match)
        }
        for subview in root.subviews {
            found.append(contentsOf: descendants(of: type, in: subview))
        }
        return found
    }

    private static func downscaledSize(for size: CGSize) -> CGSize {
        guard size.width > maxWidth else { return size }
        let scale = maxWidth / size.width
        return CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    }

    private static func downscaledJPEG(from image: UIImage) -> Data? {
        let size = downscaledSize(for: image.size)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: jpegQuality)
    }

    // MARK: - App switcher snapshots

    /// Turns a saved app-switcher image from another app's container into a small JPEG preview.
    static func thumbnailJPEG(
        from data: Data,
        maxDimension: CGFloat = 360,
        quality: CGFloat = 0.5
    ) -> (dataUrl: String, width: Int, height: Int)? {
        guard let image = UIImage(data: data) else { return nil }
        let size = image.size
        guard size.width > 1, size.height > 1 else { return nil }
        let scale = min(1, maxDimension / max(size.width, size.height))
        let target = CGSize(
            width: max(1, (size.width * scale).rounded()),
            height: max(1, (size.height * scale).rounded())
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        guard let jpeg = resized.jpegData(compressionQuality: quality) else { return nil }
        return ("data:image/jpeg;base64,\(jpeg.base64EncodedString())", Int(target.width), Int(target.height))
    }
}
