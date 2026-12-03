import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import test from 'node:test';
import {
  catchCSV, currentAreaAt, notificationPlan, parseCurrentAreas, personalCatchStatistics,
  summarizeCatchPatterns, widgetTimeline,
} from './paid-features.mjs';
import { readFishingSpots, readProFishingSpots } from '../test/helpers/no-real-root.mjs';
import { currentMapCacheKey, currentMapHourlyTimes } from './tide-table.mjs';

test('counts fish by saved tide stage and speed step, ignoring missing and sample conditions', () => {
  assert.deepEqual(personalCatchStatistics([
    { count: 3, trend: 'rising', knots: 0 },
    { count: 1, trend: 'rising', knots: 0.49 },
    { count: 2, trend: 'falling', knots: 0.5 },
    { count: 2, trend: 'falling', knots: 0.99 },
    { count: 5, trend: 'unknown', knots: 1 },
    { count: 1, knots: 1.99 },
    { count: 6, knots: 2 },
    { count: 7, knots: 2.1, sample: true },
    { count: 8, knots: null },
    { count: 9, knots: -0.1 },
    { count: 10, knots: Infinity },
    { count: 20, trend: 'falling', sampleTide: true },
    { count: 0, trend: 'falling', knots: 1 },
  ]), { tide: { rising: 4, falling: 4 }, speed: [4, 4, 6, 6], topTides: ['rising', 'falling'] });
  assert.deepEqual(personalCatchStatistics([]).topTides, []);
  assert.deepEqual(personalCatchStatistics([{ count: 1, trend: 'falling' }]).topTides, ['falling']);
});

const rectangle = (west, south, east, north) =>
  [[west, south], [east, south], [east, north], [west, north], [west, south]];

const feature = (areaCode, coordinates, nameJa = '海域', type = 'Polygon') => ({
  type: 'Feature', properties: { areaCode, nameJa }, geometry: { type, coordinates },
});
const areaFixture = {
  type: 'FeatureCollection',
  features: [
    feature('02', [rectangle(136.67, 34.56, 137.1, 35.05)], '伊勢湾'),
    feature('K1', [rectangle(130, 30, 131, 31)]),
    feature('03', [rectangle(134.08, 34.37, 135.10, 34.65)], '瀬戸内海'),
    feature('04', [130, 30], '未対応', 'Point'),
    feature('05', [[[130, 30], [131, 30], [131, 31], [130, 31]]]),
    { type: 'Feature', properties: null, geometry: null },
    feature('02', [[rectangle(136.55, 34.60, 136.66, 34.80)]], '別名', 'MultiPolygon'),
  ],
};

test('keeps usable areas and merges polygons when other features are malformed', () => {
  const areas = parseCurrentAreas(areaFixture);
  assert.deepEqual(areas.map(({ id, name, polygons }) => [id, name, polygons.length]),
    [['02', '伊勢湾', 2], ['03', '瀬戸内海', 1]]);
  assert.throws(() => parseCurrentAreas({ ...areaFixture, features: areaFixture.features.slice(3, 6) }));
  assert.throws(() => parseCurrentAreas({ ...areaFixture, type: 'GeometryCollection' }));
});

test('looks up longitude and latitude inside an area, including edges, holes and disjoint polygons', () => {
  const tokyo = { id: '01', polygons: [[rectangle(139.675, 35.2083, 140.025, 35.6417)]] };
  // Synthetic geometry exercises holes and disjoint polygons independently of the authenticated feed.
  const fixture = { id: '99', polygons: [
    [rectangle(130, 32, 131, 33), rectangle(130.2, 32.2, 130.8, 32.8)],
    [[[132, 32], [133, 32], [132, 33], [132, 32]]],
  ] };
  const lookup = (longitude, latitude) => currentAreaAt({ longitude, latitude }, [tokyo, fixture])?.id;
  assert.equal(lookup(139.675, 35.6417), '01');
  assert.equal(lookup(139.85, 35.425), '01');
  assert.equal(lookup(139.6749, 35.425), '01');
  assert.equal(lookup(139.57, 35.425), undefined);
  assert.equal(lookup(130.1, 32.5), '99');
  assert.equal(lookup(130.5, 32.5), undefined);
  assert.equal(lookup(130.2, 32.5), '99');
  assert.equal(lookup(132.1, 32.1), '99');
  assert.equal(lookup(132.9, 32.9), undefined);
  assert.equal(lookup(35.425, 139.85), undefined);
  assert.equal(lookup(NaN, 35.425), undefined);
});

