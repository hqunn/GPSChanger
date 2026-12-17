import Foundation

struct SavedPlace: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var place: Place
}

/// Favorites and the last 20 places, kept on the iPhone.
@MainActor
final class PlaceStore: ObservableObject {
    @Published var favorites: [SavedPlace] { didSet { save(favorites, "favorites") } }
    @Published var recents: [SavedPlace] { didSet { save(recents, "recents") } }

    init() {
        favorites = Self.load("favorites")
        recents = Self.load("recents")
    }

    func addRecent(_ name: String, _ place: Place) {
        var list = recents.filter { $0.place.distance(to: place) > 10 }
        list.insert(SavedPlace(name: name, place: place), at: 0)
        recents = Array(list.prefix(20))
    }

    func isFavorite(_ place: Place) -> Bool { favorites.contains { $0.place == place } }

    func toggleFavorite(_ name: String, _ place: Place) {
        if isFavorite(place) {
            favorites.removeAll { $0.place == place }
        } else {
            favorites.insert(SavedPlace(name: name, place: place), at: 0)
        }
    }

    private static func load(_ key: String) -> [SavedPlace] {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([SavedPlace].self, from: $0) } ?? []
    }

    private func save(_ list: [SavedPlace], _ key: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(list), forKey: key)
    }
}
