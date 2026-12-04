
import XCTest
import UIKit

final class ScreenshotTests: XCTestCase {
    @MainActor
    func testLightScreens() {
        captureScreens(appearance: "light")
    }

    @MainActor
    func testDarkScreens() {
        captureScreens(appearance: "dark")
    }

    @MainActor
    func testAccessibilityXLScreens() {
        continueAfterFailure = false
        for appearance in ["light", "dark"] {
            let app = XCUIApplication()
            app.launchArguments = [
                "-screenshot-demo", "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP",
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"
            ]
            if appearance == "dark" { app.launchArguments.append("-screenshot-dark") }
            app.launch()
            defer { app.terminate() }

            expectExists(element("tide-chart", in: app), in: app, "Large-text tide chart missing", timeout: 40)
            let homeCurrent = element("home-current-line", in: app)
            reveal(homeCurrent, in: app) { app.swipeUp(velocity: .slow) }
            XCTAssertTrue(homeCurrent.label.contains("次の潮止まり 12:00"), homeCurrent.label)
            let window = app.windows.firstMatch.frame
            XCTAssertTrue(window.contains(homeCurrent.frame), "Large-text home current reading is clipped")
            capture("home-accessibility-xl", appearance: appearance)

            tap(app.buttons["current-map"], in: app)
            let scroll = app.scrollViews["current-map-scroll"]
            let map = element("current-map-view", in: app)
            let reading = app.staticTexts["map-selected-current"]
            let slider = element("map-time-slider", in: app)
            expectExists(scroll, in: app, "Large-text map viewport missing", timeout: 5)
            expectExists(map, in: app, "Large-text map missing", timeout: 20)
            expectExists(reading, in: app, "Large-text current reading missing", timeout: 5)
            expectExists(slider, in: app, "Large-text time slider missing", timeout: 5)
            let viewport = scroll.frame.intersection(window)
            for _ in 0..<5 {
                if viewport.contains(reading.frame) && viewport.contains(slider.frame) { break }
                scrollMapDown(scroll)
            }
            XCTAssertTrue(viewport.contains(reading.frame) && viewport.contains(slider.frame),
                          "Large-text map controls are clipped")
            XCTAssertLessThanOrEqual(reading.frame.maxY, slider.frame.minY)
            XCTAssertLessThanOrEqual(map.frame.maxY, reading.frame.minY)
            capture("map-accessibility-xl", appearance: appearance)
        }
    }

