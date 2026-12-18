import Foundation
import UIKit

/// Connects to the iPhone's location service, sends the simulated place and keeps it alive.
@MainActor
final class LocationSession: ObservableObject {
    enum State: Equatable {
        case realGPS, connecting, simulating, reconnecting
    }

    @Published private(set) var state = State.realGPS
    /// The simulated place, or nil with real GPS.
    @Published private(set) var current: Place?
    @Published private(set) var checks: [SetupStep: CheckState] = [:]
    @Published private(set) var lastError: String?
    /// True while the open connection waits for Airplane Mode to be turned off.
    @Published private(set) var needsInternet = false
    @Published private(set) var isRunning5GFlow = false
    @Published private(set) var completed5GTarget: SavedPlace?
    @Published private(set) var log: [String] = []

    static let shortcutOnName = "GPS5G_On"
    static let shortcutOffName = "GPS5G_Off"

    let keepAlive = KeepAlive()
    private var link: DeviceLink?
    private var lastSent = Date.distantPast
    /// Goes up with every user action. Older work that is still running sees that and stops.
    private var generation = 0
    private var pending5GTarget: SavedPlace?
    private var didTurnOff5GForInternet = false

    var isActive: Bool { state == .simulating || state == .reconnecting }

    init() { refreshPairing() }

    // MARK: Pairing file

    /// Picks up a pairing file that the computer copied into the app.
    func refreshPairing() {
        do {
            if try PairingStore.takeFromInbox() { write("Pairing file received from the computer") }
        } catch {
            report(error)
        }
        if PairingStore.load() != nil, checks[.pairing] != .passed { checks[.pairing] = .passed }
    }

