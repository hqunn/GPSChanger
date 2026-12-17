import Foundation

/// Finds the remote pairing port. It is usually 49152 but can change after a restart.
/// The app always connects to 10.7.0.1, so a port from another device only fails to connect.
@MainActor
final class PortFinder: NSObject, NetServiceBrowserDelegate, NetServiceDelegate {
    static let defaultPort: UInt16 = 49152

    private let browser = NetServiceBrowser()
    private var services: [NetService] = []
    private var ports: [UInt16] = []

    func find(seconds: Double = 4) async -> [UInt16] {
        browser.delegate = self
        browser.searchForServices(ofType: "_remotepairing._tcp.", inDomain: "local.")
        try? await Task.sleep(for: .seconds(seconds))
        browser.stop()
        services.forEach { $0.stop() }
        return ports
    }

    nonisolated func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        // Bonjour calls back on the main run loop, where the search was started.
        MainActor.assumeIsolated {
            services.append(service)
            service.delegate = self
            service.resolve(withTimeout: 3)
        }
    }

    nonisolated func netServiceDidResolveAddress(_ sender: NetService) {
        MainActor.assumeIsolated {
            guard let port = UInt16(exactly: sender.port), port > 0, !ports.contains(port) else { return }
            ports.append(port)
        }
    }
}
