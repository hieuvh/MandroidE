import CryptoKit
import Foundation
import os
import Testing
@testable import MandroidCore

private let downloadPayload = Data(String(repeating: "0123456789abcdefghijklmnopqrstuvwxyz", count: 4096).utf8)
private let prefixLength = 65_536

private struct DownloadReply: Sendable {
    var status = 200
    var headers: [String: String]
    var data: Data
    var failure: URLError.Code? = nil
    var keepOpen = false
}

private final class DownloadScript: Sendable {
    private struct State { var replies: [DownloadReply]; var requests: [URLRequest] = [] }
    private let state: OSAllocatedUnfairLock<State>
    init(_ replies: [DownloadReply]) { state = OSAllocatedUnfairLock(initialState: State(replies: replies)) }
    func next(_ request: URLRequest) -> DownloadReply {
        state.withLock {
            $0.requests.append(request)
            return $0.replies.isEmpty ? DownloadReply(status: 500, headers: [:], data: Data()) : $0.replies.removeFirst()
        }
    }
    var requests: [URLRequest] { state.withLock { $0.requests } }
}

private final class DownloadProtocol: URLProtocol, @unchecked Sendable {
    static let scripts = OSAllocatedUnfairLock(initialState: [String: DownloadScript]())
    private let stopped = OSAllocatedUnfairLock(initialState: false)
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "runtime-download.test" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url, let script = Self.scripts.withLock({ $0[url.path] }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL)); return
        }
        let reply = script.next(request)
        let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: "HTTP/1.1", headerFields: reply.headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if !reply.data.isEmpty { client?.urlProtocol(self, didLoad: reply.data) }
        if let failure = reply.failure {
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.03) { [self] in
                if !stopped.withLock({ $0 }) { client?.urlProtocol(self, didFailWithError: URLError(failure)) }
            }
        } else if !reply.keepOpen { client?.urlProtocolDidFinishLoading(self) }
    }
    override func stopLoading() { stopped.withLock { $0 = true } }
}

@Suite("Resumable runtime downloads")
struct RuntimeDownloadTests {
    private struct Fixture {
        let root: URL
        let archive: SDKArchive
        let downloader: RuntimeDownload
        let script: DownloadScript
        let data = downloadPayload
        init(_ replies: [DownloadReply], attempts: Int = 4) throws {
            root = FileManager.default.temporaryDirectory.appendingPathComponent("MandroidE-download-\(UUID())")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let url = URL(string: "https://runtime-download.test/\(UUID())")!
            archive = SDKArchive(url: url, size: Int64(data.count),
                                 checksum: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined(), checksumType: "sha256")
            let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [DownloadProtocol.self]
            downloader = RuntimeDownload(root: root, configuration: config, maxAttempts: attempts, retryDelay: .zero)
            let registeredScript = DownloadScript(replies)
            script = registeredScript
            DownloadProtocol.scripts.withLock { $0[url.path] = registeredScript }
        }
        func seed(_ bytes: Data, validator: String? = "\"stable\"") throws {
            let files = downloader.files(for: archive)
            try FileManager.default.createDirectory(at: files.partial.deletingLastPathComponent(), withIntermediateDirectories: true)
            try bytes.write(to: files.partial)
            try JSONEncoder().encode(RuntimeDownload.Metadata(archive: archive, validator: validator)).write(to: files.metadata)
        }
        func cleanUp() {
            _ = DownloadProtocol.scripts.withLock { $0.removeValue(forKey: archive.url.path) }
            try? FileManager.default.removeItem(at: root)
        }
    }
    private let data = downloadPayload
    private var full: DownloadReply { DownloadReply(headers: ["Content-Length": "\(data.count)", "ETag": "\"stable\""], data: data) }
    private var tail: DownloadReply { DownloadReply(status: 206, headers: ["Content-Length": "\(data.count - prefixLength)", "Content-Range": "bytes \(prefixLength)-\(data.count - 1)/\(data.count)", "ETag": "\"stable\""], data: data.dropFirst(prefixLength)) }

    @Test func retriesLostConnectionUsingRangeAndIfRange() async throws {
        var interrupted = full; interrupted.data = data.prefix(prefixLength); interrupted.failure = .networkConnectionLost
        let fixture = try Fixture([interrupted, tail]); defer { fixture.cleanUp() }
        let file = try await fixture.downloader.fetch(fixture.archive) { _ in }
        #expect(try Data(contentsOf: file) == data)
        let requests = fixture.script.requests
        #expect(requests.count == 2)
        #expect(requests.last?.value(forHTTPHeaderField: "Range") == "bytes=\(prefixLength)-")
        #expect(requests.last?.value(forHTTPHeaderField: "If-Range") == "\"stable\"")
    }

