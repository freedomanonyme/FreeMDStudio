// Small window shown when the app is opened without a file.
import Cocoa

final class WelcomeWindow: NSObject, NSWindowDelegate {
    let window: NSWindow
    private let setupButton = NSButton()
    private let setupNote = NSTextField(wrappingLabelWithString: "")
    private let doneLabel = NSTextField(labelWithString: "")
    private let openButton = NSButton()
    var onClose: (() -> Void)?

    override init() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 420),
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

        // One button sets everything up: default app for .md, and no "Apple could not verify…" on downloaded files.
        setupButton.title = L("Use \(appName) for My .md Files", "Utiliser \(appName) pour mes fichiers .md")
        setupButton.bezelStyle = .rounded
        setupButton.controlSize = .large
        setupButton.keyEquivalent = "\r"
        setupButton.target = self
        setupButton.action = #selector(setUp)
        setupNote.stringValue = L("\(appName) will open your .md files, downloaded ones included. macOS will ask you to confirm.",
                                  "\(appName) ouvrira vos fichiers .md, y compris ceux téléchargés. macOS vous demandera de confirmer.")
        setupNote.font = .systemFont(ofSize: 11)
        setupNote.textColor = .secondaryLabelColor
        setupNote.alignment = .center
        setupNote.preferredMaxLayoutWidth = 340
        setupNote.widthAnchor.constraint(equalToConstant: 340).isActive = true

        doneLabel.stringValue = L("✓ \(appName) opens your .md files", "✓ \(appName) ouvre vos fichiers .md")
        doneLabel.textColor = .secondaryLabelColor

        openButton.title = L("Open a Markdown File…", "Ouvrir un fichier Markdown…")
        openButton.bezelStyle = .rounded
        openButton.target = self
        openButton.action = #selector(openFile)

        let stack = NSStackView(views: [icon, title, subtitle, setupButton, setupNote, doneLabel, openButton])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 10
        stack.setCustomSpacing(22, after: subtitle)
        stack.setCustomSpacing(6, after: setupButton)
        stack.setCustomSpacing(20, after: setupNote)
        stack.setCustomSpacing(16, after: doneLabel)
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

    private var isSetUp: Bool { AppDelegate.shared.isDefaultViewer && Unblock.isEnabled }

    @objc func refresh() {
        let done = isSetUp
        setupButton.isHidden = done
        setupNote.isHidden = done
        doneLabel.isHidden = !done
        openButton.keyEquivalent = done ? "\r" : ""
    }

    @objc private func setUp() {
        if !Unblock.isEnabled { Unblock.enable() }
        if !AppDelegate.shared.isDefaultViewer { AppDelegate.shared.makeDefault(nil) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.refresh() }
    }
    @objc private func openFile() { AppDelegate.shared.openDocument(nil) }

    func windowWillClose(_ n: Notification) {
        NotificationCenter.default.removeObserver(self)
        onClose?()
    }
}
