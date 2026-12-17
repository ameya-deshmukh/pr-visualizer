import AppKit
import Testing
@testable import PRVisualizer

@MainActor
struct ResizeCursorTests {
    @Test func windowCursorsFollowTheFrameWithoutCapturingClicks() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 620),
                              styleMask: [.borderless, .resizable], backing: .buffered, defer: false)
        let view = ResizeCursors.TrackingView()
        window.contentView = view
        for size in [CGSize(width: 960, height: 620), CGSize(width: 550, height: 360)] {
            window.setContentSize(size)
            view.updateTrackingAreas()
            let middle = NSPoint(x: size.width / 2, y: size.height / 2)
            func cursor(_ x: CGFloat, _ y: CGFloat) -> NSCursor? {
                let point = NSPoint(x: x, y: y)
                return view.trackingAreas.first { $0.rect.contains(point) }?.userInfo?["cursor"] as? NSCursor
            }
            #expect(view.hitTest(NSPoint(x: 1, y: middle.y)) == nil)
            #expect(cursor(middle.x, middle.y) == nil)
            #expect(cursor(10, middle.y) == nil)
            #expect(cursor(size.width + 1, middle.y) == nil)
            if #available(macOS 15, *) {
                #expect(cursor(1, middle.y) == .frameResize(position: .left, directions: .all))
                #expect(cursor(size.width - 1, middle.y) == .frameResize(position: .right, directions: .all))
                #expect(cursor(middle.x, 1) == .frameResize(position: .bottom, directions: .all))
                #expect(cursor(middle.x, size.height - 1) == .frameResize(position: .top, directions: .all))
                #expect(cursor(1, size.height - 1) == .frameResize(position: .topLeft, directions: .all))
                #expect(cursor(size.width - 1, size.height - 1) == .frameResize(position: .topRight, directions: .all))
                #expect(cursor(1, 1) == .frameResize(position: .bottomLeft, directions: .all))
                #expect(cursor(size.width - 1, 1) == .frameResize(position: .bottomRight, directions: .all))
            } else {
                #expect(cursor(1, middle.y) == .resizeLeftRight)
                #expect(cursor(middle.x, 1) == .resizeUpDown)
            }
        }
        window.styleMask.remove(.resizable)
        view.updateTrackingAreas()
        #expect(view.trackingAreas.isEmpty)
    }

    @Test(arguments: [false, true])
    func dividerFallbackCoversTheFullDragTarget(vertical: Bool) throws {
        let view = ResizeCursors.TrackingView(frame: NSRect(x: 0, y: 0, width: vertical ? 12 : 360,
                                                         height: vertical ? 360 : 12))
        view.region = .divider(vertical: vertical)
        view.updateTrackingAreas()
        let area = try #require(view.trackingAreas.first)
        #expect(area.rect == view.bounds)
        #expect(area.userInfo?["cursor"] as? NSCursor == (vertical ? .resizeLeftRight : .resizeUpDown))
    }
}
