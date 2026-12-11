import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

public struct SDKArchive: Codable, Equatable, Sendable {
    public let url: URL
    public let size: Int64
    public let checksum: String
    public let checksumType: String
}

public struct SDKPackage: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let revision: String
    public let archive: SDKArchive
    public let licenseID: String
}

public struct SDKLicense: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let text: String
}

public struct RuntimePlan: Codable, Sendable {
    public let packages: [SDKPackage]
    public let licenses: [SDKLicense]
    public var downloadSize: Int64 { packages.reduce(0) { $0 + $1.archive.size } }
    public func androidVersion(architecture: HostArchitecture = .current) throws -> AndroidVersion {
        let images = packages.filter { $0.id.hasPrefix("system-images;") }
        guard images.count == 1, let version = AndroidVersion.allCases.first(where: { version in
            SystemImageFlavor.allCases.contains { $0.packageID(architecture: architecture, version: version) == images[0].id }
        }) else { throw MandroidError.message("Invalid Android version in the runtime plan.") }
        return version
    }
    public func imageFlavor(architecture: HostArchitecture = .current) throws -> SystemImageFlavor {
        let version = try androidVersion(architecture: architecture)
        let images = packages.filter { $0.id.hasPrefix("system-images;") }
        guard images.count == 1,
              let flavor = SystemImageFlavor.allCases.first(where: { $0.packageID(architecture: architecture, version: version) == images[0].id }),
              packages.count == 3, Set(packages.map(\.id)).count == 3,
              packages.contains(where: { $0.id == "emulator" }), packages.contains(where: { $0.id == "platform-tools" }) else {
            throw MandroidError.message("The runtime installation plan is invalid or does not match the host architecture.")
        }
        return flavor
    }
}

public struct SDKRepository: Sendable {
    public static let toolsURL = URL(string: "https://dl.google.com/android/repository/repository2-3.xml")!
    public static let imagesURL = URL(string: "https://dl.google.com/android/repository/sys-img/android/sys-img2-3.xml")!
    public static let googlePlayImagesURL = URL(string: "https://dl.google.com/android/repository/sys-img/google_apis_playstore/sys-img2-3.xml")!
    public static func imagesURL(for flavor: SystemImageFlavor) -> URL {
        flavor == .googlePlay ? googlePlayImagesURL : imagesURL
    }

    public static func resolve(flavor: SystemImageFlavor = .googlePlay, architecture: HostArchitecture = .current, version: AndroidVersion = .android15) async throws -> RuntimePlan {
        async let tools = fetch(toolsURL)
        async let images = fetch(imagesURL(for: flavor))
        return try await plan(tools: tools, images: images, architecture: architecture, flavor: flavor, version: version)
    }

    public static func plan(tools: Data, images: Data, architecture: HostArchitecture, flavor: SystemImageFlavor = .googlePlay, version: AndroidVersion = .android15) throws -> RuntimePlan {
        let toolsDoc = try XMLDocument(data: tools, options: [.nodeLoadExternalEntitiesNever])
        let imagesDoc = try XMLDocument(data: images, options: [.nodeLoadExternalEntitiesNever])
        let emulator = try package(in: toolsDoc, id: "emulator", baseURL: toolsURL, architecture: architecture)
        let adb = try package(in: toolsDoc, id: "platform-tools", baseURL: toolsURL, architecture: architecture)
        let image = try package(in: imagesDoc, id: flavor.packageID(architecture: architecture, version: version),
                                baseURL: imagesURL(for: flavor), architecture: architecture)
        let packages = [emulator, adb, image]
        let licenseIDs = Set(packages.map(\.licenseID))
        let allLicenses = [toolsDoc, imagesDoc].flatMap { document in
            document.rootElement()?.elements("license").compactMap { element -> SDKLicense? in
                guard let id = element.attribute(forName: "id")?.stringValue,
                      let text = element.stringValue, !text.isEmpty else { return nil }
                return SDKLicense(id: id, text: text)
            } ?? []
        }
        let licenses = try licenseIDs.sorted().map { id in
            guard let license = allLicenses.first(where: { $0.id == id }) else {
                throw MandroidError.message("License terms were not found for package \(id).")
            }
            return license
        }
        return RuntimePlan(packages: packages, licenses: licenses)
    }

    private static func fetch(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url); request.timeoutInterval = 45
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw MandroidError.message("Unable to download the Android SDK package list from Google.")
        }
        return data
    }

    private static func package(in doc: XMLDocument, id: String, baseURL: URL,
                                architecture: HostArchitecture) throws -> SDKPackage {
        let candidates = (doc.rootElement()?.elements("remotePackage") ?? []).filter {
            $0.attribute(forName: "path")?.stringValue == id
                && ($0.first("channelRef")?.attribute(forName: "ref")?.stringValue ?? "channel-0") == "channel-0"
                && $0.attribute(forName: "obsolete")?.stringValue != "true"
                && $0.first("revision")?.first("preview") == nil
        }.sorted { revision($0).lexicographicallyPrecedes(revision($1)) }
        guard let item = candidates.last,
              let licenseID = item.first("uses-license")?.attribute(forName: "ref")?.stringValue,
              let archive = item.first("archives")?.elements("archive").first(where: {
                  let os = $0.value("host-os"); let arch = $0.value("host-arch")
                  return (os == nil || os == "macosx") && (arch == nil || arch == architecture.archiveName)
              }), let complete = archive.first("complete"),
              let relativeURL = complete.value("url"),
              let sizeText = complete.value("size"), let size = Int64(sizeText), size > 0,
              let hash = complete.value("checksum")?.lowercased() else {
            throw MandroidError.message("Google does not provide a matching stable package: \(id).")
        }
        let hashType = complete.first("checksum")?.attribute(forName: "type")?.stringValue ?? "sha1"
        guard ["sha1": 40, "sha256": 64][hashType] == hash.count,
              hash.allSatisfy({ $0.isHexDigit }), !relativeURL.contains(".."),
              let url = URL(string: relativeURL, relativeTo: baseURL)?.absoluteURL,
              url.scheme == "https", url.host == "dl.google.com", url.user == nil, url.password == nil,
              url.path.hasPrefix("/android/repository/") else {
            throw MandroidError.message("Invalid download metadata: \(id).")
        }
        return SDKPackage(id: id, name: item.value("display-name") ?? id,
                          revision: revision(item).map(String.init).joined(separator: "."),
                          archive: SDKArchive(url: url, size: size, checksum: hash, checksumType: hashType),
                          licenseID: licenseID)
    }

    private static func revision(_ item: XMLElement) -> [Int] {
        ["major", "minor", "micro"].map { Int(item.first("revision")?.value($0) ?? "0") ?? 0 }
    }
}

private extension XMLElement {
    func elements(_ localName: String) -> [XMLElement] {
        (children ?? []).compactMap { $0 as? XMLElement }.filter { $0.name?.split(separator: ":").last.map(String.init) == localName }
    }
    func first(_ name: String) -> XMLElement? { elements(name).first }
    func value(_ name: String) -> String? { first(name)?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) }
}
