import Foundation
import Network
import Observation

public enum DisplayState: String, Sendable { case stopped, connecting, streaming, failed }

@MainActor @Observable
public final class AndroidDisplaySession {
    public private(set) var state: DisplayState = .stopped
    public private(set) var dimensions = VideoDimensions(width: 1080, height: 1920)
    public private(set) var lastError: String?
    public private(set) var logURL: URL?
    @ObservationIgnored public var onVideoEvent: (@MainActor (VideoStreamEvent) -> Void)?
    @ObservationIgnored public var onClipboard: (@MainActor (String) -> Void)?
    @ObservationIgnored public var onReset: (@MainActor () -> Void)?
    @ObservationIgnored public var onReleaseInput: (@MainActor () -> [Data])?
    @ObservationIgnored public private(set) var receivedFrames = 0
    @ObservationIgnored public private(set) var lastConfiguration: EncodedVideoPacket?
    private let paths: RuntimePaths
    private var serial: String?
    private var port: String?
    private var remoteFile: String?
    private var server: Process?
    private var logHandle: FileHandle?
    private var video: DisplaySocket?
    private var control: DisplaySocket?
    private var videoTask: Task<Void, Never>?
    private var controlTask: Task<Void, Never>?
    private var sendTask: Task<Void, Never>?
    private var generation = UUID()
    private var awaitingClipboard = false
    private var stopping = false
    public var acceptsInput: Bool { state == .streaming && !stopping }

    public static let serverVersion = "5.0.1"
    private static let serverURL = URL(string: "https://github.com/Genymobile/scrcpy/releases/download/v5.0.1/scrcpy-server-v5.0.1")!
    private static let serverSHA256 = "764eb6f79811d5211fe9df341120882ba9994c7a61b897d7bf3fb662e53bc536"

    public init(paths: RuntimePaths) { self.paths = paths }

    public func start(serial: String, deviceID: UUID? = nil, quality: DisplayQuality = .balanced) async throws {
        await stop()
        let token = UUID(); generation = token
        state = .connecting; lastError = nil; receivedFrames = 0
        self.serial = serial
        do {
            try paths.prepareDirectories()
            let file = try await serverFile()
            try Task.checkCancellation()
            guard generation == token else { throw CancellationError() }
            let scid = String(format: "%08x", UInt32.random(in: 1...0x7fffffff))
            let remote = "/data/local/tmp/mandroide-display-\(scid).jar"
            remoteFile = remote
            _ = try await adb(serial, ["push", file.path, remote])
            let forwarded = try await adb(serial, ["forward", "tcp:0", "localabstract:scrcpy_\(scid)"])
            let portText = forwarded.output.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let portNumber = UInt16(portText), portNumber > 0 else {
                throw MandroidError.message("Unable to create the Android display connection.")
            }
            port = "tcp:\(portNumber)"
            let prefix = deviceID.map { "mandroide_" + $0.uuidString.lowercased().replacingOccurrences(of: "-", with: "") + "-" } ?? ""
            let log = paths.logs.appendingPathComponent(prefix + "display-\(scid).log")
            FileManager.default.createFile(atPath: log.path, contents: nil)
            let handle = try FileHandle(forWritingTo: log)
            logURL = log; logHandle = handle
            let process = Process()
            process.executableURL = paths.adb
            process.arguments = ["-s", serial, "shell", "CLASSPATH=\(remote)", "app_process", "/", "com.genymobile.scrcpy.Server", Self.serverVersion,
                                 "scid=\(scid)", "tunnel_forward=true", "audio=false", "control=true", "video_codec=h264",
                                 "send_device_meta=false",
                                 "send_stream_meta=true", "send_frame_meta=true", "send_dummy_byte=true",
                                 "video_codec_options=i-frame-interval=1",
                                 "clipboard_autosync=false", "cleanup=true", "power_on=true", "log_level=warn"] + quality.serverOptions
            process.environment = paths.environment
            process.standardInput = FileHandle.nullDevice; process.standardOutput = handle; process.standardError = handle
            try process.run(); server = process
            // adb forward accepts TCP before the Android server has bound its abstract socket.
            var connectedVideo: DisplaySocket?
            let connectionDeadline = Date().addingTimeInterval(15)
            for _ in 0..<35 {
                try Task.checkCancellation()
                guard generation == token, process.isRunning, Date() < connectionDeadline else { break }
                let candidate = DisplaySocket(port: portNumber)
                video = candidate
                do {
                    try await candidate.connect()
                    let dummy = try await candidate.readExactly(1, timeout: 4)
                    guard dummy == Data([0]) else { throw MandroidError.message("Invalid video connection session.") }
                    connectedVideo = candidate; break
                } catch {
                    candidate.cancel()
                    if Task.isCancelled { throw CancellationError() }
                    try await Task.sleep(for: .milliseconds(150))
                }
            }
            guard let connectedVideo else {
                let details = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
                throw MandroidError.message("Unable to initialize the Android display. \(details.suffix(1800))")
            }
            let controller = DisplaySocket(port: portNumber)
            control = controller
            try await controller.connect()
            let codec = try await connectedVideo.readExactly(4, timeout: 10)
            guard codec == Data("h264".utf8) else { throw MandroidError.message("Android did not provide a valid H.264 stream.") }
            try Task.checkCancellation()
            guard generation == token else { throw CancellationError() }
            videoTask = Task { [weak self] in
                do {
                    while !Task.isCancelled {
                        let header = try DisplayProtocol.parseHeader(await connectedVideo.readExactly(12))
                        switch header {
                        case .session(let size):
                            guard let self, self.generation == token else { return }
                            self.dimensions = size; self.lastConfiguration = nil
                            self.onVideoEvent?(.dimensions(size))
                        case .frame(let count, let timestamp, let configuration, let keyFrame):
                            let bytes = try await connectedVideo.readExactly(count)
                            guard let self, self.generation == token else { return }
                            let packet = EncodedVideoPacket(data: bytes, timestamp: timestamp, isConfiguration: configuration, isKeyFrame: keyFrame)
                            if configuration { self.lastConfiguration = packet }
                            else { self.receivedFrames += 1; if self.state != .streaming { self.state = .streaming } }
                            self.onVideoEvent?(.packet(packet))
                        }
                    }
                } catch {
                    guard let self, self.generation == token, !Task.isCancelled else { return }
                    await self.fail("Android display disconnected. \(error.localizedDescription)", token: token)
                }
            }
            controlTask = Task { [weak self] in
                do {
                    while !Task.isCancelled {
                        let type = try await controller.readExactly(1)
                        switch type.first {
                        case 0:
                            let lengthData = try await controller.readExactly(4)
                            let length = Int(lengthData.bigEndianInteger(at: 0, count: 4))
                            guard length <= 262_144 else { throw MandroidError.message("The clipboard exceeds the size limit.") }
                            let data = try await controller.readExactly(length)
                            guard let self, self.generation == token else { return }
                            if self.awaitingClipboard {
                                self.awaitingClipboard = false
                                self.onClipboard?(String(decoding: data, as: UTF8.self))
                            }
                        case 1: _ = try await controller.readExactly(8) // clipboard sequence acknowledgement
                        default: throw MandroidError.message("Invalid control response.")
                        }
                    }
                } catch {
                    guard let self, self.generation == token, !Task.isCancelled else { return }
                    await self.fail("Android control connection lost.", token: token)
                }
            }
        } catch {
            if generation == token {
                await stop()
                if !(error is CancellationError) { lastError = error.localizedDescription; state = .failed }
            }
            throw error
        }
    }

