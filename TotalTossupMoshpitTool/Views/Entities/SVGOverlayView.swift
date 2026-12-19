import SwiftUI
import WebKit

/// Draws an SVG over whatever is behind it, scaled to fit. WebKit does the
/// drawing so any SVG a browser can show works here. The SVG is loaded as an
/// image with scripting off, so nothing inside it can run.
struct SVGOverlayView: UIViewRepresentable {
    let svg: Data

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.backgroundColor = .clear
        view.scrollView.isScrollEnabled = false
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        guard context.coordinator.shown != svg else { return }
        context.coordinator.shown = svg
        view.loadHTMLString(Self.page(for: svg), baseURL: nil)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var shown: Data?
    }

    static func page(for svg: Data) -> String {
        """
        <!DOCTYPE html><html><head>
        <meta name="viewport" content="width=device-width, initial-scale=1, user-scalable=no">
        <style>
        html, body { margin: 0; height: 100%; background: transparent; overflow: hidden; }
        img { display: block; width: 100%; height: 100%; object-fit: contain; }
        </style></head><body>
        <img src="data:image/svg+xml;base64,\(svg.base64EncodedString())">
        </body></html>
        """
    }
}