    @MainActor
    func testCatchSizePresetsWrapAtDefaultAndLargerTextSizes() {
        continueAfterFailure = false
        for (category, launchValue) in [
            (UIContentSizeCategory.large, "UICTContentSizeCategoryL"),
            (.accessibilityMedium, "UICTContentSizeCategoryAccessibilityM")
        ] {
            let app = XCUIApplication()
            app.launchArguments = [
                "-screenshot-demo", "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP",
                "-UIPreferredContentSizeCategoryName", launchValue
            ]
            app.launch()
            defer { app.terminate() }
            tap(element("catch-log", in: app), in: app)
            tap(app.buttons["catch-entry"], in: app)

            let traits = UITraitCollection(preferredContentSizeCategory: category)
            let font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits)
            let viewport = app.windows.firstMatch.frame
            var previousX: CGFloat?
            var wrapped = false
            for size in [15, 20, 25, 30, 40, 50] {
                let chip = app.buttons["size-preset-\(size)"]
                reveal(chip, in: app) { app.swipeUp(velocity: .slow) }
                let label = "\(size) cm"
                XCTAssertEqual(chip.label, label)
                let frame = chip.frame
                let textWidth = (label as NSString).size(withAttributes: [.font: font]).width
                XCTAssertGreaterThanOrEqual(frame.width + 1, textWidth, "\(category): \(label)")
                XCTAssertGreaterThanOrEqual(frame.minX, viewport.minX)
                XCTAssertLessThanOrEqual(frame.maxX, viewport.maxX)
                if let previousX, frame.minX <= previousX { wrapped = true }
                previousX = frame.minX
            }
            XCTAssertTrue(wrapped, "\(category): size presets should wrap")
        }
    }

    @MainActor
    func testDarkCatchControlAssetContrast() throws {
        let bundle = Bundle(for: type(of: self))
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        func luminance(_ name: String) throws -> CGFloat {
            let color = try XCTUnwrap(UIColor(named: name, in: bundle, compatibleWith: dark))
            var red: CGFloat = 0
            var green: CGFloat = 0
            var blue: CGFloat = 0
            var alpha: CGFloat = 0
            XCTAssertTrue(color.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
            XCTAssertEqual(alpha, 1, name)
            func linear(_ channel: CGFloat) -> CGFloat {
                channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        }
        let foreground = try luminance("DarkControlLabel")
        let controls = [15, 20, 25, 30, 40, 50].map { ("\($0) cm", "DarkSizePresetBackground") }
            + [("釣り場", "DarkSpotPickerBackground")]
        for (label, backgroundAsset) in controls {
            let background = try luminance(backgroundAsset)
            let ratio = (max(foreground, background) + 0.05) / (min(foreground, background) + 0.05)
            print("\(label): \(String(format: "%.2f", ratio)):1")
            XCTAssertGreaterThanOrEqual(ratio, 4.5, label)
        }
    }

    @MainActor
    private func captureScreens(appearance: String) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-screenshot-demo", "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        if appearance == "dark" { app.launchArguments.append("-screenshot-dark") }
        app.launch()
        defer { app.terminate() }

        let saveSpot = app.buttons["釣り場を保存"]
        expectExists(saveSpot, in: app, "Screenshot demo home did not load", timeout: 20)
        // The day's curve is what anglers open the app for: it must be whole on the first screen.
        let chart = element("tide-chart", in: app)
        // The chart only exists once the live tide request has answered; give the relay time.
        expectExists(chart, in: app, "Tide chart missing on the home", timeout: 40)
        let viewport = app.windows.firstMatch.frame
        let homeCountdown = element("tide-countdown", in: app)
        expectExists(homeCountdown, in: app, "Tide countdown missing", timeout: 5)
        XCTAssertTrue(homeCountdown.label.contains("次の干潮 11:46（あと2時間46分）"), homeCountdown.label)
        let chartFrame = chart.frame
        XCTAssertFalse(chartFrame.isEmpty, "Tide chart has no frame")
        XCTAssertTrue(viewport.contains(chartFrame),
                      "Tide chart \(chartFrame) is not fully inside the first viewport \(viewport)")
        let currentTide = element("current-tide-level", in: app)
        expectExists(currentTide, in: app, "Current tide level label missing on home", timeout: 5)
        let tideLabel = currentTide.label
        let tideFrame = currentTide.frame
        XCTAssertTrue(tideLabel.contains("現在"), "Expected 現在 in current tide label: \(tideLabel)")
        XCTAssertTrue(tideLabel.contains("cm"), "Expected current tide cm value in label: \(tideLabel)")
        XCTAssertTrue(viewport.contains(tideFrame),
                      "Current tide level \(tideFrame) is not inside the first viewport \(viewport)")
        let homeCurrent = element("home-current-line", in: app)
        expectExists(homeCurrent, in: app, "Current summary missing on home", timeout: 20)
        XCTAssertNotNil(homeCurrent.label.range(
            of: #"^東京湾基準点の潮流 [北東南西]{1,3}へ [0-9.]+ ノット、次の潮止まり 12:00$"#,
            options: .regularExpression
        ), homeCurrent.label)
        XCTAssertFalse(homeCurrent.frame.isEmpty)
        XCTAssertTrue(viewport.contains(homeCurrent.frame), "Current summary must fit in the home viewport")
        XCTAssertGreaterThanOrEqual(homeCurrent.frame.minY, tideFrame.maxY)
        XCTAssertLessThanOrEqual(homeCurrent.frame.maxY, chart.frame.minY)
        let bestWindow = element("best-fishing-window", in: app)
        expectExists(bestWindow, in: app, "Best-time window missing", timeout: 5)
        XCTAssertTrue(bestWindow.label.contains("潮位変化"))
        XCTAssertNotNil(bestWindow.label.range(of: #"最大[0-9]+cm/時"#, options: .regularExpression),
                        "The full reason must show the tide change rate: \(bestWindow.label)")
        XCTAssertFalse(bestWindow.label.contains("…"))
        XCTAssertTrue(viewport.contains(bestWindow.frame), "Best-time reason must fit in the home viewport")
        let current = element("current-detail", in: app)
        XCTAssertTrue(element("sample-data-label", in: app).waitForNonExistence(timeout: 20),
                      "Home must not show 仮のデータ when live tide and current are loaded")
        XCTAssertFalse(element("sample-data-label", in: app).exists,
                       "Home must not show 仮のデータ when live tide and current are loaded")
        let turnLegend = element("chart-slack-legend", in: app)
        let chartWind = element("chart-wind-change", in: app)
        expectExists(turnLegend, in: app, "Chart turn legend missing", timeout: 5)
        expectExists(chartWind, in: app, "Chart wind row missing", timeout: 5)
        XCTAssertNotNil(turnLegend.label.range(of: #"^次の転流 [0-9]{2}:[0-9]{2}$"#, options: .regularExpression),
                        turnLegend.label)
        XCTAssertEqual(chartWind.label, "風速（m/s）")
        XCTAssertTrue(viewport.contains(turnLegend.frame) && viewport.contains(chartWind.frame))
        XCTAssertGreaterThanOrEqual(turnLegend.frame.minY, chart.frame.maxY)
        XCTAssertLessThan(turnLegend.frame.maxY, chartWind.frame.minY)
        capture("home", appearance: appearance)

        let weatherCard = element("weather-card", in: app)
        reveal(weatherCard) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(weatherCard.label.replacingOccurrences(of: "\u{00A0}", with: " ").contains("波 0.5 m"),
                      "Expected JMA wave text on weather card: \(weatherCard.label)")
        XCTAssertTrue(weatherCard.label.contains("晴れ"),
                      "Expected JMA weather text on weather card: \(weatherCard.label)")
        XCTAssertTrue(weatherCard.label.contains("降水確率"),
                      "Expected JMA rain chance on weather card: \(weatherCard.label)")
        XCTAssertTrue(weatherCard.label.contains("m/s"),
                      "Expected Pro current-hour wind on weather card: \(weatherCard.label)")
        let jmaWeatherCredit = element("jma-weather-credit", in: app)
        reveal(jmaWeatherCredit) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(jmaWeatherCredit.label.contains("気象庁"),
                      "Expected 気象庁 attribution on weather card: \(jmaWeatherCredit.label)")

        // List may not expose rows below the viewport until they are scrolled into view.
        let currentError = element("current-error", in: app)
        let currentLoading = element("current-loading", in: app)
        let currentUnsupported = element("current-unsupported", in: app)
        for _ in 0..<4 {
            if current.exists || currentError.exists || currentUnsupported.exists { break }
            app.swipeUp(velocity: .slow)
        }
        if !current.waitForExistence(timeout: 12) {
            let stateDetail: String
            if currentError.exists {
                stateDetail = " (current-error: \(currentError.label))"
            } else if currentLoading.exists {
                stateDetail = " (still current-loading: \(currentLoading.label))"
            } else if currentUnsupported.exists {
                stateDetail = " (current-unsupported: \(currentUnsupported.label))"
            } else {
                stateDetail = " (neither current-detail nor current-error/loading/unsupported after scrolling)"
            }
            fail("Live current reading missing on home\(stateDetail)", in: app)
        }
        tap(current, in: app)
        reveal(element("current-reading", in: app)) { app.swipeUp(velocity: .slow) }
        let countdown = element("current-countdown", in: app)
        expectExists(countdown, in: app, "Current countdown missing", timeout: 5)
        XCTAssertEqual(countdown.label, "次の潮止まりまで 3時間")
        capture("current-detail", appearance: appearance)
        for (time, speed, slack) in [("11:00", "0.04 ノット", false), ("12:00", "潮止まり・0 ノット", true)] {
            let row = labelledElement("current-reading", containing: time, in: app)
            reveal(row) { app.swipeUp(velocity: .slow) }
            XCTAssertTrue(row.label.contains(speed), row.label)
            XCTAssertEqual(row.label.contains("潮止まり"), slack, row.label)
        }
        let referencePoint = element("current-reference-point", in: app)
        reveal(referencePoint) { app.swipeUp(velocity: .slow) }
        let referenceText = "\(referencePoint.label) \(referencePoint.value as? String ?? "")"
        XCTAssertTrue(referenceText.contains("35.6083°") && referenceText.contains("139.8750°"), referenceText)
        reveal(current) { app.swipeDown(velocity: .slow) }
        current.tap()

        tap(app.buttons["current-map"], in: app)
        let hour = app.staticTexts["map-hour"]
        expectExists(hour, in: app, "Expected element missing", timeout: 12)
        XCTAssertEqual(hour.label, "09:00 日本時間")
        let date = element("map-date", in: app)
        expectExists(date, in: app, "Map date picker missing", timeout: 5)
        let map = element("current-map-view", in: app)
        let mapScroll = app.scrollViews["current-map-scroll"]
        expectExists(map, in: app, "Initial map missing", timeout: 8)
        expectExists(mapScroll, in: app, "Map viewport missing", timeout: 5)
        let mapWind = element("map-wind-reading", in: app)
        expectExists(mapWind, in: app, "Pro map wind line missing", timeout: 5)
        XCTAssertEqual(mapWind.label, "風：北北西 1.8m/s")
        let mapViewport = mapScroll.frame.intersection(app.windows.firstMatch.frame)
        XCTAssertGreaterThanOrEqual(map.frame.height, 540, "The bay map should be at least 540 pt")
        XCTAssertTrue(mapViewport.contains(map.frame), "Initial map bottom is clipped: \(map.frame)")
        let slider = element("map-time-slider", in: app)
        expectExists(slider, in: app, "Map time slider missing", timeout: 5)
        let navigationBar = app.navigationBars.firstMatch
        print("Bay map layout: navigation \(navigationBar.frame), viewport \(mapViewport), "
              + "date \(date.frame), map \(map.frame), time \(hour.frame), slider \(slider.frame)")
        assertMapSlider(slider, below: map, viewport: mapViewport)
        XCTAssertTrue(mapViewport.contains(date.frame) && mapViewport.contains(hour.frame))
        XCTAssertLessThanOrEqual(date.frame.maxY, hour.frame.minY)
        assertMapLegend(in: app, viewport: mapViewport)
        let next = app.buttons["map-next-hour"]
        let reference = element("map-reference-reading", in: app)
        let selectedCurrent = app.staticTexts["map-selected-current"]
        for selectedHour in 10...12 {
            if selectedHour == 12 {
                XCTAssertEqual(element("map-slack-marker", in: app).label, "潮止まり")
                expectExists(reference, in: app, "11:00 map reference reading missing", timeout: 5)
                XCTAssertTrue(reference.label.contains("0.04 ノット"), reference.label)
                XCTAssertTrue(map.frame.contains(reference.frame), "11:00 reference reading is outside the map")
                expectExists(selectedCurrent, in: app, "11:00 current beside the slider missing", timeout: 5)
                XCTAssertEqual(selectedCurrent.label, reference.label)
                XCTAssertNotNil(selectedCurrent.label.range(
                    of: #"[北東南西]{1,3}へ 0\.04 ノット"#, options: .regularExpression
                ), selectedCurrent.label)
                XCTAssertTrue(mapViewport.contains(selectedCurrent.frame))
                XCTAssertLessThanOrEqual(selectedCurrent.frame.maxX, slider.frame.minX)
                let arrow = labelledElement("map-current-arrow", containing: "南南東へ 0.58 ノット", in: app)
                expectExists(arrow, in: app, "11:00 map arrows still show a different prediction", timeout: 5)
                capture("map-flowing-current", appearance: appearance)
            }
            let previousLabel = hour.label
            if selectedHour == 12 {
                let x = 16 + (slider.frame.width - 32) * CGFloat(selectedHour) / 23
                slider.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: x, dy: 22)).tap()
            } else {
                tap(next, in: app)
            }
            let selectedTime = String(format: "%02d:00", selectedHour)
            let selected = NSPredicate(format: "identifier == %@ AND label == %@",
                                       "map-hour", "\(selectedTime) 日本時間")
            let updated = app.staticTexts.matching(selected).firstMatch
            // Retry one missed tap only while the previous hour is still selected.
            if selectedHour < 12, !updated.waitForExistence(timeout: 3), hour.label == previousLabel {
                tap(next, in: app)
            }
            expectExists(updated, in: app, "Map hour did not advance to \(selectedTime)", timeout: 5)
        }
        XCTAssertEqual(hour.label, "12:00 日本時間")
        XCTAssertEqual(mapWind.label, "風：北北西 0.8m/s")
        let markers = [
            (element("map-slack-marker", in: app), "潮止まり"),
            (element("map-turn-marker", in: app), "転流")
        ]
        for (marker, name) in markers {
            expectExists(marker, in: app, "Slider marker name missing", timeout: 5)
            XCTAssertTrue(marker.isHittable && marker.label.hasPrefix(name))
        }
        XCTAssertEqual(element("map-slack-marker", in: app).label, "潮止まり 12:00")
        expectExists(reference, in: app, "12:00 map reference reading missing", timeout: 5)
        XCTAssertTrue(reference.label.contains("基準点"), "Expected reference reading: \(reference.label)")
        XCTAssertTrue(reference.label.contains("東京湾"), reference.label)
        XCTAssertTrue(reference.label.contains("ノット"), "Expected knot speed in reference reading: \(reference.label)")
        XCTAssertTrue(reference.label.contains("潮止まり・0 ノット"), reference.label)
        let slackCurrent = app.staticTexts.matching(NSPredicate(
            format: "identifier == %@ AND label == %@", "map-selected-current", "東京湾基準点 潮止まり・0 ノット"
        )).firstMatch
        expectExists(slackCurrent, in: app, "No slack current beside the slider after changing the time", timeout: 5)
        XCTAssertTrue(app.staticTexts["仮のデータ"].waitForNonExistence(timeout: 20),
                      "Current map must not show 仮のデータ when live MSIL data is loaded")
        XCTAssertFalse(app.staticTexts["仮のデータ"].exists,
                       "Current map must not show 仮のデータ when live MSIL data is loaded")
        expectExists(app.staticTexts["サービスの内容は、海上保安庁が保証したものではありません。"], in: app, "Current map must show MSIL non-guarantee notice", timeout: 2)
        expectExists(element("map-fishing-spot", in: app), in: app, "Expected element missing", timeout: 2)
        expectExists(element("current-map-view", in: app), in: app, "MapKit base map missing", timeout: 8)
        expectExists(element("map-spot-pin", in: app), in: app, "Spot pin missing on map", timeout: 8)
        expectExists(element("map-current-arrow", in: app), in: app, "Current arrow missing on map", timeout: 8)
        let infoPanel = element("map-info-panel", in: app)
        expectExists(infoPanel, in: app, "Map information panel missing", timeout: 5)
        let landmarks = [
            element("map-spot-pin", in: app), element("map-fishing-spot", in: app),
            element("map-reference-pin", in: app), reference
        ]
        for landmark in landmarks {
            expectExists(landmark, in: app, "Map landmark missing", timeout: 5)
            XCTAssertTrue(map.frame.contains(landmark.frame), "\(landmark.identifier) is outside the map")
            XCTAssertGreaterThanOrEqual(landmark.frame.minY, infoPanel.frame.maxY,
                                        "\(landmark.identifier) is under the information panel")
        }
        let tide = app.staticTexts.matching(NSPredicate(
            format: "identifier == %@ AND label MATCHES %@",
            "map-spot-tide", #"若洲海浜公園 -?[0-9]+ cm (上げ|下げ)・次の(満潮|干潮) [0-9]{2}:[0-9]{2}"#
        )).firstMatch
        expectExists(tide, in: app, "Selected-hour spot tide missing", timeout: 25)
        XCTAssertTrue(mapViewport.contains(tide.frame))
        XCTAssertLessThanOrEqual(map.frame.maxY, hour.frame.minY)
        XCTAssertLessThanOrEqual(hour.frame.maxY, tide.frame.minY)
        XCTAssertLessThanOrEqual(map.frame.maxY, tide.frame.minY)
        XCTAssertLessThanOrEqual(tide.frame.maxX, slider.frame.minX)
        XCTAssertGreaterThan(tide.frame.maxY, slider.frame.minY)
        XCTAssertLessThan(tide.frame.minY, slider.frame.maxY)
        XCTAssertTrue(mapViewport.contains(slackCurrent.frame))
        XCTAssertLessThanOrEqual(tide.frame.maxY, slackCurrent.frame.minY)
        XCTAssertLessThanOrEqual(slackCurrent.frame.maxX, slider.frame.minX)
        assertMapLegend(in: app, viewport: mapViewport)
        XCTAssertGreaterThanOrEqual(map.frame.height, 540)
        XCTAssertTrue(mapViewport.contains(map.frame), "Selected-hour map bottom is clipped: \(map.frame)")
        assertMapSlider(slider, below: map, viewport: mapViewport)
        capture("map-plus-3h", appearance: appearance)
        let credit = [
            "出典：海上保安庁 海洋状況表示システム（海しる）API",
            "サービスの内容は、海上保安庁が保証したものではありません。",
            "航海には使用しないでください。"
        ].map { app.staticTexts[$0] }
        let creditViewport = mapViewport.insetBy(dx: 0, dy: 12)
        if !credit.allSatisfy({ $0.exists && creditViewport.contains($0.frame) }) {
            // Scroll from the side gutter, clear of the interactive map and slider.
            let start = mapScroll.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.94))
            let end = mapScroll.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.72))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        for line in credit {
            XCTAssertTrue(line.exists && !line.frame.isEmpty && creditViewport.contains(line.frame),
                          "MSIL attribution line is clipped: \(line.label) \(line.frame)")
        }
        let mapWindSource = app.buttons["map-wind-source"]
        expectExists(mapWindSource, in: app, "Map wind source button missing", timeout: 5)
        XCTAssertGreaterThanOrEqual(mapWindSource.frame.minY, max(slider.frame.maxY, slackCurrent.frame.maxY))
        XCTAssertEqual(mapWindSource.frame.minX, credit[0].frame.minX, accuracy: 2)
        tap(mapWindSource, in: app)
        assertReplayWindCredit(element("wind-source-time", in: app), in: app)
        app.buttons["閉じる"].tap()
        for _ in 0..<2 { scrollMapDown(mapScroll) }
        let disclaimerBottom = credit[2].frame.maxY
        scrollMapDown(mapScroll)
        XCTAssertEqual(credit[2].frame.maxY, disclaimerBottom, accuracy: 2,
                       "Map content should stop moving at the scroll end")
        XCTAssertTrue(credit.allSatisfy { !$0.frame.isEmpty && mapViewport.contains($0.frame) })
        XCTAssertGreaterThanOrEqual(mapViewport.maxY - credit[2].frame.maxY, 32,
                                    "The last disclaimer needs visible space below it at scroll end")
        capture("map-scroll-end", appearance: appearance)
        app.navigationBars.buttons.firstMatch.tap()

        tap(element("catch-log", in: app), in: app)
        let summary = element("catch-pattern-summary", in: app)
        expectExists(summary, in: app, "Catch pattern summary card missing on catch log", timeout: 5)
        capture("catch-log", appearance: appearance)
        XCTAssertTrue(summary.label.contains("6〜9時"), summary.label)
        assertCatchTimes(in: app)
        tap(summary, in: app)
        expectExists(app.navigationBars["一致した釣果"], in: app, "Matching catches did not open", timeout: 5)
        assertCatchTimes(in: app)
        tap(element("catch-pattern-tide-link", in: app), in: app)
        expectExists(app.staticTexts["若洲海浜公園 ・ 2026-11-26"], in: app, "Tide table spot or date is wrong", timeout: 5)
        expectExists(app.buttons["満潮・干潮"], in: app, "Tide predictions did not load", timeout: 15)
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        tap(app.buttons["catch-entry"], in: app)
        expectExists(app.buttons["catch-save"], in: app, "Expected element missing", timeout: 5)
        expectExists(app.buttons["size-preset-20"], in: app, "Size preset chip missing on catch entry", timeout: 2)
        if appearance == "dark" {
            let spotPicker = element("catch-spot-picker", in: app)
            expectExists(spotPicker, in: app, "Catch spot picker missing", timeout: 5)
            XCTAssertTrue([spotPicker.label, spotPicker.value as? String ?? ""]
                .contains { $0.contains("若洲海浜公園") })
            for size in [15, 20, 25, 30, 40, 50] {
                let chip = app.buttons["size-preset-\(size)"]
                expectExists(chip, in: app, "Dark size preset missing", timeout: 2)
                XCTAssertEqual(chip.label, "\(size) cm")
            }
        }
        let catchTide = element("catch-tide-summary", in: app)
        expectExists(catchTide, in: app, "Catch tide for Wakasu at 09:00 missing", timeout: 5)
        let catchHeight = tideHeight(in: catchTide.label, unit: "cm")
        XCTAssertNotNil(catchHeight, "Catch entry must display a tide height in cm: \(catchTide.label)")
        let sizeField = app.textFields["catch-size"]
        let sizeHint = app.staticTexts["catch-size-hint"]
        expectExists(sizeField, in: app, "Catch size field missing", timeout: 5)
        expectExists(sizeHint, in: app, "Catch size hint missing", timeout: 5)
        XCTAssertEqual(sizeHint.label, "cm で入力、または候補を選択")
        XCTAssertGreaterThanOrEqual(sizeHint.frame.minY, sizeField.frame.maxY)
        XCTAssertEqual(sizeField.value as? String, sizeField.placeholderValue)
        capture("catch-entry", appearance: appearance)

        let save = app.buttons["catch-save"]
        let sizeMessage = app.staticTexts["サイズを入力してください"]
        tap(save, in: app)
        expectExists(sizeMessage, in: app, "Empty save should explain the required size", timeout: 5)
        expectExists(app.keyboards.firstMatch, in: app, "Empty save should focus the size field", timeout: 5)
        sizeField.typeText("24")
        XCTAssertEqual(sizeField.value as? String, "24")
        XCTAssertTrue(sizeHint.exists)
        XCTAssertFalse(sizeMessage.exists)
        XCTAssertTrue(save.isEnabled)
        tap(save, in: app)
        XCTAssertTrue(save.waitForNonExistence(timeout: 5), "Typed size should allow the catch to save")

        // The seeded 24 cm catch is at 7:30. The newly saved entry is from the demo clock at 9:00.
        let savedCatch = labelledElement("catch-log-row", containing: "9:00", in: app)
        reveal(savedCatch, in: app) { app.swipeDown(velocity: .slow) }
        XCTAssertTrue(savedCatch.label.contains("11月26日"), savedCatch.label)
        XCTAssertTrue(savedCatch.label.contains("24 cm") || (savedCatch.value as? String) == "24 cm"
                      || savedCatch.staticTexts["24 cm"].exists, savedCatch.debugDescription)
        XCTAssertTrue(savedCatch.isHittable && app.windows.firstMatch.frame.contains(savedCatch.frame),
                      "The new catch must be visible in the list screenshot")
        capture("catch-log-saved", appearance: appearance)

        tap(app.buttons["catch-entry"], in: app)
        tap(app.buttons["size-preset-25"], in: app)
        XCTAssertEqual(sizeField.value as? String, "25")
        XCTAssertTrue(sizeHint.exists)
        XCTAssertTrue(save.isEnabled)
        tap(save, in: app)
        XCTAssertTrue(save.waitForNonExistence(timeout: 5), "Preset size should allow the catch to save")

        app.terminate()
        app.launchArguments.append("-screenshot-paywall")
        app.launch()
        tap(app.buttons["current-map"], in: app)
        tap(app.buttons["map-upgrade"], in: app)
        let paywall = app.navigationBars["有料プラン"]
        expectExists(paywall, in: app, "Free map upgrade did not present the paywall", timeout: 5)
        let paywallViewport = app.windows.firstMatch.frame
        let yearlyOption = app.buttons["plan-yearly"]
        expectExists(yearlyOption, in: app, "Yearly plan price and period missing on paywall", timeout: 5)
        let trip = app.staticTexts["paywall-trip-example"]
        expectExists(trip, in: app, "Trip example missing on paywall", timeout: 15)
        // December 12 is a Saturday 16 days after the fixture's November 26 home date.
        let tripLabel = trip.label
        let yearlyFrame = yearlyOption.frame
        XCTAssertTrue(tripLabel.contains("若洲海浜公園") && tripLabel.contains("12月12日") && tripLabel.contains("〜"))
        XCTAssertLessThan(trip.frame.maxY, yearlyFrame.midY)
        XCTAssertFalse(yearlyFrame.isEmpty, "Yearly plan option has no frame")
        XCTAssertTrue(paywallViewport.contains(yearlyFrame),
                      "Yearly plan \(yearlyFrame) is not inside the first viewport \(paywallViewport)")
        let monthlyOption = app.buttons["plan-monthly"]
        expectExists(monthlyOption, in: app, "Monthly plan price and period missing on paywall", timeout: 2)
        let monthlyFrame = monthlyOption.frame
        XCTAssertFalse(monthlyFrame.isEmpty, "Monthly plan option has no frame")
        XCTAssertTrue(paywallViewport.contains(monthlyFrame),
                      "Monthly plan \(monthlyFrame) is not inside the first viewport \(paywallViewport)")
        let purchase = app.buttons["purchase-plan"]
        expectExists(purchase, in: app, "Purchase button missing on the first paywall screen", timeout: 2)
        let purchaseFrame = purchase.frame
        XCTAssertFalse(purchaseFrame.isEmpty, "Purchase button has no frame")
        XCTAssertTrue(paywallViewport.contains(purchaseFrame),
                      "Purchase button \(purchase.frame) is not inside the first viewport \(paywallViewport)")
        XCTAssertTrue(purchase.isEnabled, "Purchase button must be enabled in screenshot demo")
        XCTAssertTrue(purchase.isHittable, "Purchase button must be hittable in the first paywall screen")
        let tideBenefit = app.staticTexts["paywall-tide-benefit"]
        let windBenefit = app.staticTexts["paywall-wind-benefit"]
        expectExists(tideBenefit, in: app, "Paid benefit missing on first view", timeout: 2)
        expectExists(windBenefit, in: app, "Paid benefit missing on first view", timeout: 2)
        let tideBenefitFrame = tideBenefit.frame
        let windBenefitFrame = windBenefit.frame
        for (benefit, frame) in [(tideBenefit, tideBenefitFrame), (windBenefit, windBenefitFrame)] {
            XCTAssertTrue(benefit.isHittable && paywallViewport.contains(frame))
            XCTAssertLessThanOrEqual(frame.maxY, purchaseFrame.minY)
        }
        XCTAssertEqual(tideBenefit.label, "潮見表は30日先まで")
        XCTAssertEqual(windBenefit.label, "釣り場ごとの毎時の風")
        XCTAssertLessThanOrEqual(tideBenefitFrame.maxY, windBenefitFrame.minY)
        expectPurchaseTerms("14日後に初回", renewal: "毎年", in: app)
        capture("paywall", appearance: appearance)

        tap(monthlyOption, in: app)
        expectPurchaseTerms("350、", renewal: "毎月", in: app)
        capture("paywall-monthly", appearance: appearance)

        let paywallArguments = app.launchArguments
        for (argument, screen, terms) in [
            ("-screenshot-trial-ineligible", "paywall-trial-ineligible", "3,500、"),
            ("-screenshot-trial-checking", "paywall-trial-checking", "無料体験の対象を確認中")
        ] {
            app.terminate()
            app.launchArguments = paywallArguments + [argument]
            app.launch()
            tap(app.buttons["current-map"], in: app)
            tap(app.buttons["map-upgrade"], in: app)
            expectExists(trip, in: app, "Trip example missing on paywall", timeout: 15)
            expectPurchaseTerms(terms, renewal: "毎年", in: app)
            capture(screen, appearance: appearance)
        }

        app.terminate()
        app.launchArguments = [
            "-screenshot-demo", "-screenshot-pro", "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        if appearance == "dark" { app.launchArguments.append("-screenshot-dark") }
        app.launch()
        let windSource = app.buttons["hourly-wind-source"]
        tap(windSource, in: app)
        assertReplayWindCredit(element("wind-source-time", in: app), in: app)
        app.buttons["閉じる"].tap()
        XCTAssertFalse(app.staticTexts["風：仮のデータ"].exists)
        let currentSlot = element("hourly-slot-9", in: app)
        expectExists(currentSlot, in: app, "Hourly strip slot 9 missing", timeout: 5)
        XCTAssertTrue(currentSlot.label.contains("風"), "Expected wind direction in hourly slot: \(currentSlot.label)")
        XCTAssertTrue(currentSlot.label.contains("メートル"), "Expected wind speed in hourly slot: \(currentSlot.label)")
        XCTAssertTrue(currentSlot.label.contains("北北西 1.8"), "Expected recorded 09:00 wind: \(currentSlot.label)")
        let windDirection = element("hourly-wind-direction-label", in: app)
        let windSpeed = element("hourly-wind-speed-label", in: app)
        let currentDirection = element("hourly-current-direction-label", in: app)
        expectExists(currentDirection, in: app, "Current direction row label missing", timeout: 5)
        expectExists(windDirection, in: app, "Wind direction row label missing", timeout: 5)
        expectExists(windSpeed, in: app, "Wind speed row label missing", timeout: 5)
        XCTAssertEqual(currentDirection.label, "潮流の向き（流れる先）")
        XCTAssertEqual(windDirection.label, "風向（来る方角）、矢印は進む先")
        XCTAssertEqual(windSpeed.label, "風速（m/s）")
        XCTAssertTrue(windDirection.isHittable && windSpeed.isHittable)
        XCTAssertLessThanOrEqual(windDirection.frame.maxY, windSpeed.frame.minY)
        XCTAssertLessThanOrEqual(windSpeed.frame.maxX, currentSlot.frame.minX)
        XCTAssertTrue(currentSlot.isHittable, "09:00 must be hittable at \(currentSlot.frame)")
        let strip = app.scrollViews["hourly-strip"]
        expectExists(strip, in: app, "Hourly strip viewport missing", timeout: 2)
        let stripViewport = strip.frame.intersection(app.windows.firstMatch.frame)
        XCTAssertTrue(stripViewport.insetBy(dx: -1, dy: -1).contains(currentSlot.frame),
                      "09:00 frame \(currentSlot.frame) is clipped by \(stripViewport)")
        for label in [windDirection, windSpeed] {
            let gap = currentSlot.frame.minX - label.frame.maxX
            XCTAssertGreaterThanOrEqual(gap, 0, label.label)
            XCTAssertLessThanOrEqual(gap, 9, label.label)
        }
        if let catchHeight {
            let expectedLabel = NSPredicate(format: "label CONTAINS %@", "潮位 \(catchHeight)センチ")
            let loadedTide = XCTNSPredicateExpectation(predicate: expectedLabel, object: currentSlot)
            XCTAssertEqual(XCTWaiter.wait(for: [loadedTide], timeout: 20), .completed,
                           "Hourly tide did not converge to the catch height: \(currentSlot.label)")
        }
        let hourlyHeight = tideHeight(in: currentSlot.label, unit: "センチ")
        XCTAssertNotNil(hourlyHeight, "09:00 strip must display a tide height: \(currentSlot.label)")
        XCTAssertEqual(hourlyHeight, catchHeight, "Wakasu tide height at 09:00 differs between screens")
        let scrollCue = element("hourly-scroll-cue", in: app)
        expectExists(scrollCue, in: app, "Hourly strip scroll cue missing", timeout: 2)
        XCTAssertTrue(scrollCue.isHittable, "The scroll cue must be visible alongside the hourly strip")
        for (adjacentHour, expectedSpeed) in [
            (11, "0.04 ノット"), (12, "潮止まり・0 ノット"), (13, "0.03 ノット")
        ] {
            let slot = element("hourly-slot-\(adjacentHour)", in: app)
            expectExists(slot, in: app, "Hourly strip slot \(adjacentHour) missing", timeout: 2)
            XCTAssertTrue(slot.label.contains(expectedSpeed), slot.label)
            if adjacentHour <= 12 {
                XCTAssertEqual(slot.label.contains("潮止まり"), adjacentHour == 12, slot.label)
            }
            let slotFrame = slot.frame
            let currentFrame = currentSlot.frame
            let context = "\(adjacentHour):00 frame \(slotFrame), 09:00 frame \(currentFrame)"
            XCTAssertEqual(slotFrame.minY, currentFrame.minY, accuracy: 1, context)
            XCTAssertEqual(slotFrame.height, currentFrame.height, accuracy: 1, context)
        }
        let datedWeatherCard = element("weather-card", in: app)
        reveal(datedWeatherCard) { app.swipeUp(velocity: .slow) }
        let window = app.windows.firstMatch
        let forecastViewport = window.frame
        let overflow = datedWeatherCard.frame.maxY - forecastViewport.maxY
        if overflow > -12 {
            let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
            let end = start.withOffset(CGVector(dx: 0, dy: -(overflow + 16)))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.15)
        }
        XCTAssertTrue(forecastViewport.contains(datedWeatherCard.frame), "Forecast dates must fit in the screenshot")
        XCTAssertTrue(currentSlot.isHittable, "Hourly wind must remain visible above the forecast")
        capture("hourly-wind", appearance: appearance)
        let label = datedWeatherCard.label.replacingOccurrences(of: "\u{00A0}", with: " ")
        let otherDay = "12月1日（別の日の予報）"
        XCTAssertEqual(label.components(separatedBy: "別の日の予報").count, 2, label)
        guard let missingWave = label.range(of: "選択日の波予報はありません"),
              let spotDate = label.range(of: "11月26日 9時の予報・Open-Meteo"),
              let spotWind = label.range(of: "北北西 1.8m/s"),
              let regionalDate = label.range(of: otherDay) else {
            return XCTFail("Expected both date headings and the spot wind: \(label)")
        }
        XCTAssertLessThan(missingWave.lowerBound, spotDate.lowerBound)
        XCTAssertLessThan(spotDate.lowerBound, spotWind.lowerBound)
        XCTAssertLessThan(spotWind.lowerBound, regionalDate.lowerBound)
        for reading in ["波 0.5 m", "晴れ", "降水確率", "南の風　後　北の風", "東京地方"] {
            XCTAssertTrue(label[regionalDate.upperBound...].contains(reading), label)
        }
    }

    private func tideHeight(in label: String, unit: String) -> Substring? {
        label.range(of: "(?<=潮位 )-?[0-9]+(?=\(unit))", options: .regularExpression)
            .map { label[$0] }
    }

    @MainActor
    private func expectPurchaseTerms(_ firstCharge: String, renewal: String, in app: XCUIApplication) {
        let terms = labelledElement("purchase-terms", containing: firstCharge, in: app)
        expectExists(terms, in: app, "Purchase terms missing for \(firstCharge)", timeout: 5)
        let label = terms.label
        XCTAssertTrue(label.contains(renewal) && label.contains("自動更新"), label)
        let frame = terms.frame
        let gap = app.buttons["purchase-plan"].frame.minY - frame.maxY
        XCTAssertTrue(!frame.isEmpty && app.windows.firstMatch.frame.contains(frame))
        XCTAssertEqual(gap, 4, accuracy: 1)
    }

    @MainActor
    private func assertMapSlider(_ slider: XCUIElement, below map: XCUIElement, viewport: CGRect) {
        let frame = slider.frame
        XCTAssertTrue(!frame.isEmpty && viewport.contains(frame),
                      "Map slider including ticks is clipped: \(frame) in \(viewport)")
        XCTAssertGreaterThanOrEqual(frame.minY, map.frame.maxY, "Slider must be below the bay map")
    }

    @MainActor
    private func assertMapLegend(in app: XCUIApplication, viewport: CGRect) {
        let legends = [element("map-speed-legend-title", in: app)]
            + (0..<4).map { element("map-speed-class-\($0)", in: app) }
        for legend in legends {
            expectExists(legend, in: app, "Map speed legend item missing", timeout: 2)
            XCTAssertTrue(legend.isHittable && viewport.contains(legend.frame),
                          "Map speed legend item \(legend.identifier) is clipped: \(legend.frame)")
        }
    }

    @MainActor
    private func assertReplayWindCredit(_ credit: XCUIElement, in app: XCUIApplication) {
        expectExists(credit, in: app, "Wind attribution missing", timeout: 5)
        XCTAssertTrue(credit.label.contains("Open-Meteo") && credit.label.contains("予報対象 2026-11-26")
                      && credit.label.contains("12月2日") && credit.label.contains("23:24")
                      && credit.label.contains("取得"), "Expected forecast target and fetch time: \(credit.label)")
        XCTAssertEqual(credit.label.components(separatedBy: "記録した予報を表示中").count, 2, credit.label)
    }

    @MainActor
    private func assertCatchTimes(in app: XCUIApplication) {
        for time in ["8:15", "6:45"] {
            let row = labelledElement("catch-log-row", containing: time, in: app)
            reveal(row) { app.swipeUp(velocity: .slow) }
            XCTAssertTrue(row.label.contains("11月24日"), row.label)
        }
    }

    @MainActor
    private func labelledElement(_ id: String, containing text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == %@ AND label CONTAINS %@", id, text)
        ).firstMatch
    }

    @MainActor
    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @MainActor
    private func tap(_ element: XCUIElement, in app: XCUIApplication) {
        reveal(element) { app.swipeUp(velocity: .slow) }
        element.tap()
    }

    /// Scrolls until `element` is hittable. Tries the caller's direction first, then sweeps the whole
    /// list from the top, because a List only builds the rows near the viewport.
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication? = nil, scrolling scroll: () -> Void) {
        let app = app ?? XCUIApplication()
        for _ in 0..<4 {
            if element.isHittable { return }
            scroll()
        }
        if !element.isHittable {
            for _ in 0..<8 { app.swipeDown() }
            for _ in 0..<14 {
                if element.isHittable { return }
                app.swipeUp(velocity: .slow)
            }
        }
        if !element.isHittable { fail("Missing control: \(element)", in: app) }
    }

    /// Single place for "an expected element is missing": waits, then logs the full accessibility tree
    /// and attaches a screenshot before failing.
    @MainActor
    private func expectExists(_ element: XCUIElement, in app: XCUIApplication, _ message: String,
                              timeout: TimeInterval) {
        // An assertion on the current screen can usually skip XCTest's first polling interval.
        if element.exists || element.waitForExistence(timeout: timeout) { return }
        fail("\(message): \(element)", in: app)
    }

    @MainActor
    private func fail(_ message: String, in app: XCUIApplication) {
        // A presented sheet leaves its underlying navigation bar in the tree.
        let navBar = app.navigationBars.allElementsBoundByIndex.last ?? app.navigationBars.firstMatch
        let screenTitle = navBar.exists
            ? (navBar.identifier.isEmpty ? navBar.staticTexts.firstMatch.label : navBar.identifier)
            : "(no navigation bar)"
        let tree = app.debugDescription
        print("=== \(message) on screen '\(screenTitle)'; app.debugDescription (\(tree.count) chars) ===")
        print(String(tree.prefix(200_000)))
        print("=== end app.debugDescription ===")
        let treeAttachment = XCTAttachment(string: tree)
        treeAttachment.name = "failure-accessibility-tree"
        treeAttachment.lifetime = .keepAlways
        add(treeAttachment)
        let shot = XCTAttachment(data: XCUIScreen.main.screenshot().pngRepresentation,
                                 uniformTypeIdentifier: "public.png")
        shot.name = "failure-screenshot"
        shot.lifetime = .keepAlways
        add(shot)
        // xcodebuild shows only the failure message, so the tree travels inside it (bounded).
        XCTFail("\(message) on screen '\(screenTitle)'\napp.debugDescription:\n\(String(tree.prefix(30_000)))")
    }

    @MainActor
    private func scrollMapDown(_ scroll: XCUIElement) {
        // The gutter keeps the gesture away from MapKit and the time slider.
        let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.94))
        let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.48))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    @MainActor
    private func capture(_ screen: String, appearance: String) {
        let attachment = XCTAttachment(data: XCUIScreen.main.screenshot().pngRepresentation,
                                       uniformTypeIdentifier: "public.png")
        attachment.name = "\(appearance)-\(screen)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
