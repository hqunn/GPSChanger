import CryptoKit
import Foundation

/// Downloads Apple's Developer Disk Image, which contains the location service.
/// iOS 26.4 and later install it as a "cryptex". Pinned to one commit and checked by hash.
enum DeveloperImage {
    private static let commit = "a9ae4c1c47105d195d860badf04c0e2a835b99d8"
    private static let files: [(name: String, sha256: String)] = [
        ("BuildManifest.plist", "537391eb2f37e604fc693f422c1568af97220067853e663391ba3e8258569d6e"),
        ("Image.dmg", "500d4139f7963650e6c796d950267ed38909e7d183ad26bba073257529bfe173"),
        ("Image.dmg.trustcache", "2719aa3f1c99245432512116fb8a56d55ec224c706e545772d4c17c1233ac475"),
        ("Image.dmg.cryptex_info", "0180ee20ce5daa7978fe38f24c742361726789ea6af82c3c1d2afc480734a531"),
        ("Image.dmg.root_hash", "5f3281961396be5fe008e11641ffc25c7db24c11d3789ff0c4ff0fa6d47b94ca"),
    ]

    static var isSupported: Bool {
        if #available(iOS 26.4, *) { return true }
        return false
    }

    /// Returns the folder with all files, downloading the missing ones (about 18 MB).
    static func prepare() async throws -> URL {
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DDI-\(commit.prefix(10))", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        for file in files {
            let target = folder.appendingPathComponent(file.name)
            if matches(target, file.sha256) { continue }
            let (temporary, _) = try await URLSession.shared.download(from: address(of: file.name))
            guard matches(temporary, file.sha256) else {
                throw AppError(String(localized: "The download failed. Check the internet connection and try again."))
            }
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.moveItem(at: temporary, to: target)
        }
        return folder
    }

    private static func address(of file: String) -> URL {
        URL(string: "https://raw.githubusercontent.com/doronz88/DeveloperDiskImage/\(commit)/PersonalizedImages/Xcode_iOS_DDI_Cryptex/\(file)")!
    }

    /// True if the download server answers right now.
    static func isServerReachable() async -> Bool {
        var request = URLRequest(url: address(of: files[0].name), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        request.httpMethod = "HEAD"
        return (try? await URLSession.shared.data(for: request)) != nil
    }

    private static func matches(_ url: URL, _ sha256: String) -> Bool {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return false }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() == sha256
    }
}
