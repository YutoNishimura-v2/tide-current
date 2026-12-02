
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
        XCTAssertTrue(saveSpot.waitForExistence(timeout: 8), "Screenshot demo home did not load")
        // The day's curve is what anglers open the app for: it must be whole on the first screen.
        let chart = element("tide-chart", in: app)
        XCTAssertTrue(chart.waitForExistence(timeout: 8), "Tide chart missing on the home")
        let viewport = app.windows.firstMatch.frame
        XCTAssertFalse(chart.frame.isEmpty, "Tide chart has no frame")
        XCTAssertTrue(viewport.contains(chart.frame),
                      "Tide chart \(chart.frame) is not fully inside the first viewport \(viewport)")
        let currentTide = element("current-tide-level", in: app)
        XCTAssertTrue(currentTide.waitForExistence(timeout: 5), "Current tide level label missing on home")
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
            let excerpt = String(app.debugDescription.prefix(2000))
            XCTFail("Live current reading missing on home\(stateDetail)\napp.debugDescription excerpt:\n\(excerpt)")
        }
        tap(current, in: app)
        reveal(element("current-reading", in: app)) { app.swipeUp(velocity: .slow) }
        capture("current-detail", appearance: appearance)
        reveal(current) { app.swipeDown(velocity: .slow) }
        current.tap()

        tap(element("current-map", in: app), in: app)
        let hour = app.staticTexts["map-hour"]
        XCTAssertTrue(hour.waitForExistence(timeout: 12))
        XCTAssertEqual(hour.label, "11月26日 09:00 日本時間")
        let mapWind = element("map-wind-reading", in: app)
        XCTAssertTrue(mapWind.waitForExistence(timeout: 5), "Pro map wind line missing")
        XCTAssertEqual(mapWind.label, "風：南 4.5m/s")
        let next = app.buttons["map-next-hour"]
        for _ in 0..<3 { tap(next, in: app) }
        XCTAssertEqual(hour.label, "11月26日 12:00 日本時間")
        XCTAssertEqual(mapWind.label, "風：南南東 5.3m/s")
        let reference = element("map-reference-reading", in: app)
        XCTAssertTrue(reference.exists)
        XCTAssertTrue(reference.label.contains("基準点"), "Expected reference reading: \(reference.label)")
        XCTAssertTrue(reference.label.contains("ノット"), "Expected knot speed in reference reading: \(reference.label)")
        XCTAssertTrue(app.staticTexts["仮のデータ"].waitForNonExistence(timeout: 20),
                      "Current map must not show 仮のデータ when live MSIL data is loaded")
        XCTAssertFalse(app.staticTexts["仮のデータ"].exists,
                       "Current map must not show 仮のデータ when live MSIL data is loaded")
        XCTAssertTrue(app.staticTexts["サービスの内容は、海上保安庁が保証したものではありません。"].exists,
                      "Current map must show MSIL non-guarantee notice")
        XCTAssertTrue(element("map-fishing-spot", in: app).exists)
        XCTAssertTrue(element("current-map-view", in: app).waitForExistence(timeout: 8), "MapKit base map missing")
        XCTAssertTrue(element("map-spot-pin", in: app).waitForExistence(timeout: 8), "Spot pin missing on map")
        XCTAssertTrue(element("map-current-arrow", in: app).waitForExistence(timeout: 8), "Current arrow missing on map")
        capture("map-plus-3h", appearance: appearance)
        app.navigationBars.buttons.firstMatch.tap()

        tap(element("catch-log", in: app), in: app)
        let summary = element("catch-pattern-summary", in: app)
        XCTAssertTrue(summary.waitForExistence(timeout: 5), "Catch pattern summary card missing on catch log")
        capture("catch-log", appearance: appearance)
        tap(app.buttons["catch-entry"], in: app)
        XCTAssertTrue(app.buttons["catch-save"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["size-preset-20"].exists, "Size preset chip missing on catch entry")
        capture("catch-entry", appearance: appearance)

        app.terminate()
        app.launchArguments.append("-screenshot-paywall")
        app.launch()
        tap(element("current-map", in: app), in: app)
        tap(app.buttons["map-upgrade"], in: app)
        let paywall = app.navigationBars["有料プラン"]
        XCTAssertTrue(paywall.waitForExistence(timeout: 5), "Free map upgrade did not present the paywall")
        let paywallViewport = app.windows.firstMatch.frame
        let yearlyOption = element("plan-yearly", in: app)
        XCTAssertTrue(yearlyOption.waitForExistence(timeout: 5), "Yearly plan price and period missing on paywall")
        XCTAssertFalse(yearlyOption.frame.isEmpty, "Yearly plan option has no frame")
        XCTAssertTrue(paywallViewport.contains(yearlyOption.frame),
                      "Yearly plan \(yearlyOption.frame) is not inside the first viewport \(paywallViewport)")
        let monthlyOption = element("plan-monthly", in: app)
        XCTAssertTrue(monthlyOption.exists, "Monthly plan price and period missing on paywall")
        XCTAssertFalse(monthlyOption.frame.isEmpty, "Monthly plan option has no frame")
        XCTAssertTrue(paywallViewport.contains(monthlyOption.frame),
                      "Monthly plan \(monthlyOption.frame) is not inside the first viewport \(paywallViewport)")
        let purchase = app.buttons["purchase-plan"]
        XCTAssertTrue(purchase.exists, "Purchase button missing on the first paywall screen")
        XCTAssertFalse(purchase.frame.isEmpty, "Purchase button has no frame")
        XCTAssertTrue(paywallViewport.contains(purchase.frame),
                      "Purchase button \(purchase.frame) is not inside the first viewport \(paywallViewport)")
        XCTAssertTrue(purchase.isEnabled, "Purchase button must be enabled in screenshot demo")
        XCTAssertTrue(purchase.isHittable, "Purchase button must be hittable in the first paywall screen")
        capture("paywall", appearance: appearance)

        app.buttons["閉じる"].tap()
        XCTAssertTrue(paywall.waitForNonExistence(timeout: 5), "Paywall did not dismiss")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["潮見表"].waitForExistence(timeout: 5),
                      "Did not return to home after closing paywall and tapping back")
        let proWindOffer = element("hourly-wind-pro-offer", in: app)
        for _ in 0..<4 {
            if proWindOffer.isHittable { break }
            app.swipeDown(velocity: .slow)
        }
        reveal(proWindOffer, in: app) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(proWindOffer.label.contains("風：Proで1時間ごとに表示"),
                      "Expected Pro wind offer row in free hourly strip: \(proWindOffer.label)")
        capture("hourly-free", appearance: appearance)
        proWindOffer.tap()
        XCTAssertTrue(app.navigationBars["有料プラン"].waitForExistence(timeout: 5),
                      "Free hourly wind offer did not present the paywall")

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
        XCTAssertTrue(currentSlot.waitForExistence(timeout: 5), "Hourly strip slot 9 missing")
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

    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication? = nil, scrolling scroll: () -> Void) {
        for _ in 0..<4 {
            if element.isHittable { break }
            scroll()
        }
        XCTAssertTrue(element.isHittable, revealFailureMessage(for: element, in: app ?? XCUIApplication()))
    }

    @MainActor
    private func revealFailureMessage(for element: XCUIElement, in app: XCUIApplication) -> String {
        let navBar = app.navigationBars.firstMatch
        let screenTitle: String
        if !navBar.exists {
            screenTitle = "(no navigation bar)"
        } else if !navBar.identifier.isEmpty {
            screenTitle = navBar.identifier
        } else if navBar.staticTexts.firstMatch.exists {
            screenTitle = navBar.staticTexts.firstMatch.label
        } else {
            screenTitle = "(untitled)"
        }
        let excerpt = String(app.debugDescription.prefix(2000))
        return "Missing control: \(element) on screen '\(screenTitle)'\napp.debugDescription excerpt:\n\(excerpt)"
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
