import XCTest
@testable import TideDomain

final class JMAWeatherTests: XCTestCase {
    func testTargetDateLabelComparesJapaneseCalendarDays() throws {
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-11-30T15:00:00Z"))
        XCTAssertEqual(JMAWeatherForecast.targetDateLabel(date, comparedToTideDay: "2026-12-01"), "12月1日")
        XCTAssertEqual(JMAWeatherForecast.targetDateLabel(date, comparedToTideDay: "2026-11-30"),
                       "12月1日（別の日の予報）")
        XCTAssertEqual(JMAWeatherForecast.targetDateLabel(date, comparedToTideDay: "2026-11-26"),
                       "12月1日（別の日の予報）")
    }

    func testForecastDecodingPreservesExactAreaTextAndChecksStaleness() throws {
        let json = """
        [
          {
            "publishingOffice": "気象庁",
            "reportDatetime": "2026-12-01T17:00:00+09:00",
            "timeSeries": [
              {
                "timeDefines": ["2026-12-01T17:00:00+09:00", "2026-12-02T00:00:00+09:00"],
                "areas": [
                  {
                    "area": { "name": "東京地方", "code": "130010" },
                    "weathers": ["晴れ", "晴れ　昼前　から　くもり"],
                    "winds": ["南の風　後　北の風", "北の風　後　東の風"],
                    "waves": ["０．５メートル", "０．５メートル"]
                  }
                ]
              },
              {
                "timeDefines": ["2026-12-01T18:00:00+09:00", "2026-12-02T00:00:00+09:00"],
                "areas": [
                  {
                    "area": { "name": "東京地方", "code": "130010" },
                    "pops": ["0", "10"]
                  }
                ]
              }
            ]
          }
        ]
        """
        let forecast = try JMAWeatherForecast.parse(Data(json.utf8), areaCode: "130010")
        XCTAssertEqual(forecast.areaName, "東京地方")
        XCTAssertEqual(forecast.days.map(\.weather), ["晴れ", "晴れ　昼前　から　くもり"])
        XCTAssertEqual(forecast.days.map(\.wind), ["南の風　後　北の風", "北の風　後　東の風"])
        XCTAssertEqual(forecast.days.map { $0.wave ?? "" }, ["０．５メートル", "０．５メートル"])
        XCTAssertEqual(forecast.todayWave, "０．５メートル")
        XCTAssertEqual(forecast.todayWeather, "晴れ")
        XCTAssertEqual(forecast.todayWind, "南の風　後　北の風")
        XCTAssertEqual(forecast.pops.map(\.percent), ["0", "10"])

        XCTAssertFalse(forecast.isStale(at: forecast.reportDatetime.addingTimeInterval(24 * 3600)))
        XCTAssertTrue(forecast.isStale(at: forecast.reportDatetime.addingTimeInterval(24 * 3600 + 1)))
        XCTAssertThrowsError(try JMAWeatherForecast.parse(Data("{}".utf8), areaCode: "130010"))
    }

    func testWarningDecodingFiltersActiveWarnings() throws {
        let json = """
        {
          "reportDatetime": "2026-12-01T17:00:00+09:00",
          "areaTypes": [
            {
              "areas": [
                { "code": "130010", "warnings": [{ "status": "発表警報・注意報はなし" }] },
                { "code": "130020", "warnings": [{ "code": "15", "status": "継続" }, { "code": "20", "status": "解除" }] }
              ]
            }
          ]
        }
        """
        let tokyo = try JMAWarning.parse(Data(json.utf8), areaCode: "130010")
        XCTAssertTrue(tokyo.activeWarnings.isEmpty)

        let izu = try JMAWarning.parse(Data(json.utf8), areaCode: "130020")
        XCTAssertEqual(izu.activeWarnings, [.init(code: "15", name: "強風注意報", status: "継続")])
    }

    func testHourlyWindStripMapsJSTSlots() throws {
        let formatter = ISO8601DateFormatter()
        let nine = try XCTUnwrap(formatter.date(from: "2026-11-26T09:00:00+09:00"))
        let ten = try XCTUnwrap(formatter.date(from: "2026-11-26T10:00:00+09:00"))
        let nextDay = try XCTUnwrap(formatter.date(from: "2026-11-27T00:00:00+09:00"))
        let rows = HourlyWindBatch.strip(for: "2026-11-26", samples: [
            (date: ten, speedMs: 4.8, directionDegrees: 175),
            (date: nine, speedMs: 4.5, directionDegrees: 180),
            (date: nextDay, speedMs: 2.0, directionDegrees: 0),
        ])
        XCTAssertEqual(rows, [
            HourlyWind(time: "202611260900", speedMs: 4.5, directionDegrees: 180),
            HourlyWind(time: "202611261000", speedMs: 4.8, directionDegrees: 175),
        ])
    }

    func testHourlyWindSelectionByDayAndHour() {
        let batch = HourlyWindBatch(
            rows: [
                HourlyWind(time: "202611260900", speedMs: 4.5, directionDegrees: 180),
                HourlyWind(time: "202611261200", speedMs: 5.3, directionDegrees: 165),
            ],
            isSample: true
        )
        let nine = batch.wind(for: "2026-11-26", hour: 9)
        XCTAssertEqual(nine?.speedMs, 4.5)
        XCTAssertEqual(nine.map { HourlyWind.directionLabel(degrees: $0.directionDegrees) }, "南")

        let twelve = batch.wind(for: "2026-11-26", hour: 12)
        XCTAssertEqual(twelve?.speedMs, 5.3)
        XCTAssertEqual(twelve.map { HourlyWind.directionLabel(degrees: $0.directionDegrees) }, "南南東")
        XCTAssertNotEqual(nine, twelve)
        XCTAssertNil(batch.wind(for: "2026-11-26", hour: 15))
    }

    func testLiveWindOnlyIncludesPeriodsStartingAfterFetch() throws {
        let formatter = ISO8601DateFormatter()
        let nine = try XCTUnwrap(formatter.date(from: "2026-11-26T09:00:00+09:00"))
        let nineThirty = nine.addingTimeInterval(1800)
        let ten = nine.addingTimeInterval(3600)
        let samples = [nine, nineThirty, ten].map { (date: $0, speedMs: 2.0, directionDegrees: 180.0) }
        for fetchedAt in [nine, nineThirty] {
            let rows = HourlyWindBatch.strip(for: "2026-11-26", samples: samples, fetchedAt: fetchedAt)
            let batch = HourlyWindBatch(rows: rows, isSample: false, fetchedAt: fetchedAt)
            XCTAssertEqual(batch.rows.map(\.time), ["202611261000"])
            XCTAssertEqual(batch.liveTargetHours, "10:00")
            XCTAssertFalse(batch.isReplay)
        }
        XCTAssertTrue(HourlyWindBatch.strip(for: "2026-11-26", samples: samples, fetchedAt: ten).isEmpty)
    }
}
