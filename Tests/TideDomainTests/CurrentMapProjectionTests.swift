import MapKit
import TideDomain
import XCTest

final class CurrentMapProjectionTests: XCTestCase {
    func testMapFitKeepsBothLandmarksBelowMeasuredPanelAtTheViewportAspectRatio() {
        let base = CGRect(x: 0, y: 0, width: 380, height: 550)
        let landmarks = [CGPoint(x: 210, y: 95), CGPoint(x: 180, y: 120)]
        let markerMargin: CGFloat = 52
        let panelHeights: [CGFloat] = [80, 150]
        for panelHeight in panelHeights {
            let top = panelHeight + markerMargin
            let visible = CGRect(x: 106, y: top, width: 168, height: 450 - top)
            let fitted = CurrentMapDay.fittedMapRect(
                base: base, landmarks: landmarks, viewport: base.size, visible: visible
            )
            XCTAssertEqual(fitted.size, base.size)
            XCTAssertLessThan(fitted.minY, base.minY)
            for landmark in landmarks {
                XCTAssertGreaterThanOrEqual(landmark.y - fitted.minY - markerMargin, panelHeight)
                XCTAssertLessThanOrEqual(landmark.y - fitted.minY, visible.maxY)
                XCTAssertGreaterThanOrEqual(landmark.x - fitted.minX, visible.minX)
                XCTAssertLessThanOrEqual(landmark.x - fitted.minX, visible.maxX)
            }
        }
    }

    func testMapFitZoomsOutWhenTheLandmarksSpanMoreThanTheUnobstructedArea() {
        let base = CGRect(x: 0, y: 0, width: 380, height: 550)
        let visible = CGRect(x: 100, y: 140, width: 180, height: 310)
        let landmarks = [CGPoint(x: 30, y: 90), CGPoint(x: 350, y: 450)]
        let fitted = CurrentMapDay.fittedMapRect(
            base: base, landmarks: landmarks, viewport: base.size, visible: visible
        )
        let scale = fitted.width / base.width
        XCTAssertGreaterThan(scale, 1)
        XCTAssertEqual(scale, fitted.height / base.height, accuracy: 0.0001)
        for landmark in landmarks {
            let x = (landmark.x - fitted.minX) / scale
            let y = (landmark.y - fitted.minY) / scale
            XCTAssertGreaterThanOrEqual(x, visible.minX - 0.0001)
            XCTAssertLessThanOrEqual(x, visible.maxX + 0.0001)
            XCTAssertGreaterThanOrEqual(y, visible.minY - 0.0001)
            XCTAssertLessThanOrEqual(y, visible.maxY + 0.0001)
        }
    }

    func testSelectedHourUsesTheHourlyReadingAndNextTideEvent() throws {
        let table = try TideTable.parse(Data("""
        {"spotName":"東京港","day":"2026-11-26",
         "hourly":[{"minute":660,"heightCm":120},{"minute":720,"heightCm":115},
                   {"minute":1380,"heightCm":188}],
         "events":[{"minute":706,"heightCm":114,"kind":"low"},
                   {"minute":1021,"heightCm":201,"kind":"high"}]}
        """.utf8))
        let tomorrow = try TideTable.parse(Data("""
        {"spotName":"東京港","day":"2026-11-27","hourly":[],
         "events":[{"minute":48,"heightCm":103,"kind":"low"}]}
        """.utf8))
        let noon = try XCTUnwrap(CurrentMapDay.spotTide(hour: 12, table: table, followingDay: tomorrow))
        XCTAssertEqual(noon.heightCm, try XCTUnwrap(table.hourlyReading(at: 12)).heightCm)
        XCTAssertEqual(noon.heightCm, 115)
        XCTAssertEqual(noon.trend, .rising)
        XCTAssertEqual(noon.nextTurn?.kind, .high)
        XCTAssertEqual(noon.nextTurn?.minute, 17 * 60 + 1)
        XCTAssertFalse(noon.nextTurnIsFollowingDay)

        let morning = try XCTUnwrap(CurrentMapDay.spotTide(hour: 11, table: table, followingDay: tomorrow))
        XCTAssertEqual(morning.trend, .falling)
        XCTAssertEqual(morning.nextTurn?.kind, .low)
        let late = try XCTUnwrap(CurrentMapDay.spotTide(hour: 23, table: table, followingDay: tomorrow))
        XCTAssertEqual(late.nextTurn?.minute, 48)
        XCTAssertTrue(late.nextTurnIsFollowingDay)
        XCTAssertNil(CurrentMapDay.spotTide(hour: 13, table: table, followingDay: nil))
    }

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
