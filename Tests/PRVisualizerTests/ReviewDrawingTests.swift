import SwiftUI
import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor
struct ReviewDrawingTests {
    @Test(arguments: VisualMode.allCases)
    func makesOneFullImagePerStyle(_ mode: VisualMode) async throws {
        let visual = Demo.visualization(for: Demo.pulls[0], mode: mode)
        let image = try #require(ReviewDrawing(visual: visual, mode: mode).render())
        #expect(image.width >= 2000 && image.height > 500)
    }

    @Test func longDiagramsStillFitTheArchive() throws {
        let details = String(repeating: "More details ", count: 46)
        let steps = (0..<7).map { n in
            VisualStep(title: "Step \(n)", detail: details, priority: .high, files: [],
                       dependsOn: n == 0 ? [] : [n - 1])
        }
        let view = Visualization(summary: details, steps: steps)
        let image = try #require(ReviewDrawing(visual: .steps(view), mode: .flow).render())
        #expect(image.width > 3000 && image.width * image.height <= 20_000_000)
    }
}
