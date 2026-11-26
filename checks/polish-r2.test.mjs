// Source checks for the second-round polish (docs/critique-r2.md): failure states, coverage,
// the Pro preview, arrow VoiceOver labels and provider notices. No Xcode on the check host,
// so each check reads the SwiftUI source directly.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { readFishingSpots, readProFishingSpots } from '../test/helpers/no-real-root.mjs';
import { cachedCurrentEvents, notificationPlan, widgetTimeline } from './paid-features.mjs';
import { currentMapMarks, nearestCurrentPoint, parseTideTable } from './tide-table.mjs';

const swiftSource = (target, file) =>
  readFileSync(new URL(`../Sources/${target}/${file}.swift`, import.meta.url), 'utf8');

const map = swiftSource('TideCurrent', 'CurrentMapScreen');
const app = swiftSource('TideCurrent', 'TideCurrentApp');
const paywall = swiftSource('TideCurrent', 'Subscriptions');
const client = swiftSource('TideDomain', 'MSILCurrentClient');
const updates = swiftSource('TideCurrent', 'PaidUpdates');
const tideClient = swiftSource('TideDomain', 'MSILTideClient');
const tideTable = swiftSource('TideDomain', 'TideTable');

test('location denied keeps the reason above the spot list picker', () => {
  assert.match(app, /if let locationReason \{[^\n]+\n\s+NavigationLink \{\s+FishingSpotPicker/);
  assert.match(app, /case \.denied: locationReason = "[^"]+釣り場を選んでください"/);
});

test('an offline current map keeps the selected arrows on the local outline and never goes blank', () => {
  assert.match(map, /let issue = isOffline \? PredictionIssue\.offline : current\?\.issue/);
  assert.match(map, /PredictionNotice\(issue: issue, topic: "潮流マップ", savedAt: current\?\.batch\?\.savedAt\) \{ retry \+= 1 \}/);
  assert.match(map, /if let prediction, !prediction\.points\.isEmpty \{\s*mapReading\(prediction, useOutline: issue != nil\)[\s\S]+?else if issue != nil \{[\s\S]+?CurrentMapPreview\(\)/);
  assert.match(map, /if useOutline \|\| ScreenshotDemo\.enabled \{\s*CurrentMapOutline\(points: prediction\.points\)/);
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
  assert.match(app, /if batch\.isSample \|\| issue != nil \|\| isOffline \{\s*Text\(displayTime\(current\.time\)\)/);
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
  assert.match(app, /let spot = chosenSpot\.flatMap[\s\S]+?Picker\("予測地点", selection: Binding\(get: \{ spot \}, set: \{ chosenSpot = \$0 \}\)\)[\s\S]+?CurrentMapScreen\(subscriptions: subscriptions, referenceSpot: spot, fishingSpot: fishingSpot/);
  assert.match(map, /currentReference: MSILCurrent\.Location\? \{ referenceSpot \?\? fishingSpot\?\.location \}/);
  assert.match(map, /mapReading\([^\n]+\n\s*if let point = currentReference\.flatMap\(\{ MSILCurrent\.nearestPoint\(to: \$0, in: prediction\.points\)/);
  assert.match(map, /hourControls\(marks: marks\(for: batch\)\)/);
  assert.match(map, /func marks\(for batch:[\s\S]+?batch\.predictions\.count == CurrentMapDay\.hours\.count[\s\S]+?let reference = currentReference \?\?[\s\S]+?CurrentMapDay\.marks\(for: reference, predictions: batch\.predictions\)/);
});

test('an empty tide table shows retry in both screens and has no saved timestamp', () => {
  const fixture = parseTideTable(JSON.stringify({ spotName: '東京', day: japanDay, events: [], hourly: [] }));
  assert.deepEqual([fixture.events.length, fixture.hourly.length], [0, 0]);
  assert.match(tideTable, /var isEmpty: Bool \{ events\.isEmpty && hourly\.isEmpty \}/);
  assert.match(app, /let empty = forecast\.tables\.first\?\.isEmpty \?\? true\s+tideStatus = \(predictionID, empty \? \.empty : nil, empty \? nil : forecast\.savedAt\)/);
  assert.match(map, /let table = forecast\.tables\.first\.flatMap \{ \$0\.isEmpty \? nil : \$0 \}\s+tideResult = \(day, fishingSpot\.id, table, table == nil \? \.empty : nil,\s*table == nil \? nil : forecast\.savedAt\)/);
  assert.match(map, /if let issue = isOffline \? PredictionIssue\.offline : tideResult\.issue \{\s*PredictionNotice\(issue: issue, topic: "潮見表", savedAt: tideResult\.savedAt\) \{ retry \+= 1 \}/);
  assert.match(tideClient, /for table in loaded where !table\.isEmpty/);
  assert.match(tideClient, /MSILTide\.prediction\(from: data, station: station, day: day\),\s*!table\.isEmpty/);
});

test('failed disk writes leave fetched current predictions usable without a saved timestamp', () => {
  assert.match(client, /let savedAt = await Self\.hourlyCache\.saveRecent\(slots, areaCode: area\.id\)\s*return Batch\(predictions: slots\.map\(\\\.prediction\), isSample: false, savedAt: savedAt\)/);
  assert.match(client, /func saveRecent[^\n]+-> Date\? \{[\s\S]+?return save\(Dictionary\(slots\.map/);
  assert.match(client, /private func save\(_ entries:[^\n]+-> Date\? \{\s*do \{\s*return MSILDiskCache\.save[^\n]+\n\s*\} catch \{[^}]+return nil/);
  assert.match(client, /enum MSILDiskCache[\s\S]+?try data\.write\(to: file, options: \.atomic\)\s*\} catch \{[^}]+return nil\s*\}\s*let savedAt = Date\.now/);
  assert.match(client, /defer \{ if changed, !Task\.isCancelled \{ savedAt = save\(cached, to: file\) \} \}/);
  assert.match(app, /PredictionNotice\(issue: shownIssue, topic: "潮流", savedAt: batch\?\.savedAt, retry: retry\)/);
  assert.match(map, /PredictionNotice\(issue: issue, topic: "潮流マップ", savedAt: current\?\.batch\?\.savedAt\)/);
  assert.doesNotMatch(map, /savedAt \?\? \.now/);
  assert.match(tideClient, /let savedAt = Cache\.save\(data, port: port, year: year\)[\s\S]+?return \(tables, savedAt\)/);
});

test('the bundled current-map preview is rendered before both the upgrade button and the price section', () => {
  assert.match(map, /else if plan == \.free \{\s*CurrentMapPreview\(\)\s*Button\("有料プランで見る"\)/);
  assert.match(map, /struct CurrentMapPreview[\s\S]+?tokyoBaySample\(\)[\s\S]+?Text\("表示例・東京湾 [^"]+"\)[\s\S]+?CurrentMapOutline\(points: prediction\.points\)/);
  assert.match(paywall, /struct Paywall[\s\S]+?Form \{\s*Section \{\s*CurrentMapPreview\(\)[\s\S]+?Section\("契約期間と料金"\)/);
});

test('live and offline map arrows expose an individual Japanese direction and speed, including slack', () => {
  assert.match(map, /Annotation\([\s\S]+?mapArrow\(point\)/);
  assert.match(map, /DemoBayMap\(points: points,[^\n]+\{ point in\s*mapArrow\(point\)/);
  assert.match(map, /private func mapArrow[\s\S]+?\.accessibilityElement\(children: \.ignore\)\s*\.accessibilityLabel\(currentArrowLabel\(point\)\)/);
  assert.doesNotMatch(map, /func currentArrow\(/);
  assert.match(app, /func currentArrowLabel[\s\S]+?"北"[\s\S]+?"西北西"[\s\S]+?if point\.speedKt == 0 \{ return "流れなし、0 ノット" \}[\s\S]+?return "\\\(directions\[index\]\)へ \\\(speed\) ノット"/);
});

test('current and tide readings display the provider credit and disclaimer alongside the values', () => {
  assert.match(app, /if batch != nil \{ MSILPredictionCredit\(\) \}/);
  assert.match(map, /private func mapReading[\s\S]+?speedLegend\s+MSILPredictionCredit\(\)/);
  assert.match(app, /struct MSILPredictionCredit[\s\S]+?海洋状況表示システム（海しる）API[\s\S]+?海上保安庁が保証したものではありません/);
  assert.match(app, /var summary: some View[\s\S]+?\} footer: \{\s*tideAttribution\(for: nextToday == nil && nextTomorrow != nil \? followingDay \?\? table : table\)/);
  assert.match(app, /private func tideAttribution\(for table: TideTable\)[\s\S]+?if let source = table\.attribution[\s\S]+?Link\(source\.text, destination: source\.url\)[\s\S]+?気象庁は加工後の表示内容を保証していません[\s\S]+?else if !isSample \{\s*MSILPredictionCredit\(\)/);
});

test('the widget credits each provider whose predictions are shown and decodes old snapshots', () => {
  const data = swiftSource('TideDomain', 'PaidPredictions');
  const widget = swiftSource('TideWidget', 'TideWidget');
  assert.match(data, /struct Tide: Codable, Sendable \{[^}]+public let isJMA: Bool\?/);
  assert.match(data, /Tide\(date: start\.addingTimeInterval[^\n]+\n\s*isJMA: table\.attribution != nil\)/);
  assert.match(widget, /let tides = data\.today\(at: entry\.date\) \?\? \[\]\s*let turn = data\.nextTurn\(at: entry\.date\)[\s\S]+?predictionCredit\(tides: tides, hasTurn: turn != nil\)/);
  assert.match(widget, /let hasMSIL = hasTurn \|\| tides\.contains \{ \$0\.isJMA == false \}\s*let hasJMA = tides\.contains \{ \$0\.isJMA == true \}\s*let hasLegacyTides = tides\.contains \{ \$0\.isJMA == nil \}/);
  assert.match(widget, /hasMSIL \? "海上保安庁・海しるAPI" : nil,\s*hasJMA \? "気象庁（加工）" : nil,\s*hasLegacyTides \? "潮汐の出典はアプリ参照" : nil[\s\S]+?Text\("\\\(sources\)（表示の保証なし）"\)/);
});
