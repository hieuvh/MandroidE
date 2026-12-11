import Darwin
import Foundation

/// Reserve a console/ADB pair across app instances before the emulator binds it.
/// The lock lives outside the data root so isolated libraries also coordinate.
final class EmulatorPortLease {
    let port: Int
    private let descriptor: Int32

    private init(port: Int, descriptor: Int32) {
        self.port = port; self.descriptor = descriptor
    }

    deinit { flock(descriptor, LOCK_UN); close(descriptor) }

    static func acquire(directory: URL = FileManager.default.temporaryDirectory.appendingPathComponent("MandroidE-emulator-ports"),
                        ports: [Int] = Array(stride(from: 5580, through: 5680, by: 2))) throws -> EmulatorPortLease {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                              attributes: [.posixPermissions: 0o700])
        for port in ports {
            let file = directory.appendingPathComponent("\(port).lock")
            let fd = open(file.path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, 0o600)
            guard fd >= 0 else { continue }
            if flock(fd, LOCK_EX | LOCK_NB) == 0, canBind(port), canBind(port + 1) {
                return EmulatorPortLease(port: port, descriptor: fd)
            }
            close(fd)
        }
        throw MandroidError.message("Unable to find an available port for Android Emulator.")
    }

    private static func canBind(_ port: Int) -> Bool {
        guard let number = UInt16(exactly: port) else { return false }
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = number.bigEndian
        address.sin_addr.s_addr = INADDR_ANY
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0
            }
        }
    }
}
