import SwiftUI

enum ResizeCursors: NSViewRepresentable, Equatable {
    case divider(vertical: Bool)
    case windowFrame

    func makeNSView(context: Context) -> TrackingView { TrackingView() }

    func updateNSView(_ view: TrackingView, context: Context) {
        guard view.region != self else { return }
        view.region = self
        view.updateTrackingAreas()
    }

    final class TrackingView: NSView {
        var region = ResizeCursors.windowFrame

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            for area in trackingAreas where area.owner === self { removeTrackingArea(area) }
            switch region {
            case .divider(let vertical):
                track(bounds, vertical ? .resizeLeftRight : .resizeUpDown)
            case .windowFrame:
                guard let window, window.styleMask.contains(.resizable), !window.styleMask.contains(.fullScreen)
                else { return }
                trackFrame(window.frame.size)
            }
        }

        private func track(_ proposed: NSRect, _ cursor: NSCursor) {
            let rect = proposed.intersection(bounds).intersection(visibleRect)
            guard !rect.isEmpty else { return }
            addTrackingArea(NSTrackingArea(rect: rect, options: [.activeInKeyWindow, .cursorUpdate],
                                           owner: self, userInfo: ["cursor": cursor]))
        }

        override func cursorUpdate(with event: NSEvent) {
            guard let cursor = event.trackingArea?.userInfo?["cursor"] as? NSCursor else {
                super.cursorUpdate(with: event)
                return
            }
            cursor.set()
        }

        private func trackFrame(_ size: CGSize) {
            let edge: CGFloat = 4
            let corner: CGFloat = 10
            guard size.width > 2 * corner, size.height > 2 * corner else { return }
            func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> NSRect {
                convert(NSRect(x: x, y: y, width: width, height: height), from: nil)
            }
            let w = size.width, h = size.height
            let left = rect(0, corner, edge, h - 2 * corner)
            let right = rect(w - edge, corner, edge, h - 2 * corner)
            let top = rect(corner, h - edge, w - 2 * corner, edge)
            let bottom = rect(corner, 0, w - 2 * corner, edge)
            if #available(macOS 15, *) {
                track(left, .frameResize(position: .left, directions: .all))
                track(right, .frameResize(position: .right, directions: .all))
                track(top, .frameResize(position: .top, directions: .all))
                track(bottom, .frameResize(position: .bottom, directions: .all))
                track(rect(0, h - corner, corner, corner), .frameResize(position: .topLeft, directions: .all))
                track(rect(w - corner, h - corner, corner, corner), .frameResize(position: .topRight, directions: .all))
                track(rect(0, 0, corner, corner), .frameResize(position: .bottomLeft, directions: .all))
                track(rect(w - corner, 0, corner, corner), .frameResize(position: .bottomRight, directions: .all))
            } else {
                track(left, .resizeLeftRight)
                track(right, .resizeLeftRight)
                track(top, .resizeUpDown)
                track(bottom, .resizeUpDown)
            }
        }
    }
}
