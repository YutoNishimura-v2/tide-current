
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
            "-screenshot-demo", "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP",
            // A previous session may have selected a spot outside the bundled map.
            "-tideSpotID", "ise-1", "-favoriteFishingSpots", "wakasu"
        ]
        if appearance == "dark" { app.launchArguments.append("-screenshot-dark") }
        app.launch()
        defer { app.terminate() }

        let current = element("current-detail", in: app)
        XCTAssertTrue(current.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["釣り場を保存"].exists)
        capture("home", appearance: appearance)

        tap(current, in: app)
        XCTAssertTrue(element("current-reading", in: app).waitForExistence(timeout: 5))
        capture("current-detail", appearance: appearance)
        tap(current, in: app)

        tap(element("current-map", in: app), in: app)
        let hour = app.staticTexts["map-hour"]
        XCTAssertTrue(hour.waitForExistence(timeout: 8))
        XCTAssertEqual(hour.label, "09:00")
        let next = app.buttons["map-next-hour"]
        for _ in 0..<3 { tap(next, in: app) }
        XCTAssertEqual(hour.label, "12:00")
        capture("map-plus-3h", appearance: appearance)
        app.navigationBars.buttons.firstMatch.tap()

        tap(element("catch-log", in: app), in: app)
        tap(app.buttons["catch-entry"], in: app)
        XCTAssertTrue(app.buttons["catch-save"].waitForExistence(timeout: 5))
        capture("catch-entry", appearance: appearance)

        app.terminate()
        app.launchArguments.append("-screenshot-paywall")
        app.launch()
        tap(element("current-map", in: app), in: app)
        tap(app.buttons["map-upgrade"], in: app)
        let purchase = app.buttons["purchase-plan"]
        XCTAssertTrue(purchase.waitForExistence(timeout: 5))
        XCTAssertFalse(purchase.isEnabled)
        capture("paywall", appearance: appearance)
    }

    @MainActor
    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @MainActor
    private func tap(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<4 {
            if element.isHittable { break }
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(element.isHittable, "Missing control: \(element)")
        element.tap()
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
