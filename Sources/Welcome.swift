// Small window shown when the app is opened without a file.
import Cocoa

final class WelcomeWindow: NSObject, NSWindowDelegate {
    let window: NSWindow
    private let defaultLabel = NSTextField(labelWithString: "")
    private let defaultButton = NSButton()
    private let unblockBox = NSButton(checkboxWithTitle: L("Open downloaded .md files without macOS blocking them", "Ouvrir les .md téléchargés sans blocage de macOS"), target: nil, action: nil)
    var onClose: (() -> Void)?

    override init() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 430),
                          styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        super.init()
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.delegate = self

        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.widthAnchor.constraint(equalToConstant: 112).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 112).isActive = true

        let title = NSTextField(labelWithString: appName)
        title.font = .systemFont(ofSize: 24, weight: .semibold)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let subtitle = NSTextField(labelWithString: L("Free Markdown viewer & editor.", "Lecteur et éditeur Markdown gratuit.") + "  ·  v" + version)
        subtitle.textColor = .secondaryLabelColor

        let open = NSButton(title: L("Open a Markdown File…", "Ouvrir un fichier Markdown…"), target: self, action: #selector(openFile))
        open.bezelStyle = .rounded
        open.keyEquivalent = "\r"
        open.controlSize = .large

        defaultButton.bezelStyle = .rounded
        defaultButton.title = L("Make Default", "Choisir par défaut")
        defaultButton.target = self
        defaultButton.action = #selector(makeDefault)
        defaultLabel.textColor = .secondaryLabelColor
        let defaultRow = NSStackView(views: [defaultLabel, defaultButton])
        defaultRow.spacing = 8

        unblockBox.target = self
        unblockBox.action = #selector(toggleUnblock)
        unblockBox.toolTip = L("Removes the download mark from .md files in Downloads, Documents and Desktop, nothing else.",
                               "Retire la marque de téléchargement des fichiers .md de Téléchargements, Documents et Bureau, rien d'autre.")

        let unblockNote = NSTextField(wrappingLabelWithString: L(
            "macOS marks files that come from the internet or another Mac, and refuses to open them in an app that is not from the App Store. This removes that mark from .md files only.",
            "macOS marque les fichiers venus d'Internet ou d'un autre Mac et refuse de les ouvrir dans une application qui ne vient pas de l'App Store. Cette option retire la marque, seulement sur les fichiers .md."))
        unblockNote.font = .systemFont(ofSize: 11)
        unblockNote.textColor = .secondaryLabelColor
        unblockNote.alignment = .center
        unblockNote.preferredMaxLayoutWidth = 360
        unblockNote.widthAnchor.constraint(equalToConstant: 360).isActive = true
        let stack = NSStackView(views: [icon, title, subtitle, open, defaultRow, unblockBox, unblockNote])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 10
        stack.setCustomSpacing(18, after: subtitle)
        stack.setCustomSpacing(22, after: open)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: content.centerYAnchor, constant: 6),
        ])
        window.contentView = content
        refresh()
        window.center()
        window.makeKeyAndOrderFront(nil)
        // The default-app state changes only after the user confirms macOS's dialog.
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: NSApplication.didBecomeActiveNotification, object: nil)
    }

    @objc func refresh() {
        let isDefault = AppDelegate.shared.isDefaultViewer
        defaultLabel.stringValue = isDefault
            ? L("✓ Opens your .md files", "✓ Ouvre vos fichiers .md")
            : L("Not yet your default for .md files.", "Pas encore par défaut pour les .md.")
        defaultButton.isHidden = isDefault
        unblockBox.state = Unblock.isEnabled ? .on : .off
    }

    @objc private func openFile() { AppDelegate.shared.openDocument(nil) }
    @objc private func makeDefault() {
        AppDelegate.shared.makeDefault(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.refresh() }
    }
    @objc private func toggleUnblock() { AppDelegate.shared.toggleUnblock(nil); refresh() }

    func windowWillClose(_ n: Notification) {
        NotificationCenter.default.removeObserver(self)
        onClose?()
    }
}
