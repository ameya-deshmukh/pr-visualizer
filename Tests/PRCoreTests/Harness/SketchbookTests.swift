import Foundation
import Testing
@testable import PRCore

private let story = Sketchbook(
    topic: "Checkout totals", question: "When do we round the price?",
    start: .init(.receipt, "2 × 2.016", "Buy two items"),
    before: .init("Round each item, then add.",
                  action: .init(.receipt, "2.02", "Round each item"),
                  outcome: .init(.window, "4.04", "Add the prices", mark: .cross)),
    after: .init("Add the prices before rounding the total.",
                 action: .init(.receipt, "4.032", "Add the prices"),
                 outcome: .init(.window, "4.03", "Round once", mark: .check)),
    example: "Two items at 2.016 each now cost 4.03 instead of 4.04.", files: ["Cart.swift"]
)

@Test func sketchbookAcceptsGroundedStories() throws {
    _ = try JSONSerialization.jsonObject(with: Data(Sketchbook.schema.utf8))
    let encoded = try JSONEncoder().encode(story)
    #expect(try Sketchbook.decode(encoded, paths: ["Cart.swift"]) == story)
    #expect(throws: HarnessError.self) { try Sketchbook.decode(encoded, paths: ["Other.swift"]) }
}

@Test(arguments: Harness.allCases)
func providersReceiveSketchSchemaAndReturnStories(_ harness: Harness) async throws {
    let answer = String(decoding: try JSONEncoder().encode(story), as: UTF8.self)
    let result = try await fakeCLI("""
    grep "before-and-after picture story" >/dev/null
    case "$1" in
        --no-daemon) grep '"outcome"' schema.json >/dev/null; printf '%s' '\(answer)' ;;
        --print) printf '%s' "$*" | grep '"outcome"' >/dev/null
                 printf '%s' '{"is_error":false,"structured_output":\(answer)}' ;;
        *) exit 1 ;;
    esac
    """, harness: harness, mode: .sketchbook)
    #expect(result == .sketchbook(story))
}

@Test func sketchbookRejectsInvalidScenesAndCitations() throws {
    let encoded = String(decoding: try JSONEncoder().encode(story), as: UTF8.self)
    for (key, replacement) in [("receipt", "html"), ("cross", "custom"),
                               ("Round once", " "), ("4.032", String(repeating: "x", count: 17)),
                               ("4.032", "two\\nlines"), ("4.032\"", "4.032\",\"other\":1"),
                               ("Cart.swift", "Cart.swift\",\"Cart.swift")] {
        let text = encoded.replacingOccurrences(of: key, with: replacement)
        #expect(throws: HarnessError.self) {
            try Sketchbook.decode(Data(text.utf8), paths: ["Cart.swift"])
        }
    }
}
