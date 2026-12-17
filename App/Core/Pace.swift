/// Small, smooth speed changes of up to 10% and about 1 m of noise, as real GPS has.
struct Pace {
    private(set) var factor = 1.0

    mutating func next() -> Double {
        factor = min(1.1, max(0.9, factor + .random(in: -0.04...0.04)))
        return factor
    }

    static func jitter(_ place: Place) -> Place {
        place.moved(north: .random(in: -0.7...0.7), east: .random(in: -0.7...0.7))
    }
}
