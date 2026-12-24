import SwiftUI
import WebKit

/// Die 3D-Figur (web/js/koerper3d.js) in einer durchsichtigen Webansicht: derselbe Betrachter wie in der Web-App.
/// Alles liegt in der App, es wird nichts aus dem Netz geladen.
@MainActor
@Observable
final class FigureController: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    /// Je eine Figur für Startseite und Detailseite, damit nichts neu geladen werden muss.
    static let home = FigureController()
    static let detail = FigureController()

    private(set) var ready = false
    /// Gerät kann die Figur nicht zeichnen.
    private(set) var failed = false
    /// Vergrößert: Dann gibt es den Knopf „Ganz zeigen“. Die Seite lässt sich trotzdem immer weiter scrollen.
    private(set) var zoomed = false

    @ObservationIgnored var onPick: ((String?) -> Void)?
    @ObservationIgnored private var state: String?
    @ObservationIgnored private var shown = true
    @ObservationIgnored private var started = false
    @ObservationIgnored private(set) lazy var web: WKWebView = makeWeb()

    private func makeWeb() -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.suppressesIncrementalRendering = true
        config.userContentController.add(self, name: "henda")
        let view = WKWebView(frame: .zero, configuration: config)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.backgroundColor = .clear
        view.scrollView.isScrollEnabled = false
        view.scrollView.bounces = false
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.allowsLinkPreview = false
        view.navigationDelegate = self
        return view
    }

    func start() {
        guard !started else { return }
        started = true
        guard let html = Self.page() else {
            failed = true
            return
        }
        web.loadHTMLString(html, baseURL: nil)
    }

    private static func page() -> String? {
        func script(_ name: String) -> String? {
            guard let url = Bundle.main.url(forResource: name, withExtension: "js"), let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
            // Module → einfaches Skript.
            return text.replacingOccurrences(of: "export const ", with: "const ").replacingOccurrences(of: "export function ", with: "function ")
        }
        guard let data = script("koerper3d-daten"), let viewer = script("koerper3d") else { return nil }
        let calm = UIAccessibility.isReduceMotionEnabled ? "true" : "false"
        return """
        <!doctype html><html><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
        <style>html,body{margin:0;height:100%;background:transparent;overflow:hidden;-webkit-user-select:none;user-select:none;-webkit-touch-callout:none;-webkit-tap-highlight-color:transparent}
        #h{position:absolute;inset:0}</style></head><body><div id="h"></div>
        <script>\(data)</script><script>\(viewer)</script>
        <script>
        const send=(m)=>webkit.messageHandlers.henda.postMessage(m);
        const css=document.createElement('style');css.textContent=FIGURE_CSS;document.head.append(css);
        let fig=null;try{fig=createFigure(document.getElementById('h'),BODY,{calm:\(calm),scroll:true,onPick:(id)=>send({pick:id===null?'':String(id)}),onZoom:(z)=>send({zoom:z})});}catch(e){}
        window.henda=fig;send({ready:!!fig});
        </script></body></html>
        """
    }

    /// Neuer Zustand als JSON (Core/Body/BodyMap.swift, `FigureState`).
    func set(_ json: String) {
        guard json != state else { return }
        state = json
        if ready { run("henda.set(\(json))") }
    }

    func show(_ on: Bool) {
        shown = on
        if ready { run("henda.show(\(on))") }
    }

    func flip() { run("henda.flip()") }
    func reset() { run("henda.reset()") }
    func zoom(by factor: Double) { run("henda.zoomBy(\(factor))") }

    private func run(_ js: String) {
        guard ready else { return }
        web.evaluateJavaScript(js + ";0", completionHandler: nil)
    }

    nonisolated func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        MainActor.assumeIsolated {
            guard let body = message.body as? [String: Any] else { return }
            if let ok = body["ready"] as? Bool {
                ready = ok
                failed = !ok
                if ok {
                    if let state { run("henda.set(\(state))") }
                    run("henda.show(\(shown))")
                }
            } else if let id = body["pick"] as? String {
                onPick?(id.isEmpty ? nil : id)
            } else if let z = body["zoom"] as? Bool {
                zoomed = z
            }
        }
    }

    nonisolated func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // iOS räumt Webansichten im Hintergrund ab: neu laden, Zustand bleibt.
        MainActor.assumeIsolated {
            ready = false
            zoomed = false
            started = false
            start()
        }
    }
}

struct Figure3DView: View {
    let controller: FigureController
    let state: String
    var onPick: (String?) -> Void = { _ in }

    var body: some View {
        ZStack {
            if controller.failed {
                Image(systemName: "figure.stand")
                    .font(.system(size: 160, weight: .ultraLight))
                    .foregroundStyle(Theme.textTertiary)
            } else {
                FigureHost(web: controller.web)
                    .opacity(controller.ready ? 1 : 0)
                    .animation(.easeOut(duration: 0.5), value: controller.ready)
                if !controller.ready { ProgressView().tint(.white) }
            }
        }
        .onAppear {
            controller.onPick = onPick
            controller.start()
            controller.set(state)
            controller.show(true)
        }
        .onDisappear { controller.show(false) }
        .onChange(of: state) { _, new in controller.set(new) }
        .accessibilityLabel("Körperfigur")
    }
}

private struct FigureHost: UIViewRepresentable {
    let web: WKWebView

    /// Ein Finger scrollt die Seite, zwei Finger bewegen die Figur – ohne Sperre, die hängen bleiben könnte.
    private final class Box: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            var above = superview
            while let view = above, !(view is UIScrollView) { above = view.superview }
            (above as? UIScrollView)?.panGestureRecognizer.maximumNumberOfTouches = 1
        }
    }

    func makeUIView(context: Context) -> UIView {
        let box = Box()
        box.backgroundColor = .clear
        attach(to: box)
        return box
    }

    func updateUIView(_ box: UIView, context: Context) {
        if web.superview !== box { attach(to: box) }
    }

    private func attach(to box: UIView) {
        web.removeFromSuperview()
        web.frame = box.bounds
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        box.addSubview(web)
    }
}
