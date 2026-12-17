import PRCore
import SwiftUI

extension DiagramQuestions {
    struct Exchange: Identifiable {
        let id: Int
        let question: String
        let images: [ChatImage]
        let reply: Explanation?
    }

    // The pending message keeps its row when a reply arrives.
    var transcript: [Exchange] {
        let history = turns
        return (0..<(history.count + (asking ? 1 : 0))).map { index in
            let turn = index < history.count ? history[index] : nil
            let images = turn?.images ?? attachments.images
            let previous = index == 0 ? [] : history[index - 1].images
            return Exchange(id: index, question: turn?.question ?? prompt,
                            images: images == previous ? [] : images, reply: turn?.response)
        }
    }
}

struct ThreadTranscript: View {
    let harness: Harness
    let accent: Color
    let openFile: (String) -> Void
    @Binding var exchangeHeight: CGFloat
    @Environment(DiagramQuestions.self) private var questions
    @Environment(\.studio) private var studio
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        let rows = questions.transcript
        let latest = rows.last?.id
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: studio.compact ? 12 : 18) {
                    ForEach(rows) { row in
                        VStack(alignment: .trailing, spacing: 6) {
                            if !row.images.isEmpty { ChatImages(images: row.images) }
                            SentMessage(text: row.question, pending: row.reply == nil)
                                .accessibilityLabel("You asked \(row.question)")
                                .padding(.leading, 42)
                            if let answer = row.reply {
                                reply(answer).id("reply-\(row.id)")
                                    .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .topLeading)))
                            }
                        }
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                            if row.id == latest && row.reply != nil { exchangeHeight = height }
                        }
                        .padding(.bottom, row.reply == nil ? studio.rowInset : 0)
                        .animation(reduced ? nil : .snappy(duration: 0.23), value: row.reply != nil)
                    }
                }
                .textSelection(.enabled)
                .padding(.horizontal, studio.compact ? 12 : 16)
                .padding(.top, studio.rowInset).padding(.bottom, questions.asking ? 0 : studio.rowInset)
            }
            .onChange(of: questions.turns.count, initial: true) {
                if let last = rows.last, last.reply != nil { proxy.scrollTo("reply-\(last.id)", anchor: .top) }
            }
            .onChange(of: questions.asking, initial: true) {
                if questions.asking, let last = rows.last { proxy.scrollTo(last.id, anchor: .bottom) }
            }
        }
    }

    private func reply(_ answer: Explanation) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Label(harness.name, systemImage: "sparkles")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(accent)
                CopyReply(text: answer.answer)
            }
            Text(verbatim: answer.answer).font(.system(size: 14)).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .modifier(ChatBubble(outgoing: false))
            if !answer.files.isEmpty {
                FileLinks(paths: answer.files, openFile: openFile).foregroundStyle(accent)
            }
        }
        .frame(maxWidth: 720, alignment: .leading)
        .padding(.trailing, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct CopyReply: View {
    let text: String
    @State private var copied: Bool?

    var body: some View {
        let label = copied == nil ? "Copy reply" : copied == true ? "Copied" : "Copy failed"
        HStack(spacing: 3) {
            IconButton(title: label, systemImage: copied == true ? "checkmark" : "doc.on.doc", size: 22) {
                NSPasteboard.general.clearContents()
                copied = NSPasteboard.general.setString(text, forType: .string)
            }.help(label)
            if copied != nil { Text(label).font(.caption) }
        }
        .foregroundStyle(.secondary)
        .task(id: copied) {
            guard copied != nil else { return }
            try? await Task.sleep(for: .seconds(1.4))
            if !Task.isCancelled { copied = nil }
        }
    }
}
