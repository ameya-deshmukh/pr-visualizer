import PRCore
import SwiftUI

struct PatchViewer: View {
    let files: [ChangedFile]
    @State var selected: ChangedFile
    var citation: PatchReference? = nil
    @Environment(\.dismiss) private var dismiss

    private func tint(for line: String) -> Color {
        if line.hasPrefix("+") { return .green }
        if line.hasPrefix("-") { return .red }
        return line.hasPrefix("@@") ? .indigo : .clear
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Picker("Changed file", selection: $selected) {
                    ForEach(files) { file in Text(file.path).tag(file) }
                }.labelsHidden().frame(maxWidth: 490)
                Spacer()
                Changes(files: [selected])
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(16)
            Divider()
            if let patch = selected.patch, !patch.isEmpty {
                let anchor = citation?.offset(in: selected)
                ScrollViewReader { reader in
                    ScrollView([.horizontal, .vertical]) {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            let lines = patch.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
                            ForEach(lines.indices, id: \.self) { index in
                                let line = lines[index]
                                Text(verbatim: line.isEmpty ? " " : line)
                                    .font(.system(size: 12, design: .monospaced))
                                    .textSelection(.enabled)
                                    .padding(.horizontal, 14).padding(.vertical, 3)
                                    .frame(minWidth: 780, alignment: .leading)
                                    .background(index == anchor ? Color.yellow.opacity(0.28) : tint(for: line).opacity(0.11))
                                    .id(index)
                            }
                        }
                    }
                    .onAppear {
                        if let anchor { reader.scrollTo(anchor, anchor: UnitPoint(x: 0, y: 0.5)) }
                    }
                }.id(selected.id)
            } else {
                ContentUnavailableView("No patch available", systemImage: "doc",
                    description: Text("This file may be binary, too large or outside the preview limit."))
            }
            Divider()
            HStack {
                Text(selected.status.capitalized)
                if let citation, citation.offset(in: selected) != nil {
                    Text("Line \(citation.line) highlighted")
                }
                Spacer()
                Text("Patch excerpts are limited to \(PatchLimits.perFile / 1024) KiB per file and \(PatchLimits.perPull / 1024) KiB per PR.")
            }.font(.caption).foregroundStyle(.secondary).padding(12)
        }
        .frame(width: 780, height: 506)
    }
}
