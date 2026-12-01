import MapKit
import TideDomain
import XCTest

final class CurrentMapProjectionTests: XCTestCase {
    func testTokyoBayGridCellsProjectToConsistentMapKitPositions() {
        let gridCells = [
            MSILCurrent.Location(latitude: 35.575, longitude: 139.815),
            MSILCurrent.Location(latitude: 35.475, longitude: 139.875),
            MSILCurrent.Location(latitude: 35.281667, longitude: 139.736667),
        ]

        let size = 320.0
        let center = CurrentMapDay.tokyoBayCenter
        let latDelta = CurrentMapDay.tokyoBayLatitudeDelta
        let lonDelta = CurrentMapDay.tokyoBayLongitudeDelta

        let northWest = MKMapPoint(CLLocationCoordinate2D(
            latitude: center.latitude + latDelta / 2,
            longitude: center.longitude - lonDelta / 2
        ))
        let southEast = MKMapPoint(CLLocationCoordinate2D(
            latitude: center.latitude - latDelta / 2,
            longitude: center.longitude + lonDelta / 2
        ))

        let mapKitPoints = gridCells.map { cell -> (x: Double, y: Double) in
            let point = MKMapPoint(CLLocationCoordinate2D(latitude: cell.latitude, longitude: cell.longitude))
            let x = (point.x - northWest.x) / (southEast.x - northWest.x) * size
            let y = (point.y - northWest.y) / (southEast.y - northWest.y) * size
            return (x, y)
        }

        for (index, cell) in gridCells.enumerated() {
            let previous = CurrentMapDay.normalizedPosition(for: cell)
            let prevX = previous.x * size
            let prevY = previous.y * size
            let mapKit = mapKitPoints[index]

            XCTAssertGreaterThanOrEqual(mapKit.x, 0)
            XCTAssertLessThanOrEqual(mapKit.x, size)
            XCTAssertGreaterThanOrEqual(mapKit.y, 0)
            XCTAssertLessThanOrEqual(mapKit.y, size)
            XCTAssertEqual(mapKit.x, prevX, accuracy: 0.01)
            XCTAssertEqual(mapKit.y, prevY, accuracy: 5.0)
        }

        // Preserve north-to-south and west-to-east ordering across all 3 grid cells.
        XCTAssertLessThan(mapKitPoints[0].y, mapKitPoints[1].y)
        XCTAssertLessThan(mapKitPoints[1].y, mapKitPoints[2].y)
        XCTAssertLessThan(mapKitPoints[2].x, mapKitPoints[0].x)
        XCTAssertLessThan(mapKitPoints[0].x, mapKitPoints[1].x)
    }
}
