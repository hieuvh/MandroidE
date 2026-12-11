import Darwin
import Foundation

/// Held for the app's lifetime. A second app must not recover an active transaction.
public final class RuntimeDataLock: Sendable {
    private let descriptor: Int32
    public init(paths: RuntimePaths) throws {
        try paths.prepareDirectories()
        let file = open(paths.root.appendingPathComponent(".data-lock").path, O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard file >= 0 else { throw MandroidError.message("Unable to open the data folder lock.") }
        guard flock(file, LOCK_EX | LOCK_NB) == 0 else {
            close(file)
            throw MandroidError.message("This data folder is already in use by another MandroidE instance.")
        }
        descriptor = file
    }
    deinit {
        // A concurrently spawned child can briefly inherit this open-file
        // description before CLOEXEC runs. Release our ownership explicitly.
        flock(descriptor, LOCK_UN)
        close(descriptor)
    }
}

public enum RuntimeRecovery {
    /// Call under RuntimeDataLock, before loading profiles or inspecting the installed SDK.
    public static func recover(paths: RuntimePaths) throws -> [String] {
        let directory = paths.root.appendingPathComponent(".transactions")
        var messages: [String] = []
        if FileTransaction.exists(directory) { try FileTransaction.validate(directory.appendingPathComponent("entry"), inside: paths.root) }
        let files = FileTransaction.exists(directory) ? try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) : []
        for item in files.sorted(by: { $0.path < $1.path }) {
            // Directory enumeration may return /private/var URLs for a /var
            // data root. Retain the caller's spelling for relative journal paths.
            let file = directory.appendingPathComponent(item.lastPathComponent, isDirectory: true)
            guard UUID(uuidString: file.lastPathComponent) != nil else {
                throw MandroidError.message("Invalid transaction journal at \(file.path). Data is preserved for recovery.")
            }
            try FileTransaction.validate(file.appendingPathComponent("journal.json"), inside: paths.root)
            let journal = file.appendingPathComponent("journal.json")
            if !FileTransaction.exists(journal) {
                // No destination is touched until journal.json has been published.
                guard !FileTransaction.exists(file.appendingPathComponent("originals")) else {
                    throw RuntimeRecoveryError.rollbackFailed(file)
                }
                try FileManager.default.removeItem(at: file)
                continue
            }
            let transaction = try FileTransaction(root: paths.root, directory: file)
            if transaction.journal.committed {
                do { try transaction.cleanUp() }
                catch { messages.append("Completed transaction data still needs cleanup at \(file.path).") }
            } else {
                try transaction.rollBack()
                messages.append("Recovered interrupted operation: \(transaction.journal.label).")
            }
        }
        // These directories were introduced with the journal protocol. Legacy
        // .install-* / .delete-* directories have no manifest and are preserved.
        for name in [".transaction-trash", ".staging"] {
            let disposable = paths.root.appendingPathComponent(name)
            if FileTransaction.exists(disposable) {
                try FileTransaction.validate(disposable.appendingPathComponent("entry"), inside: paths.root)
                do { try FileManager.default.removeItem(at: disposable) }
                catch { messages.append("Temporary files still need cleanup at \(disposable.path).") }
            }
        }
        return messages
    }
}

/// Immutable write-ahead plan plus an atomic commit marker. Backups live outside
/// installer staging, so caller cleanup cannot remove the only recoverable copy.
struct FileTransaction {
    struct Change { let source: URL?; let destination: URL }
    struct Entry: Codable {
        let source: String?
        let destination: String
        let hadOriginal: Bool
    }
    struct Journal: Codable {
        let version: Int
        let label: String
        let entries: [Entry]
        var committed: Bool
    }
    let root: URL
    let directory: URL
    var journal: Journal

