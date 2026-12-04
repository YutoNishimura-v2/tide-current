// Source checks for the second-round polish (docs/critique-r2.md): failure states, coverage,
// the Pro preview, arrow VoiceOver labels and provider notices. No Xcode on the check host,
// so each check reads the SwiftUI source directly.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { readFishingSpots, readProFishingSpots, readStoreKitConfig } from '../test/helpers/no-real-root.mjs';
import { cachedCurrentEvents, notificationPlan, widgetTimeline } from './paid-features.mjs';
import { currentMapHourlyTimes, currentMapMarks, nearestCurrentPoint, parseTideTable } from './tide-table.mjs';

const swiftSource = (target, file) =>
  readFileSync(new URL(`../Sources/${target}/${file}.swift`, import.meta.url), 'utf8');

const map = swiftSource('TideCurrent', 'CurrentMapScreen');
const app = swiftSource('TideCurrent', 'TideCurrentApp');
const paywall = swiftSource('TideCurrent', 'Subscriptions');
const client = swiftSource('TideDomain', 'MSILCurrentClient');
const updates = swiftSource('TideCurrent', 'PaidUpdates');
const tideClient = swiftSource('TideDomain', 'MSILTideClient');
const tideTable = swiftSource('TideDomain', 'TideTable');

test('the home tide getter safely checks the optional demo table before showing it', () => {
  const getter = app.match(/private var activeTideTable: TideTable\? \{[\s\S]+?\n    \}/)[0];
  assert.match(getter, /ScreenshotDemo\.enabled && table\?\.day == selectedDay \? table : nil/);
  assert.doesNotMatch(getter, /[^?]table\.day == selectedDay/);
});

