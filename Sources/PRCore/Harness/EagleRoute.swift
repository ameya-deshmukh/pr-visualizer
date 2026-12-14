import Foundation

extension EagleScenario {
    /// The same parts and operation names are used on both sides of the PR.
    public struct Part: Codable, Hashable, Sendable {
        public let name, role, file, symbol: String

        public init(_ name: String, _ role: String, _ file: String, _ symbol: String = "") {
            self.name = name
            self.role = role
            self.file = file
            self.symbol = symbol
        }

        /// Only the supplied patch can produce a source preview. Prefer a changed line.
        public func sourceLine(in files: [ChangedFile]) -> String? {
            guard !symbol.isEmpty, let patch = files.first(where: { $0.path == file })?.patch else { return nil }
            var context: String?
            for line in patch.split(separator: "\n") where line.contains(symbol) {
                if line.hasPrefix("+") || line.hasPrefix("-") { return String(line.prefix(240)) }
                if context == nil { context = String(line.prefix(240)) }
            }
            return context
        }
    }

    public struct Hop: Codable, Hashable, Sendable {
        public enum Kind: String, Codable, Sendable, CaseIterable {
            case call, check, write, send, reply, stop
        }

        public let part: Int
        public let operation, value: String
        public let kind: Kind

        public init(_ part: Int, _ operation: String, _ value: String, _ kind: Kind) {
            self.part = part
            self.operation = operation
            self.value = value
            self.kind = kind
        }
    }

    func validRoutes() -> Bool {
        let steps = before + after
        let owners = parts.indices
        let references = steps.flatMap(\.route)
        let citations = Set(files)
        return (2...12).contains(parts.count) &&
            Set(parts.map { $0.name.lowercased() }).count == parts.count &&
            parts.allSatisfy {
                $0.name.isVisualText(limit: 36) && $0.role.isVisualText(limit: 160) &&
                citations.contains($0.file) && ($0.symbol.isEmpty || $0.symbol.isVisualText(limit: 80))
            } && steps.allSatisfy { (1...5).contains($0.route.count) } &&
            references.allSatisfy {
                owners.contains($0.part) && $0.operation.isVisualText(limit: 32) && $0.value.isVisualText(limit: 36)
            } && Set(references.map(\.part)).count >= 2 &&
            Set(references.map(\.operation)).count >= 2
    }
}
