// One window showing (and optionally editing) one Markdown document.
import Cocoa
import WebKit
import UniformTypeIdentifiers

final class Viewer: NSObject, NSWindowDelegate, WKScriptMessageHandler, WKNavigationDelegate, NSToolbarDelegate {
    private(set) var url: URL?
    let window: NSWindow
    let web: WKWebView
    private var text = ""
    private var savedText = ""
    private var lastModified: Date?
    private var watchTimer: Timer?
    private var saveTimer: Timer?
    private var loaded = false
    private(set) var mode: ViewMode
    private var modeControl: NSSegmentedControl?
    var onClose: ((Viewer) -> Void)?
    private static let handlers = ["link", "edited", "saveImage", "formats", "editAt", "testResults"]
    private(set) var activeFormats: Set<String> = []

    var isDirty: Bool { text != savedText }

    init(url: URL?, mode: ViewMode = .read) {
        self.url = url?.standardizedFileURL
        self.mode = mode
        let config = WKWebViewConfiguration()
        web = WKWebView(frame: .zero, configuration: config)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 800),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        super.init()
        for name in Self.handlers { config.userContentController.add(self, name: name) }
        web.navigationDelegate = self
        web.setValue(false, forKey: "drawsBackground")

        if let u = self.url {
            text = readFile(u)
            savedText = text
        }
        window.contentView = web
        window.delegate = self
        window.isReleasedWhenClosed = false          // the Viewer owns the window
        window.titlebarSeparatorStyle = .line
        window.tabbingMode = .preferred
        window.setFrameAutosaveName(appName)
        let toolbar = NSToolbar(identifier: "toolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar
        window.toolbarStyle = .unified
        updateTitle()
        applyAppearance()

        let page = Bundle.main.url(forResource: "viewer", withExtension: "html")!
        web.loadFileURL(page, allowingReadAccessTo: URL(fileURLWithPath: "/"))
        window.makeKeyAndOrderFront(nil)
        watchTimer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { [weak self] _ in self?.checkForChanges() }
    }

    private func readFile(_ u: URL) -> String {
        lastModified = modificationDate(u)
        return (try? String(contentsOf: u, encoding: .utf8))
            ?? (try? String(contentsOf: u, encoding: .isoLatin1))
            ?? L("*This file could not be read.*", "*Ce fichier n'a pas pu être lu.*")
    }

    private func updateTitle() {
        window.title = url?.lastPathComponent ?? L("Untitled", "Sans titre")
        window.representedURL = url
        window.isDocumentEdited = isDirty
    }

    // MARK: Toolbar: table of contents, mode, find
    private let tocID = NSToolbarItem.Identifier("toc"), modeID = NSToolbarItem.Identifier("mode"),
                findID = NSToolbarItem.Identifier("find"), themeID = NSToolbarItem.Identifier("theme")
    private var themeControl: NSSegmentedControl?
    func toolbarAllowedItemIdentifiers(_ t: NSToolbar) -> [NSToolbarItem.Identifier] { [tocID, .flexibleSpace, modeID, .flexibleSpace, themeID, findID] }
    func toolbarDefaultItemIdentifiers(_ t: NSToolbar) -> [NSToolbarItem.Identifier] { [tocID, .flexibleSpace, modeID, .flexibleSpace, themeID, findID] }
    func toolbar(_ t: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar: Bool) -> NSToolbarItem? {
        let item = NSToolbarItem(itemIdentifier: id)
        switch id {
        case tocID:
            item.isBordered = true
            item.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: nil)
            item.label = L("Table of Contents", "Table des matières")
            item.toolTip = item.label + " (⌃⌘S)"
            item.target = self
            item.action = #selector(toggleSidebar)
        case themeID:
            // Two explicit choices instead of one toggle: the selected half always shows the current look.
            let c = NSSegmentedControl(images: [NSImage(systemSymbolName: "sun.max", accessibilityDescription: L("Light", "Clair"))!,
                                                NSImage(systemSymbolName: "moon", accessibilityDescription: L("Dark", "Sombre"))!],
                                       trackingMode: .selectOne, target: self, action: #selector(themeChosen(_:)))
            c.setToolTip(L("Light", "Clair"), forSegment: 0)
            c.setToolTip(L("Dark", "Sombre") + " (⇧⌘D)", forSegment: 1)
            item.view = c
            item.label = L("Light / Dark", "Clair / sombre")
            themeControl = c
            updateThemeIcon()
        case modeID:
            let c = NSSegmentedControl(labels: ViewMode.allCases.map(\.title), trackingMode: .selectOne, target: self, action: #selector(modeChanged(_:)))
            for (i, m) in ViewMode.allCases.enumerated() { c.setToolTip("\(m.title) (⌘\(i + 1))", forSegment: i) }
            c.selectedSegment = ViewMode.allCases.firstIndex(of: mode) ?? 0
            item.view = c
            item.label = L("Mode", "Mode")
            modeControl = c
        default:
            item.isBordered = true
            item.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)
            item.label = L("Find", "Rechercher")
            item.toolTip = item.label + " (⌘F)"
            item.target = self
            item.action = #selector(find(_:))
        }
        return item
    }