    public func send(_ data: Data) {
        guard let control, acceptsInput else { return }
        let previous = sendTask, token = generation
        // Preserve down/move/up and key ordering across concurrent Network callbacks.
        sendTask = Task { [weak self] in
            await previous?.value
            guard let self, self.generation == token, !Task.isCancelled else { return }
            do { try await control.send(data) }
            catch {
                if self.generation == token, !self.stopping {
                    // Do not await stop from the send queue: stop drains it.
                    Task { [weak self] in await self?.fail("Unable to send input to Android.", token: token) }
                }
            }
        }
    }
    public func key(_ code: UInt32, meta: UInt32 = 0) {
        send(DisplayProtocol.key(code: code, action: 0, meta: meta))
        send(DisplayProtocol.key(code: code, action: 1, meta: meta))
    }
    public func flushInput() async { await sendTask?.value }
    public func paste(_ text: String) { send(DisplayProtocol.clipboard(text, paste: true)) }
    public func copy(cut: Bool = false) {
        guard state == .streaming else { return }
        awaitingClipboard = true; send(DisplayProtocol.getClipboard(cut: cut))
    }

    public func stop() async {
        guard !stopping else { return }
        stopping = true
        defer { stopping = false }
        let releases = onReleaseInput?() ?? []
        if let controller = control, !releases.isEmpty {
            let previous = sendTask
            let watchdog = Task {
                do { try await Task.sleep(for: .milliseconds(500)); controller.cancel() } catch {}
            }
            // A TCP send completion only means queued locally. Half-close the
            // write side and let the server consume all UP packets before EOF.
            // Cleanup runs independently of a cancelled caller.
            await Task {
                await previous?.value
                var packets = Data()
                for packet in releases { packets.append(packet) }
                do { try await controller.send(packets); try await controller.finishSending() } catch {}
                while !controller.hasReadEnded { try? await Task.sleep(for: .milliseconds(10)) }
            }.value
            watchdog.cancel()
        }
        generation = UUID()
        let oldSerial = serial, oldPort = port, oldFile = remoteFile
        serial = nil; port = nil; remoteFile = nil
        videoTask?.cancel(); videoTask = nil; controlTask?.cancel(); controlTask = nil
        sendTask?.cancel(); sendTask = nil
        video?.cancel(); control?.cancel(); video = nil; control = nil
        if let server, server.isRunning { server.terminate() }
        server = nil; try? logHandle?.close(); logHandle = nil
        lastConfiguration = nil; awaitingClipboard = false; state = .stopped
        onReset?()
        if let oldSerial {
            // Cleanup also runs when this is called by a cancelled video/start task.
            await Task {
                if let oldPort { _ = try? await self.adb(oldSerial, ["forward", "--remove", oldPort], timeout: 4) }
                if let oldFile { _ = try? await self.adb(oldSerial, ["shell", "rm", "-f", oldFile], timeout: 4) }
            }.value
        }
    }
    private func fail(_ message: String, token: UUID) async {
        guard generation == token, !stopping else { return }
        await stop(); lastError = message; state = .failed
    }
    private func adb(_ serial: String, _ args: [String], timeout: TimeInterval = 30) async throws -> CommandResult {
        try await CommandRunner.run(paths.adb, ["-s", serial] + args, environment: paths.environment, timeout: timeout)
    }
    private func serverFile() async throws -> URL {
        let tools = paths.root.appendingPathComponent("tools")
        try FileManager.default.createDirectory(at: tools, withIntermediateDirectories: true)
        let file = tools.appendingPathComponent("scrcpy-server-v\(Self.serverVersion)")
        let archive = SDKArchive(url: Self.serverURL, size: 733_930, checksum: Self.serverSHA256, checksumType: "sha256")
        if (try? RuntimeInstaller.verify(file, archive: archive)) == nil {
            let (temporary, response) = try await URLSession.shared.download(from: Self.serverURL)
            defer { try? FileManager.default.removeItem(at: temporary) }
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw MandroidError.message("Unable to download the Android display server.") }
            try RuntimeInstaller.verify(temporary, archive: archive)
            try Data(contentsOf: temporary).write(to: file, options: .atomic)
        }
        return file
    }
}