    @Test func preservesPartialAfterFailureAndResumesWithNewDownloader() async throws {
        var interrupted = full; interrupted.data = data.prefix(prefixLength); interrupted.failure = .networkConnectionLost
        let fixture = try Fixture([interrupted, tail], attempts: 1); defer { fixture.cleanUp() }
        await #expect(throws: (any Error).self) { try await fixture.downloader.fetch(fixture.archive) { _ in } }
        #expect(try fixture.downloader.cachedByteCount(for: fixture.archive) == Int64(prefixLength))
        let newDownloader = RuntimeDownload(root: fixture.root, configuration: fixture.downloader.configuration, retryDelay: .zero)
        let file = try await newDownloader.fetch(fixture.archive) { _ in }
        #expect(try Data(contentsOf: file) == data)
        #expect(fixture.script.requests.last?.value(forHTTPHeaderField: "Range") == "bytes=\(prefixLength)-")
    }

    @Test func serverIgnoringRangeReplacesRatherThanAppends() async throws {
        let fixture = try Fixture([full]); defer { fixture.cleanUp() }
        try fixture.seed(data.prefix(prefixLength))
        let file = try await fixture.downloader.fetch(fixture.archive) { _ in }
        #expect(try Data(contentsOf: file) == data)
    }

    @Test func wrongContentRangeNeverAppendsToPartial() async throws {
        var reply = tail; reply.headers["Content-Range"] = "bytes \(prefixLength - 1)-\(data.count - 2)/\(data.count)"
        let fixture = try Fixture([reply]); defer { fixture.cleanUp() }
        try fixture.seed(data.prefix(prefixLength))
        await #expect(throws: (any Error).self) { try await fixture.downloader.fetch(fixture.archive) { _ in } }
        #expect(try Data(contentsOf: fixture.downloader.files(for: fixture.archive).partial) == data.prefix(prefixLength))
        #expect(fixture.script.requests.count == 1)
    }

    @Test(arguments: [true, false])
    func changedValidatorOrUnsatisfiableRangeRestartsSafely(changedValidator: Bool) async throws {
        var reply = tail
        if changedValidator { reply.headers["ETag"] = "\"changed\"" }
        else { reply = DownloadReply(status: 416, headers: ["Content-Range": "bytes */\(data.count)"], data: Data()) }
        let fixture = try Fixture([reply, full]); defer { fixture.cleanUp() }
        try fixture.seed(data.prefix(prefixLength))
        let file = try await fixture.downloader.fetch(fixture.archive) { _ in }
        #expect(try Data(contentsOf: file) == data)
        #expect(fixture.script.requests.count == 2)
        #expect(fixture.script.requests.last?.value(forHTTPHeaderField: "Range") == nil)
    }

    @Test func cancellationKeepsWrittenBytesAndDoesNotRetry() async throws {
        var reply = full; reply.data = data.prefix(prefixLength); reply.keepOpen = true
        let fixture = try Fixture([reply, tail]); defer { fixture.cleanUp() }
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        let task = Task {
            try await fixture.downloader.fetch(fixture.archive) { if $0.receivedBytes >= prefixLength { continuation.yield(()) } }
        }
        // A deadline makes a failed streaming callback fail the test, not hang it.
        let timeout = Task { try await Task.sleep(for: .seconds(3)); task.cancel(); continuation.finish() }
        for await _ in stream { break }
        timeout.cancel(); continuation.finish()
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(try fixture.downloader.cachedByteCount(for: fixture.archive) == Int64(prefixLength))
        #expect(fixture.script.requests.count == 1)
        let file = try await fixture.downloader.fetch(fixture.archive) { _ in }
        #expect(try Data(contentsOf: file) == data)
    }

    @Test func cachedArchiveIsVerifiedAndCorruptDataIsDiscarded() async throws {
        let fixture = try Fixture([full]); defer { fixture.cleanUp() }
        try fixture.seed(data)
        _ = try await fixture.downloader.fetch(fixture.archive) { _ in }
        #expect(fixture.script.requests.isEmpty)
        try fixture.seed(Data(repeating: 0, count: data.count))
        await #expect(throws: (any Error).self) { try await fixture.downloader.fetch(fixture.archive) { _ in } }
        #expect(!FileTransaction.exists(fixture.downloader.files(for: fixture.archive).partial))
        _ = try await fixture.downloader.fetch(fixture.archive) { _ in }
        #expect(fixture.script.requests.count == 1)
    }

    @Test func digestMismatchAfterNetworkDownloadCannotBecomeAnInstalledArchive() async throws {
        var reply = full; reply.data = Data(repeating: 0, count: data.count)
        let fixture = try Fixture([reply]); defer { fixture.cleanUp() }
        await #expect(throws: (any Error).self) { try await fixture.downloader.fetch(fixture.archive) { _ in } }
        #expect(!FileTransaction.exists(fixture.downloader.files(for: fixture.archive).partial))
    }

