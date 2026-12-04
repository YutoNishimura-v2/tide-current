import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import {
  countdownText, currentHeadlineRow, currentHourSlot, nextCurrentCountdown, nextCurrentCountdownFromEvents,
  widgetCountdownTimeline,
} from './paid-features.mjs';
import { currentMapHourlyTimes, currentMapMarks, currentTimeStrip, nextTideCountdown } from './tide-table.mjs';

const swiftSource = (target, file) =>
  readFileSync(new URL(`../Sources/${target}/${file}.swift`, import.meta.url), 'utf8');

const spot = { id: 'wakasu', name: '若洲海浜公園', latitude: 35.619, longitude: 139.835 };

test('Wakasu on November 26 marks slack at noon across detail, strip, map and countdown', () => {
  const predictions = [0.08, 0.07, 0.04, 0, 0.04].map((speedKt, index) => ({
    time: '20261126' + String(9 + index).padStart(2, '0') + '00',
    points: [{ location: spot, speedKt, direction: index === 4 ? 20 : 200 }],
  }));
  const strip = currentTimeStrip(spot, predictions);
  const shortDetail = currentTimeStrip(spot, predictions.slice(0, 3));
  assert.equal(shortDetail.at(-1).isSlack, false);
  assert.deepEqual(strip.slice(2, 4).map(row => [row.time, row.point.speedKt, row.isSlack]), [
    ['202611261100', 0.04, false],
    ['202611261200', 0, true],
  ]);
  const marks = currentMapMarks(spot, predictions);
  assert.equal(marks.some(mark => mark.hour === 11 && mark.isSlack), false);
  assert.equal(marks.find(mark => mark.hour === 12)?.isSlack, true);
  const countdown = nextCurrentCountdown(spot, predictions, Date.parse('2026-11-26T09:00:00+09:00'));
  assert.equal(countdown.event.date, Date.parse('2026-11-26T12:00:00+09:00'));
  assert.equal(countdown.text, '次の潮止まりまで 3時間');

  const app = swiftSource('TideCurrent', 'TideCurrentApp');
  assert.match(app, /private struct CurrentSection[\s\S]*?MSILCurrent\.timeStrip[\s\S]*?if row\.isSlack \{/);
  assert.match(app, /if isToday \{ return visibleCurrent \}/);
  assert.match(app, /let slack = row\?\.isSlack == true/);
  assert.match(app, /let knots = currentSpeedText\(point\.speedKt\)/);
  assert.match(app, /if knots > 0 && knots < 0\.01 \{ return "<0\.01" \}/);
  assert.match(app, /knots\.formatted\(\.number\.precision\(\.fractionLength\(2\)\)/);
  const map = swiftSource('TideDomain', 'CurrentMapDay');
  assert.match(map, /MSILCurrent\.timeStrip[\s\S]*?isSlack: reading\.isSlack/);
  const home = swiftSource('TideDomain', 'PaidPredictions');
  assert.match(home, /MSILCurrent\.timeStrip[\s\S]*?slack: row\.isSlack/);
});

function hourlySeries() {
  // 09:00 steady -> 11:00 slack (min speed) -> 12:00 turn (direction flips 180 deg) -> 14:00 steady
  const entries = [
    ['202611260900', 0, 1.4],
    ['202611261000', 0, 0.8],
    ['202611261100', 0, 0.1],
    ['202611261200', 180, 0.7],
    ['202611261300', 180, 1.3],
    ['202611261400', 180, 1.0],
  ];
  return entries.map(([time, direction, speedKt]) => ({
    time,
    points: [{ location: { latitude: spot.latitude, longitude: spot.longitude }, direction, speedKt }],
  }));
}

test('countdown pure function handles before first event, between events, exact event time, and out-of-range', () => {
  const predictions = hourlySeries();
  const slackAt1100 = Date.parse('2026-11-26T11:00:00+09:00');
  const turnAt1200 = Date.parse('2026-11-26T12:00:00+09:00');

  // 1. Before the first event (09:48 -> 11:00 slack = 1時間12分)
  const beforeFirst = nextCurrentCountdown(spot, predictions, Date.parse('2026-11-26T09:48:00+09:00'));
  assert.equal(beforeFirst.kind, 'slack');
  assert.equal(beforeFirst.remainingMinutes, 72);
  assert.equal(beforeFirst.text, '次の潮止まりまで 1時間12分');
  assert.equal(beforeFirst.event.date, slackAt1100);

  // 2. Between events (11:15 -> 12:00 turn = 45分)
  const between = nextCurrentCountdown(spot, predictions, Date.parse('2026-11-26T11:15:00+09:00'));
  assert.equal(between.kind, 'turn');
  assert.equal(between.remainingMinutes, 45);
  assert.equal(between.text, '次の転流まで 45分');
  assert.equal(between.event.date, turnAt1200);

  // 3. Exactly at an event (11:00 -> advances to 12:00 turn = 1時間; 12:00 -> null)
  const atFirst = nextCurrentCountdown(spot, predictions, slackAt1100);
  assert.equal(atFirst.kind, 'turn');
  assert.equal(atFirst.remainingMinutes, 60);
  assert.equal(atFirst.text, '次の転流まで 1時間');
  assert.equal(nextCurrentCountdown(spot, predictions, turnAt1200), null);

  // 4. No further event in range (after last event, at/after limit, empty, single prediction)
  assert.equal(nextCurrentCountdown(spot, predictions, Date.parse('2026-11-26T13:30:00+09:00')), null);
  assert.equal(nextCurrentCountdown(spot, predictions, Date.parse('2026-11-26T09:48:00+09:00'), slackAt1100), null);
  assert.equal(nextCurrentCountdown(spot, [], Date.parse('2026-11-26T09:00:00+09:00')), null);
  assert.equal(nextCurrentCountdown(spot, [predictions[0]], Date.parse('2026-11-26T08:00:00+09:00')), null);

  // Formatting checks including sub-minute ceil and Swift domain parity
  assert.equal(countdownText('turn', 72), '次の転流まで 1時間12分');
  assert.equal(
    nextCurrentCountdown(spot, predictions, Date.parse('2026-11-26T10:59:30+09:00')).text,
    '次の潮止まりまで 1分',
  );
  const predictionsSwift = swiftSource('TideDomain', 'PaidPredictions');
  assert.match(predictionsSwift, /static func countdownText\(/);
  assert.match(predictionsSwift, /static func nextCurrentCountdown\(/);
  assert.match(predictionsSwift, /"次の\\\(kind\.label\)まで \\\(duration\)"/);
});

test('spot screen puts the tide countdown first and fits the whole tide curve above the hourly detail', () => {
  const app = swiftSource('TideCurrent', 'TideCurrentApp');
  const spotBranch = app.match(/\} else if let spot \{([\s\S]+?)\n\s+\} else \{/)?.[1];
  assert.ok(spotBranch, 'Spot screen branch must exist');

  const countdownPos = spotBranch.indexOf('countdownCard()');
  const headerPos = spotBranch.indexOf('homeHeader(for: spot)');
  const chartPos = spotBranch.indexOf('TideDayChart(');
  const unifiedPos = spotBranch.indexOf('UnifiedTideCurrentSection(');
  const currentPos = spotBranch.indexOf('CurrentSection(');
  assert.ok(countdownPos >= 0 && countdownPos < headerPos, 'Countdown must appear before the spot header');
  assert.ok(headerPos < chartPos && chartPos < unifiedPos && unifiedPos < currentPos);
  assert.doesNotMatch(spotBranch, /tideSections\?\.summary/);
  const countdown = app.match(/private func countdownCard\(\)[\s\S]+?\n    \}/)[0];
  assert.match(countdown, /activeTideTable[\s\S]+?nextTideCountdown\(followingDay: followingTideTable, nowMinute: activeTideMinute\)[\s\S]+?Text\(countdown\)/);
  assert.doesNotMatch(countdown, /supportedCurrentArea|UnsupportedCurrentNotice/);
  const table = swiftSource('TideDomain', 'TideTable');
  assert.match(table, /func nextTideCountdown[\s\S]+?1440 \+ event\.minute - nowMinute/);

  // Updates every minute and stops when the screen is gone or inactive.
  assert.match(app, /private var updatesCountdown: Bool \{ !ScreenshotDemo\.enabled && isScreenVisible && scenePhase == \.active \}/);
  assert.match(app, /\.onAppear \{[\s\S]*?isScreenVisible = true/);
  assert.match(app, /\.onDisappear \{[\s\S]*?isScreenVisible = false/);
  assert.match(app, /\.task\(id: updatesCountdown\) \{[\s\S]*?Task\.sleep\(for: \.seconds\(delay\)\)/);

  const unified = app.match(/private struct UnifiedTideCurrentSection: View \{[\s\S]+?\n\}/)[0];
  assert.match(unified, /Section \{\s*DisclosureGroup\("1時間ごとの潮位・潮流"(?:, isExpanded: \$expanded)?\) \{[\s\S]+?ScrollView\(\.horizontal[\s\S]+?hourlyStrip/);
  assert.doesNotMatch(unified, /Chart|tideCurve/);
  const chart = app.match(/private struct TideDayChart: View \{[\s\S]+?\n\}/)[0];
  assert.match(chart, /\.frame\(height: min\(chartHeight - 32, 288\)\)/);
  assert.doesNotMatch(unified, /MSILPredictionCredit|Link\(source\.text/);
  assert.match(app, /Label\("設定"[\s\S]+?DisclosureGroup\("予測データの出典"\)[\s\S]+?MSILPredictionCredit\(\)/);
  assert.doesNotMatch(app, /jmaTideCredit/);
  assert.equal((app.match(/DisclosureGroup\("予測データの出典"\)/g) ?? []).length, 1);
  assert.match(chart, /\.chartXScale\(domain: 0\.\.\.24, range: \.plotDimension\(padding: 0\)\)/);
  assert.match(chart, /AxisMarks\(values: \[0\.0, 6, 12, 18, 24\]\)[\s\S]+?Text\("\\\(Int\(hour\)\)時"\)/);
  assert.match(chart, /ForEach\(events, id: \\\.minute\)[\s\S]+?PointMark\([\s\S]+?Text\("\\\(kind\) \\\(clock\(event\.minute\)\) \\\(Int\(event\.heightCm\.rounded\(\)\)\)cm"\)/);
  assert.match(chart, /RuleMark\(x: \.value\("現在", nowHour\)\)/);
  assert.match(unified, /ForEach\(0\.\.<24, id: \\\.self\) \{ hour in[\s\S]+?currentDirectionIcon\(row\.point\)[\s\S]+?Text\(row\.map \{ "\\\(currentSpeedText\(\$0\.point\.speedKt\)\)kt" \} \?\? "—"\)[\s\S]+?Text\(height\.map \{ "\\\(Int\(\$0\.rounded\(\)\)\) \\\(tideTrend \?\? ""\)" \} \?\? "—"\)/);

  // The chart uses published wind readings for the selected day.
  assert.match(chart, /guard isPro, let windBatch, !windBatch\.isSample else \{ return \[\] \}[\s\S]+?windBatch\.wind\(for: table\.day, hour: hour\)/);
  assert.match(chart, /let winds = windSnapshots[\s\S]+?Text\("風速（m\/s）"\)[\s\S]+?ForEach\(winds\.indices, id: \\\.self\) \{ index in\s*let snapshot = winds\[index\]\s*let speed = String\(format: "%\.1f", snapshot\.wind\.speedMs\)\s*VStack\(spacing: 1\) \{\s*Text\("\\\(snapshot\.hour\)時"\)\s*Text\(speed\)/);
  assert.doesNotMatch(app, /波高|水温/);
});

test('tide countdown labels high and low tides and rolls over to the next calendar day', () => {
  const table = {
    day: '2026-11-30',
    events: [{ minute: 630, kind: 'high' }, { minute: 720, kind: 'low' }],
  };
  const followingDay = { day: '2026-12-01', events: [{ minute: 5, kind: 'high' }] };
  assert.equal(nextTideCountdown(table, followingDay, 540), '次の満潮 10:30（あと1時間30分）');
  assert.equal(nextTideCountdown(table, followingDay, 710), '次の干潮 12:00（あと10分）');
  assert.equal(nextTideCountdown(table, followingDay, 1430), '次の満潮 明日 00:05（あと15分）');
  assert.equal(nextTideCountdown(table, { ...followingDay, day: '2026-12-02' }, 1430), null);
  assert.equal(nextTideCountdown(table, null, 720), null);
  assert.equal(nextTideCountdown(table, followingDay, -1), null);
});

test('widget timeline uses the same countdown function and text format as the app', () => {
  const predictionsSwift = swiftSource('TideDomain', 'PaidPredictions');
  const widgetSwift = swiftSource('TideWidget', 'TideWidget');

  assert.match(predictionsSwift, /public func nextCountdown\(at date: Date\) -> CurrentCountdown\?[\s\S]+?PaidPredictions\.nextCurrentCountdown\(/);
  assert.match(predictionsSwift, /public func timeline\(from now: Date, minuteUpdates: Int = 60\) -> \[Date\]/);
  assert.match(widgetSwift, /let countdown = data\.nextCountdown\(at: entry\.date\)/);
  assert.match(widgetSwift, /Text\(countdown\.text\)/);
  assert.match(widgetSwift, /\.atEnd/);

  const now = Date.parse('2026-11-26T09:48:00+09:00');
  const slack = Date.parse('2026-11-26T11:00:00+09:00');
  const turn = Date.parse('2026-11-26T12:00:00+09:00');
  const expires = Date.parse('2026-11-26T15:00:00+09:00');
  const events = [
    { date: slack, turn: false, slack: true },
    { date: turn, turn: true, slack: true },
  ];
  const timeline = widgetCountdownTimeline({ expires, tables: [], events }, now, 10);
  assert.equal(timeline[0].countdown.text, nextCurrentCountdownFromEvents(events, now, expires).text);
  assert.equal(timeline[0].countdown.text, '次の潮止まりまで 1時間12分');
  assert.equal(timeline[1].date, Date.parse('2026-11-26T09:49:00+09:00'));
  assert.equal(timeline[1].countdown.text, '次の潮止まりまで 1時間11分');
  assert.equal(timeline.find(entry => entry.date === slack).countdown.text, '次の転流まで 1時間');
  assert.equal(timeline.find(entry => entry.date === turn).countdown, null);
});

test('first run without a saved spot shows the spot picker and no empty chart', () => {
  const app = swiftSource('TideCurrent', 'TideCurrentApp');
  const updates = swiftSource('TideCurrent', 'PaidUpdates');

  // No fallback to spots.first outside ScreenshotDemo.
  const spotGetter = app.match(/private var spot: MSILTide\.Spot\? \{([\s\S]+?)\n    \}/)?.[1];
  assert.ok(spotGetter);
  assert.match(spotGetter, /if ScreenshotDemo\.enabled \{[\s\S]+?\?\? spots\.first[\s\S]+?\}\s*return spots\.first \{ \$0\.id == spotID \}/);
  assert.doesNotMatch(updates, /selectedSpot:[\s\S]+?\?\? spots\.first/);

  // Unselected branch renders spot picker directly without charts.
  const firstRunBranch = app.match(/\} else \{\s*(Section \{[\s\S]+?FishingSpotSections\([\s\S]+?\n\s+\})\n\s+\}/)?.[1];
  assert.ok(firstRunBranch, 'First-run branch when spot == nil must exist');
  assert.match(firstRunBranch, /Text\("釣り場を選んでください"\)/);
  assert.match(firstRunBranch, /FishingSpotSections\(/);
  assert.doesNotMatch(firstRunBranch, /UnifiedTideCurrentSection|CurrentSection|Chart|tideSections/);
});

test('docs/benchmark.md documents the 4 points with file:line and omits competitor names', () => {
  const benchmark = readFileSync(new URL('../docs/benchmark.md', import.meta.url), 'utf8');
  for (const label of ['Countdown', 'One screen', 'Hourly strip', 'First run']) {
    assert.ok(benchmark.includes(label), `Missing ${label} in docs/benchmark.md`);
  }
  assert.ok((benchmark.match(/[A-Za-z0-9_./-]+\.(?:swift|mjs):\d+/g) ?? []).length >= 4);
  assert.doesNotMatch(benchmark, /タイドグラフ|アングラーズ|魚スイッチ|釣り天気|TideGraph|ANGLERS/i);
});

test('current headline selects the current hour from a 24-slot day series rather than midnight', () => {
  const predictions = currentMapHourlyTimes('2026-11-26').map((time, hour) => ({
    time,
    points: [{ location: { latitude: spot.latitude, longitude: spot.longitude }, direction: hour >= 12 ? 180 : 0, speedKt: hour / 10 }],
  }));
  const rows = currentTimeStrip(spot, predictions);

  assert.equal(currentHourSlot(Date.parse('2026-11-26T14:20:00+09:00')), '202611261400');
  const afternoon = currentHeadlineRow(rows, Date.parse('2026-11-26T14:20:00+09:00'));
  assert.equal(afternoon.time, '202611261400');
  assert.equal(afternoon.point.speedKt, 1.4);
  assert.equal(currentHeadlineRow(rows, Date.parse('2026-11-26T00:05:00+09:00')).time, '202611260000');
  assert.equal(currentHeadlineRow(rows, Date.parse('2026-11-26T23:45:00+09:00')).time, '202611262300');
  assert.equal(currentHeadlineRow(rows, Date.parse('2026-11-27T01:00:00+09:00')).time, '202611262300');
  assert.equal(currentHeadlineRow([], Date.parse('2026-11-26T14:20:00+09:00')), null);
});

test('CurrentSection uses the current-hour now batch and avoids duplicate tide notices or charts', () => {
  const app = swiftSource('TideCurrent', 'TideCurrentApp');
  const predictionsSwift = swiftSource('TideDomain', 'PaidPredictions');

  assert.match(predictionsSwift, /static func currentHourSlot\(/);
  assert.match(predictionsSwift, /static func currentHeadlineReading\(/);
  assert.match(app, /CurrentSection\(batch: visibleNowCurrent,/);
  assert.doesNotMatch(app, /nowBatch = \.init\(predictions: Array\(all\.dropFirst\(ScreenshotDemo\.hour\)\.prefix\(3\)\), isSample: true\)/);
  assert.match(app, /let result = try await client\.current[\s\S]+?nowBatch = result\s+batch = result/);
  assert.match(app, /let fullDay = try await client\.hourly\(in: area, day: day\)\s*guard !Task\.isCancelled, id == requestID else \{ return \}\s*batch = fullDay/);

  const currentSection = app.match(/private struct CurrentSection: View \{([\s\S]+?)\n\}/)?.[1];
  assert.ok(currentSection);
  assert.doesNotMatch(currentSection, /let current = rows\.first\b/);
  assert.match(currentSection, /let current = PaidPredictions\.currentHeadlineReading\(in: rows, at: now\)/);

  const unifiedSection = app.match(/private struct UnifiedTideCurrentSection: View \{([\s\S]+?)\n\}/)?.[1];
  assert.ok(unifiedSection);
  assert.doesNotMatch(unifiedSection, /PredictionNotice\(/);
  assert.match(app, /includeHourlyGraph: false/);
  assert.match(app, /if includeHourlyGraph \{\s*tideGraph\s*\}/);
});

test('screenshot capture finds the current disclosure after taking the unscrolled home shot', () => {
  const app = swiftSource('TideCurrent', 'TideCurrentApp');
  const uiTest = readFileSync(
    new URL('../Tests/TideCurrentScreenshots/ScreenshotTests.swift', import.meta.url), 'utf8',
  );

  const label = app.match(/\} label: \{\s*VStack[^\n]*\n\s*Text\("潮流"\)[^\n]*\n[\s\S]*?\n {16}\}/)?.[0];
  assert.ok(label, 'Expected the current disclosure label');
  assert.match(label, /\.accessibilityElement\(children: \.combine\)\s*\.accessibilityIdentifier\("current-detail"\)/);

  const captureScreens = uiTest.indexOf('private func captureScreens(appearance: String) {');
  assert.ok(captureScreens >= 0);
  const homeCapture = uiTest.indexOf('capture("home", appearance: appearance)', captureScreens);
  assert.ok(homeCapture > captureScreens);
  const beforeHome = uiTest.slice(captureScreens, homeCapture);
  assert.match(beforeHome, /let saveSpot = app\.buttons\["釣り場を保存"\]/);
  assert.match(beforeHome, /expectExists\(saveSpot, in: app,/);
  assert.doesNotMatch(beforeHome, /\btap\(|swipeUp/);
  assert.match(beforeHome, /element\("current-detail", in: app\)/);
  assert.match(uiTest.slice(homeCapture), /tap\(current, in: app\)/);
  assert.match(uiTest, /reveal\(element\("current-reading", in: app\)\) \{ app\.swipeUp/);
  assert.match(uiTest, /reveal\(current\) \{ app\.swipeDown/);
  assert.match(uiTest, /reveal\(element\) \{ app\.swipeUp[^\n]+\n\s*element\.tap\(\)/);
  assert.match(uiTest, /for _ in 0\.\.<4 \{\s*if element\.isHittable \{ return \}\s*scroll\(\)\s*\}[\s\S]*?if !element\.isHittable \{ fail\("Missing control/);
  assert.doesNotMatch(uiTest, /"-tideSpotID"|"-favoriteFishingSpots"/);
});

test('tide chart and hourly strip identify turn markers and both wind rows', () => {
  const app = swiftSource('TideCurrent', 'TideCurrentApp');
  assert.match(app, /if let nextTurn \{\s*HStack\(spacing: 4\) \{\s*Image\(systemName: "diamond.fill"\)\s*\.foregroundStyle\(Color\.orange\)\s*\.accessibilityHidden\(true\)/);
  assert.match(app, /"chart-slack-legend"\)[\s\S]+?if !winds\.isEmpty \{[\s\S]+?"chart-wind-change"\)[\s\S]+?\.padding\(\.top, nextTurn == nil \? 0 : 4\)/);
  assert.match(app, /HStack\(alignment: \.top, spacing: 6\) \{\s*hourlyRowLabels\s*ScrollViewReader \{ proxy in\s*ScrollView\(\.horizontal\) \{\s*hourlyStrip/);
  assert.match(app, /Text\("風向（来る方角）\\n矢印は進む先"\)[\s\S]+?\.frame\(height: windDirectionHeight\)[\s\S]+?\.accessibilityIdentifier\("hourly-wind-direction-label"\)/);
  assert.match(app, /Text\("風速（m\/s）"\)\s*\.frame\(height: textRowHeight\)\s*\.accessibilityIdentifier\("hourly-wind-speed-label"\)/);
});

test('home shows the current card’s prediction and the next turn in the initial viewport', () => {
  const app = swiftSource('TideCurrent', 'TideCurrentApp');
  const predictions = swiftSource('TideDomain', 'PaidPredictions');
  const uiTest = readFileSync(
    new URL('../Tests/TideCurrentScreenshots/ScreenshotTests.swift', import.meta.url), 'utf8',
  );
  const beforeHome = uiTest.slice(0, uiTest.indexOf('capture("home", appearance: appearance)'));
  assert.match(app, /func homeCurrentLine[\s\S]+?guard isToday, supportedCurrentArea != nil[\s\S]+?currentRows\(for: spot, batch: visibleNowCurrent\)[\s\S]+?rows\.first\(where: \{ \$0\.time == slot \}\)[\s\S]+?HomeCurrentLine\(point: current\.point, nextSlack: nextSlack\)/);
  const homeLine = app.match(/private struct HomeCurrentLine: View \{[\s\S]+?\n\}/)[0];
  assert.match(homeLine, /東京湾基準点の潮流 \\\(currentArrowLabel\(point\)\)[\s\S]+?次の潮止まり [\s\S]+?VStack\(alignment: \.leading,[^\n]+\{\s*Text\(reading\)\s*if let slack \{\s*Text\(slack\.replacingOccurrences[^\n]+[\s\S]+?\.fixedSize\(horizontal: false, vertical: true\)/);
  assert.doesNotMatch(homeLine, /latitude|longitude|coordinates/);
  assert.match(app, /let nextSlack = events\.filter \{ \$0\.slack && \$0\.date > now \}\.map\(\\\.date\)\.min\(\)/);
  assert.match(app, /func currentArrowLabel[\s\S]+?return "\\\(directions\[index\]\)へ \\\(speed\) ノット"/);
  assert.match(app, /"current-tide-level"\)\s*\}\s*if let currentLine \{\s*currentLine\s*\}\s*chart\(/);
  assert.match(app, /let nextTurn = isToday \? PaidPredictions\.nextTurnToday\(in: currentRows, day: table\.day,\s*after: referenceMinute\) : nil[\s\S]+?if let nextTurn \{[\s\S]+?Text\("次の転流 \\\(displayHourMinute\(nextTurn\.time\)\)"\)/);
  assert.match(predictions, /func nextTurnToday[\s\S]+?\.filter \{ \$0\.isTurn && \$0\.time\.hasPrefix\(prefix\) && \$0\.time > cutoff \}\s*\.min \{ \$0\.time < \$1\.time \}/);
  assert.match(beforeHome, /element\("home-current-line", in: app\)[\s\S]+?viewport\.contains\(homeCurrent\.frame\)/);
  assert.match(beforeHome, /turnLegend\.label\.range[\s\S]+?次の転流/);
});

test('normal home tide and time-of-day highlights use the emphasis color, with red reserved for warnings', () => {
  const app = swiftSource('TideCurrent', 'TideCurrentApp');
  const catchEntry = swiftSource('TideCurrent', 'CatchEntryView');
  assert.match(app, /Text\(displayText\)\s*\.font\([^\n]+\)\s*\.foregroundStyle\(TideCardColors\.blueText\)[\s\S]+?"current-tide-level"/);
  assert.doesNotMatch(app, /\.red\b/);
  assert.equal([...catchEntry.matchAll(/\.red\b/g)].length, 1);
  assert.match(catchEntry, /if showsSizeMessage \{\s*Text\("サイズを入力してください"\)\s*\.font\(\.footnote\)\s*\.foregroundStyle\(\.red\)/);
});

test('home tide and map time legend text reach 4.5:1 in both appearances', t => {
  const app = swiftSource('TideCurrent', 'TideCurrentApp');
  const map = swiftSource('TideCurrent', 'CurrentMapScreen');
  const palette = app.match(/enum TideCardColors \{[\s\S]+?\n\}/)?.[0];
  assert.ok(palette, 'Expected the rendered tide card palette');
  assert.match(app, /Text\(displayText\)[\s\S]+?\.foregroundStyle\(TideCardColors\.blueText\)/);
  assert.match(app, /Text\(slack\.replacingOccurrences[^\n]+\s*\.foregroundStyle\(TideCardColors\.grayText\)/);
  assert.match(app, /\.foregroundStyle\(isNow \? TideCardColors\.blueText : \.secondary\)/);
  assert.match(app, /\.background\(isNow \? TideCardColors\.selectedHour : Color\.clear,/);
  assert.match(app, /TideDayChart\([\s\S]+?\)\s*\.listRowBackground\(TideCardColors\.card\)/);
  assert.match(app, /let kind = event\.kind == \.high \? "満潮" : "干潮"[\s\S]+?\.foregroundStyle\(event\.kind == \.high \? TideCardColors\.blueText : Color\.teal\)/);
  assert.match(app, /struct MSILPredictionCredit[\s\S]+?Text\("航海には使用しないでください。"\)[\s\S]+?\.foregroundStyle\(TideCardColors\.grayText\)/);
  assert.match(map, /let captionBackground = Color\(uiColor: \.systemBackground\)/);
  assert.match(map, /private var timeBarLegend:[\s\S]+?Text\("潮止まり"\)[\s\S]+?Text\("転流"\)[\s\S]+?\.foregroundStyle\(TideCardColors\.grayText\)/);
  assert.match(app, /else if let currentLine \{\s*currentLine\s*\.listRowBackground\(TideCardColors\.card\)/);
  assert.match(app, /"hourly-wind-pro-offer"[\s\S]+?\.listRowBackground\(TideCardColors\.card\)/);

  const luminance = rgb => {
    const channels = [16, 8, 0].map(shift => ((rgb >> shift) & 255) / 255);
    const [red, green, blue] = channels.map(channel =>
      channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4,
    );
    return 0.2126 * red + 0.7152 * green + 0.0722 * blue;
  };
  const tokens = Object.fromEntries(['card', 'blueText', 'grayText', 'selectedHour'].map(name => {
    const match = palette.match(new RegExp(`static let ${name} = adaptive\\(light: (0x[\\da-f]{6}), dark: (0x[\\da-f]{6})\\)`, 'i'));
    assert.ok(match, `Missing light and dark colors for ${name}`);
    return [name, { light: luminance(Number(match[1])), dark: luminance(Number(match[2])) }];
  }));
  // The slider is in the scroll view below MapKit, on UIKit's system background.
  tokens.mapBackground = { light: luminance(0xFFFFFF), dark: luminance(0x000000) };
  tokens.elevatedMapBackground = { light: luminance(0xFFFFFF), dark: luminance(0x1C1C1E) };
  for (const appearance of ['light', 'dark']) {
    for (const [label, foreground, background] of [
      ['current tide', 'blueText', 'card'],
      ['high tide', 'blueText', 'card'],
      ['slack', 'grayText', 'card'],
      ['selected hour on card', 'blueText', 'card'],
      ['selected hour on highlight', 'blueText', 'selectedHour'],
      ['map time legend and disclaimer', 'grayText', 'mapBackground'],
      ['map time legend and disclaimer (elevated)', 'grayText', 'elevatedMapBackground'],
    ]) {
      const text = tokens[foreground][appearance];
      const surface = tokens[background][appearance];
      const ratio = (Math.max(text, surface) + 0.05) / (Math.min(text, surface) + 0.05);
      const measurement = `${appearance} ${label}: ${ratio.toFixed(2)}:1`;
      t.diagnostic(measurement);
      assert.ok(ratio >= 4.5, `${measurement} must reach 4.5:1`);
    }
  }
});

test('hourly flow arrows describe the outgoing direction and tide trends use words', () => {
  const app = swiftSource('TideCurrent', 'TideCurrentApp');
  const hourly = app.match(/private struct UnifiedTideCurrentSection: View \{[\s\S]+?\n\}/)[0];
  assert.match(hourly, /潮流の向き\\n（流れる先）/);
  assert.match(hourly, /風向（来る方角）\\n矢印は進む先/);
  assert.doesNotMatch(hourly, /矢印＝流れていく向き/);
  assert.doesNotMatch(hourly, /[↗↘]/);
  assert.match(hourly, /CatchConditions\.tideState\(in: \$0, day: day, minute: hour \* 60\)\s*\}\.map \{ \$0\.trend == \.rising \? "上げ" : "下げ" \}/);
  assert.match(hourly, /Text\(height\.map \{ "[^"]*\\\(tideTrend \?\? ""\)/);
});

test('map time controls and the selected reference reading sit together beside either map', () => {
  const map = swiftSource('TideCurrent', 'CurrentMapScreen');
  assert.match(map, /let showsHourControlsOnMap = hasMap && !dynamicTypeSize\.isAccessibilitySize/);
  assert.match(map, /if let hourMarks, !showsHourControlsOnMap \{ hourControls\(marks: hourMarks\) \}\s*if hasMap && dynamicTypeSize\.isAccessibilitySize \{ speedLegend \}/);
  assert.match(map, /let prediction = current\?\.batch\?\.predictions\.first \{ \$0\.time == slot \}\s*let reference = prediction\.flatMap/);
  assert.match(map, /mapReading\(prediction, reference: reference, overlayMarks: showsHourControlsOnMap \? hourMarks : nil\)\s*timeControls\(hourMarks: hourMarks, reference: reference\)/);
  assert.match(map, /AnyLayout\(VStackLayout\(alignment: \.leading, spacing: Self\.mapSectionSpacing\)\)\s*: AnyLayout\(HStackLayout\(alignment: \.center, spacing: Self\.mapSectionSpacing\)\)/);
  assert.match(map, /controlsLayout \{\s*if plan == \.pro \{\s*selectedTimeReading\(spot: fishingSpot, reference: reference\)[\s\S]+?\}\s*if let hourMarks \{\s*CurrentHourSlider\(hour: \$hour, marks: hourMarks, captionColor: captionColor\)/);
  assert.match(map, /if let spot \{ spotTideReading\(for: spot\) \}\s*if let reference \{\s*let current = currentArrowLabel\(reference\)[\s\S]+?\.accessibilityIdentifier\("map-selected-current"\)/);
  assert.match(map, /\.overlay\(alignment: \.topLeading\) \{\s*VStack\(alignment: \.leading, spacing: 2\) \{\s*if let overlayMarks \{\s*hourControls\(marks: overlayMarks\)/);
  assert.match(map, /DatePicker\("予測日", selection: \$date, displayedComponents: \.date\)[\s\S]+?\.accessibilityIdentifier\("map-date"\)/);
  assert.match(map, /Text\("\\\(time\) 日本時間"\)\s*\.font\(\.headline\.monospacedDigit\(\)\)\s*\.accessibilityIdentifier\("map-hour"\)/);
  assert.match(map, /referenceReading: reference\.map \{ "\\\(area\?\.name \?\? "潮流"\)基準点 \\\(currentArrowLabel\(\$0\)\)" \}/);
  assert.match(map, /landmarkLabel\(fishingSpot\.name, landmark: \.fishingSpot,/);
  const outline = swiftSource('TideCurrent', 'DemoBayMap');
  assert.match(outline, /case \.fishingSpot: "mappin\.circle\.fill"\s*case \.reference: "scope"/);
  assert.match(map, /let label = Text\(name\)[\s\S]*?CurrentMapPin\(title: name, landmark: landmark\)/);
  assert.match(map, /if let reference, let labelBounds \{\s*CurrentMapPin\(title: title, landmark: \.reference\)/);
  assert.match(outline, /if let currentReference \{[\s\S]+?landmark: \.reference/);
  for (const source of [map, outline]) {
    assert.match(source, /if let fishingSpot \{[\s\S]+?landmark: \.fishingSpot/);
    assert.doesNotMatch(source, /currentReference != fishingSpot\?\.location/);
  }
  assert.match(map, /let above = CurrentMapLandmark\.reference\.anchor\(fishingSpot: fishingSpot, reference: currentReference\) == \.bottom/);
  assert.match(map, /anchor: CurrentMapLandmark\.fishingSpot\.anchor\(fishingSpot: fishingSpot, reference: currentReference\)/);
  assert.match(outline, /landmark\.anchor\(fishingSpot: fishingSpot, reference: currentReference\)/);
  assert.match(outline, /fishingSpot\.location\.latitude < reference\.latitude[\s\S]+?self == northMarker \? \.bottom : \.top/);
});

test('current map skips projected arrow frames that would touch the full reference label', () => {
  const map = swiftSource('TideCurrent', 'CurrentMapScreen');
  const pins = swiftSource('TideCurrent', 'DemoBayMap');
  // Tie the Windows geometry fixture to the CGRect construction and render path in Swift.
  assert.match(map, /^import CoreGraphics$/m);
  assert.match(map, /static func referenceLabel\(at pin: CGPoint, above: Bool, width: CGFloat\) -> CGRect \{\s*let labelWidth = min\(220, max\(0, width - 12\)\)\s*let x = min\(max\(6, pin\.x - labelWidth \/ 2\), width - labelWidth - 6\)\s*let offset = CurrentMapPin\.size \+ 2\s*let y = above \? pin\.y - offset - labelHeight : pin\.y \+ offset\s*return CGRect\(x: x, y: y, width: labelWidth, height: labelHeight\)/);
  assert.match(map, /static func showsArrow\(at center: CGPoint, in viewport: CGRect, avoiding label: CGRect\?\) -> Bool \{\s*let glyph = CGRect\(x: center\.x - arrowSize \/ 2, y: center\.y - arrowSize \/ 2,\s*width: arrowSize, height: arrowSize\)\s*return viewport\.intersects\(glyph\) && !\(label\?\.intersects\(glyph\) \?\? false\)/);
  assert.match(map, /let reference = currentReference\.flatMap \{ proxy\.convert\(mapCoordinate\(\$0\), to: \.local\) \}/);
  assert.match(map, /let labelBounds = reference\.map \{ CurrentMapSymbolLayout\.referenceLabel\(at: \$0, above: above, width: size\.width\) \}/);
  assert.match(map, /let center = proxy\.convert\(mapCoordinate\(point\.location\), to: \.local\),\s*CurrentMapSymbolLayout\.showsArrow\(at: center, in: viewport, avoiding: labelBounds\) \{\s*mapArrow\(point\)\.position\(center\)/);
  assert.match(map, /mapArrow\(point\)\.position\(center\)[\s\S]+?if let reference, let labelBounds \{[\s\S]+?\.frame\(width: labelBounds\.width, height: labelBounds\.height\)[\s\S]+?\.position\(x: labelBounds\.midX, y: labelBounds\.midY\)/);
  assert.match(map, /\.rotationEffect\([^\n]+\)\s*\.frame\(width: CurrentMapSymbolLayout\.arrowSize, height: CurrentMapSymbolLayout\.arrowSize\)\s*\.clipped\(\)/);
  assert.match(map, /private func mapSymbols\(using proxy: MapProxy, size: CGSize\) -> some View \{[\s\S]+?return ZStack/);
  assert.match(map, /MapReader \{ proxy in[\s\S]+?\.onMapCameraChange\(frequency: \.continuous\) \{ _ in updateProjection\(using: proxy\) \}/);
  assert.match(map, /projection = \(proxy, \(projection\?\.revision \?\? 0\) &\+ 1\)/);

  const arrowSize = Number(/static let arrowSize: CGFloat = (\d+)/.exec(map)[1]);
  const labelHeight = Number(/static let labelHeight: CGFloat = (\d+)/.exec(map)[1]);
  const pinSize = Number(/static let size: CGFloat = (\d+)/.exec(pins)[1]);
  const width = 376;
  const pin = { x: 190, y: 183 };
  const intersects = (a, b) => a.x <= b.x + b.width && a.x + a.width >= b.x
    && a.y <= b.y + b.height && a.y + a.height >= b.y;
  const viewport = { x: 0, y: 0, width, height: 440 };
  for (const above of [false, true]) {
    const labelWidth = Math.min(220, Math.max(0, width - 12));
    const label = {
      x: Math.min(Math.max(6, pin.x - labelWidth / 2), width - labelWidth - 6),
      y: above ? pin.y - pinSize - 2 - labelHeight : pin.y + pinSize + 2,
      width: labelWidth, height: labelHeight,
    };
    const centers = [
      [pin.x, label.y + 10], [label.x - 4, label.y + 10], [pin.x, label.y - 4],
      [label.x - arrowSize, label.y + 10], [pin.x, label.y - arrowSize], [-40, label.y],
    ];
    const glyphs = centers.map(([x, y]) => ({
      x: x - arrowSize / 2, y: y - arrowSize / 2, width: arrowSize, height: arrowSize,
    }));
    const rendered = glyphs.filter(glyph => intersects(viewport, glyph) && !intersects(label, glyph));
    assert.deepEqual(rendered, glyphs.slice(3, 5));
    assert.ok(rendered.every(glyph => !intersects(label, glyph)));
    assert.equal(glyphs.filter(glyph => intersects(viewport, glyph)).length, 5);
  }
});

test('map camera clears the information panel and the slider area shows the shared hourly tide', () => {
  const map = swiftSource('TideCurrent', 'CurrentMapScreen');
  const day = swiftSource('TideDomain', 'CurrentMapDay');
  const app = swiftSource('TideCurrent', 'TideCurrentApp');
  assert.match(map, /action: \{ infoPanelHeight = \$0 \}/);
  assert.match(map, /topInset: infoPanelHeight\s*\)/);
  assert.match(map, /let top = topInset \+ CurrentMapScreen\.landmarkClearance[\s\S]*?visible = CGRect\(x: side, y: top,[\s\S]*?CurrentMapDay\.fittedMapRect\(base: base, landmarks: landmarks, viewport: size, visible: visible\)/);
  assert.match(map, /let rect = fittedRect\(in: geometry\.size\)[\s\S]*?position = \.rect\(MKMapRect/);
  assert.match(map, /private func spotTideReading\(for spot: MSILTide\.Spot\)[\s\S]+?Text\("\\\(spot\.name\) \\\(text\)"\)/);
  assert.match(map, /Int\(reading\.heightCm\.rounded\(\)\)\) cm/);
  assert.match(map, /" 上げ" : " 下げ"/);
  assert.match(map, /"満潮" : "干潮"[\s\S]+?turn\.minute \/ 60, turn\.minute % 60/);
  assert.doesNotMatch(map, /DisclosureGroup\(/);
  assert.match(day, /table\.hourlyReading\(at: hour\)[\s\S]+?CatchConditions\.tideState\(in: table, day: table\.day, minute: height\.minute\)/);
  assert.match(app, /tideTable\?\.hourlyReading\(at: hour\)\?\.heightCm/);
});

test('the bay map keeps wind and MSIL attribution after the complete controls row', () => {
  const map = swiftSource('TideCurrent', 'CurrentMapScreen');
  const app = swiftSource('TideCurrent', 'TideCurrentApp');
  assert.match(map, /CurrentHourSlider\([^\n]+\) \{ isPlaying = false \}\s*\}\s*\}\s*\.fixedSize\(horizontal: false, vertical: true\)/);
  assert.match(map, /mapReading\(prediction,[^\n]+\)\s*timeControls\(hourMarks: hourMarks, reference: reference\)\s*mapFooter/);
  assert.match(map, /private var mapFooter: some View \{\s*VStack\(alignment: \.leading, spacing: 0\) \{\s*mapWindCredit\s*MSILPredictionCredit\(spacing: 0\)\s*\}\s*\.frame\(maxWidth: \.infinity, alignment: \.leading\)/);
  assert.match(map, /\.padding\(\.bottom, Self\.creditBottomPadding\)/);
  assert.match(app, /struct MSILPredictionCredit: View \{\s*var spacing: CGFloat = 4\s*var body: some View \{\s*VStack\(alignment: \.leading, spacing: spacing\)/);
});

test('map slider has intermediate ticks and keeps hour changes available at accessibility sizes', () => {
  const map = swiftSource('TideCurrent', 'CurrentMapScreen');
  assert.match(map, /private let ticks = \[6, 12, 18\]/);
  assert.match(map, /markerLabel\("潮止まり", symbol: \.slack,/);
  assert.match(map, /markerLabel\("転流", symbol: \.turn,/);
  assert.match(map, /func markerLabel\([\s\S]+?\} icon: \{\s*symbol\.icon/);
  assert.match(map, /ForEach\(slackRuns,[\s\S]+?Capsule\(\)\.fill\(Color\.blue\)[\s\S]+?\.position\(x: \(start \+ end\) \/ 2, y: 6\)/);
  assert.match(map, /ForEach\(marks\.filter\(\\\.isTurn\)\)[\s\S]+?MapTimeSymbol\.turn\.icon[^\n]+y: 38\)/);
  assert.match(map, /ForEach\(ticks, id: \\.self\) \{ tick in\s*Text\("\\\(tick\)時"\)/);
  assert.match(map, /ViewThatFits\(in: \.horizontal\) \{\s*HStack\(spacing: 6\) \{\s*forecastDatePicker[\s\S]+?VStack\(alignment: \.leading, spacing: 4\) \{\s*forecastDatePicker\s*if showsPlayback \{ playbackButtons \}/);
  assert.match(map, /VStack\(spacing: 0\) \{\s*track\s*tickLabels\s*\}\s*\.accessibilityElement\(children: \.ignore\)\s*\.accessibilityLabel\("予測時刻"\)\s*\.accessibilityIdentifier\("map-time-slider"\)/);
  assert.match(map, /hour = min\(CurrentMapDay\.hours\.upperBound, hour \+ 1\)[\s\S]+?Text\("＋1時間"\)/);
  assert.match(map, /Button \{\s*isPlaying = false\s*let now = ScreenshotDemo\.referenceTime\s*hour = PaidPredictions\.hourlyStart\(isToday: Self\.calendar\.isDate\(date, inSameDayAs: now\),\s*currentHour: Self\.calendar\.component\(\.hour, from: now\)\)\s*\} label: \{\s*Text\(isToday \? "現在" : "\\\(target\)時へ"\)[\s\S]+?\.accessibilityIdentifier\("map-reset-hour"\)/);
  assert.match(map, /\.accessibilityAdjustableAction \{ direction in\s*onEdit\(\)\s*switch direction \{\s*case \.increment: hour = min\(lastHour, hour \+ 1\)\s*case \.decrement: hour = max\(0, hour - 1\)/);
});

test('shared light and dark capture verifies the selected map time and reference before taking the image', () => {
  const uiTest = readFileSync(
    new URL('../Tests/TideCurrentScreenshots/ScreenshotTests.swift', import.meta.url), 'utf8',
  );
  const mapFlow = uiTest.slice(uiTest.indexOf('let hour = app.staticTexts["map-hour"]'),
    uiTest.indexOf('capture("map-plus-3h", appearance: appearance)'));
  assert.match(mapFlow, /XCTAssertEqual\(hour\.label, "09:00 日本時間"\)/);
  assert.match(mapFlow, /let mapViewport = mapScroll\.frame\.intersection\(app\.windows\.firstMatch\.frame\)/);
  assert.match(mapFlow, /XCTAssertGreaterThanOrEqual\(map\.frame\.height, 540,/);
  assert.match(mapFlow, /XCTAssertTrue\(mapViewport\.contains\(map\.frame\)/);
  assert.equal(mapFlow.match(/assertMapSlider\(slider, below: map, viewport: mapViewport\)/g)?.length, 2);
  assert.match(mapFlow, /assertMapLegend\(in: app, viewport: mapViewport\)/);
  const windClient = swiftSource('TideCurrent', 'WeatherKitWindClient');
  const fixtureName = /url\(forResource: "(wind-replay-[^"]+)", withExtension: "json"\)/.exec(windClient);
  assert.ok(fixtureName, 'The map wind client must load the bundled replay');
  const fixture = JSON.parse(readFileSync(new URL(`../Resources/${fixtureName[1]}.json`, import.meta.url), 'utf8'));
  const epoch = /static let now = Date\(timeIntervalSince1970: ([\d_]+)\)/
    .exec(swiftSource('TideCurrent', 'ScreenshotDemo'));
  assert.ok(epoch, 'The map must start at the screenshot fixture clock');
  const start = Number(epoch[1].replaceAll('_', '')) * 1000 + fixture.response.utc_offset_seconds * 1000;
  const target = new Date(start + 3 * 3_600_000);
  const hourly = fixture.response.hourly;
  const index = hourly.time.indexOf(target.toISOString().slice(0, 16));
  assert.ok(index >= 0, 'The replay must include the +3h slot');
  const time = target.toISOString().slice(11, 16);
  assert.ok(mapFlow.includes(`XCTAssertEqual(hour.label, "${time} 日本時間")`));
  assert.ok(mapFlow.includes(`${hourly.wind_speed_10m[index].toFixed(1)}m/s")`));
  const firstStep = new Date(start).getUTCHours() + 1;
  assert.ok(mapFlow.includes(`for selectedHour in ${firstStep}...${target.getUTCHours()} {`),
    'Assert every hour from the start of the replay through +3h');
  assert.match(mapFlow, /if selectedHour == 12 \{[\s\S]+?slider\.coordinate[\s\S]+?\.tap\(\)\s*\} else \{\s*tap\(next, in: app\)\s*\}[\s\S]+?expectExists\(updated, in: app,[^\n]+\)\s*\}/);
  assert.match(mapFlow, /XCTAssertEqual\(selectedCurrent\.label, reference\.label\)/);
  assert.match(mapFlow, /"map-selected-current", "東京湾基準点 潮止まり・0 ノット"[\s\S]+?expectExists\(slackCurrent,[^\n]+/);
  assert.match(mapFlow, /XCTAssertTrue\(reference\.label\.contains\("基準点"\)/);
  assert.match(mapFlow, /XCTAssertTrue\(reference\.label\.contains\("ノット"\)/);
  assert.match(mapFlow, /expectExists\(element\("current-map-view", in: app\), in: app,/);
  assert.match(mapFlow, /expectExists\(element\("map-spot-pin", in: app\), in: app,/);
  assert.match(mapFlow, /expectExists\(element\("map-current-arrow", in: app\), in: app,/);
});

test('both screenshot appearances open the paywall from the free map and verify the enabled purchase button', () => {
  const uiTest = readFileSync(
    new URL('../Tests/TideCurrentScreenshots/ScreenshotTests.swift', import.meta.url), 'utf8',
  );
  for (const appearance of ['Light', 'Dark']) {
    assert.match(uiTest, new RegExp(
      `func test${appearance}Screens\\(\\) \\{\\s*captureScreens\\(appearance: "${appearance.toLowerCase()}"\\)`,
    ));
  }

  const paywallFlow = uiTest.split('app.launchArguments.append("-screenshot-paywall")')[1]
    ?.replace(/^\s*\/\/[^\n]*$/gm, '');
  assert.ok(paywallFlow, 'Expected a relaunch in the free plan');
  assert.match(paywallFlow, /app\.launch\(\)\s*tap\(app\.buttons\["current-map"\], in: app\)\s*tap\(app\.buttons\["map-upgrade"\], in: app\)/);
  assert.match(paywallFlow, /tap\(app\.buttons\["map-upgrade"\], in: app\)\s*let paywall = app\.navigationBars\["有料プラン"\]\s*expectExists\(paywall, in: app,/,
    'Wait for the visible sheet before searching for an offscreen row');
  assert.match(paywallFlow, /let yearlyOption = app\.buttons\["plan-yearly"\][\s\S]+?let yearlyFrame = yearlyOption\.frame[\s\S]+?paywallViewport\.contains\(yearlyFrame\)/);
  assert.match(paywallFlow, /let monthlyOption = app\.buttons\["plan-monthly"\][\s\S]+?let monthlyFrame = monthlyOption\.frame[\s\S]+?paywallViewport\.contains\(monthlyFrame\)/);
  assert.match(paywallFlow, /let purchase = app\.buttons\["purchase-plan"\][\s\S]+?let purchaseFrame = purchase\.frame[\s\S]+?paywallViewport\.contains\(purchaseFrame\)[\s\S]+?XCTAssertTrue\(purchase\.isEnabled[\s\S]+?XCTAssertTrue\(purchase\.isHittable[\s\S]+?capture\("paywall", appearance: appearance\)/);
});

test('dark action and map caption text have at least 4.5:1 contrast on their rendered backgrounds', t => {
  const entry = swiftSource('TideCurrent', 'CatchEntryView');
  const log = swiftSource('TideCurrent', 'CatchLogView');
  const home = swiftSource('TideCurrent', 'TideCurrentApp');
  const map = swiftSource('TideCurrent', 'CurrentMapScreen');
  assert.match(log, /Label\("CSVを書き出す",[^\n]+\n\s*\.foregroundStyle\(colorScheme == \.dark \? Color\("DarkControlLabel"\) : Color\.accentColor\)/);
  assert.match(map, /colorScheme == \.dark \? Color\("DarkMapCaption"\) : \.secondary/);
  assert.match(map, /let captionBackground = Color\(uiColor: \.systemBackground\)/);
  assert.match(map, /\.background\(captionBackground\)\s*\.accessibilityIdentifier\("current-map-scroll"\)/);
  assert.match(map, /WindForecastInfo\(batch: batch, day: day, foreground: captionColor,\s*identifier: "map-wind-source"\)/);
  assert.match(home, /struct WindForecastInfo:[\s\S]+?\.font\(\.caption2\)\s*\.foregroundStyle\(foreground\)[\s\S]+?windCredit\(for: batch, day: day, foreground: foreground\)/);
  assert.match(home, /func windCredit\([^\n]+foreground: Color[^\n]+\{[\s\S]+?\.font\(\.caption2\)\s*\.foregroundStyle\(foreground\)/);
  assert.match(map, /CurrentHourSlider\(hour: \$hour, marks: hourMarks, captionColor: captionColor\)/);
  assert.match(map, /private var tickLabels:[\s\S]+?\.font\(\.caption\.monospacedDigit\(\)\)\s*\.foregroundStyle\(captionColor\)/);
  for (const label of [/Text\(spot\.name\)/, /Text\(window\.headline\(isToday: isToday\)\)/]) {
    assert.match(home, new RegExp(label.source + String.raw`\s*(?:\.[^\n]+\s*)*?\.foregroundStyle\(colorScheme == \.dark \? Color\("DarkControlLabel"\) : Color\.accentColor\)`));
  }
  assert.match(entry, /Picker\("魚種",[\s\S]+?\.pickerStyle\(\.menu\)\s*\.tint\(colorScheme == \.dark \? Color\("DarkControlLabel"\) : nil\)/);
  assert.match(entry, /Text\(photo == nil \? "写真を選ぶ" : "写真を変更"\)[^\n]+\s*\.foregroundStyle\(colorScheme == \.dark \? Color\("DarkControlLabel"\) : Color\.accentColor\)/);
  const sizes = /\bsizePresets = \[([0-9, ]+)\]/.exec(entry);
  assert.ok(sizes, 'Size presets are missing');
  const presets = sizes[1].split(',').map(Number);
  assert.deepEqual(presets, [15, 20, 25, 30, 40, 50]);
  assert.match(entry, /\.tint\(colorScheme == \.dark \? Color\("DarkControlLabel"\) : nil\)\s*\.listRowBackground\(colorScheme == \.dark \? Color\("DarkSpotPickerBackground"\) : nil\)/);
  assert.match(entry, /if colorScheme == \.dark \{\s*label\s*\.foregroundStyle\(Color\("DarkControlLabel"\)\)[\s\S]+?\.background\(Color\("DarkSizePresetBackground"\), in: Capsule\(\)\)/);

  const linear = channel => channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4;
  const luminance = name => {
    const { colors } = JSON.parse(readFileSync(
      new URL(`../Sources/TideCurrent/Assets.xcassets/${name}.colorset/Contents.json`, import.meta.url), 'utf8',
    ));
    const dark = colors.find(entry => entry.appearances?.some(
      appearance => appearance.appearance === 'luminosity' && appearance.value === 'dark',
    ));
    const { 'color-space': colorSpace, components } = (dark ?? colors.find(entry => !entry.appearances)).color;
    assert.equal(colorSpace, 'srgb');
    assert.equal(Number(components.alpha), 1);
    const [red, green, blue] = ['red', 'green', 'blue'].map(channel => {
      const value = Number(components[channel]);
      assert.ok(value >= 0 && value <= 1);
      return linear(value);
    });
    return 0.2126 * red + 0.7152 * green + 0.0722 * blue;
  };

  const foreground = luminance('DarkControlLabel');
  const chipBackground = luminance('DarkSizePresetBackground');
  const spotBackground = luminance('DarkSpotPickerBackground');
  const controls = presets.map(size => [`${size} cm`, foreground, chipBackground]);
  controls.push(['釣り場', foreground, spotBackground]);
  // UIKit's dark secondarySystemGroupedBackground for the grouped List and Form cards.
  const darkCard = 0.9278 * linear(28 / 255) + 0.0722 * linear(30 / 255);
  const elevatedDarkCard = 0.9278 * linear(44 / 255) + 0.0722 * linear(46 / 255);
  controls.push(['ホームのカード', foreground, darkCard], ['釣果入力のカード', foreground, elevatedDarkCard]);
  controls.push(['CSVを書き出す（標準）', foreground, darkCard],
    ['CSVを書き出す（浮き上がった画面）', foreground, elevatedDarkCard]);
  const mapCaption = luminance('DarkMapCaption');
  // UIKit's dark systemBackground is black at base level and #1c1c1e when elevated.
  for (const [surface, background] of [['標準', 0], ['浮き上がった画面', darkCard]]) {
    controls.push([`風の出典（${surface}）`, mapCaption, background],
      [`時刻目盛り（${surface}）`, mapCaption, background]);
  }
  for (const [label, text, background] of controls) {
    const ratio = (Math.max(text, background) + 0.05) / (Math.min(text, background) + 0.05);
    const measurement = `${label} ${ratio.toFixed(2)}:1`;
    t.diagnostic(measurement);
    assert.ok(ratio >= 4.5, measurement);
  }
});

test('paywall purchase button is a high-contrast filled primary button pinned below the form with safeAreaInset', () => {
  const subscriptions = swiftSource('TideCurrent', 'Subscriptions');
  const accentColors = JSON.parse(readFileSync(
    new URL('../Sources/TideCurrent/Assets.xcassets/AccentColor.colorset/Contents.json', import.meta.url), 'utf8',
  ));
  assert.ok(accentColors.colors.length >= 2, 'AccentColor must define universal and dark appearances');
  for (const entry of accentColors.colors) {
    const { red, green, blue } = entry.color.components;
    const linearize = v => (Number(v) <= 0.04045 ? Number(v) / 12.92 : ((Number(v) + 0.055) / 1.055) ** 2.4);
    const luminance = 0.2126 * linearize(red) + 0.7152 * linearize(green) + 0.0722 * linearize(blue);
    const contrastWithWhite = 1.05 / (luminance + 0.05);
    assert.ok(contrastWithWhite >= 4.5, `AccentColor contrast with white (${contrastWithWhite.toFixed(2)}) must be >= 4.5`);
  }
  assert.match(subscriptions, /Picker\("契約期間", selection: \$selection\)[\s\S]+?\.pickerStyle\(\.inline\)\s*\.labelsHidden\(\)/);
  assert.match(subscriptions, /Form \{[\s\S]+?\}\s*\.safeAreaInset\(edge: \.bottom\) \{\s*VStack\(spacing: 4\) \{\s*Text\(purchaseTerms\)[\s\S]+?\.accessibilityIdentifier\("purchase-terms"\)\s*purchaseButton/);
  assert.match(subscriptions, /private var purchaseButton: some View \{\s*Button \{[\s\S]+?ProgressView\(\)[\s\S]+?\.foregroundStyle\(\.white\)[\s\S]+?\.frame\(maxWidth: \.infinity, minHeight: 52\)[\s\S]+?\.background\([\s\S]+?Color\.accentColor[\s\S]+?\.accessibilityIdentifier\("purchase-plan"\)\s*\.disabled\(purchaseDisabled\)/);
  assert.match(subscriptions, /case \.yearly:\s*if trialShown \{ return "14日間無料で試す" \}[\s\S]+?case \.monthly:[\s\S]+?return "月額\\\(price\(\.monthly\)\)で始める"/);
  assert.match(subscriptions, /private var purchaseDisabled: Bool \{\s*\(!ScreenshotDemo\.enabled && selectedProduct == nil\) \|\| busy \|\| loading \|\| checkingTrial \|\| subscriptions\.plan == \.pro/);
  assert.match(subscriptions, /checkingAnnualTrial = true\s*products = fetched\s*loading = false\s*annualTrial = await subscription\.isEligibleForIntroOffer/);
  const uiTest = readFileSync(new URL('../Tests/TideCurrentScreenshots/ScreenshotTests.swift', import.meta.url), 'utf8');
  const exporter = readFileSync(new URL('../scripts/export-ci-shots.py', import.meta.url), 'utf8');
  assert.match(uiTest, /tap\(monthlyOption, in: app\)\s*expectPurchaseTerms\("350、", renewal: "毎月", in: app\)/);
  for (const state of ['monthly', 'trial-ineligible', 'trial-checking']) {
    assert.ok(uiTest.includes(`"paywall-${state}"`));
    assert.ok(exporter.includes(`"paywall-${state}":`));
  }
});

test('the new map and large-text scenes are captured and indexed in both appearances', () => {
  const screenshots = readFileSync(new URL('../Tests/TideCurrentScreenshots/ScreenshotTests.swift', import.meta.url), 'utf8');
  const exporter = readFileSync(new URL('../scripts/export-ci-shots.py', import.meta.url), 'utf8');
  const standard = screenshots.slice(screenshots.indexOf('private func captureScreens'));
  const large = screenshots.slice(screenshots.indexOf('func testAccessibilityXLScreens'),
    screenshots.indexOf('func testCatchSizePresetsWrapAtDefaultAndLargerTextSizes'));
  assert.match(large, /for appearance in \["light", "dark"\][\s\S]+?UICTContentSizeCategoryAccessibilityXL/);
  assert.match(exporter, /APPEARANCES = \("light", "dark"\)/);
  for (const [source, scenes] of [
    [standard, ['map-scroll-end', 'map-flowing-current']],
    [large, ['home-accessibility-xl', 'map-accessibility-xl']],
  ]) {
    for (const scene of scenes) {
      assert.ok(source.includes(`capture("${scene}", appearance: appearance)`), scene);
      assert.ok(exporter.includes(`"${scene}":`), scene);
    }
  }
});

test('the home says its data is a demo in exactly one place', () => {
  const app = swiftSource('TideCurrent', 'TideCurrentApp');
  // The map screen renders TideSections with its own label; the home views are everything before it.
  const home = app.slice(0, app.indexOf('struct TideSections: View'));
  assert.equal(home.match(/仮のデータ/g)?.length, 1);
  assert.match(home, /var sampleDataLabel: some View \{\s*if showsSampleLabel \{\s*Text\("仮のデータ"\)/);
  assert.match(home, /var showsSampleLabel: Bool \{[\s\S]+?forecastCurrent\?\.isSample == true[\s\S]+?visibleNowCurrent\?\.isSample == true/);
  // The label sits in the header, not in the countdown, the curve or the current section.
  assert.equal(app.match(/sampleDataLabel/g)?.length, 3);
});

test('home puts the day curve with times and the 現在 line in the first screen under one compact header', () => {
  const app = swiftSource('TideCurrent', 'TideCurrentApp');
  const uiTest = readFileSync(
    new URL('../Tests/TideCurrentScreenshots/ScreenshotTests.swift', import.meta.url), 'utf8',
  );
  // One header block holds spot, forecast day, tide name and sunrise/sunset; no separate cards for them.
  const body = app.match(/\} else if let spot \{([\s\S]+?)\n\s+\} else \{/)[1];
  assert.equal(body.match(/\n {20}Section \{/g)?.length, 1, 'countdown, header and chart share one section');
  assert.doesNotMatch(body, /forecastDayPicker|daylightTimes|NavigationLink/);
  const header = app.match(/private func homeHeader[\s\S]+?\n    \}/)[0];
  for (const part of [/Text\(spot\.name\)/, /forecastDayPicker/, /daylight\.tideName/, /daylightTimes\(daylight\)/]) {
    assert.match(header, part);
  }
  assert.match(app, /\.navigationBarTitleDisplayMode\(\.inline\)/);
  assert.match(app, /\.navigationDestination\(isPresented: \$showsSpotPicker\) \{\s*FishingSpotPicker\(/);
  // The curve keeps its axis, high/low times and now line, with a shared layout for the event labels and now badge.
  const chart = app.match(/private struct TideDayChart: View \{[\s\S]+?\n\}/)[0];
  assert.match(chart, /TideChartLabelBand\(minutes: \(isToday \? \[Int\(nowHour \* 60\)\] : \[\]\) \+ highs\.map/);
  assert.match(chart, /TideChartLabelBand\(minutes: lows\.map/);
  assert.match(app, /TideChartLabelPlacement\.frames\(minutes: minutes, sizes: sizes, width: width\)/);
  assert.match(chart, /if dynamicTypeSize\.isAccessibilitySize \{[\s\S]+?ForEach\(events, id: \\\.minute\)[\s\S]+?Text\("\\\(event\.kind == \.high \? "満潮" : "干潮"\)/);
  assert.match(chart, /\.accessibilityIdentifier\("tide-chart"\)/);
  // The screenshot test fails when the curve is not whole inside the first viewport, in light and dark.
  const beforeHome = uiTest.slice(0, uiTest.indexOf('capture("home", appearance: appearance)'));
  assert.match(beforeHome, /let chart = element\("tide-chart", in: app\)[\s\S]*?expectExists\(chart, in: app,/);
  assert.match(beforeHome, /let viewport = app\.windows\.firstMatch\.frame[\s\S]+?let chartFrame = chart\.frame[\s\S]+?XCTAssertTrue\(viewport\.contains\(chartFrame\)/);
  assert.match(uiTest, /func testLightScreens\(\) \{\s*captureScreens\(appearance: "light"\)/);
  assert.match(uiTest, /func testDarkScreens\(\) \{\s*captureScreens\(appearance: "dark"\)/);
});

test('home shows readable 現在 label with current tide level and prev/next day controls', () => {
  const app = swiftSource('TideCurrent', 'TideCurrentApp');
  const table = swiftSource('TideDomain', 'TideTable');
  const uiTest = readFileSync(
    new URL('../Tests/TideCurrentScreenshots/ScreenshotTests.swift', import.meta.url), 'utf8',
  );
  assert.match(table, /public func heightCm\(at minute: Int\) -> Double\?/);
  const chart = app.match(/private struct TideDayChart: View \{[\s\S]+?\n\}/)[0];
  assert.match(chart, /table\.heightCm\(at: referenceMinute\)/);
  assert.match(chart, /\.accessibilityIdentifier\("current-tide-level"\)/);
  assert.match(chart, /Text\("現在"\)[\s\S]+?\.fixedSize\(\)/);
  const picker = app.match(/private var forecastDayPicker: some View \{[\s\S]+?\n    \}/)[0];
  assert.match(picker, /\.accessibilityIdentifier\("forecast-prev-day"\)/);
  assert.match(picker, /\.accessibilityIdentifier\("forecast-next-day"\)/);
  assert.match(picker, /else if subscriptions\.plan == \.free \{\s*showsPaywall = true/);
  assert.match(uiTest, /let currentTide = element\("current-tide-level", in: app\)/);
  assert.match(uiTest, /let tideLabel = currentTide\.label\b/);
  assert.match(uiTest, /tideLabel\.contains\("現在"\)/);
  assert.match(uiTest, /tideLabel\.contains\("cm"\)/);
});
