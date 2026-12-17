import SwiftUI

/// Speed presets, plus a slider for the custom speed.
struct SpeedPicker: View {
    @EnvironmentObject private var mover: Mover

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                ForEach(Speed.Kind.allCases) { kind in
                    Button { mover.speed.kind = kind } label: {
                        Image(systemName: kind.icon)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(mover.speed.kind == kind ? Color.accentColor.opacity(0.2) : .clear,
                                        in: .rect(cornerRadius: 10))
                    }
                    .accessibilityLabel(kind.title)
                    .accessibilityAddTraits(mover.speed.kind == kind ? .isSelected : [])
                }
            }
            Text(verbatim: "\(mover.speed.kind.title) · \(Int(mover.speed.kilometersPerHour)) km/h")
                .font(.footnote).foregroundStyle(.secondary)
            if mover.speed.kind == .custom {
                Slider(value: $mover.speed.customValue, in: Speed.customRange, step: 1)
            }
        }
    }
}

/// Shown while following a route: what is left, pause and stop.
struct RoutePanel: View {
    @EnvironmentObject private var mover: Mover

    private var left: String {
        let distance = Measurement(value: mover.metersLeft, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road))
        let time = Duration.seconds(mover.metersLeft / (mover.speed.kilometersPerHour / 3.6))
            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .narrow, maximumUnitCount: 2))
        return "\(distance) · \(time)"
    }

    var body: some View {
        VStack(spacing: 12) {
            Text(left).font(.title3.monospacedDigit().bold())
            SpeedPicker()
            HStack(spacing: 12) {
                Button { mover.togglePause() } label: {
                    Label(mover.isPaused ? "Continue" : "Pause", systemImage: mover.isPaused ? "play.fill" : "pause.fill")
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
                StopButton()
            }
        }
    }
}

struct JoystickPanel: View {
    @EnvironmentObject private var mover: Mover

    var body: some View {
        VStack(spacing: 12) {
            SpeedPicker()
            Joystick { mover.stick = $0 }
            StopButton()
        }
    }
}

/// Stops moving and stays at the simulated place.
private struct StopButton: View {
    @EnvironmentObject private var mover: Mover

    var body: some View {
        Button { mover.stop() } label: {
            Label("Stop here", systemImage: "stop.fill").frame(maxWidth: .infinity, minHeight: 36)
        }
        .buttonStyle(.bordered)
    }
}

/// Drag the knob: direction is the heading (up is north), distance is how much of the speed is used.
struct Joystick: View {
    let onChange: (CGVector) -> Void
    @State private var knob = CGSize.zero

    private let radius: CGFloat = 60

    init(onChange: @escaping (CGVector) -> Void) { self.onChange = onChange }

    var body: some View {
        ZStack {
            Circle().fill(.background)
            Text(verbatim: "N").font(.caption.bold()).foregroundStyle(.secondary).offset(y: -radius + 12)
            Circle().fill(Color.accentColor).frame(width: 52, height: 52).offset(knob)
        }
        .frame(width: radius * 2, height: radius * 2)
        .contentShape(.circle)
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { value in
                let x = value.location.x - radius, y = value.location.y - radius
                let scale = min(1, radius / max(hypot(x, y), 1))
                knob = CGSize(width: x * scale, height: y * scale)
                onChange(CGVector(dx: knob.width / radius, dy: -knob.height / radius))
            }
            .onEnded { _ in
                withAnimation(.snappy) { knob = .zero }
                onChange(.zero)
            })
        .accessibilityLabel("Joystick")
    }
}
