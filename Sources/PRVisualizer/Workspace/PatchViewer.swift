import PRCore
import SwiftUI

struct PatchExcerpt {
    let lines: [String]
    let addedNumbers: [Int: Int]
    let anchor: Int?

    init(file: ChangedFile, citation: PatchReference?) {
        let patch = (file.patch ?? "").replacingOccurrences(of: "\r\n", with: "\n")
        lines = patch.isEmpty ? [] : patch.components(separatedBy: "\n")
        addedNumbers = Dictionary(uniqueKeysWithValues: file.addedRows.map { ($0.value, $0.key) })
        anchor = citation?.offset(in: file)
    }
}

struct PatchViewer: View {
    let files: [ChangedFile]
    @State var selected: ChangedFile
    var citation: PatchReference? = nil
    var reader = ReaderSize(name: "patch", width: 780, height: 506)
    @Environment(\.dismiss) private var dismiss
    @Environment(\.studio) private var studio

    private func tint(for line: String) -> Color {
        if line.hasPrefix("+") { return StudioAccent.jade.color(dark: studio.dark) }
        if line.hasPrefix("-") { return StudioAccent.rose.color(dark: studio.dark) }
        return line.hasPrefix("@@") ? .secondary : .clear
    }

    var body: some View {
        let excerpt = PatchExcerpt(file: selected, citation: citation)
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                ReviewMenu(title: "Files", icon: "doc.on.doc") {
                    Picker("Changed file", selection: $selected) {
                        ForEach(files) { file in Text(verbatim: file.path).tag(file) }
                    }.pickerStyle(.inline)
                }.help("Switch changed file")
                Divider().frame(height: 16)
                Text(verbatim: selected.path)
                    .lineLimit(1).truncationMode(.middle).help(selected.path)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Changes(files: [selected]).fixedSize()
                reader.controls
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
                    .buttonStyle(PrimaryActionStyle(accent: studio.accent, foreground: studio.onAccent))
            }
            .padding(.leading, 14).padding(.trailing, 6).padding(.vertical, 6)
            .studioGlass(cornerRadius: 17)
            Group {
                if excerpt.lines.isEmpty {
                    ContentUnavailableView("No patch available", systemImage: "doc",
                        description: Text("This file may be binary, too large or outside the preview limit."))
                } else {
                    code(excerpt).id(selected.id)
                }
            }
            .studioPanel(cornerRadius: 14).clipShape(.rect(cornerRadius: 14))
            HStack {
                Text(verbatim: selected.status.capitalized).fontWeight(.medium)
                if let citation, excerpt.anchor != nil {
                    Label("Line \(citation.line) highlighted", systemImage: "highlighter")
                        .foregroundStyle(studio.accent)
                }
                Spacer()
                Text("Patch excerpts are limited to \(PatchLimits.perFile / 1024) KiB per file and \(PatchLimits.perPull / 1024) KiB per PR.")
            }.font(.caption).foregroundStyle(.secondary).padding(.horizontal, 6)
        }
        .padding(14).readerFrame(reader).background(studio.canvas)
    }

    private func code(_ excerpt: PatchExcerpt) -> some View {
        let gutter = String(max(100, excerpt.addedNumbers.values.max() ?? 0))
        return GeometryReader { area in
            ScrollViewReader { reader in
                ScrollView([.horizontal, .vertical]) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(excerpt.lines.indices, id: \.self) { index in
                            let line = excerpt.lines[index]
                            let highlighted = index == excerpt.anchor
                            HStack(spacing: 12) {
                                if !excerpt.addedNumbers.isEmpty {
                                    Text(verbatim: gutter).hidden().overlay(alignment: .trailing) {
                                        Text(verbatim: excerpt.addedNumbers[index].map(String.init) ?? "")
                                    }.foregroundStyle(highlighted ? studio.accent : .secondary)
                                }
                                Text(verbatim: line.isEmpty ? " " : line).textSelection(.enabled)
                            }
                            .font(.system(size: 12, design: .monospaced))
                            .padding(.horizontal, 12).padding(.vertical, studio.compact ? 2 : 4)
                            .frame(minWidth: area.size.width, alignment: .leading)
                            .background(highlighted ? Color.yellow.opacity(0.25) : tint(for: line).opacity(0.09), in: Rectangle())
                            .overlay(alignment: .leading) {
                                if highlighted { Rectangle().fill(studio.accent).frame(width: 4) }
                            }
                            .id(index)
                        }
                    }.frame(minHeight: area.size.height, alignment: .topLeading)
                }
                .defaultScrollAnchor(.topLeading)
                .onAppear {
                    if let anchor = excerpt.anchor { reader.scrollTo(anchor, anchor: UnitPoint(x: 0, y: 0.5)) }
                }
            }
        }
    }
}
