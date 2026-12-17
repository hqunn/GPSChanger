import Foundation

/// The steps that must work before a location can be set, in order.
enum SetupStep: Int, CaseIterable, Identifiable {
    case pairing, vpn, connection, developerMode, image

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .pairing: return String(localized: "Pairing file")
        case .vpn: return String(localized: "Loopback VPN")
        case .connection: return String(localized: "Connection to this iPhone")
        case .developerMode: return String(localized: "Developer Mode")
        case .image: return String(localized: "Developer image")
        }
    }

    /// One clear fix if the step fails.
    var fix: String {
        switch self {
        case .pairing:
            return String(localized: "Connect the iPhone to the computer and run 3-Pair-iPhone, or import the file here.")
        case .vpn:
            return String(localized: "Open Clash Mi, select loopback.yaml and turn the VPN on. LocalDevVPN works too.")
        case .connection:
            return String(localized: "Turn on Wi-Fi. Without Wi-Fi: keep the VPN on, turn on Airplane Mode and try again. If it still fails, check that loopback.yaml is selected, restart the iPhone and run 3-Pair-iPhone again.")
        case .developerMode:
            return String(localized: "Open Settings > Privacy & Security > Developer Mode, turn it on and restart.")
        case .image:
            return String(localized: "Check the internet connection and try again. If it still fails, turn Developer Mode off, restart, and turn it on again.")
        }
    }
}

enum CheckState: Equatable {
    case waiting, running, passed, failed
}

struct AppError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}
