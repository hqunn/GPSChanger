// Runs on the GitHub Mac before the app is built:
// swiftc App/Core/*.swift Tests/main.swift -o core-tests && ./core-tests
import Foundation

var failures = 0
func check(_ name: String, _ passed: Bool) {
    print(passed ? "ok    \(name)" : "FAIL  \(name)")
    if !passed { failures += 1 }
}

check("reads lat, lng", Place(text: "10.7725, 106.6980") == Place(latitude: 10.7725, longitude: 106.698))
check("reads lat lng in brackets", Place(text: "(-33.86 151.2)") == Place(latitude: -33.86, longitude: 151.2))
check("rejects an address", Place(text: "Ben Thanh Market") == nil)
check("rejects a latitude over 90", Place(text: "106.6980, 10.7725") == nil)
check("rejects one number", Place(text: "10.7725") == nil)

let start = Place(latitude: 10.7725, longitude: 106.698)
check("moves 100 m north", abs(start.distance(to: start.moved(north: 100, east: 0)) - 100) < 1)
check("moves 100 m east", abs(start.distance(to: start.moved(north: 0, east: 100)) - 100) < 1)
check("crosses the date line", Place(latitude: 0, longitude: 179.9999).moved(north: 0, east: 100).longitude < 0)

let corner = start.moved(north: 100, east: 0)
let path = RoutePath([start, corner, corner.moved(north: 0, east: 100)])
check("route length", abs(path.length - 200) < 2)
check("route start", path.point(at: -5) == start)
check("route end", path.point(at: 9999) == path.points.last)
check("route middle", path.point(at: 50).map { abs(start.distance(to: $0) - 50) < 1 } ?? false)
check("empty route", RoutePath([]).point(at: 10) == nil)
check("repeated point", RoutePath([start, start]).point(at: 0) == start)

var pace = Pace()
var paceInRange = true
for _ in 0..<5000 where !(0.9...1.1).contains(pace.next()) { paceInRange = false }
check("pace stays within 10%", paceInRange)
check("jitter is about 1 m", (0..<500).allSatisfy { _ in start.distance(to: Pace.jitter(start)) < 1.1 })

exit(failures == 0 ? 0 : 1)
