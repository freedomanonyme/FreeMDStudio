// Application: windows, menus, default-app and unblock options.
import Cocoa
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static let shared = AppDelegate()
    private var viewers: [Viewer] = []
    private var openedAtLaunch = false
    let isAgent = CommandLine.arguments.contains(Unblock.agentFlag)
    private var themeItems: [NSMenuItem] = [], widthItems: [NSMenuItem] = []
    private var tocItem: NSMenuItem?, unblockItem: NSMenuItem?
    private var modeItems: [NSMenuItem] = []
    private var formatMenuItems: [NSMenuItem] = []

    func broadcast(_ f: (Viewer) -> Void) { viewers.forEach(f); refreshMenuStates() }

    func open(_ url: URL) {
        let u = url.standardizedFileURL
        if let v = viewers.first(where: { $0.url == u }) { v.window.makeKeyAndOrderFront(nil); return }
        let mode = ViewMode(rawValue: ProcessInfo.processInfo.environment["FMV_MODE"] ?? "") ?? .read
        add(Viewer(url: u, mode: mode))
        NSDocumentController.shared.noteNewRecentDocumentURL(u)
    }

    private func add(_ v: Viewer) {
        v.onClose = { [weak self] closed in self?.viewers.removeAll { $0 === closed } }
        viewers.append(v)
        welcomeWindow?.window.close()      // after the viewer exists, so the app does not quit
    }

    @objc func newDocument(_ sender: Any?) { add(Viewer(url: nil, mode: .split)) }

    /// Files open right now, so an update can reopen them.
    var openFiles: [URL] { viewers.compactMap(\.url) }

    var activeViewer: Viewer? { NSApp.keyWindow?.delegate as? Viewer }

    func application(_ app: NSApplication, open urls: [URL]) {
        openedAtLaunch = true
        if isAgent { NSApp.setActivationPolicy(.regular); NSApp.activate(ignoringOtherApps: true) }
        urls.forEach(open)
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        Settings.registerDefaults()
        buildMenu()
        if isAgent {
            NSApp.setActivationPolicy(.accessory)
            Unblock.runAgent()
            return
        }
        Unblock.repairIfMoved()
        NSApp.activate(ignoringOtherApps: true)
        for arg in CommandLine.arguments.dropFirst() where !arg.hasPrefix("-") && FileManager.default.fileExists(atPath: arg) {
            openedAtLaunch = true
            open(URL(fileURLWithPath: arg))
        }
        // Development: FMV_TEST_UPDATE_DMG=path installs that .dmg over this copy, as an update would.
        if let dmg = ProcessInfo.processInfo.environment["FMV_TEST_UPDATE_DMG"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { Updater.replace(with: URL(fileURLWithPath: dmg)) }
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [self] in
            if !openedAtLaunch && viewers.isEmpty { welcome() }
        }
    }

    /// Clicking the app (Dock, Finder, or the relaunch after an update) while only the background
    /// agent is running must still show the app.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
            if viewers.isEmpty { welcome() } else { viewers.first?.window.makeKeyAndOrderFront(nil) }
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool {
        if isAgent { DispatchQueue.main.async { NSApp.setActivationPolicy(.accessory) } }
        return !isAgent
    }

    // MARK: Opened without a file
    private var welcomeWindow: WelcomeWindow?
    private func welcome() {
        let w = WelcomeWindow()
        w.onClose = { [weak self] in self?.welcomeWindow = nil }
        welcomeWindow = w
        // Development: FMV_WELCOME_SNAPSHOT=out.png saves a picture of this window, then quits.
        if let out = ProcessInfo.processInfo.environment["FMV_WELCOME_SNAPSHOT"], let view = w.window.contentView?.superview {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                    view.cacheDisplay(in: view.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: out))
                }
                NSApp.terminate(nil)
            }
        }
    }

    // MARK: Actions
    @objc func openDocument(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [UTType(filenameExtension: "md")!, UTType(filenameExtension: "markdown")!, .plainText]
        if panel.runModal() == .OK { panel.urls.forEach(open) }
    }

    private var markdownType: UTType { UTType("net.daringfireball.markdown") ?? UTType(filenameExtension: "md")! }

    var isDefaultViewer: Bool {
        guard let app = NSWorkspace.shared.urlForApplication(toOpen: markdownType) else { return false }
        return Bundle(url: app)?.bundleIdentifier == Bundle.main.bundleIdentifier
    }

    @objc func makeDefault(_ sender: Any?) {
        // macOS asks the user to confirm; nothing changes until they click "Use FreeMDStudio".
        NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpen: markdownType) { _ in }
    }

    @objc func toggleUnblock(_ sender: Any?) {
        if Unblock.isEnabled {
            Unblock.disable()
        } else {
            let a = NSAlert()
            a.messageText = L("Avoid “Apple could not verify…” on .md files?",
                              "Éviter « Apple n'a pas pu vérifier… » sur les .md ?")
            a.informativeText = L("""
                When you open a .md file downloaded from the internet or received from another Mac, macOS may refuse and show "Apple could not verify…". This option prevents that, for .md files only.

                After you turn it on, macOS shows a notice that \(appName) runs in the background, and may ask for access to Downloads, Documents and Desktop: click Allow.
                """, """
                Quand vous ouvrez un .md téléchargé ou reçu d'un autre Mac, macOS peut refuser et afficher « Apple n'a pas pu vérifier… ». Cette option l'évite, seulement pour les fichiers .md.

                Ensuite, macOS affiche un avis indiquant que \(appName) fonctionne en arrière-plan, et peut demander l'accès à Téléchargements, Documents et Bureau : cliquez sur Autoriser.
                """)
            a.addButton(withTitle: L("Turn On", "Activer"))
            a.addButton(withTitle: L("Cancel", "Annuler"))
            if a.runModal() == .alertFirstButtonReturn { Unblock.enable() }
        }
        refreshMenuStates()
        welcomeWindow?.refresh()
    }

    private var lineItem: NSMenuItem?
    private func lineNumbersItem() -> NSMenuItem {
        let it = NSMenuItem(title: L("Show Line Numbers", "Numéros de ligne"), action: #selector(toggleLineNumbers(_:)), keyEquivalent: "")
        it.target = self
        lineItem = it
        return it
    }
    @objc func toggleLineNumbers(_ sender: Any?) {
        Settings.lineNumbers.toggle()
        broadcast { $0.applySettings() }
    }

    @objc func setThemeFromMenu(_ sender: NSMenuItem) {
        Settings.theme = Theme.allCases[sender.tag]
        broadcast { $0.applySettings() }
    }
    @objc func setWidthFromMenu(_ sender: NSMenuItem) {
        Settings.width = ReadingWidth.allCases[sender.tag]
        broadcast { $0.applySettings() }
    }
    @objc func showAbout(_ sender: Any?) {
        let credits = NSMutableAttributedString(string: L(
            "Markdown viewer & editor.\nFree and open source (MIT license).\nNo ads, no tracking. The network is used only when you check for updates.",
            "Lecteur et éditeur Markdown.\nGratuit et libre (licence MIT).\nSans publicité, sans pistage. Le réseau ne sert que si vous recherchez une mise à jour."),
            attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
        NSApp.activate(ignoringOtherApps: true)
    }
    @objc func checkForUpdates(_ sender: Any?) { Updater.check() }
    @objc func openHelp(_ sender: Any?) { if let u = projectURL { NSWorkspace.shared.open(u) } }

    func refreshMenuStates() {
        for (i, item) in themeItems.enumerated() { item.state = Theme.allCases[i] == Settings.theme ? .on : .off }
        for (i, item) in widthItems.enumerated() { item.state = ReadingWidth.allCases[i] == Settings.width ? .on : .off }
        tocItem?.state = Settings.sidebar ? .on : .off
        lineItem?.state = Settings.lineNumbers ? .on : .off
        let mode = activeViewer?.mode
        for (i, it) in modeItems.enumerated() { it.state = ViewMode.allCases[i] == mode ? .on : .off }
        let formats = mode == .read ? [] : (activeViewer?.activeFormats ?? [])
        for it in formatMenuItems { it.state = formats.contains(it.representedObject as? String ?? "") ? .on : .off }
        unblockItem?.state = Unblock.isEnabled ? .on : .off
    }

    // MARK: Menus
    private func buildMenu() {
        let main = NSMenu()
        func item(_ t: String, _ a: Selector?, _ k: String = "", _ mods: NSEvent.ModifierFlags = .command, target: AnyObject? = nil) -> NSMenuItem {
            let i = NSMenuItem(title: t, action: a, keyEquivalent: k)
            i.keyEquivalentModifierMask = mods
            i.target = target
            return i
        }
        @discardableResult func menu(_ title: String, _ items: [NSMenuItem]) -> NSMenu {
            let holder = NSMenuItem(), m = NSMenu(title: title)
            m.autoenablesItems = false
            items.forEach(m.addItem)
            holder.submenu = m
            main.addItem(holder)
            return m
        }
        let me: AnyObject = self
        let unblock = item(L("Avoid “Apple Could Not Verify…” on .md Files", "Éviter « Apple n'a pas pu vérifier… » sur les .md"), #selector(toggleUnblock(_:)), target: me)
        unblockItem = unblock
        menu(appName, [
            item(L("About \(appName)", "À propos de \(appName)"), #selector(showAbout(_:)), target: me),
            item(L("Check for Updates…", "Rechercher les mises à jour…"), #selector(checkForUpdates(_:)), target: me),
            .separator(),
            item(L("Make Default Markdown App", "Choisir comme application Markdown par défaut"), #selector(makeDefault(_:)), target: me),
            unblock,
            .separator(),
            item(L("Hide \(appName)", "Masquer \(appName)"), #selector(NSApplication.hide(_:)), "h"),
            item(L("Hide Others", "Masquer les autres"), #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            item(L("Show All", "Tout afficher"), #selector(NSApplication.unhideAllApplications(_:))),
            .separator(),
            item(L("Quit \(appName)", "Quitter \(appName)"), #selector(NSApplication.terminate(_:)), "q"),
        ])
        let recentMenu = NSMenu(title: L("Open Recent", "Ouvrir l'élément récent"))
        recentMenu.delegate = self
        let recentHolder = item(recentMenu.title, nil); recentHolder.submenu = recentMenu
        menu(L("File", "Fichier"), [
            item(L("New", "Nouveau"), #selector(newDocument(_:)), "n", target: me),
            item(L("Open…", "Ouvrir…"), #selector(openDocument(_:)), "o", target: me),
            recentHolder,
            .separator(),
            item(L("Close", "Fermer"), #selector(NSWindow.performClose(_:)), "w"),
            item(L("Save", "Enregistrer"), #selector(Viewer.saveDocument(_:)), "s"),
            item(L("Save As…", "Enregistrer sous…"), #selector(Viewer.saveDocumentAs(_:)), "s", [.command, .shift]),
            .separator(),
            item(L("Export as HTML…", "Exporter en HTML…"), #selector(Viewer.exportHTML(_:)), "e", [.command, .shift]),
            item(L("Print or Export as PDF…", "Imprimer ou exporter en PDF…"), #selector(Viewer.printDocument(_:)), "p"),
        ])
        menu(L("Edit", "Édition"), [
            item(L("Undo", "Annuler"), Selector(("undo:")), "z"),
            item(L("Redo", "Rétablir"), Selector(("redo:")), "z", [.command, .shift]),
            .separator(),
            item(L("Cut", "Couper"), #selector(NSText.cut(_:)), "x"),
            item(L("Copy", "Copier"), #selector(NSText.copy(_:)), "c"),
            item(L("Paste", "Coller"), #selector(NSText.paste(_:)), "v"),
            item(L("Select All", "Tout sélectionner"), #selector(NSText.selectAll(_:)), "a"),
            .separator(),
            item(L("Find…", "Rechercher…"), #selector(Viewer.find(_:)), "f"),
            item(L("Find Next", "Suivant"), #selector(Viewer.findNext(_:)), "g"),
            item(L("Find Previous", "Précédent"), #selector(Viewer.findPrevious(_:)), "g", [.command, .shift]),
        ])
        let themeMenu = NSMenu(title: L("Theme", "Thème"))
        themeItems = Theme.allCases.enumerated().map { i, t in
            let it = item(t.title, #selector(setThemeFromMenu(_:)), target: me); it.tag = i; themeMenu.addItem(it); return it
        }
        let widthMenu = NSMenu(title: L("Reading Width", "Largeur de lecture"))
        widthItems = ReadingWidth.allCases.enumerated().map { i, w in
            let it = item(w.title, #selector(setWidthFromMenu(_:)), target: me); it.tag = i; widthMenu.addItem(it); return it
        }
        let themeHolder = item(themeMenu.title, nil); themeHolder.submenu = themeMenu
        let widthHolder = item(widthMenu.title, nil); widthHolder.submenu = widthMenu
        let toc = item(L("Table of Contents", "Table des matières"), #selector(Viewer.toggleSidebar), "s", [.command, .control])
        tocItem = toc
        modeItems = [
            item(ViewMode.read.title, #selector(Viewer.showRead(_:)), "1"),
            item(ViewMode.split.title, #selector(Viewer.showSplit(_:)), "2"),
            item(ViewMode.edit.title, #selector(Viewer.showEdit(_:)), "3"),
        ]
        menu(L("View", "Présentation"), modeItems + [
            item(L("Read ↔ Edit", "Lire ↔ Modifier"), #selector(Viewer.toggleEditing(_:)), "e"),
            .separator(), toc, lineNumbersItem(),
            item(L("Light / Dark", "Clair / sombre"), #selector(Viewer.toggleLightDark(_:)), "d", [.command, .shift]),
            .separator(), themeHolder, widthHolder, .separator(),
            item(L("Zoom In", "Agrandir"), #selector(Viewer.zoomIn(_:)), "+"),
            item(L("Zoom Out", "Réduire"), #selector(Viewer.zoomOut(_:)), "-"),
            item(L("Actual Size", "Taille réelle"), #selector(Viewer.zoomReset(_:)), "0"),
            .separator(),
            item(L("Enter Full Screen", "Plein écran"), #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
        ])
        let formatItems: [NSMenuItem] = FormatCommand.all.flatMap { c -> [NSMenuItem] in
            let it = item(c.title, #selector(Viewer.applyFormat(_:)), c.key, c.mods)
            it.representedObject = c.id
            formatMenuItems.append(it)
            return ["bold", "bullet", "link"].contains(c.id) ? [.separator(), it] : [it]
        }
        menu(L("Format", "Format"), formatItems)
        let windowMenu = menu(L("Window", "Fenêtre"), [
            item(L("Minimize", "Réduire dans le Dock"), #selector(NSWindow.performMiniaturize(_:)), "m"),
            item(L("Zoom", "Agrandir la fenêtre"), #selector(NSWindow.performZoom(_:))),
            .separator(),
            item(L("Bring All to Front", "Tout ramener au premier plan"), #selector(NSApplication.arrangeInFront(_:))),
        ])
        NSApp.windowsMenu = windowMenu
        menu(L("Help", "Aide"), [item(L("\(appName) Help", "Aide de \(appName)"), #selector(openHelp(_:)), target: me)])
        NSApp.mainMenu = main
        refreshMenuStates()
    }

    // MARK: Open Recent
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let urls = NSDocumentController.shared.recentDocumentURLs
        for u in urls {
            let it = NSMenuItem(title: u.lastPathComponent, action: #selector(openRecent(_:)), keyEquivalent: "")
            it.target = self
            it.representedObject = u
            it.image = NSWorkspace.shared.icon(forFile: u.path)
            it.image?.size = NSSize(width: 16, height: 16)
            menu.addItem(it)
        }
        if !urls.isEmpty { menu.addItem(.separator()) }
        let clear = NSMenuItem(title: L("Clear Menu", "Effacer le menu"), action: #selector(clearRecent(_:)), keyEquivalent: "")
        clear.target = self
        clear.isEnabled = !urls.isEmpty
        menu.addItem(clear)
    }
    @objc private func openRecent(_ sender: NSMenuItem) { if let u = sender.representedObject as? URL { open(u) } }
    @objc private func clearRecent(_ sender: Any?) { NSDocumentController.shared.clearRecentDocuments(sender) }
}
