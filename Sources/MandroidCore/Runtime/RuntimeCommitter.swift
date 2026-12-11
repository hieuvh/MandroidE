import Foundation

public enum RuntimeRecoveryError: LocalizedError {
    case rollbackFailed(URL)
    case operationFailed(URL, String)
    public var errorDescription: String? {
        switch self {
        case .rollbackFailed(let directory):
            "Unable to fully recover the interrupted operation. Data and logs are preserved at: \(directory.path)"
        case .operationFailed(let directory, let detail):
            "Unable to fully recover the interrupted operation at \(directory.path): \(detail). Data and logs are preserved."
        }
    }
}

// Replace only the selected image and shared tools, preserving all other images and AVD data.
enum RuntimeCommitter {
    static func commit(stagedSDK: URL, sdk: URL, components: [String], receipt: Data,
                       receiptURL: URL, dataRoot: URL) throws {
        let changes = components.map { FileTransaction.Change(source: stagedSDK.appendingPathComponent($0), destination: sdk.appendingPathComponent($0)) }
        var transaction = try FileTransaction(root: dataRoot, changes: changes, metadata: receipt, metadataURL: receiptURL, label: "Install runtime / ramdisk")
        try transaction.commit()
    }
}
