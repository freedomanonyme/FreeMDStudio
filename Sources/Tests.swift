// Automated tests (development only): scripts/test.sh runs the app with FMV_TEST_SCRIPT and FMV_TEST_OUT.
import Cocoa
import WebKit

enum Tests {
    static func swiftChecks() -> [[String: Any]] {
        func check(_ name: String, _ ok: Bool, _ detail: String = "") -> [String: Any] { ["name": name, "ok": ok, "detail": detail] }
        // Control + scroll wheel (one notch up, then two down) changes the text size, like Word.
        func wheel(_ lines: Int32, _ flags: CGEventFlags) -> NSEvent {
            let e = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: lines, wheel2: 0, wheel3: 0)!
            e.flags = flags
            return NSEvent(cgEvent: e)!
        }
        let w = ZoomWebView(frame: NSRect(x: 0, y: 0, width: 200, height: 200), configuration: WKWebViewConfiguration())
        let physical: (Int32) -> Int32 = { n in wheel(n, []).isDirectionInvertedFromDevice ? -n : n }
        w.scrollWheel(with: wheel(physical(1), .maskControl)); let up = w.pageZoom
        w.scrollWheel(with: wheel(physical(-1), .maskControl)); w.scrollWheel(with: wheel(physical(-1), .maskControl)); let down = w.pageZoom
        w.scrollWheel(with: wheel(physical(1), [])); let plain = w.pageZoom
        w.scrollWheel(with: wheel(physical(1), .maskCommand)); let cmd = w.pageZoom
        for _ in 0..<40 { w.zoom(by: 0.1) }; let top = w.pageZoom
        return [
            check("Contrôle + molette vers le haut agrandit le texte", up > 1.05, "\(up)"),
            check("Contrôle + molette vers le bas réduit le texte", down < 0.95, "\(down)"),
            check("molette sans touche : défilement, taille inchangée", plain == down, "\(plain)"),
            check("Commande + molette agrandit aussi", cmd > plain, "\(cmd)"),
            check("taille du texte plafonnée à 300 %", top == ZoomWebView.maxZoom, "\(top)"),
            check("version 1.10.0 > 1.9.2", Updater.isNewer("1.10.0", than: "1.9.2")),
            check("version 1.3.0 > 1.2.9", Updater.isNewer("1.3.0", than: "1.2.9")),
            check("version 1.3 = 1.3.0 (pas plus récente)", !Updater.isNewer("1.3", than: "1.3.0")),
            check("notes de version en texte simple", Updater.plain("- **Gras** et `code` [lien](http://x)") == "• Gras et code lien",
                  Updater.plain("- **Gras** et `code` [lien](http://x)")),
        ]
    }

    // A Control + wheel event handed to the window, which hit-tests and routes it to the view under the pointer,
    // as it does for the mouse. (An event detached from a window carries its point in window coordinates here.)
    static func finish(js: [[String: Any]], viewer: Viewer) {
        let web = viewer.web, win = viewer.window
        web.pageZoom = 1
        let mid = web.convert(NSPoint(x: web.bounds.midX, y: web.bounds.midY), to: nil)
        let e = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: 1, wheel2: 0, wheel3: 0)!
        e.location = CGPoint(x: mid.x, y: NSScreen.screens[0].frame.maxY - mid.y)
        e.flags = .maskControl
        if NSEvent(cgEvent: e)!.isDirectionInvertedFromDevice { e.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: -1) }
        win.sendEvent(NSEvent(cgEvent: e)!)
        let z = web.pageZoom
        web.pageZoom = 1
        report(js + [["name": "Contrôle + molette dans la fenêtre (routage AppKit) agrandit le texte", "ok": z > 1.05, "detail": "\(z)"]])
    }

    private static func report(_ js: [[String: Any]]) {
        let all = swiftChecks() + js
        let failed = all.filter { ($0["ok"] as? Bool) != true }
        var report = ""
        for t in all {
            let ok = (t["ok"] as? Bool) == true
            report += (ok ? "✓ " : "✗ ") + (t["name"] as? String ?? "?")
            if !ok, let d = t["detail"] as? String, !d.isEmpty { report += " — " + d }
            report += "\n"
        }
        report += "\n\(all.count - failed.count)/\(all.count) tests réussis\n"
        if let out = ProcessInfo.processInfo.environment["FMV_TEST_OUT"] {
            try? report.write(toFile: out, atomically: true, encoding: .utf8)
        }
        print(report)
        exit(failed.isEmpty ? 0 : 1)
    }
}
