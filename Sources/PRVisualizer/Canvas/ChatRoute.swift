import PRCore

/// One set of native illustrations supplies the map, individual paths and examples.
struct ChatMap {
    let diagram: ChatDiagram
    let scenes: [Sketchbook.Scene]
    let endings: [Int]

    init(_ diagram: ChatDiagram) {
        self.diagram = diagram
        let parents = Set(diagram.nodes.map { $0.parent - 1 })
        endings = diagram.nodes.indices.filter { !parents.contains($0) }
        scenes = diagram.nodes.map { node in
            let mark: Sketchbook.Scene.Mark = switch node.kind {
            case .decision: .question
            case .caution: .alert
            case .outcome: .check
            default: .none
            }
            return Sketchbook.Scene(node.drawing, node.label, node.title, mark: mark)
        }
    }

    func indices(ending: Int?) -> [Int] {
        guard let ending, endings.contains(ending) else { return Array(diagram.nodes.indices) }
        var path = [ending]
        var current = ending
        while diagram.nodes[current].parent > 0 {
            current = diagram.nodes[current].parent - 1
            path.append(current)
        }
        return path.reversed()
    }

    func route(ending: Int? = nil, example: ChatExample? = nil) -> ChatRoute {
        if let example {
            let cards = example.steps.enumerated().map { index, step in
                let node = step.node > 0 ? diagram.nodes[step.node - 1] : nil
                let first = index == 0
                let asset = node == nil ? nil : scenes[step.node - 1]
                let scene = Sketchbook.Scene(asset?.drawing ?? (first ? .window : .receipt),
                                            step.value, step.title, mark: asset?.mark ?? .none)
                return ChatRoute.Card(parent: first ? nil : index - 1, source: node == nil ? nil : step.node - 1,
                    kind: node?.kind ?? (first ? .subject : .outcome), scene: scene,
                    relation: node?.relation ?? (first ? "Trigger" : "Result"),
                    title: step.title, detail: step.detail, replies: node?.replies ?? [], value: step.value)
            }
            return ChatRoute(title: example.title, takeaway: example.answer, cards: cards)
        }
        let path = indices(ending: ending)
        let cards = path.map { index in
            let node = diagram.nodes[index]
            return ChatRoute.Card(parent: path.firstIndex(of: node.parent - 1), source: index,
                kind: node.kind, scene: scenes[index], relation: node.relation, title: node.title,
                detail: node.detail, replies: node.replies, value: nil)
        }
        return ChatRoute(title: diagram.title, takeaway: diagram.takeaway, cards: cards)
    }
}

struct ChatRoute {
    struct Card {
        let parent: Int?
        let source: Int?
        let kind: ChatDiagram.Node.Kind
        let scene: Sketchbook.Scene
        let relation, title, detail: String
        let replies: [Int]
        let value: String?
    }

    let title, takeaway: String
    let cards: [Card]
    var isExample: Bool { cards.first?.value != nil }
}