    @objc private func modeChanged(_ c: NSSegmentedControl) { setMode(ViewMode.allCases[c.selectedSegment]) }
    func setMode(_ m: ViewMode) {
        mode = m
        modeControl?.selectedSegment = ViewMode.allCases.firstIndex(of: m) ?? 0
        if loaded { web.evaluateJavaScript("setMode('\(m.rawValue)')") }
        if m != .read { window.makeFirstResponder(web) }
        AppDelegate.shared.refreshMenuStates()
    }
    @objc func showRead(_ s: Any?) { setMode(.read) }
    @objc func showSplit(_ s: Any?) { setMode(.split) }
    @objc func showEdit(_ s: Any?) { setMode(.edit) }
    @objc func toggleEditing(_ s: Any?) { setMode(mode == .read ? .split : .read) }

    // MARK: Light / dark
    private var isDark: Bool {
        switch Settings.theme {
        case .dark: return true
        case .light, .sepia: return false
        case .auto: return NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
    }
    @objc func toggleLightDark(_ s: Any?) { setLook(dark: !isDark) }
    @objc private func themeChosen(_ c: NSSegmentedControl) { setLook(dark: c.selectedSegment == 1) }
    private func setLook(dark: Bool) {
        guard dark != isDark || Settings.theme == .auto || Settings.theme == .sepia else { updateThemeIcon(); return }
        Settings.theme = dark ? .dark : .light
        AppDelegate.shared.broadcast { $0.applySettings() }
    }
    func updateThemeIcon() { themeControl?.selectedSegment = isDark ? 1 : 0 }

    // MARK: Format (Format menu and shortcuts; the format bar calls the editor directly)
    @objc func applyFormat(_ sender: NSMenuItem) {
        guard let cmd = sender.representedObject as? String else { return }
        if mode == .read { setMode(.split) }
        web.evaluateJavaScript("format('\(cmd)')")
    }

    // MARK: Commands
    @objc func toggleSidebar() {
        Settings.sidebar.toggle()
        AppDelegate.shared.broadcast { $0.applySettings() }
    }
    @objc func find(_ s: Any?) { web.evaluateJavaScript("openFind()") }
    @objc func findNext(_ s: Any?) { web.evaluateJavaScript("findNext(1)") }
    @objc func findPrevious(_ s: Any?) { web.evaluateJavaScript("findNext(-1)") }
    @objc func zoomIn(_ s: Any?) { web.pageZoom = min(web.pageZoom + 0.1, 3) }
    @objc func zoomOut(_ s: Any?) { web.pageZoom = max(web.pageZoom - 0.1, 0.5) }
    @objc func zoomReset(_ s: Any?) { web.pageZoom = 1 }

    @objc func printDocument(_ sender: Any?) {
        let info = NSPrintInfo.shared.copy() as! NSPrintInfo
        info.topMargin = 40; info.bottomMargin = 40; info.leftMargin = 40; info.rightMargin = 40
        info.isVerticallyCentered = false
        let op = web.printOperation(with: info)
        op.view?.frame = web.bounds
        op.jobTitle = documentName
        op.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
    }

    private var documentName: String { url?.deletingPathExtension().lastPathComponent ?? L("Untitled", "Sans titre") }

    @objc func exportHTML(_ sender: Any?) {
        let name = documentName
        web.evaluateJavaScript("exportHTML(\(jsString(name)))") { [weak self] result, _ in
            guard let self, let html = result as? String else { return }
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.html]
            panel.nameFieldStringValue = name + ".html"
            panel.beginSheetModal(for: self.window) { r in
                if r == .OK, let u = panel.url { try? html.write(to: u, atomically: true, encoding: .utf8) }
            }
        }
    }