private final class DisplaySocket: @unchecked Sendable {
    private let connection: NWConnection
    private let queue = DispatchQueue(label: "app.mandroide.display.socket", qos: .userInteractive)
    private let stateLock = NSLock()
    private var readEnded = false
    var hasReadEnded: Bool { stateLock.withLock { readEnded } }
    init(port: UInt16) { connection = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!, using: .tcp) }
    func connect() async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let once = ConnectionCompletion(continuation)
                connection.stateUpdateHandler = { state in
                    switch state {
                    case .ready: once.finish(nil)
                    case .failed(let error): once.finish(error)
                    case .cancelled: once.finish(CancellationError())
                    default: break
                    }
                }
                connection.start(queue: queue)
                queue.asyncAfter(deadline: .now() + 4) { [connection] in
                    if once.finish(MandroidError.message("The display connection timed out.")) { connection.cancel() }
                }
            }
        } onCancel: { self.connection.cancel() }
    }
    func readExactly(_ count: Int, timeout: TimeInterval? = nil) async throws -> Data {
        let watchdog: Task<Void, Never>? = timeout.map { seconds in
            Task { [connection] in
                do { try await Task.sleep(for: .seconds(seconds)); connection.cancel() } catch {}
            }
        }
        defer { watchdog?.cancel() }
        return try await withTaskCancellationHandler {
            var result = Data()
            result.reserveCapacity(count)
            while result.count < count {
                try Task.checkCancellation()
                let chunk: Data = try await withCheckedThrowingContinuation { continuation in
                    connection.receive(minimumIncompleteLength: 1, maximumLength: min(count - result.count, 1_048_576)) { data, _, complete, error in
                        if let data, !data.isEmpty { continuation.resume(returning: data) }
                        else {
                            self.stateLock.withLock { self.readEnded = true }
                            continuation.resume(throwing: error ?? MandroidError.message(complete ? "The display stream has closed." : "Unable to read the display stream."))
                        }
                    }
                }
                result.append(chunk)
            }
            return result
        } onCancel: { self.connection.cancel() }
    }
    func send(_ data: Data) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            connection.send(content: data, completion: .contentProcessed { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            })
        }
    }
    func finishSending() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            connection.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            })
        }
    }
    func cancel() { stateLock.withLock { readEnded = true }; connection.cancel() }
}

private final class ConnectionCompletion: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, any Error>?
    init(_ continuation: CheckedContinuation<Void, any Error>) { self.continuation = continuation }
    @discardableResult func finish(_ error: (any Error)?) -> Bool {
        lock.lock(); let continuation = self.continuation; self.continuation = nil; lock.unlock()
        guard let continuation else { return false }
        if let error { continuation.resume(throwing: error) } else { continuation.resume() }
        return true
    }
}
