import PRCore
import SwiftUI

/// This self-contained example is also available while reviewing a connected repository.
struct EagleExample: View {
    @Environment(\.dismiss) private var dismiss
    @State private var questions = DiagramQuestions()

    static let map = RepositoryMap(planes: [
        .init("Control plane", [.init("Run queue", .input), .init("Scheduler", .route), .init("Watchdog", .clock)]),
        .init("Probabilistic plane", [.init("Model router", .route), .init("Model provider", .model)]),
        .init("Execution plane", [.init("Worker", .worker), .init("Session pool", .connection), .init("Browser", .browser)]),
        .init("State & outputs", [.init("Job history", .database), .init("PDF preview", .file)])
    ], origin: .sample)

    static let story: EagleScenario = {
        let start: [EagleScenario.Step] = [
            .init(0, "Queue a preview", "job 42", "A user asks for a PDF preview. The queue accepts job 42."),
            .init(3, "Choose a renderer", "browser required", "The router picks a model that requests a browser to render the page."),
            .init(2, "The run times out", "session closed", "The watchdog closes the session while the render request is still in flight."),
            .init(5, "A late request arrives", "job 42 · retry", "The worker receives the delayed request and asks the pool for a browser.")
        ]
        return EagleScenario(
            title: "Can a late job reopen a closed browser?",
            setup: "Job 42 needs a PDF preview. Its browser session closes before the render request arrives.",
            edgeCase: "A missing browser can mean “never started” or “already shut down.”",
            change: "The pool remembers that shutdown is final. It rejects the late request before a new browser can launch.",
            before: start + [
                .init(6, "Treat an empty pool as available", "browser = nil", "The pool sees no browser and assumes this is the first request."),
                .init(7, "Launch a second browser", "Browser reopened", "A new process starts for a run that has already ended.")
            ],
            after: start + [
                .init(6, "Check the session state", "closed = true", "The pool checks whether shutdown already happened before trying to create a browser."),
                .init(8, "Record a rejected request", "Browser stays closed", "Job 42 ends with a closed-session error. No new browser process starts.")
            ], files: ["session.swift"])
    }()

    private static let playing: EaglePlayback = {
        var player = EaglePlayback()
        player.toggle(in: story)
        return player
    }()

    var body: some View {
        EagleWalkthrough(map: Self.map, story: Self.story, openFile: nil, heading: {
            Label("Sample run", systemImage: "play.rectangle").font(.headline)
                .foregroundStyle(SketchInk.after.accent)
            Text("PDF preview").foregroundStyle(.secondary)
            Spacer()
            Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
        }, player: Self.playing)
        .environment(questions)
        .frame(width: 836, height: 620)
    }
}
