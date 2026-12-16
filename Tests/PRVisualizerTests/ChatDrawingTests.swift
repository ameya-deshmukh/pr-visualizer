@testable import PRCore
import SwiftUI
import Testing
@testable import PRVisualizer

@Test(arguments: VisualMode.allCases)
@MainActor func chatDrawingRendersBranchesAndWideTextWithoutOverlappingNodes(_ mode: VisualMode) async throws {
    await SketchFonts.load()
    for parents in [[0, 1], [0, 1, 2, 2, 1, 5], [0, 1, 1, 1, 1, 1, 1, 1, 1], Array(0...8)] {
        let items = parents.map { parent in
            """
            {"kind":"decision","parent":\(parent),"relation":"Check local edits",
             "title":"Keep the unsaved edits in the second tab",
             "detail":"A Tuesday update must wait when the writer in the second tab has been typing.",
             "drawing":"tabs","label":"Tab B","replies":[1]}
            """
        }
        let data = Data("""
        {"title":"When does a tab change?","takeaway":"Protect unsaved text.","nodes":[\(items.joined(separator: ","))]}
        """.utf8)
        let diagram = try JSONDecoder().decode(ChatDiagram.self, from: data)
        let route = ChatMap(diagram).route()
        let turn = DiagramTurn(question: "Which file?", response: Explanation(answer: "Tabs", files: ["Demo.swift"]))
        let layout = ChatLayout(route, style: mode, overview: parents.count == 9, turns: [turn])
        #expect(layout.files.allSatisfy { $0 == 1 })
        for (index, box) in layout.boxes.enumerated() {
            #expect(CGRect(origin: .zero, size: layout.size).contains(box))
            #expect(!layout.boxes.prefix(index).contains(where: box.intersects))
            if index > 0 && mode != .impact {
                let end = try #require(layout.link(from: parents[index] - 1, to: index).currentPoint)
                #expect(box.insetBy(dx: -5, dy: -5).contains(end))
            }
        }
        for scheme in [ColorScheme.light, .dark] {
            let bank = ChatImageBank()
            let image = try #require(bank.image(for: "map") { ChatDrawing(route: route, layout: layout).render(scheme) })
            #expect(bank.image(for: "map") { nil } === image)
            #expect(image.width == Int(layout.size.width * 2))
            #expect(image.height > Int(layout.size.height * 2))
            if parents.count == 6 {
                let board = NSPasteboard.withUniqueName()
                defer { board.releaseGlobally() }
                try #require(ChatPictureView.copy(image, to: board))
                let data = try #require(board.data(forType: .png))
                let png = try #require(NSBitmapImageRep(data: data))
                #expect(png.pixelsWide == image.width && png.pixelsHigh == image.height)
            }
        }
    }
}
