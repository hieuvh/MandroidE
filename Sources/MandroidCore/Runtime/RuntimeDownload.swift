import CryptoKit
import Foundation

struct RuntimeDownloadProgress: Sendable {
    let receivedBytes: Int64
    let totalBytes: Int64
    var retryAttempt: Int? = nil
}

/// Cache identity includes the pinned digest, size and URL, never a package name.
/// A partial file is only trusted after a complete checksum verification.
struct RuntimeDownload: Sendable {
    struct Metadata: Codable { let archive: SDKArchive; var validator: String? }
    let root: URL
    var configuration: URLSessionConfiguration = .ephemeral
    var maxAttempts = 4
    var retryDelay: Duration = .seconds(1)

    func files(for archive: SDKArchive) -> (partial: URL, metadata: URL) {
        let identity = "\(archive.url.absoluteString)\n\(archive.size)\n\(archive.checksumType)\n\(archive.checksum)"
        let key = SHA256.hash(data: Data(identity.utf8)).map { String(format: "%02x", $0) }.joined()
        let directory = root.appendingPathComponent(".downloads")
        return (directory.appendingPathComponent(key + ".part"), directory.appendingPathComponent(key + ".json"))
    }

    func cachedByteCount(for archive: SDKArchive) throws -> Int64 {
        let files = files(for: archive)
        try FileTransaction.validate(files.partial, inside: root)
        try FileTransaction.validate(files.metadata, inside: root)
        guard let data = try? Data(contentsOf: files.metadata),
              let metadata = try? JSONDecoder().decode(Metadata.self, from: data), metadata.archive == archive else { return 0 }
        let size = (try? FileManager.default.attributesOfItem(atPath: files.partial.path)[.size] as? NSNumber)?.int64Value ?? 0
        return size <= archive.size ? size : 0
    }

    func fetch(_ archive: SDKArchive, onProgress: @escaping @Sendable (RuntimeDownloadProgress) -> Void) async throws -> URL {
        guard archive.size > 0 else { throw MandroidError.message("Invalid runtime size.") }
        let files = files(for: archive)
        try FileTransaction.validate(files.partial, inside: root)
        try FileTransaction.validate(files.metadata, inside: root)
        try FileManager.default.createDirectory(at: files.partial.deletingLastPathComponent(), withIntermediateDirectories: true)
        var lastError: (any Error)?
        for attempt in 0..<max(1, maxAttempts) {
            try Task.checkCancellation()
            var metadata = (try? Data(contentsOf: files.metadata)).flatMap { try? JSONDecoder().decode(Metadata.self, from: $0) }
            let fileSize = (try? FileManager.default.attributesOfItem(atPath: files.partial.path)[.size] as? NSNumber)?.int64Value ?? 0
            if metadata?.archive != archive || fileSize > archive.size {
                try discard(archive)
                metadata = Metadata(archive: archive)
                try JSONEncoder().encode(metadata).write(to: files.metadata, options: .atomic)
            }
            if !FileTransaction.exists(files.partial) {
                guard FileManager.default.createFile(atPath: files.partial.path, contents: nil) else {
                    throw MandroidError.message("Unable to create the runtime download file.")
                }
            }
            let offset = try cachedByteCount(for: archive)
            onProgress(RuntimeDownloadProgress(receivedBytes: offset, totalBytes: archive.size))
            if offset == archive.size {
                do { try RuntimeInstaller.verify(files.partial, archive: archive); return files.partial }
                catch is CancellationError { throw CancellationError() }
                catch { try discard(archive); throw error }
            }
            var request = URLRequest(url: archive.url)
            request.timeoutInterval = 30
            request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
            if offset > 0 {
                request.setValue("bytes=\(offset)-", forHTTPHeaderField: "Range")
                if let validator = metadata?.validator { request.setValue(validator, forHTTPHeaderField: "If-Range") }
            }
            do {
                let transfer = DownloadTransfer(archive: archive, file: files.partial, metadataFile: files.metadata,
                                                offset: offset, validator: metadata?.validator, onProgress: onProgress)
                try await transfer.run(request, configuration: configuration)
                try Task.checkCancellation()
                do { try RuntimeInstaller.verify(files.partial, archive: archive) }
                catch is CancellationError { throw CancellationError() }
                catch { try discard(archive); throw error }
                onProgress(RuntimeDownloadProgress(receivedBytes: archive.size, totalBytes: archive.size))
                return files.partial
            } catch {
                if Task.isCancelled || error is CancellationError { throw CancellationError() }
                lastError = error
                if case DownloadFailure.restart = error { try discard(archive) }
                guard Self.retryable(error) else { throw error }
                guard attempt + 1 < maxAttempts else { break }
                onProgress(RuntimeDownloadProgress(receivedBytes: try cachedByteCount(for: archive), totalBytes: archive.size, retryAttempt: attempt + 1))
                try await Task.sleep(for: retryDelay * (1 << attempt))
            }
        }
        throw MandroidError.message("Runtime download interrupted: \(lastError?.localizedDescription ?? "Disconnected"). Downloaded data is kept. Run setup again to resume.")
    }

    func discard(_ archive: SDKArchive) throws {
        let files = files(for: archive)
        for file in [files.partial, files.metadata] {
            try FileTransaction.validate(file, inside: root)
            if FileTransaction.exists(file) { try FileManager.default.removeItem(at: file) }
        }
    }
    private static func retryable(_ error: any Error) -> Bool {
        if let failure = error as? DownloadFailure {
            switch failure { case .restart, .incomplete, .http(408), .http(429): return true
            case .http(let status): return (500...599).contains(status)
            case .invalidResponse: return false }
        }
        guard let error = error as? URLError else { return false }
        return [.timedOut, .networkConnectionLost, .notConnectedToInternet, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed].contains(error.code)
    }
}

