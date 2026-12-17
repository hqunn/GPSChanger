/// A line of points that can be walked along by distance.
struct RoutePath {
    let points: [Place]
    let length: Double
    /// Meters from the start to each point.
    private let distances: [Double]

    init(_ points: [Place]) {
        var total = 0.0
        var distances: [Double] = points.isEmpty ? [] : [0]
        for (from, to) in zip(points, points.dropFirst()) {
            total += from.distance(to: to)
            distances.append(total)
        }
        self.points = points
        self.distances = distances
        length = total
    }

    func point(at meters: Double) -> Place? {
        guard let first = points.first, let last = points.last else { return nil }
        if meters <= 0 { return first }
        guard let next = distances.firstIndex(where: { $0 >= meters }), next > 0 else { return last }
        let part = distances[next] - distances[next - 1]
        let share = part > 0 ? (meters - distances[next - 1]) / part : 0
        let a = points[next - 1], b = points[next]
        return Place(latitude: a.latitude + (b.latitude - a.latitude) * share,
                     longitude: a.longitude + (b.longitude - a.longitude) * share)
    }
}
