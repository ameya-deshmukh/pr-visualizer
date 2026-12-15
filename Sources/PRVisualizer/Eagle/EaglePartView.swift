import PRCore
import SwiftUI

/// One part's two timelines, kept separate even when the number of visits differs.
struct EaglePartView: View {
    let trace: EagleTrace
    let part: Int
    let point: EagleTrace.Point
    let files: [ChangedFile]
    let openFile: ((String) -> Void)?
    let seek: (EagleTrace.Point) -> Void

    private var owner: EagleScenario.Part { trace.parts[part] }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: owner.role).font(.custom("Figtree-SemiBold", size: 15))
                .fixedSize(horizontal: false, vertical: true)
            lane(after: false)
            lane(after: true)
            if let openFile {
                Button { openFile(owner.file) } label: {
                    Label(owner.file, systemImage: "doc.text").font(.system(size: 12, design: .monospaced))
                        .lineLimit(1).truncationMode(.middle)
                }
                .buttonStyle(.plain).foregroundStyle(SketchInk.after.accent)
                if let source = owner.excerpt(in: files) {
                    SourcePreview(source: source, symbol: owner.symbol).id(part)
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(SketchInk.start.wash.opacity(0.12), in: .rect(cornerRadius: 12))
    }

    private func lane(after: Bool) -> some View {
        let items = trace.visits(to: part, after: after)
        let tone = after ? SketchInk.after : .before
        return HStack(spacing: 9) {
            Text(after ? "After" : "Before").font(.custom("CaveatRoman-Bold", size: 22))
                .foregroundStyle(tone.accent).background(SketchMarker().fill(tone.marker))
                .frame(width: 57)
            if items.isEmpty {
                Label("Not reached in this run", systemImage: "minus.circle.dashed")
                    .font(.custom("Figtree-Medium", size: 14)).foregroundStyle(.secondary)
                    .frame(height: 65)
            } else {
                GeometryReader { area in
                    let visible = min(items.count, max(1, Int(area.size.width / 105)))
                    let width = min(202, (area.size.width + 15) / CGFloat(visible) - 15)
                    ScrollViewReader { proxy in
                        ScrollView(.horizontal) {
                            HStack(spacing: 0) {
                                ForEach(items, id: \.self) { target in
                                    if target != items.first {
                                        Image(systemName: "arrow.right").foregroundStyle(tone.accent)
                                            .frame(width: 15)
                                    }
                                    let name = "\(target.hop.operation) · \(target.hop.value)"
                                    EagleButton(target: .operation(target), name: name, hint: "Jump to \(name)") {
                                        seek(target)
                                    } label: {
                                        cell(for: target, width: width, tone: tone)
                                    }
                                    .id(target)
                                    .accessibilityAddTraits(point == target ? .isSelected : [])
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .scrollIndicators(.visible)
                        .onChange(of: point, initial: true) {
                            if items.contains(point) { proxy.scrollTo(point, anchor: .center) }
                            else if let last = items.last { proxy.scrollTo(last, anchor: .trailing) }
                        }
                    }
                }.frame(height: 72)
            }
        }
    }

    private func cell(for target: EagleTrace.Point, width: CGFloat, tone: SketchInk) -> some View {
        let active = target == point
        let shape = RoundedRectangle(cornerRadius: 9)
        return VStack(spacing: 4) {
            Label(target.hop.operation, systemImage: target.hop.kind.glyph)
                .font(.custom("Figtree-Bold", size: 13)).foregroundStyle(tone.accent)
            Text(verbatim: target.hop.value).font(.system(size: 11.5, weight: .medium, design: .monospaced))
        }
        .lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center)
        .padding(.horizontal, 5).frame(width: width, height: 62)
        .background(active ? tone.wash : SketchInk.paper, in: shape)
        .overlay(shape.strokeBorder(tone.accent.opacity(active ? 1 : 0.35), lineWidth: active ? 2 : 1))
        .contentShape(shape)
    }
}

private struct SourcePreview: View {
    let source: EagleScenario.Part.Excerpt
    let symbol: String
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            HStack {
                Text(verbatim: source.match).font(.system(size: 12, design: .monospaced))
                    .lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 5)
                Label("View context", systemImage: "text.alignleft")
                    .font(.callout.weight(.medium)).foregroundStyle(SketchInk.start.accent).fixedSize()
            }
            .padding(8).background(SketchInk.start.wash.opacity(0.35), in: .rect(cornerRadius: 6))
        }
        .buttonStyle(.plain).help("Show \(symbol) in the cited patch")
        .popover(isPresented: $showing) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Patch around \(symbol)").font(.headline).lineLimit(2)
                    Spacer()
                    Button("Done") { showing = false }.keyboardShortcut(.cancelAction)
                }
                ScrollView(.horizontal) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(source.lines.indices, id: \.self) { i in
                            let line = source.lines[i]
                            let color = line.hasPrefix("-") ? SketchInk.before.accent :
                                line.hasPrefix("+") ? SketchInk.after.accent : SketchInk.pencil
                            Text(verbatim: line.isEmpty ? " " : line)
                                .font(.system(size: 12, weight: source.selected == i ? .bold : .regular, design: .monospaced))
                                .foregroundStyle(color).textSelection(.enabled)
                                .padding(.vertical, 4).padding(.horizontal, 8)
                                .frame(minWidth: 504, alignment: .leading)
                                .background(source.selected == i ? SketchInk.start.wash.opacity(0.55) : Color.clear)
                        }
                    }
                }
            }
            .frame(width: 508).padding(15).background(SketchInk.paper)
            .environment(\.colorScheme, .light)
        }
    }
}
