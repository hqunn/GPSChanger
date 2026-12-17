import Foundation

/// Keeps the RPPairing file, which lets the app talk to this iPhone's developer service.
enum PairingStore {
    /// Used when pairing (3-pair.ps1 and 3-Pair-iPhone.command in Kit) and when connecting; both must match.
    static let hostname = "gpschanger"

    private static let fileManager = FileManager.default

    /// Where the computer drops the file over USB.
    private static var inbox: URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("rppairing.plist")
    }

    private static var stored: URL {
        fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("rppairing.plist")
    }

    static func load() -> Data? { try? Data(contentsOf: stored) }

    /// Moves a file copied by the computer into private storage. Returns true if there was one.
    static func takeFromInbox() throws -> Bool {
        guard fileManager.fileExists(atPath: inbox.path) else { return false }
        try save(Data(contentsOf: inbox))
        try fileManager.removeItem(at: inbox)
        return true
    }

    static func save(_ data: Data) throws {
        let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        guard plist?["private_key"] != nil, plist?["identifier"] != nil else {
            throw AppError(String(localized: "This is not a valid pairing file. Make one with 3-Pair-iPhone on the computer."))
        }
        try fileManager.createDirectory(at: stored.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: stored, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
