// Formatting commands shared by the Format menu and the format bar tooltips.
import Cocoa

struct FormatCommand {
    let id: String, title: String, key: String, mods: NSEvent.ModifierFlags

    var shortcut: String {
        guard !key.isEmpty else { return "" }
        var s = ""
        if mods.contains(.control) { s += "⌃" }
        if mods.contains(.option) { s += "⌥" }
        if mods.contains(.shift) { s += "⇧" }
        if mods.contains(.command) { s += "⌘" }
        return s + key.uppercased()
    }
    var tooltip: String { shortcut.isEmpty ? title : "\(title) (\(shortcut))" }

    static let all: [FormatCommand] = [
        .init(id: "h1", title: L("Heading 1", "Titre 1"), key: "1", mods: [.command, .control]),
        .init(id: "h2", title: L("Heading 2", "Titre 2"), key: "2", mods: [.command, .control]),
        .init(id: "h3", title: L("Heading 3", "Titre 3"), key: "3", mods: [.command, .control]),
        .init(id: "bold", title: L("Bold", "Gras"), key: "b", mods: .command),
        .init(id: "italic", title: L("Italic", "Italique"), key: "i", mods: .command),
        .init(id: "strike", title: L("Strikethrough", "Barré"), key: "x", mods: [.command, .shift]),
        .init(id: "code", title: L("Inline Code", "Code dans le texte"), key: "c", mods: [.command, .shift]),
        .init(id: "bullet", title: L("Bulleted List", "Liste à puces"), key: "8", mods: [.command, .shift]),
        .init(id: "number", title: L("Numbered List", "Liste numérotée"), key: "7", mods: [.command, .shift]),
        .init(id: "task", title: L("Checklist", "Liste de cases à cocher"), key: "l", mods: [.command, .shift]),
        .init(id: "quote", title: L("Quote", "Citation"), key: "9", mods: [.command, .shift]),
        .init(id: "link", title: L("Link", "Lien"), key: "k", mods: .command),
        .init(id: "image", title: L("Image", "Image"), key: "", mods: []),
        .init(id: "table", title: L("Table", "Tableau"), key: "", mods: []),
        .init(id: "codeblock", title: L("Code Block", "Bloc de code"), key: "", mods: []),
        .init(id: "rule", title: L("Horizontal Line", "Ligne de séparation"), key: "", mods: []),
    ]
}
