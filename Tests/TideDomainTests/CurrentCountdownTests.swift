import Foundation
import TideDomain
import XCTest

final class CurrentCountdownTests: XCTestCase {
    private func makeSpot() throws -> MSILTide.Spot {
        let json = """
        {"id":"wakasu","name":"若洲海浜公園","latitude":35.619,"longitude":139.835,"nearestTideStation":"東京"}
        """
        return try JSONDecoder().decode(MSILTide.Spot.self, from: Data(json.utf8))
    }

    private func hourlySeries(location: MSILCurrent.Location) -> [MSILCurrent.Prediction] {
        let entries: [(String, Double, Double)] = [
            ("202611260900", 0, 1.4),
            ("202611261000", 0, 0.8),
            ("202611261100", 0, 0.1),
            ("202611261200", 180, 0.7),
            ("202611261300", 180, 1.3),
            ("202611261400", 180, 1.0),
        ]
        return entries.map { time, direction, speedKt in
            MSILCurrent.Prediction(
                time: time,
                points: [
                    MSILCurrent.Point(
                        location: location,
                        direction: direction,
                        speedMs: speedKt * 0.5144,
                        speedKt: speedKt
                    )
                ]
            )
        }
    }

    private func jst(_ hour: Int, _ minute: Int, _ second: Int = 0) -> Date {
        var components = DateComponents()
        components.calendar = PaidPredictions.calendar
        components.timeZone = PaidPredictions.calendar.timeZone
        components.year = 2026
        components.month = 11
        components.day = 26
        components.hour = hour
        components.minute = minute
        components.second = second
        return components.date!
    }

    func testNextTurnTodayOmitsSlackWithoutAChangeAndDoesNotRollIntoTomorrow() throws {
        let spot = try makeSpot()
        let predictions = hourlySeries(location: spot.location) + [
            MSILCurrent.Prediction(time: "202611262300", points: [
                .init(location: spot.location, direction: 180, speedMs: 0.5, speedKt: 1)
            ]),
            MSILCurrent.Prediction(time: "202611270000", points: [
                .init(location: spot.location, direction: 0, speedMs: 0.5, speedKt: 1)
            ]),
        ]
        let rows = try MSILCurrent.timeStrip(for: spot.location, predictions: predictions)
        XCTAssertTrue(rows.last?.isTurn == true)
        XCTAssertEqual(PaidPredictions.nextTurnToday(in: Array(rows.reversed()), day: "2026-11-26", after: 9 * 60)?.time,
                       "202611261200")
        XCTAssertNil(PaidPredictions.nextTurnToday(in: rows, day: "2026-11-26", after: 12 * 60))
        XCTAssertNil(PaidPredictions.nextTurnToday(in: [], day: "2026-11-26", after: 9 * 60))
    }

    func testCountdownCoversBeforeBetweenAtEventAndOutOfRange() throws {
        let spot = try makeSpot()
        let predictions = hourlySeries(location: spot.location)
        let slackAt1100 = jst(11, 0)
        let turnAt1200 = jst(12, 0)

        let beforeFirst = PaidPredictions.nextCurrentCountdown(for: spot, predictions: predictions, at: jst(9, 48))
        XCTAssertEqual(beforeFirst?.kind, .slack)
        XCTAssertEqual(beforeFirst?.remainingMinutes, 72)
        XCTAssertEqual(beforeFirst?.text, "次の潮止まりまで 1時間12分")

        let between = PaidPredictions.nextCurrentCountdown(for: spot, predictions: predictions, at: jst(11, 15))
        XCTAssertEqual(between?.kind, .turn)
        XCTAssertEqual(between?.remainingMinutes, 45)
        XCTAssertEqual(between?.text, "次の転流まで 45分")

        let atFirst = PaidPredictions.nextCurrentCountdown(for: spot, predictions: predictions, at: slackAt1100)
        XCTAssertEqual(atFirst?.kind, .turn)
        XCTAssertEqual(atFirst?.remainingMinutes, 60)
        XCTAssertEqual(atFirst?.text, "次の転流まで 1時間")
        XCTAssertNil(PaidPredictions.nextCurrentCountdown(for: spot, predictions: predictions, at: turnAt1200))

        XCTAssertNil(PaidPredictions.nextCurrentCountdown(for: spot, predictions: predictions, at: jst(13, 30)))
        XCTAssertNil(PaidPredictions.nextCurrentCountdown(for: spot, predictions: predictions,
                                                          at: jst(9, 48), before: slackAt1100))
        XCTAssertNil(PaidPredictions.nextCurrentCountdown(for: spot, predictions: [], at: jst(9, 0)))
    }

    func testHeadlineReadingSelectsCurrentHourInsteadOfMidnight() throws {
        let spot = try makeSpot()
        let predictions = (0..<24).map { hour -> MSILCurrent.Prediction in
            let time = String(format: "20261126%02d00", hour)
            return MSILCurrent.Prediction(
                time: time,
                points: [
                    MSILCurrent.Point(
                        location: spot.location,
                        direction: hour >= 12 ? 180 : 0,
                        speedMs: Double(hour) * 0.05,
                        speedKt: Double(hour) * 0.1
                    )
                ]
            )
        }
        let rows = try MSILCurrent.timeStrip(for: spot.location, predictions: predictions)
        let headline = PaidPredictions.currentHeadlineReading(in: rows, at: jst(14, 20))
        XCTAssertEqual(headline?.time, "202611261400")
        XCTAssertEqual(PaidPredictions.currentHeadlineReading(in: rows, at: jst(0, 5))?.time, "202611260000")
        XCTAssertEqual(PaidPredictions.currentHeadlineReading(in: rows, at: jst(23, 50))?.time, "202611262300")
        XCTAssertNil(PaidPredictions.currentHeadlineReading(in: [], at: jst(14, 20)))
    }

    func testWakasuSlackAtNoonAcrossPredictionWindows() throws {
        let spot = try makeSpot()
        let predictions = [0.08, 0.07, 0.04, 0, 0.04].enumerated().map { index, speed in
            MSILCurrent.Prediction(time: String(format: "20261126%02d00", 9 + index), points: [
                .init(location: spot.location, direction: index == 4 ? 20 : 200,
                      speedMs: speed * 0.5144, speedKt: speed),
            ])
        }
        let shortDetail = try MSILCurrent.timeStrip(for: spot.location, predictions: Array(predictions.prefix(3)))
        XCTAssertEqual(shortDetail.last?.isSlack, false)
        let rows = try MSILCurrent.timeStrip(for: spot.location, predictions: predictions)
        XCTAssertEqual(rows[2...3].map(\.isSlack), [false, true])
        XCTAssertEqual(rows[2...3].map(\.point.speedKt), [0.04, 0])
        let map = try CurrentMapDay.marks(for: spot.location, predictions: predictions)
        XCTAssertFalse(map.contains { $0.hour == 11 && $0.isSlack })
        XCTAssertTrue(map.contains { $0.hour == 12 && $0.isSlack })
        let countdown = PaidPredictions.nextCurrentCountdown(for: spot, predictions: predictions, at: jst(9, 0))
        XCTAssertEqual(countdown?.event.date, jst(12, 0))
        XCTAssertEqual(countdown?.text, "次の潮止まりまで 3時間")
    }
}
