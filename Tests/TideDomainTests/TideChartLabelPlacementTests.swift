import CoreGraphics
import Foundation
import TideDomain
import XCTest

final class TideChartLabelPlacementTests: XCTestCase {
    func testRecordedTideLabelsFitAndNeverIntersect() throws {
        let bundle = Bundle(for: TideChartLabelPlacementTests.self)
        let url = try XCTUnwrap(bundle.url(forResource: "tide-sample-tokyo-bay", withExtension: "json"))
        let table = try TideTable.parse(Data(contentsOf: url))
        let events = table.dailyHighLow(on: table.day)
        let highs = events.filter { $0.kind == .high }.map(\.minute)
        let lows = events.filter { $0.kind == .low }.map(\.minute)
        XCTAssertFalse(highs.isEmpty)
        XCTAssertFalse(lows.isEmpty)

        let eventSize = CGSize(width: 78, height: 15)
        let nowSize = CGSize(width: 40, height: 19)
        let widths: [CGFloat] = [260, 326, 390, 1280]
        for width in widths {
            let lower = TideChartLabelPlacement.frames(
                minutes: lows, sizes: lows.map { _ in eventSize }, width: width
            )
            assertFits(lower, count: lows.count, width: width)

            // Check when the current-time badge is above each event and near either edge.
            for minute in 0..<1440 {
                let upper = TideChartLabelPlacement.frames(
                    minutes: [minute] + highs, sizes: [nowSize] + highs.map { _ in eventSize }, width: width
                )
                assertFits(upper, count: highs.count + 1, width: width)
            }
        }
    }

    func testClusteredLabelsGrowTheBandAndKeepUnobstructedLabelsNearThePlot() {
        let sizes = Array(repeating: CGSize(width: 78, height: 15), count: 4)
        let frames = TideChartLabelPlacement.frames(minutes: [0, 1, 2, 1439], sizes: sizes, width: 260)
        assertFits(frames, count: 4, width: 260)
        XCTAssertEqual(frames.map(\.minY), [0, 19, 38, 0])
        XCTAssertEqual(frames.map(\.minX), [0, 0, 0, 182])
    }

    private func assertFits(_ frames: [CGRect], count: Int, width: CGFloat,
                            file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(frames.count, count, file: file, line: line)
        for (index, frame) in frames.enumerated() {
            XCTAssertGreaterThanOrEqual(frame.minX, 0, file: file, line: line)
            XCTAssertLessThanOrEqual(frame.maxX, width, file: file, line: line)
            for previous in frames.prefix(index) {
                XCTAssertFalse(previous.intersects(frame), "\(previous) and \(frame)", file: file, line: line)
            }
        }
    }
}
