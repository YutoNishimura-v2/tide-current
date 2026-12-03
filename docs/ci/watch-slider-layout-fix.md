# Watch: Mac screenshots run with the slider/map layout fix (48613ef)

Outcome: NO qualifying result observed within this turn's time budget.

- Source: https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/ci-shots/index.md
- Last SHA seen: 9950659803130296f5b8f4a609abbdb08d77023d (run 47186357977), the pre-fix publish (cdf9f1d). It is not newer than 9950659, so it does not qualify.
- It failed at step "Build and capture screens" with:
  `ScreenshotTests.swift:562: error: testDarkScreens / testLightScreens : XCTAssertGreaterThanOrEqual failed: ("660.6666870117188") is less than ("725.0") - Slider must be below the bay map`
- Checked about 19:54Z-onward publish window repeatedly (see report for check count); ci-shots still showed 9950659 at the last check.
- The fix publish has not appeared on ci-shots yet. Re-watch is needed.
