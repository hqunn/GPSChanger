import MapKit
import SwiftUI

/// Finds a place by name, or takes pasted coordinates.
struct SearchView: View {
    let onSelect: (SavedPlace) -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var suggestions = Suggestions()
    @State private var text = ""
    @State private var notFound = false
    @FocusState private var isFocused: Bool

    init(onSelect: @escaping (SavedPlace) -> Void) { self.onSelect = onSelect }

    var body: some View {
        NavigationStack {
            List {
                HStack {
                    TextField("Place, address or lat, lng", text: $text)
                        .focused($isFocused)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .onSubmit(search)
                    PasteButton(payloadType: String.self) { strings in
                        guard let pasted = strings.first else { return }
                        Task { @MainActor in text = pasted }
                    }
                    .labelStyle(.iconOnly)
                }
                if let place = Place(text: text) {
                    Button { choose(SavedPlace(name: place.text, place: place)) } label: {
                        Label(place.text, systemImage: "mappin.and.ellipse")
                    }
                } else {
                    ForEach(suggestions.results, id: \.self) { result in
                        Button { open(result) } label: {
                            VStack(alignment: .leading) {
                                Text(result.title)
                                Text(result.subtitle).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if notFound { Text("Nothing found").foregroundStyle(.secondary) }
            }
            .tint(.primary)
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .onAppear { isFocused = true }
        .onChange(of: text) { _, newText in
            notFound = false
            suggestions.update(newText)
        }
    }

    private func search() {
        if let place = Place(text: text) { return choose(SavedPlace(name: place.text, place: place)) }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        run(request, name: text)
    }

    private func open(_ suggestion: MKLocalSearchCompletion) {
        run(MKLocalSearch.Request(completion: suggestion), name: suggestion.title)
    }

    private func run(_ request: MKLocalSearch.Request, name: String) {
        Task {
            guard let item = try? await MKLocalSearch(request: request).start().mapItems.first else {
                notFound = true
                return
            }
            choose(SavedPlace(name: item.name ?? name, place: Place(item.placemark.coordinate)))
        }
    }

    private func choose(_ place: SavedPlace) {
        onSelect(place)
        dismiss()
    }
}

/// Apple Maps suggestions while typing.
private final class Suggestions: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    @Published var results: [MKLocalSearchCompletion] = []
    private let source = MKLocalSearchCompleter()

    override init() {
        super.init()
        source.delegate = self
    }

    func update(_ text: String) {
        if text.isEmpty { results = [] }
        source.queryFragment = text
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) { results = completer.results }
    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) { results = [] }
}
