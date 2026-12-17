import PRCore
import SwiftUI

/// Fictional PDF service, available even when a real repository is connected.
struct EagleExample: View {
    @Environment(\.dismiss) private var dismiss
    @State private var questions = DiagramQuestions()
    var reader = ReaderSize(name: "sample run", width: 892, height: 632)

    static let map = RepositoryMap(planes: [
        .init("Control plane", [.init("Run queue", .input), .init("Scheduler", .route), .init("Watchdog", .clock)]),
        .init("Probabilistic plane", [.init("Model router", .route), .init("Model provider", .model)]),
        .init("Execution plane", [.init("Worker", .worker), .init("Browser", .browser), .init("PDF preview", .file)]),
        .init("State & outputs", [.init("Job history", .database), .init("Files", .file)])
    ], origin: .sample)

    static let story: EagleScenario = {
        let start: [EagleScenario.Step] = [
            .init(0, "Queue a preview", "job 42", "A user asks for a PDF preview. The queue accepts job 42.", [
                .init(0, "accept", "job 42", .call), .init(0, "dispatch", "render(42)", .send)
            ]),
            .init(2, "The run times out", "close requested", "The watchdog times out while the render request is in flight.", [
                .init(1, "deadline", "expired", .check), .init(1, "close session", "close()", .send)
            ]),
            .init(6, "Shut down the browser", "browser = nil", "The pool releases the session. The backend closes the process and clears its handle.", [
                .init(3, "release session", "lease returned", .write),
                .init(4, "close()", "close browser", .send),
                .init(5, "exit", "process gone", .reply),
                .init(4, "clear handle", "browser = nil", .write)
            ]),
            .init(5, "The delayed job arrives", "render(42)", "The worker receives job 42 and requests a browser from the pool.", [
                .init(2, "receive", "job 42", .call), .init(2, "submit", "render(42)", .send)
            ])
        ]
        let request: [EagleScenario.Hop] = [
            .init(3, "mailbox", "render(42)", .call), .init(3, "take request", "job 42", .send)
        ]
        var fixed = start
        fixed[2] = .init(6, "Remember shutdown", "closed = true", "The backend records shutdown before releasing its browser handle.",
                         start[2].route.prefix(1) + [.init(4, "mark closed", "closed = true", .write)] + start[2].route.dropFirst())
        return EagleScenario(
            title: "Can a late job reopen a closed browser?",
            setup: "Job 42 needs a PDF preview. Its browser session closes before the render request arrives.",
            edgeCase: "A missing browser can mean “never started” or “already shut down.”",
            change: "The backend now remembers that shutdown is final. Its guard stops job 42 before it can reach the launcher.",
            before: start + [
                .init(6, "Mistake absence for a first launch", "browser = nil", "The backend sees an empty handle and treats the session as new.", request + [
                    .init(4, "admit request", "handle empty", .check)
                ]),
                .init(6, "Launch a second browser", "Browser reopened", "The backend launches Chromium for a run that already ended.", [
                    .init(4, "launch()", "start Chromium", .send),
                    .init(5, "start process", "new browser", .write),
                    .init(5, "ready", "running", .reply)
                ])
            ],
            after: fixed + [
                .init(6, "Check the shutdown flag", "closed = true", "The pool forwards the same request. The backend checks its terminal state first.", request + [
                    .init(4, "admit request", "closed = true", .check)
                ]),
                .init(6, "Return the error to the pool", "Browser stays closed", "The guard rejects job 42. The pool receives the error and Chromium stays stopped.", [
                    .init(4, "reject", "SessionClosed", .stop),
                    .init(3, "return error", "job 42 refused", .reply)
                ])
            ], files: ["session.swift"], parts: [
                .init("Run queue", "Accepts a preview job and dispatches it to a worker.", "session.swift"),
                .init("Watchdog", "Ends the session at its deadline, even when work is still on the way.", "session.swift"),
                .init("Worker", "Receives the delayed job and asks the pool for a browser.", "session.swift"),
                .init("Session pool actor", "Serializes requests in its mailbox and hands each render job to the backend.", "session.swift"),
                .init("Browser backend", "Owns the browser handle. It decides whether a request can start a new process.", "session.swift"),
                .init("Chromium", "The browser process renders the PDF. Only a launch request can bring it back.", "session.swift")
            ])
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
            reader.controls
            Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
        }, player: Self.playing)
        .environment(questions)
        .readerFrame(reader)
    }
}