    func importPairing(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            try PairingStore.save(Data(contentsOf: url))
            checks[.pairing] = .passed
            lastError = nil
            write("Pairing file imported")
        } catch {
            report(error)
        }
    }

    // MARK: Actions

    /// Runs all setup checks and leaves the connection open.
    func runSetup() async -> Bool {
        guard !isActive, state != .connecting else { return isActive }
        let id = newGeneration()
        dropLink()
        state = .connecting
        lastError = nil
        do {
            link = try await connect(id)
            state = .realGPS
            return true
        } catch {
            guard id == generation else { return false }
            state = .realGPS
            report(error)
            return false
        }
    }

    /// Jumps to a place. Returns false if it did not work; `lastError` says why.
    func teleport(to place: Place) async -> Bool {
        let id = newGeneration()
        if link == nil { state = .connecting }
        lastError = nil
        do {
            try await send(place, id)
            guard id == generation else { return false }
            current = place
            state = .simulating
            keepAlive.start()
            startSending(id)
            return true
        } catch {
            guard id == generation else { return false }
            stop()
            report(error)
            return false
        }
    }

    /// The next point of a movement. The sending loop picks it up right away.
    func move(to place: Place) {
        if state == .simulating { current = place }
    }

    /// Always available, also while connecting or reconnecting.
    func useRealGPS() async {
        _ = newGeneration()
        let oldLink = link
        link = nil
        stop()
        do {
            try await oldLink?.clear()
            write("Location cleared")
        } catch {
            write(error.localizedDescription)
        }
        // Closing the connection also brings the real location back.
        oldLink?.close()
    }

    // MARK: Sending

    /// Sends each new point, and the same point again every 20 seconds so the connection stays open.
    private func startSending(_ id: Int) {
        Task { [weak self] in
            var sent = self?.current
            while true {
                try? await Task.sleep(for: .milliseconds(200))
                guard let self, id == self.generation, let place = self.current else { return }
                guard place != sent || Date.now.timeIntervalSince(self.lastSent) > 20 else { continue }
                do {
                    try await self.send(place, id)
                    sent = place
                    if id == self.generation { self.state = .simulating }
                } catch {
                    guard id == self.generation else { return }
                    self.state = .reconnecting
                    self.report(error)
                    try? await Task.sleep(for: .seconds(5))
                }
            }
        }
    }

    /// Uses the open connection, or makes a new one if there is none or it broke.
    private func send(_ place: Place, _ id: Int) async throws {
        if let link {
            do {
                try await link.set(place)
                lastSent = .now
                return
            } catch {
                write("Connection lost: \(error.localizedDescription)")
                link.close()
                guard id == generation else { throw CancellationError() }
                self.link = nil
                state = isActive ? .reconnecting : .connecting
            }
        }
        let newLink = try await connect(id)
        link = newLink
        try await newLink.set(place)
        lastSent = .now
    }

    private func stop() {
        dropLink()
        keepAlive.stop()
        current = nil
        state = .realGPS
    }

    private func dropLink() {
        link?.close()
        link = nil
    }

    private func newGeneration() -> Int {
        generation += 1
        return generation
    }

    // MARK: Connecting, one check at a time

    private func connect(_ id: Int) async throws -> DeviceLink {
        for step in SetupStep.allCases { checks[step] = .waiting }

        let pairing = try await check(.pairing) {
            guard let data = PairingStore.load() else {
                throw AppError(String(localized: "There is no pairing file yet."))
            }
            return data
        }
        try await check(.vpn) {
            guard LoopbackVPN.isConnected else { throw AppError(String(localized: "The VPN is off.")) }
        }
        let link = try await check(.connection) { try await self.openTunnel(pairing) }
        do {
            try await check(.developerMode) {
                // An unclear answer is not a reason to stop; the next steps will show it.
                let isOn = (try? await link.isDeveloperModeOn()) ?? true
                guard isOn else { throw AppError(String(localized: "Developer Mode is off.")) }
            }
            try await check(.image) {
                try await self.installImageIfNeeded(link, id)
                try await link.openLocationService()
            }
            // "Use real GPS" may have been tapped while this was connecting.
            guard id == generation else { throw CancellationError() }
            write("Connected")
            return link
        } catch {
            link.close()
            throw error
        }
    }

    private func check<T>(_ step: SetupStep, _ work: () async throws -> T) async throws -> T {
        checks[step] = .running
        do {
            let result = try await work()
            checks[step] = .passed
            return result
        } catch {
            checks[step] = .failed
            throw error
        }
    }

    private func openTunnel(_ pairing: Data) async throws -> DeviceLink {
        if let link = await tryPort(PortFinder.defaultPort, pairing) { return link }
        write("Searching for another port...")
        for port in await PortFinder().find() where port != PortFinder.defaultPort {
            if let link = await tryPort(port, pairing) { return link }
        }
        throw AppError(String(localized: "The iPhone did not answer through the VPN."))
    }

    private func tryPort(_ port: UInt16, _ pairing: Data) async -> DeviceLink? {
        let link = DeviceLink()
        do {
            try await link.connect(port: port, pairing: pairing)
            write("Tunnel open on port \(port)")
            return link
        } catch {
            write("Port \(port): \(error.localizedDescription)")
            link.close()
            return nil
        }
    }

    private func installImageIfNeeded(_ link: DeviceLink, _ id: Int) async throws {
        guard DeveloperImage.isSupported else {
            // Older iOS uses another image format that this app does not install.
            write("iOS is older than 26.4: the developer image is not installed automatically")
            return
        }
        if try await link.isImageInstalled() { return }
        try await waitForInternet(id)
        write("Downloading the developer image (18 MB)")
        let folder = try await DeveloperImage.prepare()
        try await link.installImage(from: folder)
        write("Developer image installed")
    }

    /// Without Wi-Fi, iOS only accepts a new connection in Airplane Mode, but the image needs the internet.
    /// The open connection stays alive, so wait up to 3 minutes for Airplane Mode to be turned off.
    private func waitForInternet(_ id: Int) async throws {
        defer { needsInternet = false }
        let end = Date.now.addingTimeInterval(180)
        while await !DeveloperImage.isServerReachable() {
            guard id == generation else { throw CancellationError() }
            guard Date.now < end else {
                throw AppError(String(localized: "The download failed. Check the internet connection and try again."))
            }
            if !needsInternet { write("Connected, but there is no internet. Waiting for Airplane Mode to be turned off") }
            needsInternet = true
            if isRunning5GFlow, !didTurnOff5GForInternet {
                didTurnOff5GForInternet = true
                openShortcut(Self.shortcutOffName, callbackHost: "5g-internet-back")
            }
            try await Task.sleep(for: .seconds(2))
        }
    }

    // MARK: 5G Shortcut Flow

    /// Jumps to Apple Shortcuts (`GPS5G_On`) to enable Airplane Mode, returns to connect/teleport,
    /// then jumps to `GPS5G_Off` to turn 5G back on and return to the app.
    func start5GFlow(target: SavedPlace? = nil) {
        guard !isRunning5GFlow, state != .connecting else { return }
        pending5GTarget = target
        completed5GTarget = nil
        didTurnOff5GForInternet = false
        isRunning5GFlow = true
        lastError = nil
        write("Starting 5G Shortcut flow")
        openShortcut(Self.shortcutOnName, callbackHost: "5g-ready")
    }

    func handleIncomingURL(_ url: URL) {
        guard url.scheme?.lowercased() == "gpschanger" else { return }
        switch url.host?.lowercased() {
        case "5g-ready":
            Task { await continue5GFlowAfterAirplaneOn() }
        case "5g-internet-back":
            write("5G restored for developer image download")
        case "5g-done":
            isRunning5GFlow = false
            write("5G Shortcut flow completed")
        case "5g-cancel":
            isRunning5GFlow = false
            pending5GTarget = nil
            write("5G Shortcut flow canceled")
        case "5g-error":
            isRunning5GFlow = false
            pending5GTarget = nil
            report(AppError("Shortcuts could not run. Create shortcuts named \(Self.shortcutOnName) and \(Self.shortcutOffName)."))
        default:
            break
        }
    }

    private func continue5GFlowAfterAirplaneOn() async {
        // Give iOS a brief moment to settle the Airplane Mode radio state before opening the tunnel.
        try? await Task.sleep(for: .milliseconds(500))
        let target = pending5GTarget
        pending5GTarget = nil

        if let target {
            let ok = await teleport(to: target.place)
            if ok { completed5GTarget = target }
        } else {
            _ = await runSetup()
        }

        if !didTurnOff5GForInternet {
            openShortcut(Self.shortcutOffName, callbackHost: "5g-done")
        } else {
            isRunning5GFlow = false
        }
    }

    private func openShortcut(_ name: String, callbackHost: String) {
        var components = URLComponents(string: "shortcuts://x-callback-url/run-shortcut")!
        components.queryItems = [
            URLQueryItem(name: "name", value: name),
            URLQueryItem(name: "x-success", value: "gpschanger://\(callbackHost)"),
            URLQueryItem(name: "x-cancel", value: "gpschanger://5g-cancel"),
            URLQueryItem(name: "x-error", value: "gpschanger://5g-error"),
        ]
        guard let url = components.url else {
            isRunning5GFlow = false
            return
        }
        UIApplication.shared.open(url) { [weak self] opened in
            guard !opened else { return }
            Task { @MainActor [weak self] in
                self?.isRunning5GFlow = false
                self?.pending5GTarget = nil
                self?.report(AppError("Could not open Shortcuts for \(name)."))
            }
        }
    }

    // MARK: Log

    private func report(_ error: Error) {
        lastError = error.localizedDescription
        write(error.localizedDescription)
    }

    private func write(_ line: String) {
        log.append("\(Date.now.formatted(date: .omitted, time: .standard))  \(line)")
        if log.count > 200 { log.removeFirst() }
    }
}
