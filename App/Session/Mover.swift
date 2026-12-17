import MapKit

/// Moves the simulated place about once a second, along a route or with the joystick.
@MainActor
final class Mover: ObservableObject {
    enum Mode: Equatable {
        case none, route, joystick
    }

    @Published private(set) var mode = Mode.none
    @Published private(set) var isPaused = false
    @Published private(set) var isFindingRoute = false
    @Published private(set) var route: RoutePath?
    @Published private(set) var metersLeft = 0.0
    @Published var speed = Speed.saved {
        didSet { speed.save() }
    }

    /// Joystick position: dx to the east and dy to the north, each from -1 to 1.
    var stick = CGVector.zero

    private let session: LocationSession
    private var timer: Task<Void, Never>?
    private var travelled = 0.0
    /// The joystick position without GPS noise, so the noise does not add up.
    private var exactPlace: Place?
    private var pace = Pace()
    /// Goes up with every stop, so a route that is still being calculated does not start afterwards.
    private var generation = 0

    init(session: LocationSession) { self.session = session }

    // MARK: Actions

    /// Follows streets from the current place to `destination`.
    func startRoute(to destination: Place) async throws {
        stop()
        guard let start = session.current ?? session.keepAlive.lastPlace else {
            throw AppError(String(localized: "Your current position is unknown. Teleport somewhere first."))
        }
        let id = generation
        isFindingRoute = true
        defer { isFindingRoute = false }

        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: start.coordinate))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: destination.coordinate))
        request.transportType = speed.usesRoads ? .automobile : .walking
        let found = try? await MKDirections(request: request).calculate().routes.first
        guard id == generation else { return }
        guard let found else {
            throw AppError(String(localized: "Apple Maps found no route there. Try another place or speed."))
        }
        let path = RoutePath([start] + found.polyline.places + [destination])

        if !session.isActive {
            let isConnected = await session.teleport(to: start)
            guard id == generation else { return }
            guard isConnected else { throw AppError(session.lastError ?? String(localized: "Could not connect.")) }
        }
        route = path
        metersLeft = path.length
        travelled = 0
        mode = .route
        startTimer()
    }

    func startJoystick() {
        guard session.isActive else { return }
        stop()
        exactPlace = session.current
        mode = .joystick
        startTimer()
    }

    func togglePause() { isPaused.toggle() }

    /// Stops moving and stays at the current simulated place.
    func stop() {
        generation += 1
        timer?.cancel()
        timer = nil
        mode = .none
        isPaused = false
        route = nil
        stick = .zero
    }

    // MARK: Moving

    private func startTimer() {
        timer = Task { [weak self] in
            var last = Date.now
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { return }
                // Capped, so the place does not jump after iOS paused the app.
                let seconds = min(3, Date.now.timeIntervalSince(last))
                last = .now
                self.step(seconds)
            }
        }
    }

    private func step(_ seconds: Double) {
        guard session.isActive else { return stop() }
        // Wait while the connection is being restored.
        guard !isPaused, session.state == .simulating else { return }
        let meters = speed.kilometersPerHour / 3.6 * pace.next() * seconds
        switch mode {
        case .route: followRoute(meters)
        case .joystick: followStick(meters)
        case .none: break
        }
    }

    private func followRoute(_ meters: Double) {
        guard let route, let end = route.points.last else { return }
        travelled += meters
        metersLeft = max(0, route.length - travelled)
        if travelled >= route.length {
            session.move(to: end)
            stop()
        } else if let place = route.point(at: travelled) {
            session.move(to: Pace.jitter(place))
        }
    }

    private func followStick(_ meters: Double) {
        guard stick != .zero, let place = exactPlace else { return }
        let next = place.moved(north: meters * stick.dy, east: meters * stick.dx)
        exactPlace = next
        session.move(to: Pace.jitter(next))
    }
}

private extension MKPolyline {
    var places: [Place] {
        var coordinates = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid, count: pointCount)
        getCoordinates(&coordinates, range: NSRange(location: 0, length: pointCount))
        return coordinates.map { Place($0) }
    }
}
