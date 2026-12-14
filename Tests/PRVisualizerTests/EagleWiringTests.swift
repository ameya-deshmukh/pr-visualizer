import Foundation
import Testing
@testable import PRVisualizer

@MainActor @Test func wiresReachTheIntendedOperationWithoutCrossingLabels() throws {
    let trace = EagleTrace(EagleExample.story)
    for size in [CGSize(width: 630, height: 218), CGSize(width: 1010, height: 254)] {
        for point in trace.points {
            let layout = EagleWiring(trace: trace, point: point, size: size)
            let bounds = CGRect(origin: .zero, size: size)
            for column in layout.columns {
                #expect(bounds.contains(column.rect))
                #expect(column.ports.allSatisfy(column.rect.contains))
            }
            guard let previous = trace.adjacent(to: point, by: -1) else { continue }
            let wire = try #require(layout.connect(previous, point))
            #expect(bounds.contains(wire.path.boundingRect))
            for i in 1...49 {
                let p = try #require(wire.path.trimmedPath(from: 0, to: Double(i) / 50).currentPoint)
                #expect(!layout.columns.flatMap(\.ports).contains { $0.insetBy(dx: 1, dy: 1).contains(p) })
            }
            #expect(layout.connect(point, point) == nil)
        }
    }
}