test('prefers containment, then the closest segment within 0.1 degrees', () => {
  const areas = [
    { id: '01', polygons: [[rectangle(0, 0, 1, 1)]] },
    { id: '02', polygons: [[rectangle(1.1, 0, 2, 1)]] },
  ];
  const lookup = (longitude, latitude) => currentAreaAt({ longitude, latitude }, areas)?.id;
  assert.equal(lookup(1.07, 0.5), '02');
  assert.equal(lookup(1.09, 0.5), '02');
  assert.equal(lookup(1.1, 0.5), '02');
  assert.equal(lookup(-0.1, 0.5), '01');
  assert.equal(lookup(2.08, 1.08), undefined);
  const inner = { id: '03', polygons: [[rectangle(0.55, 0.55, 0.75, 0.75)]] };
  assert.equal(currentAreaAt({ longitude: 0.5, latitude: 0.5 }, [inner, ...areas])?.id, '01');
});

test('keeps all four additional shore spot groups and distinct usable IDs', () => {
  const pro = JSON.parse(readProFishingSpots());
  assert.deepEqual(pro.map(group => group.area), ['伊勢湾', '瀬戸内海', '九州', '沖縄']);
  assert.ok(pro.every(group => group.spots.length === 10));
  const spots = [...JSON.parse(readFishingSpots()), ...pro].flatMap(group => group.spots);
  assert.equal(new Set(spots.map(spot => spot.id)).size, spots.length);
  assert.ok(spots.every(spot => spot.name && Number.isFinite(spot.latitude) && Math.abs(spot.latitude) <= 90 &&
    Number.isFinite(spot.longitude) && Math.abs(spot.longitude) <= 180));
});

const source = path => readFileSync(new URL('../' + path, import.meta.url), 'utf8');

test('routes production current requests only for the Tokyo Bay catalog', () => {
  const updates = source('Sources/TideCurrent/PaidUpdates.swift');
  assert.match(updates, /spotGroups = loadSpots\("tokyo-bay-fishing-spots"\)/);
  assert.match(updates, /tokyoBaySpotIDs = Set\(spotGroups\.flatMap\(\\\.spots\)\.map\(\\\.id\)\)/);
  assert.match(updates, /tokyoBaySpotIDs\.contains\(spot\.id\) \? \.tokyoBay : nil/);
  const tokyoIDs = new Set(JSON.parse(readFishingSpots()).flatMap(group => group.spots.map(spot => spot.id)));
  assert.equal(tokyoIDs.size, 20);
  assert.ok(JSON.parse(readProFishingSpots()).flatMap(group => group.spots).every(spot => !tokyoIDs.has(spot.id)));
});

test('plans advance alerts and replaces old at-turn requests with the same event ID', () => {
  const predictions = source('Sources/TideDomain/PaidPredictions.swift');
  const updates = source('Sources/TideCurrent/PaidUpdates.swift');
  assert.match(predictions, /notificationDate: Date \{ date\.addingTimeInterval\(-30 \* 60\) \}/);
  assert.match(predictions, /\.filter \{ \$0\.notificationDate > now && \$0\.date < expires \}/);
  assert.match(updates, /nextTriggerDate\(\) == event\.notificationDate/);
  assert.match(updates, /from: event\.notificationDate/);
  const now = Date.parse('2027-01-02T09:00:00+09:00');
  const lead = 30 * 60_000;
  const expires = now + 2 * lead;
  const due = { id: 'due', date: now + lead };
  const future = { id: 'future', date: due.date + 1 };
  assert.deepEqual(notificationPlan([due, future, { id: 'expired', date: expires }], now, expires, 0), [future]);
});

test('the widget excludes turns at or beyond subscription expiry', () => {
  const predictions = source('Sources/TideDomain/PaidPredictions.swift');
  assert.match(predictions, /turns\.first \{ \$0 > date && \$0 < expires \}/);
  const now = Date.parse('2027-01-02T09:00:00+09:00');
  const expires = now + 3600_000;
  const events = [now, expires, expires + 1].map(date => ({ date, turn: true }));
  assert.equal(widgetTimeline({ expires, tables: [], events }, now)[0].nextTurn, null);
});

test('the widget explains unavailable current coverage while older snapshots can still decode', () => {
  const predictions = source('Sources/TideDomain/PaidPredictions.swift');
  const updates = source('Sources/TideCurrent/PaidUpdates.swift');
  const widget = source('Sources/TideWidget/TideWidget.swift');
  assert.match(predictions, /public let currentSupported: Bool\?/);
  assert.match(updates, /currentSupported: Self\.currentArea\(for: spot\) != nil/);
  assert.match(widget, /data\.currentSupported == false[\s\S]+?Text\("東京湾の釣り場のみ"\)/);
});

