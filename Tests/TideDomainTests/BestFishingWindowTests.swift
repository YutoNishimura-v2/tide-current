import Foundation
import TideDomain
import XCTest

final class BestFishingWindowTests: XCTestCase {
    private let day = "2026-11-26"
    private let location = MSILCurrent.Location(latitude: 35.619, longitude: 139.835)

    private func makeTideTable(heights: [Double]) throws -> TideTable {
        let hourly = heights.enumerated().map { hour, height in
            ["minute": hour * 60, "heightCm": height] as [String: Any]
        }
        let payload: [String: Any] = [
            "spotName": "東京港",
            "day": day,
            "hourly": hourly,
            "events": []
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        return try TideTable.parse(data)
    }

    private func makeCurrentRows(speedsKt: [Double]) throws -> [MSILCurrent.Reading] {
        let predictions = speedsKt.enumerated().map { hour, speedKt in
            MSILCurrent.Prediction(
                time: String(format: "20261126%02d00", hour),
                points: [
                    MSILCurrent.Point(
                        location: location,
                        direction: 90,
                        speedMs: speedKt * 0.5144,
                        speedKt: speedKt
                    )
                ]
            )
        }
        return try MSILCurrent.timeStrip(for: location, predictions: predictions)
    }

    private func makeWindBatch(speedsMs: [Double], isSample: Bool = false) -> HourlyWindBatch {
        let rows = speedsMs.enumerated().map { hour, speedMs in
            HourlyWind(
                time: String(format: "20261126%02d00", hour),
                speedMs: speedMs,
                directionDegrees: 180
            )
        }
        return HourlyWindBatch(rows: rows, isSample: isSample)
    }

    func testRisingAndFallingTideWindows() throws {
        // Rising tide 06:00..10:00 (+25cm/h), flat elsewhere
        var risingHeights = Array(repeating: 100.0, count: 24)
        for hour in 7...10 { risingHeights[hour] = risingHeights[hour - 1] + 25 }
        for hour in 11..<24 { risingHeights[hour] = risingHeights[10] }
        let risingTable = try makeTideTable(heights: risingHeights)
        let risingWindow = BestFishingWindow.evaluate(
            day: day, tideTable: risingTable, currentRows: [], windBatch: nil, isPro: false
        )
        XCTAssertEqual(risingWindow?.startHour, 6)
        XCTAssertEqual(risingWindow?.endHour, 10)
        XCTAssertEqual(risingWindow?.trend, .rising)
        XCTAssertEqual(risingWindow?.headline(), "今日の狙い目 06:00〜10:00")
        XCTAssertEqual(risingWindow?.shortReason, "上げ潮・潮位変化 最大25cm/時")

        // Falling tide 13:00..16:00 (-20cm/h), flat elsewhere
        var fallingHeights = Array(repeating: 160.0, count: 24)
        for hour in 14...16 { fallingHeights[hour] = fallingHeights[hour - 1] - 20 }
        for hour in 17..<24 { fallingHeights[hour] = fallingHeights[16] }
        let fallingTable = try makeTideTable(heights: fallingHeights)
        let fallingWindow = BestFishingWindow.evaluate(
            day: day, tideTable: fallingTable, currentRows: [], windBatch: nil, isPro: false
        )
        XCTAssertEqual(fallingWindow?.startHour, 13)
        XCTAssertEqual(fallingWindow?.endHour, 16)
        XCTAssertEqual(fallingWindow?.trend, .falling)
        XCTAssertEqual(fallingWindow?.headline(), "今日の狙い目 13:00〜16:00")
        XCTAssertEqual(fallingWindow?.shortReason, "下げ潮・潮位変化 最大20cm/時")
    }

    func testStrongCurrentAndHighWindFilterOutUnsafeHours() throws {
        var heights = Array(repeating: 100.0, count: 24)
        for hour in 7...10 { heights[hour] = heights[hour - 1] + 20 }
        for hour in 11..<24 { heights[hour] = heights[10] }
        let table = try makeTideTable(heights: heights)

        // Strong current (> 2.5kt) at 06:00 and 07:00 leaves 08:00〜10:00
        var speeds = Array(repeating: 0.8, count: 24)
        speeds[6] = 3.0
        speeds[7] = 2.8
        let currents = try makeCurrentRows(speedsKt: speeds)
        let afterCurrent = BestFishingWindow.evaluate(
            day: day, tideTable: table, currentRows: currents, windBatch: nil, isPro: false
        )
        XCTAssertEqual(afterCurrent?.startHour, 8)
        XCTAssertEqual(afterCurrent?.endHour, 10)

        // High wind (> 6.0m/s) at 09:00 for Pro leaves 08:00〜09:00
        var winds = Array(repeating: 3.0, count: 24)
        winds[9] = 7.5
        let realWind = makeWindBatch(speedsMs: winds, isSample: false)
        let afterWind = BestFishingWindow.evaluate(
            day: day, tideTable: table, currentRows: currents, windBatch: realWind, isPro: true
        )
        XCTAssertEqual(afterWind?.startHour, 8)
        XCTAssertEqual(afterWind?.endHour, 9)

        // All moving hours blocked by strong current -> nil
        let allStrong = try makeCurrentRows(speedsKt: Array(repeating: 3.2, count: 24))
        XCTAssertNil(BestFishingWindow.evaluate(
            day: day, tideTable: table, currentRows: allStrong, windBatch: nil, isPro: true
        ))
    }

    func testSampleWindIsExcludedAndNoDataReturnsNil() throws {
        var heights = Array(repeating: 100.0, count: 24)
        for hour in 7...10 { heights[hour] = heights[hour - 1] + 20 }
        for hour in 11..<24 { heights[hour] = heights[10] }
        let table = try makeTideTable(heights: heights)

        // High wind marked isSample: true must be excluded, not presented as real
        let sampleHighWind = makeWindBatch(speedsMs: Array(repeating: 9.0, count: 24), isSample: true)
        let window = BestFishingWindow.evaluate(
            day: day, tideTable: table, currentRows: [], windBatch: sampleHighWind, isPro: true
        )
        XCTAssertEqual(window?.startHour, 6)
        XCTAssertEqual(window?.endHour, 10)
        XCTAssertEqual(window?.windExcludedAsSample, true)
        XCTAssertNil(window?.maxWindMs)
        XCTAssertTrue(window?.reasonLines.contains("風：予報なしのため潮位・潮流で判定") == true)

        // No data -> nil
        XCTAssertNil(BestFishingWindow.evaluate(
            day: day, tideTable: nil, currentRows: [], windBatch: nil, isPro: true
        ))
    }
}
