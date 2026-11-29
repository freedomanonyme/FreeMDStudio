// FreeMDStudio — a free, clean Markdown viewer for macOS.
import Cocoa

/// Menu commands that belong to a window go to the Viewer of the active window.
final class App: NSApplication {
    override func sendAction(_ action: Selector, to target: Any?, from sender: Any?) -> Bool {
        if target == nil, let v = keyWindow?.delegate as? Viewer, v.responds(to: action) {
            v.perform(action, with: sender)
            return true
        }
        return super.sendAction(action, to: target, from: sender)
    }
}

let app = App.shared
app.delegate = AppDelegate.shared
app.setActivationPolicy(.regular)
app.run()