test('saved spots remain identifiable while browsing by area', () => {
  const app = source('Sources/TideCurrent/TideCurrentApp.swift');
  assert.match(app, /if favoriteIDs\.contains\(spot\.id\) \{\s*Image\(systemName: "star\.fill"\)\.accessibilityLabel\("保存済み"\)/);
});

test('catch history identifies each trip by its Japan date and location', () => {
  const log = source('Sources/TideCurrent/CatchLogView.swift');
  assert.match(log, /func catchRow[\s\S]+?record\.date\.formatted\(tripDateFormat\)[\s\S]+?record\.spotName/);
  assert.match(log, /var tripDateFormat: Date\.FormatStyle \{\s*\.init\(date: \.abbreviated, time: \.shortened,[\s\S]+?timeZone: PaidPredictions\.calendar\.timeZone\)/);
  assert.equal([...log.matchAll(/catchRow\(record[),]/g)].length, 2);
  assert.match(log, /timeZone: PaidPredictions\.calendar\.timeZone/);
});

test('hourly fills only attach a disk modification date to an unchanged cached batch', () => {
  const client = source('Sources/TideDomain/MSILCurrentClient.swift');
  assert.match(client, /var savedAt: Date\? = nil\s+if reusedRecent, !Task\.isCancelled \{\s+savedAt = save\(cached, to: file\)\s+\} else if missing\.isEmpty \{\s+savedAt = try\? file\.resourceValues/);
  assert.match(client, /if changed, !Task\.isCancelled \{ savedAt = save\(cached, to: file\) \}/);
});

test('uses distinct daily current cache keys across future dates and areas', () => {
  const day = '2027-01-15';
  const hours = currentMapHourlyTimes(day);
  assert.equal(hours.length, 24);
  assert.equal(hours[0], '202701150000');
  assert.equal(hours.at(-1), '202701152300');
  assert.notEqual(currentMapCacheKey(day, '01'), currentMapCacheKey(day, '99'));
  assert.notEqual(currentMapCacheKey(day, '01'), currentMapCacheKey('2027-02-15', '01'));
});

test('exports UTF-8 BOM, Japanese headers, CRLF records and escaped spreadsheet text', () => {
  const empty = catchCSV([]);
  assert.deepEqual([...empty.subarray(0, 3)], [0xef, 0xbb, 0xbf]);
  assert.match(empty.toString('utf8'), /^\uFEFF"日時（日本時間）","釣り場",/);
  assert.equal(empty.toString('utf8').trimEnd().split(',').length, 17);
  assert.match(empty.toString('utf8'), /"潮流の種類","潮汐の種類"\r\n$/);
  const csv = catchCSV([[
    '2027-01-15T10:00:00+09:00', '四日市港', 34.964, 136.657, 'アジ', 22.5, 3, 'メモ, "朝"\n岸',
    '四日市', '上げ潮', '満潮', '11:00', '10:00', 0.5, 180, '予測', '予測',
  ], [' =2+2', '@SUM(1)', -2, null, '\t式', '+42', '-42']]);
  assert.equal(csv.subarray(0, empty.length).compare(empty), 0);
  assert.equal(csv.subarray(empty.length).toString('utf8'),
    '"2027-01-15T10:00:00+09:00","四日市港",34.964,136.657,"アジ",22.5,3,"メモ, ""朝""\n岸",' +
    '"四日市","上げ潮","満潮","11:00","10:00",0.5,180,"予測","予測"\r\n' +
    `"' =2+2","'@SUM(1)",-2,,"'\t式","'+42","'-42"\r\n`);
});

test('catch pattern summary picks the most frequent tide phase and time band and is hidden under 2 catches', () => {
  const jst = (day, hour, minute = 0) => Date.parse(`2026-11-${String(day).padStart(2, '0')}T${String(hour).padStart(2, '0')}:${String(minute).padStart(2, '0')}:00+09:00`);

  assert.equal(summarizeCatchPatterns([]), null);
  assert.equal(summarizeCatchPatterns([
    { date: jst(26, 7), tideTrend: 'falling', tideName: '大潮', currentSpeed: 0.8 },
  ]), null);

  const sample = [
    { date: jst(26, 6, 30), tideTrend: 'falling', tideName: '大潮', currentSpeed: 0.9 },
    { date: jst(25, 7, 15), tideTrend: 'falling', tideName: '大潮', currentSpeed: 1.0 },
    { date: jst(24, 8, 10), tideTrend: 'falling', tideName: '大潮', currentSpeed: 0.7 },
    { date: jst(23, 7, 45), tideTrend: 'falling', tideName: '中潮', currentSpeed: 0.8 },
    { date: jst(22, 16, 0), tideTrend: 'rising', tideName: '小潮', currentSpeed: 0.6 },
    { date: jst(21, 17, 20), tideTrend: 'rising', tideName: '小潮', currentSpeed: 0.1 },
  ];
  const summary = summarizeCatchPatterns(sample);
  assert.deepEqual(summary, {
    tidePhase: 'falling',
    tideName: '大潮',
    timeBand: '6〜9時',
    total: 6,
    topCount: 3,
    matchingIndices: [0, 1, 2],
    headline: '大潮・下げ・6〜9時',
    countText: '6件中3件',
  });

  const slackDominant = [
    { date: jst(26, 10, 50), tideTrend: 'rising', tideName: '中潮', nextTurnMinute: 660, currentSpeed: 0.5 },
    { date: jst(25, 11, 10), tideTrend: 'falling', tideName: '中潮', currentSpeed: 0.2 },
    { date: jst(24, 15, 0), tideTrend: 'rising', tideName: '大潮', currentSpeed: 1.2 },
  ];
  assert.equal(summarizeCatchPatterns(slackDominant).tidePhase, 'slack');
  assert.equal(summarizeCatchPatterns(slackDominant).headline, '中潮・潮止まり・9〜12時');
  assert.equal(summarizeCatchPatterns(slackDominant).countText, '3件中2件');

  const logSwift = source('Sources/TideCurrent/CatchLogView.swift');
  assert.match(logSwift, /catchPatternSection/);
  assert.match(logSwift, /PersonalCatches\.summarize\(/);
  assert.match(logSwift, /2件以上記録すると/);
  assert.match(logSwift, /\.accessibilityIdentifier\("catch-pattern-summary"\)/);
  assert.match(logSwift, /ForEach\(summary\.matchingIndices, id: \\.self\) \{ index in\s*let record = records\[index\]\s*Section \{\s*catchRow\(record, tideLabel: inputs\[index\]\.tideLabel\)/);
  assert.match(logSwift, /if let tideLabel \{\s*Text\(tideLabel\)/);
  const catchesSwift = source('Sources/TideDomain/PersonalCatches.swift');
  assert.match(catchesSwift, /var tideLabel: String \{\s*let pattern = Pattern\(self\)\s*return \[pattern\.tideName \?\? "潮回り不明", pattern\.tidePhase\?\.label \?\? "潮の向き不明"\]/);
  assert.match(catchesSwift, /let patterns = catches\.map\(Pattern\.init\)/);
  assert.match(logSwift, /NavigationLink\("この釣り場の潮見表"\) \{\s*CatchTideTableView\(record: record\)/);
  assert.match(logSwift, /near: record\.location, day: day, includeFollowingDay: false/);

  const entrySwift = source('Sources/TideCurrent/CatchEntryView.swift');
  assert.match(entrySwift, /sizePresets\s*=\s*\[15,\s*20,\s*25,\s*30,\s*40,\s*50\]/);
  assert.match(entrySwift, /sizePresetsRow/);
  assert.match(entrySwift, /\.accessibilityIdentifier\("size-preset-\\\(preset\)"\)/);
});

test('paywall trip example uses the shared window and appears before prices', () => {
  const paywall = source('Sources/TideCurrent/Subscriptions.swift');
  const example = paywall.indexOf('"paywall-trip-example"');
  assert.ok(example >= 0 && example < paywall.indexOf('Section("契約期間と料金")'));
  assert.match(paywall, /tripDate\.formatted\(dateFormat\)[^\n]*example\.timeRangeText/);
  assert.match(paywall, /example\.timeRangeText[^\n]*\n\s*\.font\([^\n]+\)\s*Text\(example\.shortReason\)/);
  assert.match(source('Sources/TideCurrent/TideCurrentApp.swift'), /Text\(window\.shortReason\)/);
  assert.match(paywall, /let day = PaidPredictions\.day\(tripDate\)/);
  assert.match(paywall, /MSILTideClient\(\)\.predictions\(for: spot, day: day/);
  assert.match(paywall, /loadedWindow = BestFishingWindow\.evaluate\(day: day, tideTable: tables\?\.first/);
});

test('CatchConditions.TideState exposes a public initializer when constructed from the app target', () => {
  const appDir = new URL('../Sources/TideCurrent/', import.meta.url);
  const usesTideStateInit = readdirSync(appDir)
    .filter(name => name.endsWith('.swift'))
    .some(name => readFileSync(new URL(name, appDir), 'utf8').includes('CatchConditions.TideState('));
  if (usesTideStateInit) {
    assert.match(source('Sources/TideDomain/CatchConditions.swift'), /struct TideState[\s\S]*?public init\(trend:/);
  }
});
