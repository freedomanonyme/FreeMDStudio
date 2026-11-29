// Automated tests (development only): scripts/test.sh runs the app with FMV_TEST_SCRIPT and FMV_TEST_OUT.
import Cocoa

enum Tests {
    static func swiftChecks() -> [[String: Any]] {
        func check(_ name: String, _ ok: Bool, _ detail: String = "") -> [String: Any] { ["name": name, "ok": ok, "detail": detail] }
        return [
            check("version 1.10.0 > 1.9.2", Updater.isNewer("1.10.0", than: "1.9.2")),
            check("version 1.3.0 > 1.2.9", Updater.isNewer("1.3.0", than: "1.2.9")),
            check("version 1.3 = 1.3.0 (pas plus récente)", !Updater.isNewer("1.3", than: "1.3.0")),
            check("notes de version en texte simple", Updater.plain("- **Gras** et `code` [lien](http://x)") == "• Gras et code lien",
                  Updater.plain("- **Gras** et `code` [lien](http://x)")),
        ]
    }

    static func finish(js: [[String: Any]]) {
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
