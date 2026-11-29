// User preferences, stored in UserDefaults.
import Foundation

enum Theme: String, CaseIterable {
    case auto, light, sepia, dark
    var title: String {
        switch self {
        case .auto: return L("Automatic", "Automatique")
        case .light: return L("Light", "Clair")
        case .sepia: return L("Sepia", "Sépia")
        case .dark: return L("Dark", "Sombre")
        }
    }
}

enum ReadingWidth: String, CaseIterable {
    case narrow, medium, wide
    var title: String {
        switch self {
        case .narrow: return L("Narrow", "Étroite")
        case .medium: return L("Medium", "Moyenne")
        case .wide: return L("Wide", "Large")
        }
    }
}

enum ViewMode: String, CaseIterable {
    case read, split, edit
    var title: String {
        switch self {
        case .read: return L("Read", "Lire")
        case .split: return L("Side by Side", "Côte à côte")
        case .edit: return L("Edit", "Modifier")
        }
    }
    var symbol: String {
        switch self {
        case .read: return "doc.richtext"
        case .split: return "rectangle.split.2x1"
        case .edit: return "pencil"
        }
    }
}

enum Settings {
    private static let d = UserDefaults.standard
    static func registerDefaults() {
        d.register(defaults: ["lineNumbers": false, "sidebar": true, "theme": Theme.auto.rawValue, "width": ReadingWidth.medium.rawValue])
    }
    static var sidebar: Bool {
        get { d.bool(forKey: "sidebar") }
        set { d.set(newValue, forKey: "sidebar") }
    }
    static var lineNumbers: Bool {
        get { d.bool(forKey: "lineNumbers") }
        set { d.set(newValue, forKey: "lineNumbers") }
    }
    static var theme: Theme {
        get { Theme(rawValue: d.string(forKey: "theme") ?? "") ?? .auto }
        set { d.set(newValue.rawValue, forKey: "theme") }
    }
    static var width: ReadingWidth {
        get { ReadingWidth(rawValue: d.string(forKey: "width") ?? "") ?? .medium }
        set { d.set(newValue.rawValue, forKey: "width") }
    }
}
