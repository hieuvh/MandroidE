import Foundation

public struct CommandResult: Sendable {
    public let status: Int32
    public let output: String
}

// Process output goes to a temporary file: a full pipe must never deadlock ADB or unzip.
public enum CommandRunner {
    public static func run(_ executable: URL, _ arguments: [String],
                           environment: [String: String]? = nil,
                           timeout: TimeInterval = 30, check: Bool = true) async throws -> CommandResult {
        try Task.checkCancellation()
        let running = try RunningCommand(executable, arguments, environment: environment)
        return try await withTaskCancellationHandler {
            let deadline = Date().addingTimeInterval(timeout)
            while running.isRunning {
                try Task.checkCancellation()
                if Date() >= deadline {
                    running.cancel()
                    throw MandroidError.message("Lệnh quá thời gian chờ: \(executable.lastPathComponent).")
                }
                try await Task.sleep(for: .milliseconds(100))
            }
            try Task.checkCancellation()
            let result = running.result()
            if check && result.status != 0 {
                throw MandroidError.message("\(executable.lastPathComponent): \(result.output.suffix(4000))")
            }
            return result
        } onCancel: { running.cancel() }
    }
}

private final class RunningCommand: @unchecked Sendable {
    private let process: Process
    private let file: URL
    private let handle: FileHandle
    private let lock = NSLock()
    init(_ executable: URL, _ arguments: [String], environment: [String: String]?) throws {
        file = FileManager.default.temporaryDirectory.appendingPathComponent("mandroide-command-\(UUID().uuidString)")
        FileManager.default.createFile(atPath: file.path, contents: nil)
        handle = try FileHandle(forWritingTo: file)
        process = Process(); process.executableURL = executable; process.arguments = arguments
        process.environment = environment; process.standardOutput = handle; process.standardError = handle
        process.standardInput = FileHandle.nullDevice
        do { try process.run() } catch {
            try? handle.close(); try? FileManager.default.removeItem(at: file); throw error
        }
    }
    var isRunning: Bool { process.isRunning }
    func cancel() {
        lock.lock(); defer { lock.unlock() }
        if process.isRunning {
            process.terminate()
            // ADB may not honor TERM. This PID remains owned by this Process object.
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
    }
    func result() -> CommandResult {
        let data = (try? Data(contentsOf: file)) ?? Data()
        return CommandResult(status: process.terminationStatus, output: String(decoding: data, as: UTF8.self))
    }
    deinit {
        cancel(); try? handle.close(); try? FileManager.default.removeItem(at: file)
    }
}
