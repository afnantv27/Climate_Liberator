import Foundation

/// Runs a command-line tool without blocking any thread; output goes to a log file.
/// Apps opened from Finder get a minimal PATH, so the usual Python install
/// locations (Homebrew, python.org) are added.
enum ToolProcess {
    static let searchPath = [
        "/opt/homebrew/bin", "/usr/local/bin",
        "/Library/Frameworks/Python.framework/Versions/Current/bin",
        "/usr/bin", "/bin", "/usr/sbin", "/sbin",
    ].joined(separator: ":")

    nonisolated struct Failure: LocalizedError, Sendable {
        let message: String
        var errorDescription: String? { message }
    }

    /// Runs `executable` in `directory`; returns the exit status.
    static func run(_ executable: URL, arguments: [String], in directory: URL, log: URL) async throws -> Int32 {
        FileManager.default.createFile(atPath: log.path, contents: nil)
        let handle = try FileHandle(forWritingTo: log)
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = directory
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = searchPath + ":" + (environment["PATH"] ?? "")
        environment["PYTHONUNBUFFERED"] = "1"
        process.environment = environment
        process.standardOutput = handle
        process.standardError = handle
        return try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { finished in
                try? handle.close()
                continuation.resume(returning: finished.terminationStatus)
            }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                try? handle.close()
                continuation.resume(throwing: Failure(message: "Could not start \(executable.lastPathComponent): \(error.localizedDescription)"))
            }
        }
    }

    /// The last few lines of a log, enough to explain a failure.
    static func tail(_ log: String, lines: Int = 6) -> String {
        log.split(separator: "\n").suffix(lines).joined(separator: "\n")
    }
}
