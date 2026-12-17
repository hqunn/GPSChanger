import SwiftUI
import UniformTypeIdentifiers

/// Checks everything the app needs, in order, and shows one fix for the first problem.
struct SetupView: View {
    @Binding var isSetupDone: Bool

    @EnvironmentObject private var session: LocationSession
    @Environment(\.dismiss) private var dismiss
    @State private var isImporting = false

    init(isSetupDone: Binding<Bool>) { _isSetupDone = isSetupDone }

    private var failedStep: SetupStep? { SetupStep.allCases.first { session.checks[$0] == .failed } }
    private var isChecking: Bool { session.state == .connecting }
    private var allPassed: Bool { SetupStep.allCases.allSatisfy { session.checks[$0] == .passed } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(SetupStep.allCases) { step in
                        HStack {
                            Text(step.title)
                            Spacer()
                            icon(session.checks[step] ?? .waiting)
                        }
                    }
                }
                if session.needsInternet {
                    Section { Text("Turn off Airplane Mode now. The app continues by itself.").font(.headline) }
                }
                if let step = failedStep, !isChecking { fix(step) }
                Section {
                    Button(action: runChecks) {
                        Text(isChecking ? "Checking..." : "Check now").frame(maxWidth: .infinity, minHeight: 32)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isChecking || session.isActive)
                } footer: {
                    if allPassed { Text("Everything is ready. Close this and pick a place on the map.") }
                }
                Section("VPN") {
                    Link("Get Clash Mi", destination: LoopbackVPN.appStoreURL)
                    if let profile = LoopbackVPN.importURL { Link("Add the VPN profile", destination: profile) }
                }
                Section("Pairing file") {
                    Button("Import from Files") { isImporting = true }
                }
                Section("Help") {
                    NavigationLink("Log") { LogView() }
                }
            }
            .navigationTitle("Setup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Close") { dismiss() } } }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.propertyList, .data]) { result in
            if case .success(let url) = result { session.importPairing(from: url) }
        }
    }

    private func fix(_ step: SetupStep) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                if let error = session.lastError { Text(error).font(.headline) }
                Text(step.fix)
            }
        }
    }

    @ViewBuilder private func icon(_ state: CheckState) -> some View {
        switch state {
        case .waiting: Image(systemName: "circle").foregroundStyle(.tertiary).accessibilityLabel("Not checked")
        case .running: ProgressView()
        case .passed: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel("Passed")
        case .failed: Image(systemName: "xmark.circle.fill").foregroundStyle(.red).accessibilityLabel("Failed")
        }
    }

    private func runChecks() {
        session.keepAlive.requestPermission()
        Task {
            if await session.runSetup() { isSetupDone = true }
        }
    }
}

/// Technical details to send when something fails.
private struct LogView: View {
    @EnvironmentObject private var session: LocationSession

    private var text: String { session.log.joined(separator: "\n") }

    var body: some View {
        ScrollView {
            Text(text)
                .font(.caption.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .navigationTitle("Log")
        .toolbar { Button("Copy") { UIPasteboard.general.string = text } }
    }
}
