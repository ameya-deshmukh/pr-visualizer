import PRCore
import SwiftUI

struct ConflictReview: View {
    let edits: [ConflictEdit]
    @Binding var index: Int

    var body: some View {
        let edit = edits[index]
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(verbatim: "\(edit.path) · line \(edit.line)").font(.system(.callout, design: .monospaced))
                    .lineLimit(1).truncationMode(.middle).help(edit.path)
                Spacer()
                HStack(spacing: 2) {
                    IconButton(title: "Previous conflict", systemImage: "chevron.left") { index -= 1 }
                        .disabled(index == 0).help("Previous conflict")
                    PageCount(index: index, count: edits.count)
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 10) {
                        code("PR branch", edit.ours, .blue)
                        code("Incoming base", edit.theirs, .orange)
                    }
                    code("Codex proposal", edit.replacement, .green)
                    Text(verbatim: edit.reason).foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
            .frame(height: 210).id(edit.id)
        }
    }

    private func code(_ title: String, _ lines: [String], _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Circle().fill(tint).frame(width: 7, height: 7)
                Text(title).font(.callout.bold())
            }
            if lines.isEmpty {
                Text("No lines").italic().foregroundStyle(.secondary)
            } else {
                Text(verbatim: lines.joined(separator: "\n")).font(.system(size: 12, design: .monospaced))
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(tint.opacity(0.16)))
    }
}