    init(root: URL, changes: [Change], metadata: Data, metadataURL: URL, label: String) throws {
        self.root = root.standardizedFileURL
        directory = self.root.appendingPathComponent(".transactions/\(UUID().uuidString)")
        try Self.validate(directory.appendingPathComponent("journal.json"), inside: self.root)
        try Self.validate(metadataURL, inside: self.root)
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: metadataURL.path, isDirectory: &isDirectory), isDirectory.boolValue {
            throw MandroidError.message("The state file has been replaced with a directory: \(metadataURL.path)")
        }
        let metadataSource = directory.appendingPathComponent("metadata")
        let all = changes + [Change(source: metadataSource, destination: metadataURL)]
        let destinations = all.map { $0.destination.standardizedFileURL.path }
        guard Set(destinations).count == destinations.count,
              !destinations.contains(where: { a in destinations.contains { b in a != b && a.hasPrefix(b + "/") } }) else {
            throw MandroidError.message("Transaction paths overlap.")
        }
        let transactionRoot = self.root
        let entries = try all.map { change -> Entry in
            try Self.validate(change.destination, inside: transactionRoot)
            if let source = change.source { try Self.validate(source, inside: transactionRoot) }
            return Entry(source: change.source.map { Self.relative($0, root: transactionRoot) },
                         destination: Self.relative(change.destination, root: transactionRoot), hadOriginal: Self.exists(change.destination))
        }
        journal = Journal(version: 1, label: label, entries: entries, committed: false)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try metadata.write(to: metadataSource, options: .atomic)
        try saveJournal()
    }

    init(root: URL, directory: URL) throws {
        self.root = root.standardizedFileURL; self.directory = directory
        do { journal = try JSONDecoder().decode(Journal.self, from: Data(contentsOf: directory.appendingPathComponent("journal.json"))) }
        catch { throw RuntimeRecoveryError.rollbackFailed(directory) }
        guard journal.version == 1, !journal.entries.isEmpty else { throw RuntimeRecoveryError.rollbackFailed(directory) }
        for entry in journal.entries {
            for path in [entry.destination, entry.source].compactMap({ $0 }) {
                guard !path.hasPrefix("/"), !path.split(separator: "/").contains("..") else { throw RuntimeRecoveryError.rollbackFailed(directory) }
                try Self.validate(root.appendingPathComponent(path), inside: root)
            }
        }
    }

    mutating func commit() throws {
        do {
            for index in journal.entries.indices {
                try stageOriginal(at: index)
                try installReplacement(at: index)
            }
            try markCommitted()
        } catch {
            let originalError = error
            try rollBack()
            throw originalError
        }
        // A cleanup failure cannot turn a committed change into a failed change.
        // The next launch will finish removing these committed backups.
        try? cleanUp()
    }

    func stageOriginal(at index: Int) throws {
        let entry = journal.entries[index]
        guard entry.hadOriginal else { return }
        let backup = original(at: index)
        try FileManager.default.createDirectory(at: backup.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: root.appendingPathComponent(entry.destination), to: backup)
    }
    func installReplacement(at index: Int) throws {
        let entry = journal.entries[index]
        guard let source = entry.source else { return }
        let destination = root.appendingPathComponent(entry.destination)
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: root.appendingPathComponent(source), to: destination)
    }
    mutating func markCommitted() throws {
        journal.committed = true
        do { try saveJournal() }
        catch { journal.committed = false; throw error }
    }
    func restoreOriginal(at index: Int) throws {
        let entry = journal.entries[index], backup = original(at: index)
        let destination = root.appendingPathComponent(entry.destination)
        try Self.validate(destination, inside: root)
        try Self.validate(backup, inside: root)
        if Self.exists(backup) {
            if Self.exists(destination) { try FileManager.default.removeItem(at: destination) }
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: backup, to: destination)
        } else if !entry.hadOriginal, let source = entry.source, !Self.exists(root.appendingPathComponent(source)), Self.exists(destination) {
            try FileManager.default.removeItem(at: destination)
        } else if entry.hadOriginal, !Self.exists(destination) {
            throw RuntimeRecoveryError.rollbackFailed(directory)
        }
        // Existing destination + absent backup means either never touched or
        // already restored, including a crash immediately after a restore move.
    }
    func rollBack() throws {
        do {
            for index in journal.entries.indices.reversed() { try restoreOriginal(at: index) }
            try cleanUp()
        } catch { throw RuntimeRecoveryError.operationFailed(directory, error.localizedDescription) }
    }
    func cleanUp() throws {
        let trash = root.appendingPathComponent(".transaction-trash/\(directory.lastPathComponent)")
        try Self.validate(trash, inside: root)
        try FileManager.default.createDirectory(at: trash.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Leave the recovery scan atomically before recursive deletion. A crash
        // during removeItem must never leave a half-deleted active journal.
        try FileManager.default.moveItem(at: directory, to: trash)
        try? FileManager.default.removeItem(at: trash)
    }
    private func original(at index: Int) -> URL { directory.appendingPathComponent("originals/\(index)") }
    private func saveJournal() throws {
        let file = directory.appendingPathComponent("journal.json")
        try JSONEncoder().encode(journal).write(to: file, options: .atomic)
        if let handle = try? FileHandle(forWritingTo: file) {
            try? handle.synchronize(); try? handle.close()
        }
    }
    static func exists(_ file: URL) -> Bool { (try? FileManager.default.attributesOfItem(atPath: file.path)) != nil }
    static func validate(_ file: URL, inside root: URL) throws {
        let prefix = root.standardizedFileURL.path + "/"
        let resolvedPrefix = root.resolvingSymlinksInPath().standardizedFileURL.path + "/"
        let parent = file.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path
        guard file.standardizedFileURL.path.hasPrefix(prefix),
              (parent + "/" == resolvedPrefix || parent.hasPrefix(resolvedPrefix)),
              (try? file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true else {
            throw MandroidError.message("Refusing a transaction through a symlink or outside MandroidE data: \(file.path)")
        }
        var cursor = file.standardizedFileURL
        while cursor.path != root.standardizedFileURL.path {
            if (try? FileManager.default.attributesOfItem(atPath: cursor.path)[.type] as? FileAttributeType) == .typeSymbolicLink {
                throw MandroidError.message("Refusing a transaction through a symlink: \(cursor.path)")
            }
            cursor.deleteLastPathComponent()
        }
    }
    private static func relative(_ file: URL, root: URL) -> String { String(file.standardizedFileURL.path.dropFirst(root.path.count + 1)) }
}
