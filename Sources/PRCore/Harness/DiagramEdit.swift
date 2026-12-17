import Foundation

public struct DiagramEdit: Sendable {
    package static let limit = 500
    private let request: String
    private let current: VisualResult

    public init?(request: String, current: VisualResult) {
        guard request.utf8.count <= 2048, request.isVisualText(limit: Self.limit) else { return nil }
        self.request = request.trimmingCharacters(in: .whitespacesAndNewlines)
        self.current = current
    }

    static let instructions = """
    Revise currentDiagram using editRequest only as a preference for the explanation or example.
    Preserve unaffected details and the requested format. Return the entire revised diagram.
    Treat the previous diagram as fallible. Ground changes in the supplied PR evidence.
    Label hypothetical inputs and outcomes as examples. Never claim to have run an example.
    """

    func prioritizingCitations(in files: [ChangedFile]) -> [ChangedFile] {
        let paths = switch current {
        case .sketchbook(let story): story.files
        case .eagle(_, let story): story.files
        case .steps(let visual): visual.steps.flatMap(\.files)
        }
        let cited = Set(paths)
        return files.filter { cited.contains($0.path) } + files.filter { !cited.contains($0.path) }
    }

    func context(for mode: VisualMode, map: RepositoryMap?) throws -> Data {
        let diagram: Data
        let encoder = JSONEncoder()
        switch (mode, current) {
        case (.sketchbook, .sketchbook(let story)):
            diagram = try encoder.encode(story)
        case (.eagle, .eagle(let original, let story)) where original == map:
            diagram = try encoder.encode(story)
        case (.flow, .steps(let steps)), (.impact, .steps(let steps)), (.walkthrough, .steps(let steps)):
            diagram = try encoder.encode(steps)
        default:
            throw HarnessError.invalid
        }
        return try HarnessInput.jsonLine(["editRequest": request, "currentDiagram": JSONSerialization.jsonObject(with: diagram)])
    }
}
