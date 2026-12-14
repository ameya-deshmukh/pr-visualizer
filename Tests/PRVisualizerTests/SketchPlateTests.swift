import PRCore
import SwiftUI
import Testing
@testable import PRVisualizer

@MainActor
@Test func everySketchDrawingRendersAtCompactSize() async {
    await SketchFonts.load()
    for (index, drawing) in Sketchbook.Scene.Drawing.allCases.enumerated() {
        let marks = Sketchbook.Scene.Mark.allCases
        let scene = Sketchbook.Scene(drawing, "long label value", "Test", mark: marks[index % marks.count])
        let plate = SketchPlate(scene: scene, ink: .after).frame(width: 112, height: 77)
        #expect(ImageRenderer(content: plate).cgImage != nil)
    }
}
