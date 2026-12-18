import CoreLocation
import MapKit
import SwiftUI

/// The map, with all controls at the bottom so they can be reached with one thumb.
struct HomeView: View {
    private enum Sheet: String, Identifiable {
        case search, places, setup
        var id: String { rawValue }
    }

    @EnvironmentObject private var session: LocationSession
    @EnvironmentObject private var mover: Mover
    @EnvironmentObject private var places: PlaceStore
    @AppStorage("isSetupDone") private var isSetupDone = false

    @State private var camera = MapCameraPosition.userLocation(fallback: .region(MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 10.7725, longitude: 106.6980),
        latitudinalMeters: 3000, longitudinalMeters: 3000)))
    @State private var selected: SavedPlace?
    @State private var sheet: Sheet?
    @State private var message: String?

    var body: some View {
        map
            .safeAreaInset(edge: .bottom, spacing: 0) { controls }
            .sheet(item: $sheet) { sheet in
                switch sheet {
                case .search: SearchView { select($0, moveMap: true) }
                case .places: PlacesView { select($0, moveMap: true) }
                case .setup: SetupView(isSetupDone: $isSetupDone)
                }
            }
            .alert("That did not work", isPresented: Binding(
                get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK") {}
            } message: {
                Text(message ?? "")
            }
            .task {
                if isSetupDone { session.keepAlive.requestPermission() } else { sheet = .setup }
            }
            .onChange(of: session.completed5GTarget) { _, target in
                guard let target else { return }
                places.addRecent(target.name, target.place)
                selected = nil
                center(on: target.place)
            }
    }

    // MARK: Map

    private var map: some View {
        MapReader { proxy in
            Map(position: $camera) {
                // The blue dot is what iOS reports to every app.
                UserAnnotation()
                if let route = mover.route {
                    MapPolyline(coordinates: route.points.map(\.coordinate)).stroke(.blue, lineWidth: 5)
                }
                if let current = session.current {
                    Annotation("", coordinate: current.coordinate) {
                        Image(systemName: "location.circle.fill")
                            .font(.title)
                            .foregroundStyle(.white, .green)
                    }
                }
                if let selected {
                    Marker(selected.name, coordinate: selected.place.coordinate)
                }
            }
            .mapControls {
                MapUserLocationButton()
                MapCompass()
                MapScaleView()
            }
            .onTapGesture { point in
                guard let coordinate = proxy.convert(point, from: .local) else { return }
                let place = Place(coordinate)
                select(SavedPlace(name: place.text, place: place), moveMap: false)
                findName(of: place)
            }
        }
    }

    // MARK: Controls

    private var controls: some View {
        VStack(spacing: 12) {
            if mover.mode == .joystick {
                JoystickPanel()
            } else if mover.mode == .route {
                RoutePanel()
            } else if let selected {
                selectionPanel(selected)
            }
            toolbar
            realGPSButton
        }
        .padding()
        .background(.regularMaterial)
    }

    private func selectionPanel(_ selected: SavedPlace) -> some View {
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading) {
                    Text(selected.name).font(.headline).lineLimit(1)
                    Text(selected.place.text).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Button { places.toggleFavorite(selected.name, selected.place) } label: {
                    Image(systemName: places.isFavorite(selected.place) ? "star.fill" : "star")
                        .font(.title2).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Favorite")
                Button { self.selected = nil } label: {
                    Image(systemName: "xmark").font(.title3).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Close")
            }
            SpeedPicker()
            HStack(spacing: 10) {
                Button { moveThere(selected) } label: {
                    Label("Move there", systemImage: mover.speed.kind.icon).frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.bordered)
                Button { teleport(selected) } label: {
                    Label("Teleport", systemImage: "bolt.fill").frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
                Button { teleportVia5G(selected) } label: {
                    Label("5G", systemImage: "antenna.radiowaves.left.and.right").frame(minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
            }
            .disabled(isWorking)
        }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            Button { sheet = .search } label: {
                Label("Search or paste lat, lng", systemImage: "magnifyingglass")
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .background(.background, in: .capsule)
            }
            .foregroundStyle(.secondary)
            iconButton("star", "Places") { sheet = .places }
            iconButton("dpad", "Joystick") {
                selected = nil
                if session.isActive {
                    mover.startJoystick()
                    followMovement()
                } else {
                    message = String(localized: "Teleport somewhere first, then use the joystick.")
                }
            }
            iconButton("antenna.radiowaves.left.and.right", "5G Reconnect") {
                mover.stop()
                session.start5GFlow(target: nil)
            }
            iconButton("gearshape", "Setup") { sheet = .setup }
        }
    }

    private func iconButton(_ icon: String, _ label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.title3).frame(width: 44, height: 44).background(.background, in: .circle)
        }
        .accessibilityLabel(label)
    }

    /// Always visible and never disabled.
    private var realGPSButton: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                if isWorking { ProgressView() }
                Text(status).font(.subheadline).foregroundStyle(session.isActive ? Color.green : Color.secondary)
            }
            Button {
                mover.stop()
                Task { await session.useRealGPS() }
            } label: {
                Label("Use real GPS", systemImage: "location.fill").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(session.isActive ? .red : .gray)
        }
    }

    private var isWorking: Bool { session.state == .connecting || session.isRunning5GFlow || mover.isFindingRoute }

    private var status: LocalizedStringKey {
        if mover.isFindingRoute { return "Finding a route..." }
        if session.needsInternet { return "Turn off Airplane Mode now. The app continues by itself." }
        switch session.state {
        case .realGPS: return "Real GPS is on"
        case .connecting: return "Connecting..."
        case .simulating: return "Simulated location is on"
        case .reconnecting: return "Connection lost. Turn on the VPN, then Wi-Fi or Airplane Mode."
        }
    }

    // MARK: Actions

    private func select(_ place: SavedPlace, moveMap: Bool) {
        // Changing the target during a movement would be confusing; stop it first.
        guard mover.mode == .none else { return }
        selected = place
        if moveMap { center(on: place.place) }
    }

    private func center(on place: Place) {
        withAnimation {
            camera = .region(MKCoordinateRegion(center: place.coordinate, latitudinalMeters: 1500, longitudinalMeters: 1500))
        }
    }

    /// Keeps the blue dot, which is the simulated place, on screen until the map is dragged.
    private func followMovement() {
        withAnimation { camera = .userLocation(fallback: .automatic) }
    }

    /// Replaces the coordinates of a tapped point with its street name.
    private func findName(of place: Place) {
        Task {
            let location = CLLocation(latitude: place.latitude, longitude: place.longitude)
            guard let name = try? await CLGeocoder().reverseGeocodeLocation(location).first?.name,
                  selected?.place == place else { return }
            selected?.name = name
        }
    }

    private func teleport(_ target: SavedPlace) {
        mover.stop()
        Task {
            if await session.teleport(to: target.place) {
                places.addRecent(target.name, target.place)
                selected = nil
                center(on: target.place)
            } else if session.lastError != nil {
                sheet = .setup
            }
        }
    }

    private func teleportVia5G(_ target: SavedPlace) {
        mover.stop()
        session.start5GFlow(target: target)
    }

    private func moveThere(_ target: SavedPlace) {
        Task {
            do {
                try await mover.startRoute(to: target.place)
                guard mover.mode == .route else { return }
                followMovement()
                places.addRecent(target.name, target.place)
                selected = nil
            } catch {
                if session.checks.values.contains(.failed) { sheet = .setup } else { message = error.localizedDescription }
            }
        }
    }
}
