import PRCore
import SwiftUI

struct ThreadTranscript: View {
    let harness: Harness
    let accent: Color
    let openFile: (String) -> Void
    @Environment(DiagramQuestions.self) private var questions
    @Environment(\.studio) private var studio

    var body: some View {
        let turns = questions.turns
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: studio.compact ? 12 : 18) {
                    ForEach(turns.indices, id: \.self) { index in
                        let turn = turns[index]
                        VStack(alignment: .leading, spacing: 10) {
                            let previous = index == 0 ? [] : turns[index - 1].images
                            message(turn.question, images: turn.images == previous ? [] : turn.images)
                            reply(turn.response)
                        }
                        .id(index)
                    }
                    if questions.asking {
                        message(questions.prompt, images: questions.attachments.images).id(turns.count)
                    }
                }
                .textSelection(.enabled)
                .padding(.horizontal, studio.compact ? 12 : 16).padding(.vertical, studio.rowInset)
            }
            .onChange(of: turns.count, initial: true) {
                if !turns.isEmpty { proxy.scrollTo(turns.count - 1, anchor: .top) }
            }
            .onChange(of: questions.asking) {
                if questions.asking { proxy.scrollTo(turns.count, anchor: .bottom) }
            }
        }
    }

    private func message(_ question: String, images: [ChatImage]) -> some View {
        VStack(alignment: .trailing, spacing: 6) {
            if !images.isEmpty { ChatImages(images: images) }
            Text(verbatim: question)
                .font(.system(size: 14)).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(accent.opacity(0.11), in: .rect(cornerRadius: 12))
                .accessibilityLabel("You asked \(question)")
        }
        .padding(.leading, 42)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private func reply(_ answer: Explanation) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(harness.name, systemImage: "sparkles")
                .font(.subheadline.weight(.semibold)).foregroundStyle(accent)
            Text(verbatim: answer.answer).font(.system(size: 14)).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            if !answer.files.isEmpty { FileLinks(paths: answer.files, openFile: openFile) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
