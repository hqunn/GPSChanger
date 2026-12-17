import Foundation
import IDevice

/// One connection to this iPhone's developer services, through the idevice library:
/// RPPairing tunnel -> service list (RSD) -> developer image -> location simulation.
/// After a failure, throw the link away and make a new one.
final class DeviceLink: @unchecked Sendable {
    // idevice calls block, so they all run on this queue, one at a time.
    private let queue = DispatchQueue(label: "gpschanger.device", qos: .utility)

    private var adapter: OpaquePointer?
    private var handshake: OpaquePointer?
    private var server: OpaquePointer?
    private var location: OpaquePointer?

    func connect(port: UInt16, pairing: Data) async throws {
        try await run("Connect", timeout: 30) { [self] in
            var address = LoopbackVPN.socketAddress(port: port)

            var file: OpaquePointer?
            try Self.check("Read pairing file", pairing.withUnsafeBytes {
                rp_pairing_file_from_bytes($0.bindMemory(to: UInt8.self).baseAddress, UInt(pairing.count), &file)
            })
            defer { rp_pairing_file_free(file) }

            try Self.check("Open tunnel", withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    tunnel_create_rppairing($0, socklen_t(MemoryLayout<sockaddr_in>.size), PairingStore.hostname,
                                            file, nil, nil, &adapter, &handshake)
                }
            })
        }
    }

    /// False only when the iPhone clearly says that Developer Mode is off.
    func isDeveloperModeOn() async throws -> Bool {
        try await run("Check Developer Mode", timeout: 30) { [self] in
            var lockdown: OpaquePointer?
            try Self.check("Check Developer Mode", lockdownd_connect_rsd(adapter, handshake, &lockdown))
            defer { lockdownd_client_free(lockdown) }
            var value: plist_t?
            try Self.check("Check Developer Mode", lockdownd_get_value(
                lockdown, "DeveloperModeStatus", "com.apple.security.mac.amfi", &value))
            defer { plist_free(value) }
            guard plist_get_node_type(value) == PLIST_BOOLEAN else { return true }
            var isOn: UInt8 = 0
            plist_get_bool_val(value, &isOn)
            return isOn != 0
        }
    }

    func isImageInstalled() async throws -> Bool {
        try await run("Check developer image", timeout: 30) { [self] in
            var installed: UnsafeMutablePointer<InstalledCryptexC>?
            try Self.check("Check developer image", cryptexd_installed_ddi(adapter, handshake, &installed))
            defer { cryptexd_free_installed_cryptex(installed) }
            return installed != nil
        }
    }

    func installImage(from folder: URL) async throws {
        try await run("Install developer image", timeout: 180) { [self] in
            var assets: OpaquePointer?
            try Self.check("Load developer image", cryptex1_assets_load(folder.path, &assets))
            defer { cryptex1_assets_free(assets) }
            try Self.check("Install developer image", cryptexd_install_ddi(adapter, handshake, assets, nil))
        }
    }

    func openLocationService() async throws {
        try await run("Open location service", timeout: 20) { [self] in
            try Self.check("Connect developer tools", remote_server_connect_rsd(adapter, handshake, &server))
            try Self.check("Open location service", location_simulation_new(server, &location))
        }
    }

    func set(_ place: Place) async throws {
        try await run("Set location", timeout: 15) { [self] in
            guard location != nil else { throw AppError("Set location: not connected") }
            try Self.check("Set location", location_simulation_set(location, place.latitude, place.longitude))
        }
    }

    func clear() async throws {
        try await run("Clear location", timeout: 15) { [self] in
            guard location != nil else { return }
            try Self.check("Clear location", location_simulation_clear(location))
        }
    }

    /// Frees everything in reverse order. Waits behind a call that is still stuck.
    func close() {
        queue.async { [self] in
            if let location { location_simulation_free(location) }
            if let server { remote_server_free(server) }
            if let handshake { rsd_handshake_free(handshake) }
            if let adapter { adapter_free(adapter) }
            location = nil
            server = nil
            handshake = nil
            adapter = nil
        }
    }

    /// Runs a blocking call on the queue and gives up waiting after `timeout` seconds.
    private func run<T>(_ step: String, timeout: TimeInterval, _ body: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            let once = Once()
            queue.async {
                let result = Result { try body() }
                if once.claim() { continuation.resume(with: result) }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                if once.claim() { continuation.resume(throwing: AppError("\(step): no answer after \(Int(timeout)) s")) }
            }
        }
    }

    private static func check(_ step: String, _ error: UnsafeMutablePointer<IdeviceFfiError>?) throws {
        guard let error else { return }
        defer { idevice_error_free(error) }
        let message = error.pointee.message.map { String(cString: $0) } ?? "unknown error"
        throw AppError("\(step): \(message) (\(error.pointee.code)/\(error.pointee.sub_code))")
    }
}

/// Makes sure a continuation is resumed only once.
private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var used = false

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if used { return false }
        used = true
        return true
    }
}
