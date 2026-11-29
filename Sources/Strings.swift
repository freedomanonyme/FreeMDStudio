// Interface strings: English by default, French when the system prefers French.
import Foundation

let isFrench = (Locale.preferredLanguages.first ?? "en").hasPrefix("fr")
func L(_ en: String, _ fr: String) -> String { isFrench ? fr : en }

let appName = "FreeMDStudio"
let repository = "freedomanonyme/FreeMDStudio"
let projectURL = URL(string: "https://github.com/\(repository)")
