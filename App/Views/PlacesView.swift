import SwiftUI

/// Favorites and recent places. Swipe to delete.
struct PlacesView: View {
    let onSelect: (SavedPlace) -> Void

    @EnvironmentObject private var places: PlaceStore
    @Environment(\.dismiss) private var dismiss

    init(onSelect: @escaping (SavedPlace) -> Void) { self.onSelect = onSelect }

    var body: some View {
        NavigationStack {
            List {
                section("Favorites", empty: "Tap the star on a place to keep it here.", $places.favorites)
                section("Recent", empty: "Places you go to appear here.", $places.recents)
            }
            .tint(.primary)
            .navigationTitle("Places")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func section(_ title: LocalizedStringKey, empty: LocalizedStringKey,
                         _ list: Binding<[SavedPlace]>) -> some View {
        Section(title) {
            if list.wrappedValue.isEmpty { Text(empty).foregroundStyle(.secondary) }
            ForEach(list.wrappedValue) { place in
                Button {
                    onSelect(place)
                    dismiss()
                } label: {
                    VStack(alignment: .leading) {
                        Text(place.name)
                        Text(place.place.text).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .onDelete { list.wrappedValue.remove(atOffsets: $0) }
        }
    }
}