    @Test(arguments: [true, false])
    func invalidCacheMetadataOrOversizedFileStartsFresh(invalidMetadata: Bool) async throws {
        let fixture = try Fixture([full]); defer { fixture.cleanUp() }
        try fixture.seed(invalidMetadata ? data.prefix(prefixLength) : data + Data([0]))
        if invalidMetadata { try Data("invalid metadata".utf8).write(to: fixture.downloader.files(for: fixture.archive).metadata) }
        let file = try await fixture.downloader.fetch(fixture.archive) { _ in }
        #expect(try Data(contentsOf: file) == data)
        #expect(fixture.script.requests.first?.value(forHTTPHeaderField: "Range") == nil)
    }

    @Test func changedChecksumCannotReuseAnotherArchiveOrFollowCacheSymlink() throws {
        let fixture = try Fixture([]); defer { fixture.cleanUp() }
        try fixture.seed(data.prefix(prefixLength))
        let changed = SDKArchive(url: fixture.archive.url, size: fixture.archive.size,
                                 checksum: String(repeating: "0", count: 64), checksumType: "sha256")
        #expect(fixture.downloader.files(for: changed).partial != fixture.downloader.files(for: fixture.archive).partial)
        #expect(try fixture.downloader.cachedByteCount(for: changed) == 0)
        let outside = fixture.root.appendingPathComponent("sentinel")
        try data.write(to: outside)
        let file = fixture.downloader.files(for: fixture.archive).partial
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createSymbolicLink(at: file, withDestinationURL: outside)
        #expect(throws: (any Error).self) { try fixture.downloader.discard(fixture.archive) }
        #expect(try Data(contentsOf: outside) == data)
    }

    @Test(arguments: [408, 429, 503])
    func retriesTransientHTTPFailuresWithoutLosingPartial(status: Int) async throws {
        let fixture = try Fixture([DownloadReply(status: status, headers: [:], data: Data()), tail]); defer { fixture.cleanUp() }
        try fixture.seed(data.prefix(prefixLength))
        let file = try await fixture.downloader.fetch(fixture.archive) { _ in }
        #expect(try Data(contentsOf: file) == data)
        #expect(fixture.script.requests.allSatisfy { $0.value(forHTTPHeaderField: "Range") == "bytes=\(prefixLength)-" })
    }

    @Test func resumesAfterAnActualTCPDisconnect() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("MandroidE-http-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let script = root.appendingPathComponent("server.py"), portFile = root.appendingPathComponent("port")
        let requestsFile = root.appendingPathComponent("requests.json"), payload = root.appendingPathComponent("payload")
        try data.write(to: payload)
        try #"""
        import http.server, json, pathlib, socket, sys, time
        payload = pathlib.Path(sys.argv[1]).read_bytes()
        requests = []
        class Handler(http.server.BaseHTTPRequestHandler):
            def log_message(self, *args): pass
            def do_GET(self):
                requested = self.headers.get('Range')
                requests.append(requested)
                pathlib.Path(sys.argv[3]).write_text(json.dumps(requests))
                start = int(requested[6:-1]) if requested else 0
                self.send_response(206 if requested else 200)
                self.send_header('Content-Length', str(len(payload) - start))
                self.send_header('ETag', '"stable"')
                if requested:
                    self.send_header('Content-Range', f'bytes {start}-{len(payload)-1}/{len(payload)}')
                self.end_headers()
                self.wfile.write(payload[start:] if requested else payload[:65536])
                self.wfile.flush()
                if not requested:
                    # Drop the connection only once the client has persisted the
                    # prefix; otherwise an immediate FIN can race header delivery.
                    for _ in range(200):
                        partials = pathlib.Path(sys.argv[4]).glob('.downloads/*.part')
                        if any(p.stat().st_size >= 65536 for p in partials): break
                        time.sleep(0.01)
                    self.connection.shutdown(socket.SHUT_RDWR)
                    self.connection.close()
        server = http.server.HTTPServer(('127.0.0.1', 0), Handler)
        pathlib.Path(sys.argv[2]).write_text(str(server.server_port))
        server.serve_forever()
        """#.write(to: script, atomically: true, encoding: .utf8)
        let process = Process(); process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        process.arguments = [script.path, payload.path, portFile.path, requestsFile.path, root.path]
        process.standardOutput = FileHandle.nullDevice; process.standardError = FileHandle.nullDevice
        try process.run()
        defer { if process.isRunning { process.terminate() }; process.waitUntilExit() }
        for _ in 0..<150 {
            if FileTransaction.exists(portFile) || !process.isRunning { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        let port = try String(contentsOf: portFile, encoding: .utf8)
        let archive = SDKArchive(url: URL(string: "http://127.0.0.1:\(port)/runtime.zip")!, size: Int64(data.count),
                                 checksum: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined(), checksumType: "sha256")
        let downloader = RuntimeDownload(root: root, retryDelay: .zero)
        let file = try await downloader.fetch(archive) { _ in }
        #expect(try Data(contentsOf: file) == data)
        let requests = try JSONDecoder().decode([String?].self, from: Data(contentsOf: requestsFile))
        #expect(requests == [nil, "bytes=\(prefixLength)-"])
    }
}
