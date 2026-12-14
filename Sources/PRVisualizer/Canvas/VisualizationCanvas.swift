import PRCore
import SwiftUI

struct VisualizationCanvas: View {
    let mode: VisualMode
    let visualization: Visualization
    let openFile: (String) -> Void
    @State private var position = 0
    @State private var showingSummary = false
    @Environment(DiagramQuestions.self) private var questions

    private var steps: [VisualStep] { visualization.steps }
    private var order: [Int] {
        guard mode == .impact else { return Array(steps.indices) }
        return ReviewPriority.allCases.reversed().flatMap { priority in
            steps.indices.filter { steps[$0].priority == priority }
        }
    }

    var body: some View {
        if !steps.isEmpty {
            let order = order
            let selected = order.indices.contains(position) ? order[position] : order[0]
            GeometryReader { area in
                VStack(spacing: 0) {
                    header
                    Divider()
                    if mode == .walkthrough {
                        walkthrough(selected)
                    } else {
                        if mode == .flow {
                            FlowDiagram(steps: steps, selected: selected, select: { position = $0 },
                                        explain: explain)
                        } else {
                            impact(selected, order: order, compact: area.size.height < 480)
                        }
                        Divider()
                        ViewThatFits(in: .vertical) {
                            detail(steps[selected]).fixedSize(horizontal: false, vertical: true)
                            ScrollView { detail(steps[selected]) }
                        }
                        .frame(maxHeight: area.size.height * 0.44, alignment: .top)
                        .fixedSize(horizontal: false, vertical: true)
                        .id(selected)
                    }
                }
            }
            .onChange(of: visualization) { position = 0 }
            .onChange(of: mode) { position = 0 }
            .onChange(of: selected) {
                if questions.selection != nil { questions.select(visualization.focus(steps[selected])) }
            }
        }
    }

    private func explain(_ row: Int) {
        position = row
        questions.select(visualization.focus(steps[order[row]]))
    }