    // MARK: Saving
    @objc func saveDocument(_ sender: Any?) {
        saveTimer?.invalidate()
        if url == nil { saveDocumentAs(sender); return }
        writeNow()
    }

    @objc func saveDocumentAs(_ sender: Any?) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType("net.daringfireball.markdown") ?? .plainText]
        panel.nameFieldStringValue = (url?.lastPathComponent) ?? L("Untitled.md", "Sans titre.md")
        panel.beginSheetModal(for: window) { [weak self] r in
            guard let self, r == .OK, let u = panel.url else { return }
            self.url = u.standardizedFileURL
            self.writeNow()
            NSDocumentController.shared.noteNewRecentDocumentURL(u)
            self.reloadPage(keepScroll: true)
        }
    }

    private func writeNow() {
        guard let u = url else { return }
        do {
            try text.write(to: u, atomically: true, encoding: .utf8)
            savedText = text
            lastModified = modificationDate(u)
        } catch {
            NSAlert(error: error).beginSheetModal(for: window)
        }
        updateTitle()
    }

    /// Saved files autosave shortly after typing stops, like Notes or TextEdit.
    private func scheduleAutosave() {
        updateTitle()
        guard url != nil else { return }
        saveTimer?.invalidate()
        saveTimer = Timer.scheduledTimer(withTimeInterval: 0.7, repeats: false) { [weak self] _ in self?.writeNow() }
    }

    // MARK: Settings
    func applyAppearance() {
        switch Settings.theme {
        case .auto: window.appearance = nil
        case .light, .sepia: window.appearance = NSAppearance(named: .aqua)
        case .dark: window.appearance = NSAppearance(named: .darkAqua)
        }
    }

    func applySettings() {
        applyAppearance()
        updateThemeIcon()
        guard loaded else { return }
        web.evaluateJavaScript("setSidebar(\(Settings.sidebar)); setTheme('\(Settings.theme.rawValue)'); setWidth('\(Settings.width.rawValue)'); setLineNumbers(\(Settings.lineNumbers))")
    }

    // MARK: Page
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loaded = true
        let strings = ["find": L("Find", "Rechercher"), "none": L("No results", "Aucun résultat"), "of": L("of", "sur"),
                       "copy": L("Copy", "Copier"), "copied": L("Copied", "Copié"),
                       "words": L("words", "mots"), "min": L("min read", "min de lecture")] as [String: Any]
        var all = strings
        all["fmt"] = Dictionary(uniqueKeysWithValues: FormatCommand.all.map { ($0.id, $0.tooltip) })
        if let data = try? JSONSerialization.data(withJSONObject: all), let json = String(data: data, encoding: .utf8) {
            web.evaluateJavaScript("setStrings(\(json))")
        }
        applySettings()
        reloadPage(keepScroll: false)
        web.evaluateJavaScript("setMode('\(mode.rawValue)')") { [weak self] _, _ in self?.runSelfTestIfRequested() }
    }

    private func reloadPage(keepScroll: Bool) {
        guard loaded else { return }
        let base = (url?.deletingLastPathComponent() ?? FileManager.default.homeDirectoryForCurrentUser).absoluteString
        web.evaluateJavaScript("load(\(jsString(text)), \(jsString(base)), \(keepScroll))")
    }

    private func jsString(_ s: String) -> String {
        let data = try! JSONSerialization.data(withJSONObject: [s])
        let json = String(data: data, encoding: .utf8)!
        return String(json.dropFirst().dropLast())
    }

    private func modificationDate(_ u: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: u.path))?[.modificationDate] as? Date
    }

    /// Picks up changes made by other apps (or an AI assistant) to the open file.
    private func checkForChanges() {
        guard let u = url, let date = modificationDate(u), date != lastModified else { return }
        if isDirty {
            lastModified = date
            let a = NSAlert()
            a.messageText = L("This file was changed by another app.", "Ce fichier a été modifié par une autre application.")
            a.informativeText = L("Keep your version, or reload the one on disk?", "Garder votre version, ou recharger celle du disque ?")
            a.addButton(withTitle: L("Reload", "Recharger"))
            a.addButton(withTitle: L("Keep Mine", "Garder la mienne"))
            a.beginSheetModal(for: window) { [weak self] r in
                guard let self else { return }
                if r == .alertFirstButtonReturn { self.text = self.readFile(u); self.savedText = self.text; self.reloadPage(keepScroll: true); self.updateTitle() }
                else { self.writeNow() }
            }
            return
        }
        text = readFile(u)
        savedText = text
        reloadPage(keepScroll: true)
    }

    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        switch message.name {
        case "edited":
            if let t = message.body as? String { text = t; scheduleAutosave() }
        case "link":
            if let href = message.body as? String { follow(href) }
        case "editAt":
            if let line = message.body as? Int {
                setMode(.edit)
                web.evaluateJavaScript("editAt(\(line))")
            }
        case "testResults":
            Tests.finish(js: message.body as? [[String: Any]] ?? [])
        case "formats":
            activeFormats = Set(message.body as? [String] ?? [])
            AppDelegate.shared.refreshMenuStates()
        case "saveImage":
            if let m = message.body as? [String: Any], let b64 = m["data"] as? String,
               let data = Data(base64Encoded: b64) {
                saveImage(data, ext: m["ext"] as? String ?? "png", at: m["pos"] as? Int ?? 0)
            }
        default: break
        }
    }

    /// Pasted or dropped images go to an "images" folder next to the document.
    private func saveImage(_ data: Data, ext: String, at pos: Int) {
        guard let u = url else {
            let a = NSAlert()
            a.messageText = L("Save the document first.", "Enregistrez d'abord le document.")
            a.informativeText = L("Images are stored in a folder next to the document.", "Les images sont rangées dans un dossier à côté du document.")
            a.beginSheetModal(for: window)
            return
        }
        let folder = u.deletingLastPathComponent().appendingPathComponent("images")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let base = u.deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: "[^A-Za-z0-9_-]+", with: "-", options: .regularExpression)
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyyMMdd-HHmmss"
        var name = "\(base)-\(stamp.string(from: Date())).\(ext)", n = 2
        while FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path) {
            name = "\(base)-\(stamp.string(from: Date()))-\(n).\(ext)"; n += 1
        }
        do { try data.write(to: folder.appendingPathComponent(name)) } catch {
            NSAlert(error: error).beginSheetModal(for: window); return
        }
        web.evaluateJavaScript("FMVEditor.insertAt(\(pos), \(jsString("![](images/\(name))")))")
    }

    private func follow(_ href: String) {
        if href.hasPrefix("wiki:") {
            let name = (String(href.dropFirst(5)).removingPercentEncoding ?? "").components(separatedBy: "#")[0]
            if let target = findWikiPage(name) { AppDelegate.shared.open(target) } else { NSSound.beep() }
            return
        }
        let baseDir = url?.deletingLastPathComponent() ?? FileManager.default.homeDirectoryForCurrentUser
        guard let link = URL(string: href, relativeTo: baseDir) ?? URL(string: href) else { return }
        if link.isFileURL || link.scheme == nil {
            let file = URL(fileURLWithPath: link.path)
            if ["md", "markdown"].contains(file.pathExtension.lowercased()) { AppDelegate.shared.open(file) }
            else { NSWorkspace.shared.open(file) }
        } else {
            NSWorkspace.shared.open(link.absoluteURL)
        }
    }

    /// Looks for "name.md" in the file's folder, then up to three parent folders.
    private func findWikiPage(_ name: String) -> URL? {
        guard let start = url?.deletingLastPathComponent() else { return nil }
        let wanted = name.trimmingCharacters(in: .whitespaces).lowercased() + ".md"
        var dir = start
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        for _ in 0..<4 {
            if let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil,
                                                      options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
                for case let f as URL in e {
                    if f.lastPathComponent.lowercased() == wanted { return f }
                    if f.lastPathComponent == "node_modules" { e.skipDescendants() }
                }
            }
            let parent = dir.deletingLastPathComponent()
            if parent.path == dir.path || dir.path == home { break }
            dir = parent
        }
        return nil
    }

    // MARK: Closing
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if url != nil { if isDirty { writeNow() }; return true }
        guard isDirty, !text.isEmpty else { return true }
        let a = NSAlert()
        a.messageText = L("Save this new document?", "Enregistrer ce nouveau document ?")
        a.addButton(withTitle: L("Save…", "Enregistrer…"))
        a.addButton(withTitle: L("Don't Save", "Ne pas enregistrer"))
        a.addButton(withTitle: L("Cancel", "Annuler"))
        a.beginSheetModal(for: window) { [weak self] r in
            guard let self else { return }
            if r == .alertFirstButtonReturn { self.saveDocumentAs(nil) }
            else if r == .alertSecondButtonReturn { self.savedText = self.text; self.window.close() }
        }
        return false
    }

    func windowWillClose(_ notification: Notification) {
        watchTimer?.invalidate()
        saveTimer?.invalidate()
        for name in Self.handlers { web.configuration.userContentController.removeScriptMessageHandler(forName: name) }
        onClose?(self)
    }

    // MARK: Self-test (development only)
    // FMV_SNAPSHOT=out.png, optional FMV_FIND=term, FMV_TOGGLE=1, FMV_TYPE=text (appended in the editor), FMV_JS=script.
    private var selfTested = false
    private func runSelfTestIfRequested() {
        let env = ProcessInfo.processInfo.environment
        if !selfTested, let script = env["FMV_TEST_SCRIPT"], let js = try? String(contentsOfFile: script, encoding: .utf8) {
            selfTested = true
            web.evaluateJavaScript(js)
            return
        }
        guard !selfTested, let out = env["FMV_SNAPSHOT"] else { return }
        selfTested = true
        if env["FMV_TOGGLE"] != nil { web.evaluateJavaScript("toggleTask(0)") }
        if let term = env["FMV_FIND"] { web.evaluateJavaScript("openFind(\(jsString(term)))") }
        if let js = env["FMV_JS"] { web.evaluateJavaScript(js) }
        if let typed = env["FMV_TYPE"] {
            web.evaluateJavaScript("FMVEditor.set(FMVEditor.get() + \(jsString(typed))); source = FMVEditor.get(); post('edited', source); renderPreview(true)")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [self] in
            if let whole = env["FMV_WINDOW_SNAPSHOT"], let frame = window.contentView?.superview,
               let rep = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) {
                frame.cacheDisplay(in: frame.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: whole))
            }
            web.takeSnapshot(with: nil) { image, _ in
                if let tiff = image?.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
                   let png = rep.representation(using: .png, properties: [:]) {
                    try? png.write(to: URL(fileURLWithPath: out))
                }
                self.window.performClose(nil)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { NSApp.terminate(nil) }
            }
        }
    }
}
