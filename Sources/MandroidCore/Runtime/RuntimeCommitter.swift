import Foundation

public enum RuntimeRecoveryError: LocalizedError {
    case rollbackFailed(URL)
    case operationFailed(URL, String)
    public var errorDescription: String? {
        switch self {
        case .rollbackFailed(let directory):
            "Không phục hồi đủ thao tác bị gián đoạn. Dữ liệu và nhật ký được giữ tại: \(directory.path)"
        case .operationFailed(let directory, let detail):
            "Không phục hồi đủ thao tác bị gián đoạn tại \(directory.path): \(detail). Dữ liệu và nhật ký được giữ nguyên."
        }
    }
}

// Replace only the selected image and shared tools, preserving all other images and AVD data.
enum RuntimeCommitter {
    static func commit(stagedSDK: URL, sdk: URL, components: [String], receipt: Data,
                       receiptURL: URL, dataRoot: URL) throws {
        let changes = components.map { FileTransaction.Change(source: stagedSDK.appendingPathComponent($0), destination: sdk.appendingPathComponent($0)) }
        var transaction = try FileTransaction(root: dataRoot, changes: changes, metadata: receipt, metadataURL: receiptURL, label: "Cài runtime / ramdisk")
        try transaction.commit()
    }
}
