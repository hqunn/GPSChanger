import Foundation

/// The VPN app that sends 10.7.0.1 back to this iPhone. Any app that does this works.
enum LoopbackVPN {
    static let deviceAddress = "10.7.0.1"
    static let appStoreURL = URL(string: "https://apps.apple.com/app/clash-mi/id6744321968")!

    /// Opens Clash Mi and imports Kit/loopback.yaml. Nil in a build without a profile address.
    static var importURL: URL? {
        guard let profile = Bundle.main.object(forInfoDictionaryKey: "LoopbackProfileURL") as? String,
              !profile.isEmpty,
              let encoded = profile.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return nil }
        return URL(string: "clashmi://install-config?url=\(encoded)&name=loopback.yaml")
    }

    /// True if iOS would send traffic for 10.7.0.1 through a VPN. Nothing is sent.
    static var isConnected: Bool {
        guard let local = localAddress() else { return false }
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return false }
        defer { freeifaddrs(list) }
        var next = list
        while let entry = next {
            next = entry.pointee.ifa_next
            guard let address = entry.pointee.ifa_addr, address.pointee.sa_family == sa_family_t(AF_INET),
                  String(cString: entry.pointee.ifa_name).hasPrefix("utun") else { continue }
            let ip = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr.s_addr }
            if ip == local { return true }
        }
        return false
    }

    static func socketAddress(port: UInt16) -> sockaddr_in {
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        inet_pton(AF_INET, deviceAddress, &address.sin_addr)
        return address
    }

    /// Connecting a UDP socket only makes iOS choose a route and a local address.
    private static func localAddress() -> in_addr_t? {
        let descriptor = socket(AF_INET, SOCK_DGRAM, 0)
        guard descriptor >= 0 else { return nil }
        defer { close(descriptor) }
        let size = socklen_t(MemoryLayout<sockaddr_in>.size)
        var remote = socketAddress(port: 9)
        let connected = withUnsafePointer(to: &remote) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(descriptor, $0, size) }
        }
        guard connected == 0 else { return nil }
        var local = sockaddr_in()
        var length = size
        let named = withUnsafeMutablePointer(to: &local) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(descriptor, $0, &length) }
        }
        return named == 0 ? local.sin_addr.s_addr : nil
    }
}
