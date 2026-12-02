
import XCTest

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
        XCTAssertFalse(chart.frame.isEmpty, "Tide chart has no frame")
        XCTAssertTrue(viewport.contains(chart.frame),
                      "Tide chart \(chart.frame) is not fully inside the first viewport \(viewport)")
        let currentTide = element("current-tide-level", in: app)
        expectExists(currentTide, in: app, "Current tide level label missing on home", timeout: 5)
        XCTAssertTrue(currentTide.label.contains("現在"), "Expected 現在 in current tide label: \(currentTide.label)")
        XCTAssertTrue(currentTide.label.contains("cm"), "Expected current tide cm value in label: \(currentTide.label)")
        XCTAssertTrue(viewport.contains(currentTide.frame),
                      "Current tide level \(currentTide.frame) is not inside the first viewport \(viewport)")
        let current = element("current-detail", in: app)
        XCTAssertTrue(element("sample-data-label", in: app).waitForNonExistence(timeout: 20),
                      "Home must not show 仮のデータ when live tide and current are loaded")
        XCTAssertFalse(element("sample-data-label", in: app).exists,
                       "Home must not show 仮のデータ when live tide and current are loaded")
        capture("home", appearance: appearance)

        let weatherCard = element("weather-card", in: app)
        reveal(weatherCard) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(weatherCard.label.contains("波 ０．５メートル"),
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
        capture("current-detail", appearance: appearance)
        reveal(current) { app.swipeDown(velocity: .slow) }
        current.tap()

        tap(element("current-map", in: app), in: app)
        let hour = app.staticTexts["map-hour"]
        expectExists(hour, in: app, "Expected element missing", timeout: 12)
        XCTAssertEqual(hour.label, "11月26日 09:00 日本時間")
        let mapWind = element("map-wind-reading", in: app)
        expectExists(mapWind, in: app, "Pro map wind line missing", timeout: 5)
        XCTAssertEqual(mapWind.label, "風：南 4.5m/s")
        let next = app.buttons["map-next-hour"]
        for _ in 0..<3 { tap(next, in: app) }
        XCTAssertEqual(hour.label, "11月26日 12:00 日本時間")
        XCTAssertEqual(mapWind.label, "風：南南東 5.3m/s")
        let reference = element("map-reference-reading", in: app)
        expectExists(reference, in: app, "Expected element missing", timeout: 2)
        XCTAssertTrue(reference.label.contains("基準点"), "Expected reference reading: \(reference.label)")
        XCTAssertTrue(reference.label.contains("ノット"), "Expected knot speed in reference reading: \(reference.label)")
        XCTAssertTrue(app.staticTexts["仮のデータ"].waitForNonExistence(timeout: 20),
                      "Current map must not show 仮のデータ when live MSIL data is loaded")
        XCTAssertFalse(app.staticTexts["仮のデータ"].exists,
                       "Current map must not show 仮のデータ when live MSIL data is loaded")
        expectExists(app.staticTexts["サービスの内容は、海上保安庁が保証したものではありません。"], in: app, "Current map must show MSIL non-guarantee notice", timeout: 2)
        expectExists(element("map-fishing-spot", in: app), in: app, "Expected element missing", timeout: 2)
        expectExists(element("current-map-view", in: app), in: app, "MapKit base map missing", timeout: 8)
        expectExists(element("map-spot-pin", in: app), in: app, "Spot pin missing on map", timeout: 8)
        expectExists(element("map-current-arrow", in: app), in: app, "Current arrow missing on map", timeout: 8)
        capture("map-plus-3h", appearance: appearance)
        app.navigationBars.buttons.firstMatch.tap()

        tap(element("catch-log", in: app), in: app)
        let summary = element("catch-pattern-summary", in: app)
        expectExists(summary, in: app, "Catch pattern summary card missing on catch log", timeout: 5)
        capture("catch-log", appearance: appearance)
        tap(app.buttons["catch-entry"], in: app)
        expectExists(app.buttons["catch-save"], in: app, "Expected element missing", timeout: 5)
        expectExists(app.buttons["size-preset-20"], in: app, "Size preset chip missing on catch entry", timeout: 2)
        capture("catch-entry", appearance: appearance)

        app.terminate()
        app.launchArguments.append("-screenshot-paywall")
        app.launch()
        tap(element("current-map", in: app), in: app)
        tap(app.buttons["map-upgrade"], in: app)
        let paywall = app.navigationBars["有料プラン"]
        expectExists(paywall, in: app, "Free map upgrade did not present the paywall", timeout: 5)
        let paywallViewport = app.windows.firstMatch.frame
        let yearlyOption = element("plan-yearly", in: app)
        expectExists(yearlyOption, in: app, "Yearly plan price and period missing on paywall", timeout: 5)
        XCTAssertFalse(yearlyOption.frame.isEmpty, "Yearly plan option has no frame")
        XCTAssertTrue(paywallViewport.contains(yearlyOption.frame),
                      "Yearly plan \(yearlyOption.frame) is not inside the first viewport \(paywallViewport)")
        let monthlyOption = element("plan-monthly", in: app)
        expectExists(monthlyOption, in: app, "Monthly plan price and period missing on paywall", timeout: 2)
        XCTAssertFalse(monthlyOption.frame.isEmpty, "Monthly plan option has no frame")
        XCTAssertTrue(paywallViewport.contains(monthlyOption.frame),
                      "Monthly plan \(monthlyOption.frame) is not inside the first viewport \(paywallViewport)")
        let purchase = app.buttons["purchase-plan"]
        expectExists(purchase, in: app, "Purchase button missing on the first paywall screen", timeout: 2)
        XCTAssertFalse(purchase.frame.isEmpty, "Purchase button has no frame")
        XCTAssertTrue(paywallViewport.contains(purchase.frame),
                      "Purchase button \(purchase.frame) is not inside the first viewport \(paywallViewport)")
        XCTAssertTrue(purchase.isEnabled, "Purchase button must be enabled in screenshot demo")
        XCTAssertTrue(purchase.isHittable, "Purchase button must be hittable in the first paywall screen")
        capture("paywall", appearance: appearance)

        app.buttons["閉じる"].tap()
        XCTAssertTrue(paywall.waitForNonExistence(timeout: 5), "Paywall did not dismiss")
        app.navigationBars.buttons.firstMatch.tap()
        expectExists(app.navigationBars["潮見表"], in: app, "Did not return to home after closing paywall and tapping back", timeout: 5)
        // The map is below the hourly strip. Use the adjacent weather card as a landmark,
        // then scroll toward earlier rows in small steps so the List materializes the offer.
        let proWindOffer = app.buttons["hourly-wind-pro-offer"]
        if !proWindOffer.isHittable {
            reveal(weatherCard, in: app) { app.swipeDown(velocity: .slow) }
            let list = app.collectionViews.firstMatch
            let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.42))
            let end = list.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.57))
            for _ in 0..<6 {
                if proWindOffer.isHittable { break }
                start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
            }
        }
        if !proWindOffer.isHittable { fail("Free hourly wind offer missing above the weather card", in: app) }
        XCTAssertTrue(proWindOffer.label.contains("風：Proで1時間ごとに表示"),
                      "Expected Pro wind offer row in free hourly strip: \(proWindOffer.label)")
        capture("hourly-free", appearance: appearance)
        proWindOffer.tap()
        expectExists(app.navigationBars["有料プラン"], in: app, "Free hourly wind offer did not present the paywall", timeout: 5)

        app.terminate()
        app.launchArguments = [
            "-screenshot-demo", "-screenshot-pro", "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"
        ]
        if appearance == "dark" { app.launchArguments.append("-screenshot-dark") }
        app.launch()
        let appleWeather = element("apple-weather-credit", in: app)
        reveal(appleWeather) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(appleWeather.label.contains("Weather"),
                      "Expected Apple Weather attribution on hourly wind strip: \(appleWeather.label)")
        let currentSlot = element("hourly-slot-9", in: app)
        expectExists(currentSlot, in: app, "Hourly strip slot 9 missing", timeout: 5)
        XCTAssertTrue(currentSlot.label.contains("風"), "Expected wind direction in hourly slot: \(currentSlot.label)")
        XCTAssertTrue(currentSlot.label.contains("メートル"), "Expected wind speed in hourly slot: \(currentSlot.label)")
        capture("hourly-wind", appearance: appearance)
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
        if element.waitForExistence(timeout: timeout) { return }
        fail("\(message): \(element)", in: app)
    }

    @MainActor
    private func fail(_ message: String, in app: XCUIApplication) {
        let navBar = app.navigationBars.firstMatch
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
    private func capture(_ screen: String, appearance: String) {
        let attachment = XCTAttachment(data: XCUIScreen.main.screenshot().pngRepresentation,
                                       uniformTypeIdentifier: "public.png")
        attachment.name = "\(appearance)-\(screen)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
