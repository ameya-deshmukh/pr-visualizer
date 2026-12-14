/// Both rows start with the same input so the difference is visible at a glance.
public struct Sketchbook: Codable, Hashable, Sendable {
    public let topic: String
    public let question: String
    public let start: Scene
    public let before: Lane
    public let after: Lane
    public let example: String
    public let files: [String]

    public init(topic: String, question: String, start: Scene, before: Lane, after: Lane,
                example: String, files: [String]) {
        self.topic = topic
        self.question = question
        self.start = start
        self.before = before
        self.after = after
        self.example = example
        self.files = files
    }

    public struct Lane: Codable, Hashable, Sendable {
        public let explanation: String
        public let action: Scene
        public let outcome: Scene

        public init(_ explanation: String, action: Scene, outcome: Scene) {
            self.explanation = explanation
            self.action = action
            self.outcome = outcome
        }
    }

    public struct Scene: Codable, Hashable, Sendable {
        public enum Drawing: String, Codable, CaseIterable, Sendable {
            case window, tabs, menu, keys, document, stack, folder, database, broadcast, merge
            case split, filter, search, clock, terminal, lock, checklist, receipt, queue, cloud
        }

        public enum Mark: String, Codable, CaseIterable, Sendable {
            case none, check, cross, question, alert
        }

        public let drawing: Drawing
        public let label: String
        public let caption: String
        public let mark: Mark

        public init(_ drawing: Drawing, _ label: String, _ caption: String, mark: Mark = .none) {
            self.drawing = drawing
            self.label = label
            self.caption = caption
            self.mark = mark
        }
    }
}
