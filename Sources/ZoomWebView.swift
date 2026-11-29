// Web view whose text size follows Control (or Command) + scroll wheel, like Word, and trackpad pinch.
import Cocoa
import WebKit

final class ZoomWebView: WKWebView {
    static let minZoom: CGFloat = 0.5, maxZoom: CGFloat = 3
    private var pending: CGFloat = 0          // trackpad deltas accumulated until one step

    func zoom(by step: CGFloat) {
        let z = (pageZoom + step).clamped(Self.minZoom, Self.maxZoom)
        pageZoom = (z * 10).rounded() / 10
    }

    override func scrollWheel(with event: NSEvent) {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard mods.contains(.control) || mods.contains(.command) else { return super.scrollWheel(with: event) }
        // Wheel pushed away from the user (up) = bigger, whatever the "natural scrolling" setting.
        var dy = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.deltaY
        if event.isDirectionInvertedFromDevice { dy = -dy }
        if !event.hasPreciseScrollingDeltas {
            if dy != 0 { zoom(by: dy > 0 ? 0.1 : -0.1) }
            return
        }
        pending += dy
        while abs(pending) >= 20 { zoom(by: pending > 0 ? 0.1 : -0.1); pending -= pending > 0 ? 20 : -20 }
        if event.phase == .ended || event.momentumPhase == .ended { pending = 0 }
    }

    override func magnify(with event: NSEvent) {
        pending += event.magnification
        while abs(pending) >= 0.1 { zoom(by: pending > 0 ? 0.1 : -0.1); pending -= pending > 0 ? 0.1 : -0.1 }
        if event.phase == .ended { pending = 0 }
    }
}

private extension CGFloat {
    func clamped(_ lo: CGFloat, _ hi: CGFloat) -> CGFloat { Swift.min(Swift.max(self, lo), hi) }
}
