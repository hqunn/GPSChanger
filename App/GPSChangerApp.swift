import SwiftUI

@main
struct GPSChangerApp: App {
    @StateObject private var session: LocationSession
    @StateObject private var mover: Mover
    @StateObject private var places = PlaceStore()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let session = LocationSession()
        _session = StateObject(wrappedValue: session)
        _mover = StateObject(wrappedValue: Mover(session: session))
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(session)
                .environmentObject(mover)
                .environmentObject(places)
                .onOpenURL { url in
                    session.handleIncomingURL(url)
                }
        }
        .onChange(of: scenePhase) { _, phase in
            // The computer may have copied a new pairing file while the app was in the background.
            if phase == .active { session.refreshPairing() }
        }
    }
}