private enum DownloadFailure: LocalizedError {
    case http(Int), invalidResponse, restart, incomplete
    var errorDescription: String? {
        switch self {
        case .http(let status): "Runtime download server returned HTTP \(status)"
        case .invalidResponse: "Invalid resume response. Previously downloaded data is kept."
        case .restart: "The file on the server has changed. Restarting the download."
        case .incomplete: "The connection ended before the runtime download completed"
        }
    }
}

/// Legacy URLSession bridge. Every mutable field, including cancellation and the
/// continuation, is protected by lock; no lock is held across a suspension.
private final class DownloadTransfer: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private struct State {
        var task: URLSessionDataTask?
        var continuation: CheckedContinuation<Void, any Error>?
        var handle: FileHandle?
        var count: Int64
        var responseEnd: Int64
        var error: (any Error)?
        var cancelled = false
        var lastProgress = Date.distantPast
    }
    private let lock = NSLock()
    private var state: State
    private let archive: SDKArchive
    private let file: URL
    private let metadataFile: URL
    private let offset: Int64
    private let validator: String?
    private let onProgress: @Sendable (RuntimeDownloadProgress) -> Void

    init(archive: SDKArchive, file: URL, metadataFile: URL, offset: Int64, validator: String?,
         onProgress: @escaping @Sendable (RuntimeDownloadProgress) -> Void) {
        self.archive = archive; self.file = file; self.metadataFile = metadataFile
        self.offset = offset; self.validator = validator; self.onProgress = onProgress
        state = State(count: offset, responseEnd: archive.size)
    }

    func run(_ request: URLRequest, configuration: URLSessionConfiguration) async throws {
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                lock.withLock {
                    guard !state.cancelled else { continuation.resume(throwing: CancellationError()); return }
                    state.continuation = continuation
                    let task = session.dataTask(with: request)
                    state.task = task
                    task.resume()
                }
            }
        } onCancel: {
            self.lock.withLock { self.state.cancelled = true; self.state.task?.cancel() }
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void) {
        let allowed = lock.withLock { () -> Bool in
            do {
                guard !state.cancelled else { throw CancellationError() }
                guard let http = response as? HTTPURLResponse else { throw DownloadFailure.invalidResponse }
                let etag = http.value(forHTTPHeaderField: "ETag")
                let newValidator = etag.flatMap { $0.hasPrefix("W/") ? nil : $0 } ?? http.value(forHTTPHeaderField: "Last-Modified")
                switch http.statusCode {
                case 200:
                    if response.expectedContentLength >= 0, response.expectedContentLength != archive.size { throw DownloadFailure.invalidResponse }
                    state.count = 0; state.responseEnd = archive.size
                case 206:
                    guard let range = http.value(forHTTPHeaderField: "Content-Range"), range.hasPrefix("bytes ") else { throw DownloadFailure.invalidResponse }
                    let parts = range.dropFirst(6).split(separator: "/")
                    let bounds = parts.first?.split(separator: "-") ?? []
                    guard parts.count == 2, bounds.count == 2, Int64(parts[1]) == archive.size,
                          let start = Int64(bounds[0]), let end = Int64(bounds[1]), start == offset,
                          end >= start, end < archive.size,
                          response.expectedContentLength < 0 || response.expectedContentLength == end - start + 1 else { throw DownloadFailure.invalidResponse }
                    if let validator, let newValidator, validator != newValidator { throw DownloadFailure.restart }
                    state.responseEnd = end + 1
                case 416: throw DownloadFailure.restart
                default: throw DownloadFailure.http(http.statusCode)
                }
                let handle = try FileHandle(forWritingTo: file)
                state.handle = handle
                if http.statusCode == 200 { try handle.truncate(atOffset: 0) }
                try handle.seek(toOffset: UInt64(state.count))
                try JSONEncoder().encode(RuntimeDownload.Metadata(archive: archive, validator: newValidator ?? (http.statusCode == 206 ? validator : nil)))
                    .write(to: metadataFile, options: .atomic)
                return true
            } catch { state.error = error; return false }
        }
        completionHandler(allowed ? .allow : .cancel)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let progress = lock.withLock { () -> RuntimeDownloadProgress? in
            guard state.error == nil, !state.cancelled else { return nil }
            do {
                guard state.count + Int64(data.count) <= state.responseEnd, let handle = state.handle else { throw DownloadFailure.invalidResponse }
                try handle.write(contentsOf: data)
                state.count += Int64(data.count)
                guard Date().timeIntervalSince(state.lastProgress) >= 0.1 else { return nil }
                state.lastProgress = Date()
                return RuntimeDownloadProgress(receivedBytes: state.count, totalBytes: archive.size)
            } catch { state.error = error; dataTask.cancel(); return nil }
        }
        if let progress { onProgress(progress) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let result = lock.withLock { () -> (CheckedContinuation<Void, any Error>?, (any Error)?) in
            var failure = state.cancelled ? CancellationError() : (state.error ?? error)
            do { try state.handle?.synchronize(); try state.handle?.close() }
            catch { if failure == nil { failure = error } }
            state.handle = nil
            if failure == nil, state.count != archive.size { failure = DownloadFailure.incomplete }
            let continuation = state.continuation
            state.continuation = nil; state.task = nil
            return (continuation, failure)
        }
        if let failure = result.1 { result.0?.resume(throwing: failure) }
        else { result.0?.resume() }
    }
}
