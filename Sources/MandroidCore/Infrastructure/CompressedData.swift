import CArchive
import Foundation

public enum CompressedData {
    public enum Format { case xz, gzip }
    public static func decompress(_ input: Data, format: Format, limit: Int = 134_217_728) throws -> Data {
        guard !input.isEmpty, limit > 0, let reader = archive_read_new() else { throw invalid() }
        defer { archive_read_free(reader) }
        let filter = format == .xz ? archive_read_support_filter_xz(reader) : archive_read_support_filter_gzip(reader)
        guard filter == 0, archive_read_support_format_raw(reader) == 0 else { throw invalid() }
        return try input.withUnsafeBytes { source in
            guard archive_read_open_memory(reader, source.baseAddress, source.count) == 0 else { throw invalid() }
            var entry: OpaquePointer?
            guard archive_read_next_header(reader, &entry) == 0,
                  archive_filter_code(reader, 0) == (format == .xz ? 6 : 1) else { throw invalid() }
            var output = Data(), buffer = [UInt8](repeating: 0, count: 65_536)
            while true {
                try Task.checkCancellation()
                let count = buffer.withUnsafeMutableBytes { archive_read_data(reader, $0.baseAddress, $0.count) }
                guard count >= 0, count <= limit - output.count else { throw invalid() }
                if count == 0 { break }
                output.append(contentsOf: buffer.prefix(count))
            }
            guard !output.isEmpty else { throw invalid() }
            return output
        }
    }
    private static func invalid() -> MandroidError { .message("Compressed data is invalid or exceeds the size limit.") }
}
