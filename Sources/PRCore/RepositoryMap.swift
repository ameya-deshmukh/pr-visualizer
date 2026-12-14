import Foundation

/// A small, locally compiled asset library. The order also fixes the coordinates and node IDs.
public struct RepositoryMap: Codable, Hashable, Sendable {
    public enum Origin: String, Codable, Sendable { case repository, partialTree, changes, sample }
    public enum Icon: String, Codable, Sendable {
        case input, route, clock, model, worker, browser, database, file, screen, connection, checks, gear
    }

    public struct Component: Codable, Hashable, Sendable {
        public let name: String
        public let icon: Icon

        public init(_ name: String, _ icon: Icon) {
            self.name = name
            self.icon = icon
        }
    }

    public struct Plane: Codable, Hashable, Sendable {
        public let name: String
        public let components: [Component]

        public init(_ name: String, _ components: [Component]) {
            self.name = name
            self.components = components
        }
    }

    public let planes: [Plane]
    public let origin: Origin
    public var components: [Component] { planes.flatMap(\.components) }

    public init(planes: [Plane], origin: Origin) {
        self.planes = planes
        self.origin = origin
    }

    public var isValid: Bool {
        (1...4).contains(planes.count) && planes.allSatisfy {
            $0.name.isVisualText(limit: 28) && (1...3).contains($0.components.count) &&
            $0.components.allSatisfy { $0.name.isVisualText(limit: 24) }
        } && Set(components.map(\.name)).count == components.count
    }

    /// Infer recognizable roles only when a path names them. Other modules keep their own names.
    public static func build(paths: [String], origin: Origin) -> Self {
        let sources = Set(paths.compactMap(Module.init)).sorted { $0.path < $1.path }
        var used = Set<String>()
        var planes: [Plane] = []
        for (plane, families) in catalog where planes.count < 4 {
            var components: [Component] = []
            for (icon, terms) in families {
                var best: Module?
                var rank = terms.count * 2
                for module in sources where !used.contains(module.name) {
                    let score = module.rank(terms)
                    if score < rank { best = module; rank = score }
                    if rank == 0 { break }
                }
                guard let match = best else { continue }
                components.append(Component(match.name, icon))
                used.insert(match.name)
            }
            if !components.isEmpty { planes.append(Plane(plane, components)) }
        }

        // For less conventional trees, favor sizeable directories over individual utility files.
        let other = sources.filter { !used.contains($0.name) }
        let folders = Dictionary(grouping: other, by: \.folder).sorted {
            $0.value.count == $1.value.count ? $0.key < $1.key : $0.value.count > $1.value.count
        }
        for (folder, files) in folders where planes.count < 4 {
            var extras: [Component] = []
            for module in files where extras.count < 3 && used.insert(module.name).inserted {
                extras.append(Component(module.name, .gear))
            }
            if !extras.isEmpty {
                planes.append(Plane(folder.isEmpty ? "Application" : folder, extras))
            }
        }
        if planes.isEmpty { planes = [Plane("Repository", [Component("Project files", .file)])] }
        return Self(planes: planes, origin: origin)
    }

    private typealias Family = (Icon, [String])
    private static let catalog: [(String, [Family])] = [
        ("Control plane", [
            (.input, ["run", "main", "entry", "controller", "cli", "command", "commands", "app"]),
            (.route, ["loop", "scheduler", "dispatch", "orchestrator", "coordinator", "queue", "manager", "kernel"]),
            (.clock, ["watchdog", "budget", "timeout", "lifecycle", "monitor", "policy", "guard"])
        ]),
        ("Probabilistic plane", [
            (.route, ["modelrouter", "inference", "planner", "llm", "agents", "agent"]),
            (.model, ["providerpool", "openai", "anthropic", "providers", "embedding", "embeddings", "transformer"]),
            (.checks, ["judge", "evaluator", "prompt", "prompts", "completion", "sampling"])
        ]),
        ("Execution plane", [
            (.worker, ["worker", "executor", "runtime", "tasks", "jobs", "tools", "service", "api", "server"]),
            (.connection, ["browsersession", "sessionpool", "session", "client", "transport", "network", "http", "connection"]),
            (.browser, ["browserbackend", "browser", "backend", "engine", "process", "renderer", "driver"])
        ]),
        ("State & data", [
            (.database, ["store", "storage", "database", "sqlite", "db", "repository", "persistence"]),
            (.gear, ["memory", "cache", "state", "index", "query", "schema", "models"]),
            (.file, ["report", "events", "output", "logs", "export", "history", "results"])
        ]),
        ("Interface", [
            (.screen, ["view", "screen", "page", "window", "layout", "menu", "ui", "frontend"]),
            (.input, ["editor", "form", "input", "button", "navigation", "panel", "list"]),
            (.route, ["router", "routes", "handler", "middleware", "binding", "store"])
        ])
    ]
}

private struct Module: Hashable {
    let path, name, folder: String
    let tokens: Set<String>

    private static let ignored: Set<String> = [
        "test", "tests", "__tests__", "spec", "node_modules", "dist", "vendor", "build", "target",
        "fixtures", "migrations", "generated", "examples", "third_party", "pods"
    ]
    private static let extensions: Set<String> = [
        "swift", "m", "mm", "py", "rb", "ts", "tsx", "js", "jsx", "kt", "go", "java", "scala", "rs", "c",
        "cpp", "cs", "php", "vue", "svelte", "dart", "ex", "exs", "sh", "lua", "clj", "html", "sql", "r"
    ]

    init?(_ path: String) {
        let parts = path.split(separator: "/").map(String.init)
        guard path.utf8.count <= 400, let file = parts.last, let dot = file.lastIndex(of: "."),
              Self.extensions.contains(file[file.index(after: dot)...].lowercased()),
              !parts.contains(where: { $0.hasPrefix(".") || Self.ignored.contains($0.lowercased()) }),
              !file.hasPrefix("test_"), !file.contains(".test."), !file.contains(".spec.") else { return nil }
        let stem = String(file[..<dot])
        let words = Self.words(stem)
        guard !words.isEmpty, !["init", "mod", "lib", "setup"].contains(words.joined().lowercased()) else { return nil }
        self.path = path
        self.name = Self.label(words)
        self.folder = Self.label(Self.words(parts.dropLast().last ?? ""))
        tokens = Set((words + [words.joined()]).map { $0.lowercased() })
    }

    func rank(_ terms: [String]) -> Int {
        guard let index = terms.firstIndex(where: { tokens.contains($0) }) else { return terms.count * 2 }
        return 2 * index + (name.lowercased() == terms[index] ? 0 : 1)
    }

    private static func words(_ stem: String) -> [String] {
        stem.replacing(/([a-z0-9])([A-Z])/, with: { "\($0.1) \($0.2)" })
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }

    private static func label(_ words: [String]) -> String {
        let text = words.joined(separator: " ")
        return String((text.prefix(1).uppercased() + text.dropFirst()).prefix(24))
    }
}
