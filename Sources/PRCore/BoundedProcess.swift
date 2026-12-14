import Darwin
import Foundation

enum BoundedProcess {
    enum Failure: Error { case timeout, limit }

    /// Pump both pipes without blocking a cooperative executor, even when a CLI stalls or exits early.
    static func run(_ process: Process, input: Data, timeout: Duration, limit: Int) async throws -> (Data, Int32) {
        let stdin = Pipe(), stdout = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        let writer = stdin.fileHandleForWriting, reader = stdout.fileHandleForReading
        let writeFD = writer.fileDescriptor, readFD = reader.fileDescriptor
        guard fcntl(writeFD, F_SETNOSIGPIPE, 1) == 0, fcntl(writeFD, F_SETFL, O_NONBLOCK) == 0,
              fcntl(readFD, F_SETFL, O_NONBLOCK) == 0 else { throw POSIXError(.EIO) }
        try Task.checkCancellation()
        try process.run()
        defer {
            if process.isRunning {
                let pid = process.processIdentifier
                kill(getpgid(pid) == pid ? -pid : pid, SIGKILL)
            }
        }

        if input.isEmpty { try writer.close() }
        let deadline = ContinuousClock.now + timeout
        var sent = 0, output = Data(), buffer = [UInt8](repeating: 0, count: 16384)
        while true {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else { throw Failure.timeout }
            if sent < input.count {
                let count = input.withUnsafeBytes {
                    Darwin.write(writeFD, $0.baseAddress!.advanced(by: sent), input.count - sent)
                }
                if count > 0 {
                    sent += count
                    if sent == input.count { try writer.close() }
                } else if count < 0 && errno != EAGAIN && errno != EINTR {
                    throw POSIXError(.EIO)
                }
            }
            let count = Darwin.read(readFD, &buffer, buffer.count)
            if count > 0 {
                guard output.count + count <= limit else { throw Failure.limit }
                output.append(contentsOf: buffer.prefix(count))
            } else if count < 0 && errno != EAGAIN && errno != EINTR {
                throw POSIXError(.EIO)
            } else if count == 0 && !process.isRunning {
                guard sent == input.count, process.terminationReason == .exit else { throw POSIXError(.EIO) }
                return (output, process.terminationStatus)
            } else {
                try await Task.sleep(for: .milliseconds(20))
            }
        }
    }
}
