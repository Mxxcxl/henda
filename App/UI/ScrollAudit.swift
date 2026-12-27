#if DEBUG
import SwiftUI

/// Nur für den Simulator-Test (`-hendaAudit`): öffnet nacheinander alle Seiten, scrollt sie durch und schreibt auf,
/// ob eine Seite breiter ist als der Bildschirm. Dann ließe sie sich beim Scrollen seitlich verschieben.
@MainActor
enum ScrollAudit {
    static let routes = ["heute", "nacht", "nacht#woche", "nacht#monat", "essen", "essensplan", "koerper", "mehr", "figur", "figur?ansicht=muskeln", "figur?ansicht=aufbau",
                         "verlauf/restinghr", "verlauf/sleep", "verlauf/weight", "labor", "labor/ldl", "trends", "schlaf", "schlafnacht", "schlafplan", "henda-alter", "herz", "training",
                         "stress", "wetter", "herkunft", "dna-uebersicht", "gene", "rueckblick", "arztbericht", "messungen", "dokumente", "profile", "erfolge", "ernaehrung", "beschwerden"]

    static func runIfRequested(_ model: AppModel) {
        guard ProcessInfo.processInfo.arguments.contains("-hendaAudit") else { return }
        Task { @MainActor in
            var lines: [String] = ["Schrift \(UIApplication.shared.preferredContentSizeCategory.rawValue)"]
            for route in routes {
                guard let url = URL(string: "henda://" + route) else { continue }
                model.handleDeepLink(url)
                try? await Task.sleep(nanoseconds: 1_100_000_000)
                lines += await measure(route)
                write(lines, done: false)
            }
            write(lines, done: true)
        }
    }

    private static func write(_ lines: [String], done: Bool) {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("audit.txt")
        try? ((lines + (done ? ["FERTIG"] : [])).joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    private static func pages() -> [UIScrollView] {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        guard let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first else { return [] }
        var out: [UIScrollView] = []
        func walk(_ view: UIView) {
            if let s = view as? UIScrollView, s.bounds.height > 300, s.contentSize.height > s.bounds.height * 0.5 {
                let frame = s.convert(s.bounds, to: window)
                if frame.intersects(window.bounds), frame.width > 200 { out.append(s) }
            }
            view.subviews.forEach(walk)
        }
        walk(window)
        return out
    }

    /// Hilfe, wenn iOS seinen Aufbau ändert: was liegt überhaupt im Fenster?
    private static func tree() -> [String] {
        var out: [String] = []
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows {
                out.append("  Fenster \(type(of: window)) \(window.bounds.size) wichtig \(window.isKeyWindow)")
                func walk(_ view: UIView, _ depth: Int) {
                    let name = String(describing: type(of: view))
                    if view is UIScrollView || name.contains("Scroll") || depth < 6 {
                        out.append("  " + String(repeating: " ", count: depth) + name.prefix(70) + " \(view.frame) α\(view.alpha) \(view.isHidden ? "versteckt" : "") \((view as? UIScrollView).map { "Inhalt \($0.contentSize)" } ?? "")")
                    }
                    if out.count < 120 { view.subviews.forEach { walk($0, depth + 1) } }
                }
                walk(window, 0)
            }
        }
        return out
    }

    private static func measure(_ route: String) async -> [String] {
        var out: [String] = []
        for s in pages() where !String(describing: type(of: s)).contains("WK") {
            var widest = s.contentSize.width
            var culprits: Set<String> = []
            var y: CGFloat = 0
            for _ in 0..<14 {
                widest = max(widest, s.contentSize.width)
                func walk(_ view: UIView, _ depth: Int) {
                    if let inner = view as? UIScrollView, inner !== s { return }
                    let f = view.convert(view.bounds, to: s)
                    if f.maxX > s.bounds.width + 1 || f.minX < -1, f.width > 1, !view.isHidden {
                        culprits.insert("\(type(of: view)) x \(Int(f.minX))…\(Int(f.maxX)) h \(Int(f.height)) \(view.accessibilityLabel ?? "")")
                    }
                    if depth < 40 { view.subviews.forEach { walk($0, depth + 1) } }
                }
                walk(s, 0)
                let end = max(0, s.contentSize.height - s.bounds.height + s.adjustedContentInset.bottom)
                guard y < end else { break }
                y = min(end, y + s.bounds.height * 0.8)
                s.setContentOffset(CGPoint(x: s.contentOffset.x, y: y), animated: false)
                try? await Task.sleep(nanoseconds: 120_000_000)
            }
            let wide = widest > s.bounds.width + 0.5 || s.alwaysBounceHorizontal || s.adjustedContentInset.left + s.adjustedContentInset.right > 0.5
            out.append("\(wide ? "BREIT" : "ok") \(route): Inhalt \(widest) Seite \(s.bounds.width) Rand \(s.adjustedContentInset.left)/\(s.adjustedContentInset.right) hüpft-seitlich \(s.alwaysBounceHorizontal) sperre \(s.isDirectionalLockEnabled) x \(s.contentOffset.x)" + (culprits.isEmpty ? "" : "\n    " + culprits.sorted().prefix(6).joined(separator: "\n    ")))
        }
        return out.isEmpty ? ["? \(route): keine Seite gefunden"] + (route == "heute" ? tree() : []) : out
    }
}
#endif