    private var summary: some View {
        DiagramText(visualization.summary, font: .systemFont(ofSize: 13)) { [visualization] text in
            DiagramSelection(text: text, context: visualization.summary, files: visualization.steps.flatMap(\.files))
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var header: some View {
        HStack(spacing: 16) {
            ViewThatFits(in: .vertical) {
                summary
                HStack {
                    Text(visualization.summary).lineLimit(2)
                    Button("Read full summary", systemImage: "ellipsis.circle") { showingSummary = true }
                        .labelStyle(.iconOnly).buttonStyle(.borderless)
                        .popover(isPresented: $showingSummary) {
                            summary.frame(width: 380).padding()
                        }
                }
            }
            .frame(maxHeight: 54).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Button("Previous step", systemImage: "chevron.left") { position -= 1 }
                    .disabled(position == 0)
                    .keyboardShortcut(.leftArrow, modifiers: .option)
                Text("\(position + 1) / \(steps.count)").monospacedDigit().foregroundStyle(.secondary)
                Button("Next step", systemImage: "chevron.right") { position += 1 }
                    .disabled(position >= steps.count - 1)
                    .keyboardShortcut(.rightArrow, modifiers: .option)
            }
            .labelStyle(.iconOnly).controlSize(.small).fixedSize()
        }
        .padding(.horizontal, 22).padding(.vertical, 14)
    }

    private func detail(_ step: VisualStep) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                DiagramText(step.title, font: .systemFont(ofSize: mode == .walkthrough ? 23 : 16,
                                                          weight: .semibold)) { [visualization] text in
                    visualization.focus(step, text: text)
                }
                .fixedSize(horizontal: false, vertical: true)
                priority(step)
                Spacer(minLength: 0)
                ExplainButton(target: visualization.focus(step))
            }
            DiagramText(step.detail, font: .systemFont(ofSize: mode == .walkthrough ? 15 : 13),
                        spacing: 3) { [visualization] text in
                visualization.focus(step, text: text)
            }
            .fixedSize(horizontal: false, vertical: true)
            FileLinks(paths: step.files, openFile: openFile)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 22).padding(.vertical, 16)
    }

    private func priority(_ step: VisualStep) -> some View {
        HStack(spacing: 5) {
            Circle().fill(step.priority.tint).frame(width: 7, height: 7)
            Text("\(step.priority.rawValue.capitalized) priority").font(.caption.weight(.medium))
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(step.priority.tint.opacity(0.11), in: Capsule())
        .fixedSize()
    }

    private func impact(_ selected: Int, order: [Int], compact: Bool) -> some View {
        let largest = max(steps.map(\.files.count).max() ?? 1, 1)
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(order.indices, id: \.self) { row in
                        let step = steps[order[row]]
                        Button { position = row } label: {
                            HStack(spacing: 14) {
                                priority(step).frame(width: 115, alignment: .leading)
                                Text(step.title).font(.headline)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(minWidth: 125, maxWidth: 240, alignment: .leading)
                                GeometryReader { track in
                                    Capsule().fill(step.priority.tint)
                                        .frame(width: track.size.width * CGFloat(step.files.count) / CGFloat(largest))
                                }
                                .frame(height: 10)
                                .background(.secondary.opacity(0.1), in: Capsule())
                                Text(step.files.count == 1 ? "1 file" : "\(step.files.count) files")
                                    .monospacedDigit().foregroundStyle(.secondary)
                                    .frame(width: 56, alignment: .trailing)
                            }
                            .padding(.horizontal, 12).padding(.vertical, compact ? 6 : 12)
                            .background(.indigo.opacity(row == position ? 0.11 : 0), in: .rect(cornerRadius: 10))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu { Button("Explain this change…") { explain(row) } }
                        .accessibilityAddTraits(row == position ? .isSelected : [])
                        .id(row)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, compact ? 10 : 14)
            }
            .onChange(of: selected) { proxy.scrollTo(position) }
        }
    }

    private func walkthrough(_ selected: Int) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(steps.indices, id: \.self) { index in
                        Button { position = index } label: {
                            VStack(spacing: 8) {
                                HStack(spacing: 0) {
                                    connector(hidden: index == 0, filled: index <= selected)
                                    Text("\(index + 1)").font(.headline.monospacedDigit())
                                        .frame(width: 32, height: 32)
                                        .foregroundStyle(index == selected ? .white : Color.primary)
                                        .background(index == selected ? .indigo : .secondary.opacity(0.12), in: Circle())
                                    connector(hidden: index == steps.count - 1, filled: index < selected)
                                }
                                if steps.count <= 5 {
                                    Text(steps[index].title).font(.callout.weight(.medium))
                                        .foregroundStyle(index == selected ? Color.indigo : .secondary)
                                        .multilineTextAlignment(.center)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .padding(.horizontal, 4)
                                }
                            }
                            .frame(maxWidth: .infinity).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu { Button("Explain this step…") { explain(index) } }
                        .accessibilityLabel("Step \(index + 1), \(steps[index].title)")
                        .help(steps[index].title)
                        .accessibilityAddTraits(index == selected ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 12)
                detail(steps[selected])
                if !steps[selected].dependsOn.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Builds on").font(.headline).foregroundStyle(.secondary)
                        ForEach(steps[selected].dependsOn, id: \.self) { index in
                            Button { position = index } label: {
                                Label(steps[index].title, systemImage: "arrow.turn.up.left")
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 22)
                }
            }
            .padding(.vertical, 26)
            .frame(maxWidth: 840)
            .frame(maxWidth: .infinity)
        }
        .id(selected)
    }

    private func connector(hidden: Bool, filled: Bool) -> some View {
        Rectangle().fill(filled ? Color.indigo : .secondary.opacity(0.15))
            .frame(height: 2).opacity(hidden ? 0 : 1)
    }
}

struct FileLinks: View {
    let paths: [String]
    let openFile: (String) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { links }.fixedSize()
            VStack(alignment: .leading, spacing: 9) { links }
        }
    }

    private var links: some View {
        ForEach(paths, id: \.self) { path in
            Button { openFile(path) } label: {
                Label(path, systemImage: "doc.text")
                    .font(.system(size: 12, design: .monospaced))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .buttonStyle(.link)
            .help("View the patch for \(path)")
        }
    }
}

private extension ReviewPriority {
    var tint: Color {
        switch self {
        case .high: .red
        case .medium: .orange
        case .low: .teal
        }
    }
}