test('the date picker allows seven days of free tides and offers the paid range beyond that', () => {
  assert.match(app, /let days = subscriptions\.plan == \.pro \? 30 : 7\s+return today\.\.\.today\.addingTimeInterval\(Double\(days\) \* 86_400\)/);
  assert.match(app, /forecastDate: Date \{\s*min\(max\(today, selectedDate \?\? today\), forecastRange\.upperBound\)/);
  assert.match(app, /func loadSelectedCurrent[\s\S]+?guard subscriptions\.plan == \.pro, day != self\.day/);
  assert.match(app, /var forecastDayPicker: some View \{[\s\S]+?DatePicker[\s\S]+?in: forecastRange/);
  assert.match(app, /var forecastUpgradeButton: some View \{\s*if subscriptions\.plan == \.free \{\s*Button\("8日先以降の潮見表を有料プランで見る"\) \{ showsPaywall = true \}/);
  assert.match(paywall, /Text\("潮見表は30日先まで"\)/);
  assert.match(paywall, /Label\("東京湾の毎時潮流は30日先まで"/);
  const metadata = JSON.parse(readFileSync(new URL('../docs/app-store/metadata.ja.json', import.meta.url), 'utf8'));
  assert.match(metadata.description, /潮汐は無料で7日先まで確認できます[\s\S]+?有料プランでは、30日先までの潮汐/);
});

test('relay transport retries the per-minute limit once and leaves the daily cap as an error', () => {
  const transport = client.slice(client.indexOf('enum MSILTransport'));
  assert.match(client, /func fill[\s\S]+?client\.responseData\(for: request, retryClientRateLimit: true\)/);
  assert.match(client, /func fetchSlot[\s\S]+?responseData\(for: request\)/);
  assert.match(transport, /retryClientRateLimit: Bool = false/);
  assert.match(transport, /var \(data, response\) = try await session\.data\(for: request, delegate: RejectRedirects\(\)\)/);
  assert.match(transport, /if retryClientRateLimit, let delay = clientRateLimitDelay\(data: data, response: response\) \{\s*try await Task\.sleep\(for: \.seconds\(delay\)\)\s*\(data, response\) = try await session\.data\(for: request, delegate: RejectRedirects\(\)\)/);
  assert.equal([...transport.matchAll(/session\.data\(/g)].length, 2);
  assert.match(transport, /http\.statusCode == 429,[\s\S]+?\.code == "CLIENT_RATE_LIMIT",[\s\S]+?value\(forHTTPHeaderField: "Retry-After"\)[\s\S]+?\(1\.\.\.60\)\.contains\(seconds\)/);
  assert.doesNotMatch(transport, /DAILY_CAP/);
});

test('home keeps the current slots and reports a failed hourly forecast instead of hiding the error', () => {
  const load = app.match(/private func loadCurrent[\s\S]+?\n    \}/)[0];
  assert.match(load, /let fullDay = try await client\.hourly\(in: area, day: day\)/);
  assert.match(load, /tomorrowSeries[\s\S]+?try await client\.earlyHours\(in: area, day: tomorrow, reusing: result\)/);
  assert.match(load, /catch \{[\s\S]+?if currentSpotID != spot\.id \|\| batch == nil \{[\s\S]+?currentIssue = PredictionIssue\(error\)/);
});

test('cold launch refreshes full-day forecasts for Pro users with saved alerts', () => {
  const initial = app.split('.refreshable {')[1].split('private func loadTides')[0];
  const paidTask = initial.match(/\.task\(id: paidRefreshKey\) \{[\s\S]+?\n        \}/)[0];
  assert.match(paidTask, /if subscriptions\.plan == \.pro, !paidUpdates\.savedIDs\.isEmpty \{\s*_ = await paidUpdates\.refresh\(subscriptions: subscriptions\)/);
});

test('the home forecasts need fewer than 30 distinct current and tide slots even across midnight', () => {
  const initial = app.split('.refreshable {')[1].split('private func loadTides')[0];
  assert.match(initial, /guard !ScreenshotDemo\.enabled, let spot else \{ return \}[\s\S]+?await \(currents, tides, forecast, weather, wind\)\s+_ = await paidUpdates\.refresh/);
  assert.match(updates, /private func handle[\s\S]+?let completed = await paidUpdates\.refresh/);
  assert.match(app, /guard subscriptions\.plan == \.pro, day != self\.day/);
  assert.match(app, /let fullDay = try await client\.hourly\(in: area, day: day\)/);
  assert.doesNotMatch(app, /client\.hourly\(in: area, day: tomorrow\)/);
  assert.match(app, /try await client\.earlyHours\(in: area, day: tomorrow, reusing: result\)/);
  assert.match(client, /recent = \(areaCode, entries\)/);
  assert.match(client, /let recentEntries = recent\?\.areaCode == areaCode[\s\S]+?else if let data = recentEntries\[time\][\s\S]+?cached\[time\] = data[\s\S]+?else \{\s*missing\.append/);
  assert.match(client, /func earlyHours[\s\S]+?cached \+ recent\.predictions[\s\S]+?if let prediction = known\[time\][\s\S]+?else \{[\s\S]+?try await fetch\(time: time, request: request\)/);
  assert.match(app, /client\.forecast\(for: spot, day: day, allowCached: false\)/);
  assert.match(tideClient, /func forecast\([^\n]+includeFollowingDay: Bool = true/);
  assert.match(tideClient, /return \[day, next\]/);

  const recentCount = Number(client.match(/let requests = try \(0\.\.\.(\d+)\)\.map/)[1]) + 1;
  const followingCount = Number(client.match(/hourlyTimes\(for: day\)\.prefix\((\d+)\)/)[1]);
  const today = currentMapHourlyTimes('2026-11-30');
  const tomorrow = currentMapHourlyTimes('2026-12-01');
  for (const hour of today.keys()) {
    const recent = [...today, ...tomorrow].slice(hour, hour + recentCount);
    const slots = new Set([...recent, ...today, ...tomorrow.slice(0, followingCount)]);
    assert.ok(slots.size + 2 < 30, 'hour ' + hour);
  }
});

test('location denied keeps the reason above the spot header that opens the spot list picker', () => {
  assert.match(app, /if let locationReason \{[^\n]+\n\s+homeHeader\(for: spot\)/);
  assert.match(app, /Button \{ showsSpotPicker = true \} label: \{[\s\S]+?Text\(spot\.name\)/);
  assert.match(app, /case \.denied: locationReason = "[^"]+釣り場を選んでください"/);
});

test('an offline current map keeps the selected arrows on the local outline and never goes blank', () => {
  assert.match(map, /let issue = isOffline \? PredictionIssue\.offline : current\?\.issue/);
  assert.match(map, /PredictionNotice\(issue: issue, topic: "潮流マップ", savedAt: current\?\.batch\?\.savedAt\) \{ retry \+= 1 \}/);
  assert.match(map, /let hasMap = [^\n]+prediction\?\.points\.isEmpty == false/);
  assert.match(map, /if hasMap, let prediction \{[\s\S]+?mapReading\(prediction, reference: reference, overlayMarks: showsHourControlsOnMap \? hourMarks : nil\)[\s\S]+?if issue != nil \{[\s\S]+?CurrentMapPreview\(\)/);
  assert.match(map, /liveMap\(points: prediction\.points, reference: reference\)/);
  assert.doesNotMatch(map, /CurrentMapOutline|DemoBayMap/);
  assert.match(map, /try await Self\.client\.hourly[\s\S]+?catch \{[\s\S]+?Self\.client\.cachedMap\(in: area, day: day\)[\s\S]+?savedAt: cached\.savedAt/);
  assert.match(map, /private var loadKey: String \{ "[^\n]*\\\(retry\)" \}/);
  assert.match(map, /\.task\(id: plan == \.pro \? loadKey : nil\) \{\s*isPlaying = false\s*if plan == \.pro, let area \{ await load\(day: day, area: area\) \}/);
  assert.match(app, /struct PredictionNotice[\s\S]+?SavedPredictionAge\(savedAt: savedAt\)[\s\S]+?"保存データなし"[\s\S]+?Button\("もう一度読み込む", action: retry\)/);
  assert.match(app, /style: \.relative\)前/);
});

test('offline, relay and provider failures resolve to separate one-sentence Japanese notices', () => {
  assert.match(client, /statusCode == 502[\s\S]+?decode\(Failure\.self, from: data\)\)\?\.code == "UPSTREAM_UNAVAILABLE"[\s\S]+?throw MSILCurrentClient\.LoadError\.upstreamUnavailable[\s\S]+?throw MSILCurrentClient\.LoadError\.unsuccessfulResponse/);
  assert.match(app, /case \.upstreamUnavailable\? = error as\? MSILCurrentClient\.LoadError \{\s*self = \.upstream/);
  assert.match(app, /case \.unsuccessfulResponse\? = error as\? MSILCurrentClient\.LoadError \{\s*self = \.relay/);
  assert.match(app, /\.notConnectedToInternet, \.networkConnectionLost, \.dataNotAllowed[^\n]+\n\s*self = \.offline\s*\} else if error is URLError \{\s*self = \.relay/);
  const messages = app.match(/func message\(for topic: String\) -> String \{([\s\S]+?)\n    \}/)[1];
  const lines = [...messages.matchAll(/case \.(\w+): "([^"\n]+)"/g)];
  assert.deepEqual(lines.map(([, issue]) => issue), ['offline', 'empty', 'upstream', 'relay', 'failed']);
  for (const [, , text] of lines) assert.equal(text.split('。').length, 2, `one sentence: ${text}`);
  assert.match(app, /PredictionNotice\(issue: issue, topic: "潮見表", savedAt: tideStatus\.savedAt\) \{ tideRetry \+= 1 \}/);
  assert.match(map, /PredictionNotice\(issue: issue, topic: "潮見表", savedAt: tideResult\.savedAt\) \{ retry \+= 1 \}/);
});

test('home currents persist the fetched slots and label the retained forecast time after a failed refresh', () => {
  assert.match(client, /await Self\.hourlyCache\.saveRecent\(slots, areaCode: area\.id\)/);
  assert.match(client, /public func cachedCurrent[\s\S]+?hourlyCache\.snapshot[\s\S]+?savedAt: cached\.savedAt/);
  assert.match(app, /let cached = await client\.cachedCurrent\(in: area\)[\s\S]+?if currentSpotID != spot\.id \|\| batch == nil \{\s*batch = cached\s*\}/);
  assert.match(app, /if batch\.isSample \|\| issue != nil \|\| isOffline \{\s*Text\("\\\(displayHourMinute\(current\.time\)\) 時点"\)/);
  assert.doesNotMatch(app, /func displayTime\(/);
});

test('the cold offline map can reuse home slots only for the requested Japan day', () => {
  assert.match(client, /func cachedMap[\s\S]+?if let daily = await Self\.hourlyCache\.snapshot\(key: key\) \{ return daily \}[\s\S]+?snapshot\(key: "recent-\\\(area\.id\)\.json"\)[\s\S]+?let prefix = day\.replacingOccurrences\(of: "-", with: ""\)\s+let predictions = recent\.predictions\.filter \{ \$0\.time\.hasPrefix\(prefix\) \}\s*return predictions\.isEmpty \? nil : \(predictions, recent\.savedAt\)/);
  assert.match(map, /let cached = await Self\.client\.cachedMap\(in: area, day: day\)[\s\S]+?if !availableHours\.contains\(hour\), let first = availableHours\.first \{ hour = first \}/);
});

test('Tokyo Bay coverage gates the home fetch and map arrows with an explicit notice', () => {
  assert.match(app, /private var supportedCurrentArea[^\n]+\n\s*spot\.flatMap \{ PaidUpdates\.currentArea\(for: \$0\) \}/);
  assert.match(app, /private func loadCurrent[\s\S]+?guard let spot, let area = PaidUpdates\.currentArea\(for: spot\) else \{ return \}[\s\S]+?client\.current\(in: area/);
  assert.match(app, /if fishingSpot != nil && area == nil \{\s*UnsupportedCurrentNotice\(\)/);
  assert.match(app, /struct UnsupportedCurrentNotice[\s\S]+?"この釣り場は潮流の対象外です（東京湾のみ）。"/);
  assert.match(map, /fishingSpot\.flatMap \{ PaidUpdates\.currentArea\(for: \$0\) \}/);
  assert.match(map, /if area == nil \{\s*UnsupportedCurrentNotice\(\)\s*\} else if plan == \.free/);
});

const japanDay = '2026-11-26';

function fixturePredictions(first, second) {
  return [9, 10, 11, 12].map((hour, index) => ({
    time: '20261126' + String(hour).padStart(2, '0') + '00',
    points: [
      { location: first, speedKt: [1, 0.5, 1, 1][index], direction: [0, 180, 180, 180][index] },
      { location: second, speedKt: [1, 1, 0.5, 1][index], direction: [90, 90, 270, 270][index] },
    ],
  }));
}

test('all 20 Tokyo Bay fishing spots share one eligibility rule, including existing alerts and widget events', () => {
  const standard = JSON.parse(readFishingSpots()).flatMap(group => group.spots);
  const extra = JSON.parse(readProFishingSpots()).flatMap(group => group.spots);
  const standardIDs = new Set(standard.map(spot => spot.id));
  assert.equal(standard.length, 20);
  assert.equal(standardIDs.size, 20);
  assert.equal(extra.length, 40);
  assert.ok(extra.every(spot => !standardIDs.has(spot.id)));
  const area = swiftSource('TideDomain', 'MSILCurrentArea');
  const mapDay = swiftSource('TideDomain', 'CurrentMapDay');
  assert.match(area, /tokyoBay = Self\(id: CurrentMapDay\.areaCode/);
  assert.match(mapDay, /areaCode = "01"/);
  assert.match(updates, /spotGroups = loadSpots\("tokyo-bay-fishing-spots"\)/);
  assert.match(updates, /tokyoBaySpotIDs = Set\(spotGroups\.flatMap\(\\\.spots\)\.map\(\\\.id\)\)/);
  assert.match(updates, /func currentArea\(for spot: MSILTide\.Spot\) -> MSILCurrentArea\? \{\s*\/\/[^\n]+\n\s*tokyoBaySpotIDs\.contains\(spot\.id\) \? \.tokyoBay : nil/);
  assert.match(app, /area: supportedCurrentArea/);
  assert.match(app, /if let spot, supportedCurrentArea != nil \{\s*Section\("釣り場の通知"\)[\s\S]+?savedIDs\.contains\(spot\.id\)/);
  assert.match(updates, /guard Self\.currentArea\(for: spot\) != nil/);
  assert.match(updates, /func currentAreas[\s\S]+?Self\.currentArea\(for: spot\)\.map \{ \(spot\.id, \$0\) \}/);
  assert.match(updates, /func applyCachedPredictions[\s\S]+?let bySpot = currentAreas\(for: relevant\)[\s\S]+?let area = bySpot\[spot\.id\][\s\S]+?events\(for: spot, predictions: predictions\)/);
  assert.match(updates, /relevant\.filter \{ savedIDs\.contains\(\$0\.id\) \}\.flatMap \{ events\(for: \$0\) \}/);
  assert.match(updates, /WidgetData\(spotName: spot\.name[\s\S]+?events: events\(for: spot\)/);
  assert.match(updates, /spots\.filter \{ \$0\.id == selectedID \|\| savedIDs\.contains\(\$0\.id\) \}/);
  assert.match(updates, /stringArray\(forKey: "currentAlertSpots"\)/);

  const now = Date.parse(japanDay + 'T09:00:00+09:00');
  const expires = now + 86400000;
  const turn = now + 3600000;
  for (const spot of standard) {
    const events = cachedCurrentEvents(spot, fixturePredictions(spot, { latitude: 35.4, longitude: 139.9 }));
    const savedRequest = 'current-alert.' + spot.id + '.' + turn / 1000;
    assert.ok(notificationPlan(events, now, expires, 0).some(event => event.id === savedRequest), spot.id);
    assert.equal(widgetTimeline({ expires, tables: [], events }, now)[0].nextTurn, turn, spot.id);
  }
});

test('the grid point picked on the home screen drives both map readings and turn marks', () => {
  const fishing = { latitude: 35.401, longitude: 139.8 };
  const first = { latitude: 35.4, longitude: 139.8 };
  const selected = { latitude: 35.42, longitude: 139.8 };
  const predictions = fixturePredictions(first, selected);
  assert.equal(nearestCurrentPoint(fishing, predictions[0].points).direction, 0);
  assert.equal(nearestCurrentPoint(selected, predictions[0].points).direction, 90);
  assert.equal(currentMapMarks(fishing, predictions).find(mark => mark.isTurn).hour, 10);
  assert.equal(currentMapMarks(selected, predictions).find(mark => mark.isTurn).hour, 11);
  assert.match(app, /let spot = currentReferencePoint\(chosenSpot, near: fishingSpot\?\.location,[\s\S]+?Picker\("基準点[^"\n]*[\s\S]+?selection: Binding\(get: \{ spot \}, set: \{ chosenSpot = \$0 \}\)\)[\s\S]+?Text\(coordinates\(location\)\)\.tag\(location\)[\s\S]+?CurrentMapScreen\(subscriptions: subscriptions, referenceSpot: spot, fishingSpot: fishingSpot/);
  assert.match(app, /func currentReferencePoint[\s\S]+?if let chosen, points\.contains\(where: \{ \$0\.location == chosen \}\) \{ return chosen \}[\s\S]+?MSILCurrent\.nearestPoint/);
  assert.match(map, /currentReference: MSILCurrent\.Location\? \{ referenceSpot \?\? fishingSpot\?\.location \}/);
  assert.match(map, /let reference = prediction\.flatMap \{ prediction in\s*currentReference\.flatMap \{ MSILCurrent\.nearestPoint\(to: \$0, in: prediction\.points\)/);
  assert.match(map, /mapReading\(prediction, reference: reference,[^\n]+\n\s*timeControls\(hourMarks: hourMarks, reference: reference\)/);
  assert.match(map, /let hourMarks = current\?\.batch\.map \{ marks\(for: \$0\) \}[\s\S]+?hourControls\(marks: hourMarks\)/);
  assert.match(map, /func marks\(for batch:[\s\S]+?let reference = currentReference \?\?[\s\S]+?CurrentMapDay\.marks\(for: reference, predictions: batch\.predictions\)/);
  const acrossGap = [
    { time: '202611260900', points: [{ location: selected, direction: 0, speedKt: 0.4 }] },
    { time: '202611261100', points: [{ location: selected, direction: 180, speedKt: 0.1 }] },
  ];
  assert.deepEqual(currentMapMarks(selected, acrossGap), []);
});

test('an empty tide table shows retry in both screens and has no saved timestamp', () => {
  const fixture = parseTideTable(JSON.stringify({ spotName: '東京', day: japanDay, events: [], hourly: [] }));
  assert.deepEqual([fixture.events.length, fixture.hourly.length], [0, 0]);
  assert.match(tideTable, /var isEmpty: Bool \{ events\.isEmpty && hourly\.isEmpty \}/);
  assert.match(app, /let empty = forecast\.tables\.first\?\.isEmpty \?\? true\s+tideStatus = \(predictionID, empty \? \.empty : nil, empty \? nil : forecast\.savedAt\)/);
  assert.match(map, /let hasTable = forecast\.tables\.contains \{ \$0\.day == day && !\$0\.isEmpty \}\s+tideResult = TideResult\(day: day, spotID: fishingSpot\.id, tables: forecast\.tables,\s*issue: hasTable \? nil : \.empty, savedAt: hasTable \? forecast\.savedAt : nil\)/);
  assert.match(map, /if let tideResult = selectedTide, let issue = isOffline \? PredictionIssue\.offline : tideResult\.issue \{\s*PredictionNotice\(issue: issue, topic: "潮見表", savedAt: tideResult\.savedAt\) \{ retry \+= 1 \}/);
  assert.match(tideClient, /let table = try MSILTide\.prediction\(from: data, station: station, day: day\)\s+guard !table\.isEmpty/);
  assert.match(tideClient, /MSILTide\.prediction\(from: data, station: station, day: day\),\s*!table\.isEmpty/);
});

test('failed disk writes leave fetched current predictions usable without a saved timestamp', () => {
  assert.match(client, /let savedAt = await Self\.hourlyCache\.saveRecent\(slots, areaCode: area\.id\)\s*return Batch\(predictions: slots\.map\(\\\.prediction\), isSample: false, savedAt: savedAt\)/);
  assert.match(client, /func saveRecent[^\n]+-> Date\? \{[\s\S]+?let entries = Dictionary\(slots\.map[\s\S]+?return save\(entries, to: file\)/);
  assert.match(client, /private func save\(_ entries:[^\n]+-> Date\? \{\s*do \{\s*return MSILDiskCache\.save[^\n]+\n\s*\} catch \{[^}]+return nil/);
  assert.match(client, /enum MSILDiskCache[\s\S]+?try data\.write\(to: file, options: \.atomic\)\s*\} catch \{[^}]+return nil\s*\}\s*let savedAt = Date\.now/);
  assert.match(client, /defer \{ if changed, !Task\.isCancelled \{ savedAt = save\(cached, to: file\) \} \}/);
  assert.match(app, /PredictionNotice\(issue: shownIssue, topic: "潮流", savedAt: batch\?\.savedAt, retry: retry\)/);
  assert.match(map, /PredictionNotice\(issue: issue, topic: "潮流マップ", savedAt: current\?\.batch\?\.savedAt\)/);
  assert.doesNotMatch(map, /savedAt \?\? \.now/);
  assert.match(tideClient, /let savedAt = Cache\.save\(data, name: "tide-\\\(station\.code\)-\\\(day\)\.json"\)\s+return \(table, savedAt\)/);
});

test('the bundled current-map preview is rendered before both the upgrade button and the price section', () => {
  assert.match(map, /else if plan == \.free \{\s*CurrentMapPreview\(\)\s*Button\("有料プランで見る"\)/);
  assert.match(map, /struct CurrentMapPreview[\s\S]+?tokyoBaySample\(\)[\s\S]+?Text\("表示例・東京湾 [^"]+"\)[\s\S]+?TokyoBayCurrentMap\(points: prediction\.points\)/);
  assert.match(paywall, /struct Paywall[\s\S]+?Form \{\s*Section \{[^}]*\}[\s\S]+?Section\("契約期間と料金"\)[\s\S]+?CurrentMapPreview\(\)/);
});

test('live and preview map arrows expose an individual Japanese direction and speed, including slack', () => {
  assert.match(map, /proxy\.convert\(mapCoordinate\(point\.location\), to: \.local\)[\s\S]+?mapArrow\(point\)\.position\(center\)/);
  assert.match(map, /TokyoBayCurrentMap\([\s\S]+?points: points,/);
  assert.match(map, /private func mapArrow[\s\S]+?\.accessibilityElement\(children: \.ignore\)\s*\.accessibilityLabel\(currentArrowLabel\(point\)\)/);
  assert.doesNotMatch(map, /func currentArrow\(/);
  assert.match(app, /func currentArrowLabel[\s\S]+?"北"[\s\S]+?"西北西"[\s\S]+?if point\.speedKt == 0 \{ return "潮止まり・0 ノット" \}[\s\S]+?return "\\\(directions\[index\]\)へ \\\(speed\) ノット"/);
  assert.doesNotMatch(app + map, /流れなし/);
});

test('current and tide readings display the provider credit and disclaimer alongside the values', () => {
  assert.match(app, /DisclosureGroup\("予測データの出典"\)[\s\S]+?if currentBatch != nil \|\| usesMSILTides \{\s*MSILPredictionCredit\(\)/);
  assert.match(map, /timeControls\(hourMarks: hourMarks, reference: reference\)\s*mapFooter/);
  assert.match(map, /private var mapFooter: some View \{\s*VStack\(alignment: \.leading, spacing: 0\) \{\s*mapWindCredit\s*MSILPredictionCredit\(spacing: 0\)/);
  assert.match(map, /if !dynamicTypeSize\.isAccessibilitySize \{ speedLegend \}/);
  assert.match(app, /struct MSILPredictionCredit[\s\S]+?海洋状況表示システム（海しる）API[\s\S]+?海上保安庁が保証したものではありません/);
  assert.match(app, /var summary: some View[\s\S]+?\} footer: \{\s*tideAttribution\(for: nextToday == nil && nextTomorrow != nil \? followingDay \?\? table : table\)/);
  assert.doesNotMatch(app, /jmaTideCredit/);
  assert.match(app, /private func tideAttribution\(for table: TideTable\)[\s\S]+?if !isSample \{\s*MSILPredictionCredit\(\)/);
});

test('the widget credits each provider whose predictions are shown and decodes old snapshots', () => {
  const data = swiftSource('TideDomain', 'PaidPredictions');
  const widget = swiftSource('TideWidget', 'TideWidget');
  assert.match(data, /struct Tide: Codable, Sendable \{[^}]+public let isJMA: Bool\?/);
  assert.match(data, /Tide\(date: start\.addingTimeInterval[^\n]+\n\s*isJMA: table\.attribution != nil\)/);
  assert.match(widget, /let tides = data\.today\(at: entry\.date\) \?\? \[\]\s*let turn = data\.nextTurn\(at: entry\.date\)[\s\S]+?predictionCredit\(tides: tides, hasTurn: turn != nil, hasWind: data\.todayWind\.map \{ !\$0\.isEmpty \} \?\? false\)/);
  assert.match(widget, /let hasMSIL = hasTurn \|\| tides\.contains \{ \$0\.isJMA == false \}\s*let hasJMA = tides\.contains \{ \$0\.isJMA == true \}\s*let hasLegacyTides = tides\.contains \{ \$0\.isJMA == nil \}/);
  assert.match(widget, /hasMSIL \? "海上保安庁・海しるAPI" : nil,\s*hasJMA \? "気象庁（加工）" : nil,\s*hasWind \? "気象庁" : nil,\s*hasLegacyTides \? "潮汐の出典はアプリ参照" : nil[\s\S]+?Text\("\\\(sources\)（表示の保証なし）"\)/);
});

// Round 5 checks. Mirror the Swift astronomical equations for the Node-only runner.
function daylightTide(day, latitude, longitude) {
  const noon = Date.parse(day + 'T12:00:00+09:00');
  const year = Number(day.slice(0, 4));
  const yearStart = Date.UTC(year, 0, 1);
  const yearLength = (Date.UTC(year + 1, 0, 1) - yearStart) / 86_400_000;
  const radians = degrees => degrees * Math.PI / 180;
  const { cos, sin, acos } = Math;
  const days = noon / 86_400_000 - 10_957.5;
  const elongation = 297.850 + 12.190749 * days;
  const lunarAnomaly = radians(134.963 + 13.064993 * days);
  const solarAnomaly = radians(357.529 + 0.985600 * days);
  const twiceElongation = radians(2 * elongation);
  const phase = elongation + 6.289 * sin(lunarAnomaly)
    + 1.274 * sin(twiceElongation - lunarAnomaly) + 0.658 * sin(twiceElongation)
    + 0.214 * sin(2 * lunarAnomaly) - 2.101 * sin(solarAnomaly);
  const degrees = (phase % 360 + 360) % 360;
  const names = [[0, '大潮'], [24, '中潮'], [72, '小潮'], [108, '長潮'], [120, '若潮'],
    [132, '中潮'], [156, '大潮'], [204, '中潮'], [252, '小潮'], [288, '長潮'],
    [300, '若潮'], [312, '中潮'], [336, '大潮']];
  const tideName = names.findLast(([start]) => degrees >= start)[1];

  const dayIndex = Math.floor((noon - yearStart) / 86_400_000);
  const angle = 2 * Math.PI * dayIndex / yearLength;
  const equation = 229.18 * (0.000075 + 0.001868 * cos(angle) - 0.032077 * sin(angle)
    - 0.014615 * cos(2 * angle) - 0.040849 * sin(2 * angle));
  const declination = 0.006918 - 0.399912 * cos(angle) + 0.070257 * sin(angle)
    - 0.006758 * cos(2 * angle) + 0.000907 * sin(2 * angle)
    - 0.002697 * cos(3 * angle) + 0.00148 * sin(3 * angle);
  const lat = radians(latitude);
  const hourCosine = (cos(radians(90.833)) - sin(lat) * sin(declination))
    / (cos(lat) * cos(declination));
  const solarNoon = 720 - 4 * longitude - equation + 9 * 60;
  const offset = acos(hourCosine) * 720 / Math.PI;
  return { tideName, sunrise: Math.round(solarNoon - offset), sunset: Math.round(solarNoon + offset) };
}

test('round 5: Tokyo Bay days show the approximate lunar tide and daylight in Japanese time', () => {
  const atSpot = day => daylightTide(day, 35.6169, 139.8364);
  assert.equal(atSpot('2026-11-09').tideName, '大潮');
  assert.equal(atSpot('2026-11-17').tideName, '小潮');
  assert.equal(atSpot('2026-11-24').tideName, '大潮');
  assert.equal(atSpot('2026-12-01').tideName, '小潮');
  for (const day of ['2026-01-15', '2026-03-20', '2026-06-21', '2028-02-29']) {
    const { sunrise, sunset } = atSpot(day);
    assert.ok(sunrise >= 4 * 60 && sunrise <= 7 * 60 + 30, day);
    assert.ok(sunset >= 16 * 60 && sunset <= 19 * 60 + 30, day);
  }
  assert.ok(atSpot('2026-06-21').sunrise < atSpot('2026-01-15').sunrise);
  assert.ok(atSpot('2026-06-21').sunset > atSpot('2026-01-15').sunset);
  const math = swiftSource('TideDomain', 'DaylightTide');
  assert.match(math, /PaidPredictions\.calendar[\s\S]+solarNoon = 720 - 4 \* location\.longitude - equation \+ 9 \* 60/);
  assert.match(math, /case \.\.<24, 156\.\.<204, 336\.\.\.: return "大潮"\s*case 72\.\.<108, 252\.\.<288: return "小潮"/);
});

test('round 5: choosing a date drives both forecast sources and the chart while the countdown follows now', () => {
  assert.match(app, /@State private var selectedDate: Date\?/);
  assert.match(app, /selectedDay: String \{ PaidPredictions\.day\(forecastDate\) \}/);
  assert.match(app, /DatePicker\("予測日（日本時間）", selection: Binding\(\s*get: \{ forecastDate \},\s*set: \{ selectedDate = \$0 \}/);
  assert.match(app, /var tideKey: String \{ "[^\n]+\\\(selectedDay\)" \}/);
  assert.match(app, /\.task\(id: scenePhase == \.active \? "\\\(tideKey\)-\\\(tideRetry\)" : nil\)[\s\S]+loadTides\(for: spot, day: selectedDay\)[\s\S]+loadSelectedCurrent\(for: spot, day: selectedDay\)/);
  assert.match(app, /UnifiedTideCurrentSection\(\s*spot: spot,\s*day: selectedDay,\s*isToday: isToday,[\s\S]+?currentRows: currentRows\(for: spot, batch: forecastCurrent\)/);
  assert.match(app, /DaylightTide\(date: forecastDate, location: spot\.location\)\s*let tideName = Text\("\\\(daylight\.tideName\)（目安）"\)/);
  assert.match(app, /Text\("日の出 \\\(daylight\.sunriseMinute/);
  assert.match(app, /Text\("日の入 \\\(daylight\.sunsetMinute/);
  const currentEvents = app.match(/private func currentEvents[\s\S]+?\n    \}/)[0];
  assert.match(currentEvents, /visibleNowCurrent[\s\S]+PaidPredictions\.events/);
  assert.doesNotMatch(currentEvents, /selectedDay|forecastCurrent/);
  assert.match(app, /let events = currentEvents\(for: spot\)[\s\S]+?countdown: PaidPredictions\.nextCurrentCountdown\(from: events, at: now\)/);
});

test('round 5: the paid benefits lead the preview and match the listing and catalog', () => {
  const scope = '伊勢湾・瀬戸内海・九州・沖縄の追加40地点の潮汐';
  const description = JSON.parse(readFileSync(new URL('../docs/app-store/metadata.ja.json', import.meta.url), 'utf8')).description;
  assert.match(paywall, /Form \{\s*Section \{\s*if let tripSpot, let example = loadedWindow \{[\s\S]+?\.accessibilityIdentifier\("paywall-trip-example"\)\s*\} else \{\s*Text\("風と潮が合う釣れる時間帯を1画面で"\)[^}]+\}\s*VStack[^{]*\{\s*Text\("潮見表は30日先まで"\)\s*\.accessibilityIdentifier\("paywall-tide-benefit"\)\s*Text\("釣り場ごとの毎時の風"\)\s*\.accessibilityIdentifier\("paywall-wind-benefit"\)[\s\S]+?Section\("契約期間と料金"\)/);
  assert.match(paywall, /Section\("契約期間と料金"\)[\s\S]+?Label\("風の予報は Apple Weather", systemImage: "wind"\)[\s\S]+?CurrentMapPreview\(\)/);
  assert.ok(paywall.includes(scope) && description.includes(scope));
  assert.match(paywall, /東京湾20地点限定の潮流マップと転流・潮止まり通知/);
  assert.match(description, /潮流マップと転流・潮止まり通知は東京湾20地点限定/);
  assert.equal(JSON.parse(readProFishingSpots()).flatMap(group => group.spots).length, 40);
  assert.equal(JSON.parse(readFishingSpots()).flatMap(group => group.spots).length, 20);
  assert.match(paywall, /無料：東京湾20地点の7日先までの潮見表・今日の潮流（1時間ごと）・釣果記録[\s\S]+?東京湾の毎時潮流は30日先まで[\s\S]+?無料と有料でできること/);
  assert.doesNotMatch(paywall, /表示例/);
  assert.match(paywall, /yearly\.price < monthly\.price \* 12[\s\S]+?yearly\.price \/ 12/);
});

test('the local Japan StoreKit price includes a discounted annual plan and a 14-day trial', () => {
  const configuration = readStoreKitConfig();
  const config = JSON.parse(configuration);
  const [group] = config.subscriptionGroups;
  const byPeriod = new Map(group.subscriptions.map(product => [product.recurringSubscriptionPeriod, product]));
  const yearly = byPeriod.get('P1Y');
  const monthly = byPeriod.get('P1M');
  assert.equal(config.settings._storefront, 'JPN');
  assert.deepEqual(config.nonRenewingSubscriptions, []);
  assert.equal(group.subscriptions.length, 2);
  assert.ok(group.subscriptions.every(product => product.type === 'RecurringSubscription'));
  assert.equal(Number(yearly.displayPrice), 3500);
  assert.equal(Number(monthly.displayPrice), 350);
  assert.equal(yearly.referenceName, '年額プラン 3,500円');
  assert.equal(yearly.localizations[0].displayName, '年額プラン 3,500円');
  assert.equal(monthly.referenceName, '月額プラン 350円');
  assert.equal(monthly.localizations[0].displayName, '月額プラン 350円');
  assert.ok(Number(yearly.displayPrice) / 12 < Number(monthly.displayPrice));
  assert.equal(Math.round((Number(monthly.displayPrice) * 12 - Number(yearly.displayPrice)) * 100 / (Number(monthly.displayPrice) * 12)), 17);
  assert.ok(paywall.includes('previewPrice: Decimal { self == .yearly ? ' +
    yearly.displayPrice + ' : ' + monthly.displayPrice + ' }'));
  assert.equal(yearly.introductoryOffer.paymentMode, 'free');
  assert.equal(yearly.introductoryOffer.subscriptionPeriod, 'P2W');
  assert.equal(yearly.introductoryOffer.numberOfPeriods, 1);
  assert.equal(monthly.introductoryOffer, null);
  assert.doesNotMatch(configuration, /仮の値|provisional|TBD|4,?000/);
});

test('the release paywall displays StoreKit prices and annual savings directly', () => {
  const nonDemo = paywall.replace(/^([ \t]*)if ScreenshotDemo\.enabled \{[\s\S]*?^\1\}/gm, '');
  assert.doesNotMatch(paywall, /\bprovisionalPrice\b|仮の値|provisional|TBD|4,?000/);
  assert.match(nonDemo, /return product\.displayPrice\s*\n/);
  assert.match(nonDemo, /let equivalent = \(yearly\.price \/ 12\)\.formatted\(yearly\.priceFormatStyle\)\s+return savingsSummary\(/);
  assert.match(paywall, /private func savingsSummary\([\s\S]+?年額は月あたり約\\\(equivalent\)（月額12回分より約\\\(percent\)%お得）/);
});

test('store listing text, preview HTML, and docs show confirmed ¥350 and ¥3,500 without provisional marks', () => {
  const readDoc = rel => readFileSync(new URL('../' + rel, import.meta.url), 'utf8');
  const metadata = JSON.parse(readDoc('docs/app-store/metadata.ja.json'));
  const previewPaywall = readDoc('tools/preview/paywall.html');
  const readme = readDoc('README.md');
  const checklist = readDoc('docs/release-checklist.md');
  const checklistDetail = readDoc('docs/release-checklist-detail.md');
  const reviewNotes = readDoc('docs/app-store/review-notes.ja.md');
  const terms = readDoc('docs/legal/terms.md');

  for (const [label, text] of [
    ['metadata.description', metadata.description],
    ['tools/preview/paywall.html', previewPaywall],
    ['README.md', readme],
    ['docs/release-checklist.md', checklist],
    ['docs/release-checklist-detail.md', checklistDetail],
    ['docs/app-store/review-notes.ja.md', reviewNotes],
    ['docs/legal/terms.md', terms],
  ]) {
    assert.match(text, /350/, `${label} must include 350`);
    assert.match(text, /3,500/, `${label} must include 3,500`);
    assert.doesNotMatch(text, /4,?000|仮の値|仮の料金|仮の価格|未確定|\bprovisional\b|\bTBD\b/i, `${label} must not contain provisional price marks or 4,000`);
  }
  assert.match(previewPaywall, /約￥292（月額12回分より約17%お得）/);
  assert.match(metadata.description, /約17%お得/);
  assert.match(readme, /約17%お得/);
});

test('round 5: the map opens at the Japanese hour and shows tide and pins for the chosen day and spot', () => {
  assert.match(map, /@State private var hour = PaidPredictions\.calendar\.component\(\.hour, from: ScreenshotDemo\.referenceTime\)/);
  assert.match(map, /\.onChange\(of: day\)[\s\S]+?hour = day == PaidPredictions\.day\(now\) \? Self\.calendar\.component\(\.hour, from: now\) : 0/);
  assert.doesNotMatch(map, /referenceMinute:\s*-1/);
  assert.match(map, /CurrentMapDay\.spotTide\(hour: hour, table: \$0, followingDay: selectedTide\?\.followingDay\)/);
  assert.match(map, /tideResult\.day == PaidPredictions\.day\(date\),\s*tideResult\.spotID == fishingSpot\?\.id/);
  assert.match(map, /let reference = prediction\.flatMap \{ prediction in\s*currentReference\.flatMap \{ MSILCurrent\.nearestPoint\(to: \$0, in: prediction\.points\) \}\s*\?\? prediction\.points\.first\s*\}[\s\S]+?liveMap\(points: prediction\.points, reference: reference\)/);
  const bayMap = map.match(/private struct TokyoBayCurrentMap: View \{[\s\S]+?\n\}/)[0];
  assert.match(bayMap, /let reference = currentReference\.flatMap \{ proxy\.convert\(mapCoordinate\(\$0\), to: \.local\) \}[\s\S]+?let title = referenceReading[\s\S]+?if let reference, let labelBounds \{\s*CurrentMapPin\(title: title, landmark: \.reference\)/);
  assert.match(bayMap, /if let fishingSpot \{\s*Annotation\("", coordinate: mapCoordinate\(fishingSpot\.location\)[\s\S]+?landmarkLabel\(fishingSpot\.name/);
  assert.match(bayMap, /\.mapStyle\(\.standard\(emphasis: \.muted, pointsOfInterest: \.excludingAll\)\)/);
  assert.doesNotMatch(bayMap, /MKDirections|MKLocalSearch|UserAnnotation|MapUserLocationButton|showsUserLocation/);
  const demo = swiftSource('TideCurrent', 'DemoBayMap');
  assert.match(demo, /if let currentReference \{\s*pin\(at: currentReference, title: "潮流の基準点"/);
  assert.match(demo, /if let fishingSpot \{\s*pin\(at: fishingSpot\.location, title: fishingSpot\.name/);
});

test('round 5: the shared chart and hourly strip expose tide values and current direction to VoiceOver', () => {
  const section = app.match(/private struct UnifiedTideCurrentSection: View \{[\s\S]+?\n\}/)[0];
  assert.match(section, /@ScaledMetric\(relativeTo: \.caption2\) private var slotWidth/);
  const chart = app.match(/private struct TideDayChart: View \{[\s\S]+?\n\}/)[0];
  assert.match(chart, /func chart[\s\S]+?"最高[\s\S]+?"最低 [\s\S]+?"満潮" : "干潮"[\s\S]+?\.accessibilityValue\(\(extremes \+ turns\)/);
  assert.match(section, /var hourlyStrip[\s\S]+?currentArrowLabel\(\$0\.point\)[\s\S]+?\.minimumScaleFactor\(0\.7\)[\s\S]+?\.accessibilityLabel\("\\\(hour\)時、\\\(speed\)、\\\(tide\)\\\(windVoice\)\\\(turn\)\\\(slack\)"/);
});
