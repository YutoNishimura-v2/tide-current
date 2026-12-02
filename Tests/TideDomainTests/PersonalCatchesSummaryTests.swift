import Foundation
import TideDomain
import XCTest

final class PersonalCatchesSummaryTests: XCTestCase {
    private let tokyoBay = MSILCurrent.Location(latitude: 35.619, longitude: 139.835)

    private func jst(day: Int, hour: Int, minute: Int = 0) -> Date {
        var components = DateComponents()
        components.calendar = PaidPredictions.calendar
        components.timeZone = PaidPredictions.calendar.timeZone
        components.year = 2026
        components.month = 11
        components.day = day
        components.hour = hour
        components.minute = minute
        return components.date!
    }

    func testSummaryHiddenUnderTwoCatches() {
        XCTAssertNil(PersonalCatches.summarize([]))
        let single = PersonalCatches.CatchPatternInput(
            date: jst(day: 26, hour: 7),
            location: tokyoBay,
            tideTrend: CatchConditions.Trend.falling.rawValue,
            nextTurnMinute: nil,
            currentSpeed: 0.9
        )
        XCTAssertNil(PersonalCatches.summarize([single]))
    }

    func testSummaryMatchesTideNamePhaseAndTimeBandTogether() {
        let catches = [
            PersonalCatches.CatchPatternInput(date: jst(day: 24, hour: 6, minute: 30), location: tokyoBay,
                                              tideTrend: "falling", nextTurnMinute: nil, currentSpeed: 0.9),
            PersonalCatches.CatchPatternInput(date: jst(day: 24, hour: 7, minute: 15), location: tokyoBay,
                                              tideTrend: "falling", nextTurnMinute: nil, currentSpeed: 1.1),
            PersonalCatches.CatchPatternInput(date: jst(day: 24, hour: 8, minute: 10), location: tokyoBay,
                                              tideTrend: "falling", nextTurnMinute: nil, currentSpeed: 0.8),
            PersonalCatches.CatchPatternInput(date: jst(day: 25, hour: 7, minute: 40), location: tokyoBay,
                                              tideTrend: "falling", nextTurnMinute: nil, currentSpeed: 0.7),
            PersonalCatches.CatchPatternInput(date: jst(day: 26, hour: 16, minute: 0), location: tokyoBay,
                                              tideTrend: "rising", nextTurnMinute: nil, currentSpeed: 0.6),
            PersonalCatches.CatchPatternInput(date: jst(day: 26, hour: 17, minute: 20), location: tokyoBay,
                                              tideTrend: "rising", nextTurnMinute: nil, currentSpeed: 0.5),
        ]
        let summary = PersonalCatches.summarize(catches)
        XCTAssertEqual(summary?.tidePhase, .falling)
        XCTAssertEqual(summary?.tideName, "大潮")
        XCTAssertEqual(summary?.timeBand, .h6to9)
        XCTAssertEqual(summary?.total, 6)
        XCTAssertEqual(summary?.topCount, 4)
        XCTAssertEqual(summary?.matchingIndices, [0, 1, 2, 3])
        XCTAssertEqual(summary?.headline, "大潮・下げ・6〜9時")
        XCTAssertEqual(summary?.countText, "6件中4件")

        let differentTideName = PersonalCatches.CatchPatternInput(
            date: jst(day: 21, hour: 7), location: tokyoBay,
            tideTrend: "falling", nextTurnMinute: nil, currentSpeed: 0.7
        )
        let extended = PersonalCatches.summarize(catches + [differentTideName])
        XCTAssertEqual(extended?.matchingIndices, [0, 1, 2, 3])
        XCTAssertEqual(extended?.countText, "7件中4件")
    }
}
