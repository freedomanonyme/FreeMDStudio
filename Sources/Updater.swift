// "Check for Updates…": the only time FreeMDStudio uses the network, and only when the user asks.
//
// Asks GitHub for the latest release, downloads its .dmg and replaces the app. Files downloaded by
// the app itself are not quarantined, so macOS does not ask for "Open Anyway" again.
import Cocoa

enum Updater {
    struct Release { let version: String; let dmg: URL; let notes: String }

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// "1.10.0" > "1.9.2"
    static func isNewer(_ a: String, than b: String) -> Bool {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }, pb = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0, y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    static func check(interactive: Bool = true) {
        let api = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
        var request = URLRequest(url: api)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: request) { data, _, error in
            let release = data.flatMap(parse)
            DispatchQueue.main.async {
                guard let release else {
                    if interactive { alert(L("Could not check for updates.", "Impossible de vérifier les mises à jour."),
                                           error?.localizedDescription ?? L("Try again later.", "Réessayez plus tard.")) }
                    return
                }
                if isNewer(release.version, than: currentVersion) { offer(release) }
                else if interactive {
                    alert(L("You're up to date.", "Vous avez la dernière version."),
                          L("\(appName) \(currentVersion) is the latest version.", "\(appName) \(currentVersion) est la version la plus récente."))
                }
            }
        }.resume()
    }

    private static func parse(_ data: Data) -> Release? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String,
              let assets = json["assets"] as? [[String: Any]],
              let dmg = assets.compactMap({ $0["browser_download_url"] as? String }).first(where: { $0.hasSuffix(".dmg") }),
              let url = URL(string: dmg) else { return nil }
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        return Release(version: version, dmg: url, notes: json["body"] as? String ?? "")
    }

    private static func offer(_ r: Release) {
        let a = NSAlert()
        a.icon = NSApp.applicationIconImage
        a.messageText = L("\(appName) \(r.version) is available.", "\(appName) \(r.version) est disponible.")
        let notes = plain(r.notes)
        a.informativeText = L("You have version \(currentVersion).", "Vous avez la version \(currentVersion).")
            + (notes.isEmpty ? "" : "\n\n" + String(notes.prefix(600)))
        a.addButton(withTitle: L("Install and Relaunch", "Installer et relancer"))
        a.addButton(withTitle: L("Later", "Plus tard"))
        if a.runModal() == .alertFirstButtonReturn { install(r) }
    }

    /// Release notes are Markdown; the alert shows plain text.
    static func plain(_ md: String) -> String {
        var s = md.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "__", with: "")
            .replacingOccurrences(of: "`", with: "")
        s = s.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1", options: .regularExpression)
        s = s.replacingOccurrences(of: #"(?m)^\s*[-*+]\s+"#, with: "• ", options: .regularExpression)
        s = s.replacingOccurrences(of: #"(?m)^#{1,6}\s+"#, with: "", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func install(_ r: Release) {
        URLSession.shared.downloadTask(with: r.dmg) { file, _, error in
            guard let file else {
                DispatchQueue.main.async { alert(L("The download failed.", "Le téléchargement a échoué."), error?.localizedDescription ?? "") }
                return
            }
            let dmg = FileManager.default.temporaryDirectory.appendingPathComponent("FreeMDStudio-update.dmg")
            try? FileManager.default.removeItem(at: dmg)
            do { try FileManager.default.moveItem(at: file, to: dmg) } catch { return }
            DispatchQueue.main.async { replace(with: dmg) }
        }.resume()
    }

    /// A tiny script waits for the app to quit, swaps the bundle, restarts the unblock agent if on, and relaunches.
    static func replace(with dmg: URL) {
        let app = Bundle.main.bundlePath
        let pid = ProcessInfo.processInfo.processIdentifier
        // Reopen the documents that were open (or the welcome window if none).
        let files = AppDelegate.shared.openFiles.map { " '" + $0.path.replacingOccurrences(of: "'", with: "'\\''") + "'" }.joined()
        let agent = Unblock.isEnabled ? "launchctl kickstart -k gui/$(id -u)/\(Unblock.label) >/dev/null 2>&1" : ":"
        let script = """
        set -e
        while kill -0 \(pid) 2>/dev/null; do sleep 0.2; done
        MNT=$(hdiutil attach -nobrowse -readonly '\(dmg.path)' | tail -1 | cut -f3)
        rm -rf '\(app).old'
        mv '\(app)' '\(app).old'
        ditto "$MNT/\(appName).app" '\(app)' || { mv '\(app).old' '\(app)'; hdiutil detach -quiet "$MNT"; open '\(app)'; exit 1; }
        hdiutil detach -quiet "$MNT"
        rm -rf '\(app).old' '\(dmg.path)'
        \(agent)
        open -a '\(app)'\(files)
        """
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = ["-c", script]
        do { try p.run() } catch {
            alert(L("The update could not be installed.", "La mise à jour n'a pas pu être installée."), error.localizedDescription)
            return
        }
        NSApp.terminate(nil)
    }

    private static func alert(_ title: String, _ text: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.runModal()
    }
}
