import Foundation

/// A speed preset, or the user's own speed.
struct Speed: Equatable, Codable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case walk, run, bike, motorbike, custom
        var id: String { rawValue }
    }

    var kind: Kind
    var customValue: Double = 60

    static let customRange = 1.0...200.0

    var kilometersPerHour: Double {
        switch kind {
        case .walk: return 5
        case .run: return 10
        case .bike: return 18
        case .motorbike: return 40
        case .custom: return customValue
        }
    }

    /// Routes for cars, instead of footpaths.
    var usesRoads: Bool { kilometersPerHour > 18 }

    static var saved: Speed {
        UserDefaults.standard.data(forKey: "speed").flatMap { try? JSONDecoder().decode(Speed.self, from: $0) }
            ?? Speed(kind: .walk)
    }

    func save() { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: "speed") }
}

extension Speed.Kind {
    var title: String {
        switch self {
        case .walk: return String(localized: "Walk")
        case .run: return String(localized: "Run")
        case .bike: return String(localized: "Bike")
        case .motorbike: return String(localized: "Motorbike")
        case .custom: return String(localized: "Custom")
        }
    }

    var icon: String {
        switch self {
        case .walk: return "figure.walk"
        case .run: return "figure.run"
        case .bike: return "bicycle"
        case .motorbike: return "scooter"
        case .custom: return "gauge.with.needle"
        }
    }
}
