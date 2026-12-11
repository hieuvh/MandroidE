import Foundation
import Testing
@testable import MandroidCore

@Suite("Emulator port reservations")
struct EmulatorPortLeaseTests {
    @Test func reservesAcrossSeparateLeasesAndReleasesOnClose() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let candidates = Array(stride(from: 32000, through: 33000, by: 2))
        var first: EmulatorPortLease? = try .acquire(directory: directory, ports: candidates)
        let port = first!.port
        #expect(throws: (any Error).self) { try EmulatorPortLease.acquire(directory: directory, ports: [port]) }
        let second = try EmulatorPortLease.acquire(directory: directory, ports: candidates)
        #expect(second.port != port)
        first = nil
        let reacquired = try EmulatorPortLease.acquire(directory: directory, ports: [port])
        #expect(reacquired.port == port)
        withExtendedLifetime(second) {}
    }
}
