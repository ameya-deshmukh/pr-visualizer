import PRCore
import SwiftUI

struct PatchViewer: View {
    let files: [ChangedFile]
    @State var selected: ChangedFile
    @Environment(\.dismiss) private var dismiss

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
                ScrollView([.horizontal, .vertical]) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        let lines = patch.components(separatedBy: "\n")
                        ForEach(lines.indices, id: \.self) { index in
                            let line = lines[index]
                            let tint: Color = line.hasPrefix("+") ? .green : line.hasPrefix("-") ? .red :
                                line.hasPrefix("@@") ? .indigo : .clear
                            Text(verbatim: line.isEmpty ? " " : line)
                                .font(.system(size: 12, design: .monospaced))
                                .textSelection(.enabled)
                                .padding(.horizontal, 14).padding(.vertical, 3)
                                .frame(minWidth: 780, alignment: .leading)
                                .background(tint.opacity(0.11))
                        }
                    }
                }.id(selected.id)
            } else {
                ContentUnavailableView("No patch available", systemImage: "doc",
                    description: Text("This file may be binary, too large or outside the preview limit."))
            }
            Divider()
            HStack {
                Text(selected.status.capitalized)
                Spacer()
                Text("Patch excerpts are limited to 12 KiB per file and 96 KiB per PR.")
            }.font(.caption).foregroundStyle(.secondary).padding(12)
        }
        .frame(width: 780, height: 506)
    }
}
