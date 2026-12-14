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

        public struct Excerpt: Sendable {
            public let lines: [String]
            public let selected: Int
            public var match: String { lines[selected] }
        }

        /// Select an identifier in the supplied patch, preferring a changed line. No generated source.
        public func excerpt(in files: [ChangedFile]) -> Excerpt? {
            guard !symbol.isEmpty, let patch = files.first(where: { $0.path == file })?.patch else { return nil }
            let lines = patch.split(separator: "\n", omittingEmptySubsequences: false)
            var match: Int?
            for (index, text) in lines.enumerated() where containsSymbol(text) {
                if text.hasPrefix("+") || text.hasPrefix("-") {
                    match = index
                    break
                }
                if match == nil { match = index }
            }
            guard let match else { return nil }
            var start = match
            while start > 0 && match - start < 4 && !lines[start].hasPrefix("@@") { start -= 1 }
            var end = match
            while end + 1 < lines.count && end - match < 4 && !lines[end + 1].hasPrefix("@@") { end += 1 }
            return Excerpt(lines: lines[start...end].map(String.init), selected: match - start)
        }

        private func containsSymbol(_ line: Substring) -> Bool {
            func identifier(_ c: Character?) -> Bool {
                guard let c else { return false }
                return c.isLetter || c.isNumber || c == "_"
            }
            return line.ranges(of: symbol).contains { range in
                !(identifier(symbol.first) && identifier(line[..<range.lowerBound].last)) &&
                !(identifier(symbol.last) && identifier(line[range.upperBound...].first))
            }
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
