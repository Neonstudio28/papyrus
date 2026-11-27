import SwiftUI
import WebKit

/// Renders the bundled ASCII-gradient canvas from the local web resources.
struct GradientASCIIView: NSViewRepresentable {
    var colors: [String]
    var shape: String

    func makeCoordinator() -> Coordinator {
        Coordinator(colors: colors, shape: shape)
    }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.suppressesIncrementalRendering = false
        configuration.userContentController.add(context.coordinator, name: "corvidBackdrop")
        configuration.websiteDataStore = .nonPersistent()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true

        let webView = PassthroughWebView(frame: .zero, configuration: configuration)
        webView.setValue(false, forKey: "drawsBackground")
        webView.underPageBackgroundColor = .clear
        webView.allowsMagnification = false
        webView.allowsBackForwardNavigationGestures = false
        webView.navigationDelegate = context.coordinator
        context.coordinator.webView = webView

        let directory = Bundle.main.resourceURL?.appendingPathComponent("web")
            ?? Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/web")
        let page = directory.appendingPathComponent("gradient-ascii.html")
        if FileManager.default.isReadableFile(atPath: page.path) {
            webView.loadFileURL(page, allowingReadAccessTo: directory)
        }
        return webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        context.coordinator.update(colors: colors, shape: shape)
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        weak var webView: WKWebView?
        private var colors: [String]
        private var shape: String
        private var loaded = false

        init(colors: [String], shape: String) {
            self.colors = colors
            self.shape = shape
        }

        func update(colors: [String], shape: String) {
            guard colors != self.colors || shape != self.shape else { return }
            self.colors = colors
            self.shape = shape
            apply()
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            loaded = true
            apply()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                self?.apply()
            }
        }

        func apply() {
            guard loaded, let webView else { return }
            let colorsJSON = (try? JSONSerialization.data(withJSONObject: colors))
                .flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
            let script = """
            window.corvidSetBackdrop && window.corvidSetBackdrop({ colors: \(colorsJSON), shape: "\(shape)" });
            """
            webView.evaluateJavaScript(script, completionHandler: nil)
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            if let text = message.body as? String, text.hasPrefix("error") {
                NSLog("[backdrop] %@", text)
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            decisionHandler(navigationAction.request.url?.isFileURL == true ? .allow : .cancel)
        }
    }
}

/// The backdrop is decorative only: never let it swallow clicks or scrolling.
final class PassthroughWebView: WKWebView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
