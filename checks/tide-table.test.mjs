import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import test from 'node:test';
import './app-store-metadata.test.mjs';
import './icon-candidates.test.mjs';
import './personal-features.test.mjs';
import './polish-r2.test.mjs';
import './publication-allowlist.test.mjs';
import './relay.test.mjs';
import './round4.test.mjs';
import {
  cachedCurrentEvents, currentAreaAt, notificationPlan, opensPaywall, personalCatchStatistics, widgetTimeline,
} from './paid-features.mjs';
import { readCurrentSample, readFishingSpots, readSample, readStoreKitConfig } from '../test/helpers/no-real-root.mjs';
import {
  currentMapCacheKey, currentMapHourlyTimes, currentMapMarks, currentMapSpeedStep,
  currentTimeStrip, dailyHighLow, nearestCurrentPoint, nextTurn, parseCurrent, parseTideTable,
  nearestTideStation, parseMSILTide, parseMSILTideStations,
  roundedCatchLocation, tideState, validateCatchEntry,
} from './tide-table.mjs';

const day = '2026-11-26';
const tokyoBaySpot = { latitude: 35.282, longitude: 139.737 };
const empty = { spotName: '東京港', day, hourly: [], events: [] };
const encode = input => parseTideTable(JSON.stringify(input));

test('finds a flat slack and a turn across Japan midnight without comparing across cache gaps', () => {
  const spot = { ...tokyoBaySpot, id: 'saved' };
  const predictions = [
    ['202611262100', 0, 1], ['202611262200', 0, 0.2], ['202611262300', 0, 0.2],
    ['202611270000', 180, 1], ['202611270200', 0, 1], ['202611270300', 0, 0.1],
  ].map(([time, direction, speedKt]) => ({ time, points: [{ location: spot, direction, speedKt }] }));
  const slack = Date.parse('2026-11-26T22:00:00+09:00');
  const turn = Date.parse('2026-11-27T00:00:00+09:00');
  assert.deepEqual(cachedCurrentEvents(spot, [...predictions, predictions[0]].reverse()), [
    { id: 'current-alert.saved.' + slack / 1000, date: slack, turn: false, slack: true },
    { id: 'current-alert.saved.' + turn / 1000, date: turn, turn: true, slack: true },
  ]);
  assert.deepEqual(cachedCurrentEvents(spot, [predictions[0]]), []);
});

test('keeps Japan midnight at a month boundary and does not use North American DST', () => {
  const now = Date.UTC(2026, 9, 31, 14, 59);
  const midnight = Date.UTC(2026, 9, 31, 15);
  const followingMidnight = Date.UTC(2026, 10, 1, 15);
  const expires = followingMidnight + 1;
  const days = ['2026-10-31', '2026-11-01', '2026-11-02'];
  const tables = days.map((tableDay, minute) => ({
    day: tableDay, events: [{ minute, kind: 'high' }],
  }));
  assert.deepEqual(widgetTimeline({ expires, tables, events: [] }, now).slice(0, 3), [
    { date: now, tides: tables[0].events, nextTurn: null },
    { date: midnight, tides: tables[1].events, nextTurn: null },
    { date: followingMidnight, tides: tables[2].events, nextTurn: null },
  ]);
  const times = currentMapHourlyTimes(days[1]);
  assert.equal(times.length, 24);
  assert.equal(times[0], '202611010000');
  assert.equal(times.at(-1), '202611012300');
});

test('keeps a stopped current and distinguishes it from missing prediction points', () => {
  const point = { location: tokyoBaySpot, direction: 360, speedKt: 0 };
  const stopped = { time: '202612010000', points: [point] };
  assert.deepEqual(currentTimeStrip(tokyoBaySpot, [stopped]), [
    { time: stopped.time, point, isSlack: true, isTurn: false },
  ]);
  assert.deepEqual(currentTimeStrip(tokyoBaySpot, []), []);
  assert.throws(() => currentTimeStrip(tokyoBaySpot, [{ ...stopped, points: [] }]), /Missing current points/);
  assert.equal(nearestCurrentPoint(tokyoBaySpot, []), null);
});

test('keeps the first supplied area for an exact tie within the shore buffer', () => {
  const area = (id, left, right) => ({
    id, polygons: [[[[left, 0], [right, 0], [right, 1], [left, 1], [left, 0]]]],
  });
  const west = area('01', 0, 1);
  const east = area('02', 1.125, 2);
  const midpoint = { latitude: 0.5, longitude: 1.0625 };
  assert.equal(currentAreaAt(midpoint, [west, east]), west);
  assert.equal(currentAreaAt(midpoint, [east, west]), east);
});

test('keeps a catch with missing tide data and aggregates only its available current', () => {
  assert.deepEqual(personalCatchStatistics([]), {
    tide: { rising: 0, falling: 0 }, speed: [0, 0, 0, 0], topTides: [],
  });
  assert.deepEqual(personalCatchStatistics([{ count: 2, trend: null, sampleTide: null, knots: 0 }]), {
    tide: { rising: 0, falling: 0 }, speed: [2, 0, 0, 0], topTides: [],
  });
  const entry = readFileSync(new URL('../Sources/TideCurrent/CatchEntryView.swift', import.meta.url), 'utf8');
  assert.match(entry, /return try await MSILTideClient\(\)\.predictions/);
  assert.match(entry, /catch \{\s*tideTable = nil\s*tideIssue = PredictionIssue\(error\)/);
  assert.match(entry, /context\.insert\(record\)[\s\S]*try context\.save\(\)\s*if isPro, !ScreenshotDemo\.enabled, let tideIssue/);
  assert.match(entry, /潮汐を取得できませんでした。保存した釣果は記録から確認できます/);
});

test('uses Japanese recovery copy without interpolating raw errors in Swift UI literals', () => {
  const directory = new URL('../Sources/TideCurrent/', import.meta.url);
  const sources = readdirSync(directory).filter(name => name.endsWith('.swift')).map(name =>
    readFileSync(new URL(name, directory), 'utf8'));
  for (const line of sources.join('\n').split('\n')) {
    if (/\blogger\./i.test(line)) continue;
    if (line.includes('"')) {
      assert.doesNotMatch(line, /localizedDescription|failureReason|\\\([^\n]*\berror\b/i);
    }
  }
  const source = sources.join('\n');
  assert.match(source, /位置情報がオフです。釣り場を選んでください/);
  assert.match(source, /位置情報が制限されています。釣り場を選んでください/);
  assert.match(source, /case \.offline: "インターネットに接続できません。"/);
  assert.match(source, /case \.failed: "\\\(topic\)を取得できませんでした。"/);
  assert.match(source, /Button\("もう一度読み込む", action: retry\)/);
  assert.match(source, /釣果はまだありません。最初の釣果を記録してください/);
});

test('deduplicates notifications, keeps the earliest future slots and counts other pending requests', () => {
  const lead = 30 * 60_000;
  const upcoming = Array.from({ length: 70 }, (_, index) => ({ id: String(index), date: lead + 100 + index }));
  const input = [...upcoming, upcoming[0], { id: 'past', date: 99 + lead }].reverse();
  assert.deepEqual(notificationPlan(input, 99, lead + 200, 0), upcoming.slice(0, 64));
  assert.deepEqual(notificationPlan(input, 99, lead + 200, 61), upcoming.slice(0, 3));
  assert.deepEqual(notificationPlan(input, 100, lead + 103, 0), upcoming.slice(1, 3));
  assert.deepEqual(notificationPlan(input, 99, lead + 200, 64), []);
});

test('widget changes tide day at Japan midnight and advances at the turn and subscription expiry', () => {
  const now = Date.parse('2026-11-26T23:30:00+09:00');
  const midnight = Date.parse('2026-11-27T00:00:00+09:00');
  const turn = Date.parse('2026-11-27T02:00:00+09:00');
  const expires = Date.parse('2026-11-27T03:00:00+09:00');
  const today = [{ minute: 100, kind: 'high' }];
  const tomorrow = [{ minute: 150, kind: 'low' }];
  const input = {
    expires,
    tables: [{ day, events: today }, { day: '2026-11-27', events: tomorrow }],
    events: [{ date: midnight, turn: false }, { date: turn, turn: true },
      { date: expires, turn: true }, { date: expires + 3600000, turn: true }],
  };
  assert.deepEqual(widgetTimeline(input, now), [
    { date: now, tides: today, nextTurn: turn },
    { date: midnight, tides: tomorrow, nextTurn: turn },
    { date: turn, tides: tomorrow, nextTurn: null },
    { date: expires, tides: null, nextTurn: null },
  ]);
  assert.deepEqual(widgetTimeline({ ...input, tables: [] }, now)[0], { date: now, tides: null, nextTurn: turn });
  assert.deepEqual(widgetTimeline(input, expires), [{ date: expires, tides: null, nextTurn: null }]);
});

test('opens the paywall only for a free plan requesting a locked action', () => {
  assert.equal(opensPaywall('free', 'lockedMap'), true);
  assert.equal(opensPaywall('free', 'notificationToggle', true), true);
  assert.equal(opensPaywall('free', 'notificationToggle', false), false);
  assert.equal(opensPaywall('free', 'widget'), false);
  assert.equal(opensPaywall('pro', 'lockedMap'), false);
  assert.equal(opensPaywall('pro', 'notificationToggle', true), false);
});

test('local StoreKit config offers two provisional Japan prices and a yearly 14-day trial', () => {
  const config = JSON.parse(readStoreKitConfig());
  const [group] = config.subscriptionGroups;
  const byPeriod = new Map(group.subscriptions.map(product => [product.recurringSubscriptionPeriod, product]));
  const yearly = byPeriod.get('P1Y');
  const monthly = byPeriod.get('P1M');
  assert.equal(config.settings._storefront, 'JPN');
  assert.equal(group.subscriptions.length, 2);
  assert.equal(yearly.displayPrice, '4000');
  assert.equal(monthly.displayPrice, '500');
  assert.match(yearly.referenceName, /仮の値/);
  assert.match(monthly.referenceName, /仮の値/);
  assert.equal(yearly.introductoryOffer.paymentMode, 'free');
  assert.equal(yearly.introductoryOffer.subscriptionPeriod, 'P2W');
  assert.equal(yearly.introductoryOffer.numberOfPeriods, 1);
  assert.equal(monthly.introductoryOffer, null);
});

test('converts the portal minute series to hourly heights and midpoint tide turns', () => {
  const station = { code: '0114', name: '根室' };
  const tide = Array(1440).fill(20);
  tide.fill(65, 250, 254);
  tide.fill(-5, 699, 703);
  const response = { time: '2026-11-26T12:00:00Z', interval: 60, stationCode: station.code, tide };
  const parsed = parseMSILTide(JSON.stringify(response), station, day);
  assert.equal(parsed.spotName, station.name);
  assert.deepEqual(parsed.hourly, Array.from({ length: 24 }, (_, hour) => ({
    minute: hour * 60, heightCm: tide[hour * 60],
  })));
  const low = { minute: 700, heightCm: -5, kind: 'low' };
  assert.deepEqual(parsed.events, [{ minute: 251, heightCm: 65, kind: 'high' }, low]);
  assert.deepEqual(nextTurn(parsed, day, 251), low);
  assert.equal(nextTurn(parsed, day, 700), null);
  const rising = { ...response, interval: undefined, tide: Array.from({ length: 1440 }, (_, index) => index) };
  assert.deepEqual(parseMSILTide(JSON.stringify(rising), station, day).events, []);
  for (const invalid of [
    { stationCode: '114' }, { interval: 1 }, { tide: tide.slice(1) }, { tide: [1.5, ...tide.slice(1)] },
  ]) {
    assert.throws(() => parseMSILTide(JSON.stringify({ ...response, ...invalid }), station, day));
  }
});

test('maps bundled fishing spots to the closest portal station using longitude then latitude', () => {
  const groups = JSON.parse(readFishingSpots());
  assert.equal(groups.length, 4);
  const spots = groups.flatMap(group => group.spots);
  assert.equal(spots.length, 20);
  assert.equal(new Set(spots.map(spot => spot.id)).size, spots.length);

  // Synthetic station codes and locations exercise the portal shape without network access.
  const feature = (stationCode, nameJa, coordinates) => ({
    type: 'Feature', geometry: { type: 'Point', coordinates }, properties: { stationCode, nameJa, nameEn: '' },
  });
  const features = [
    feature('0002', '東京', [139.8, 35.62]),
    feature('0001', '東京', [139.8, 35.62]),
    feature('0010', '横須賀', [139.68, 35.29]),
    feature('0020', '木更津', [139.91, 35.39]),
  ];
  const stations = parseMSILTideStations(JSON.stringify({ type: 'FeatureCollection', features }));
  for (const id of ['wakasu', 'umikaze', 'kisarazu']) {
    const spot = spots.find(entry => entry.id === id);
    assert.equal(nearestTideStation(spot, stations).name, spot.nearestTideStation);
  }
  assert.equal(nearestTideStation(spots[0], stations).code, '0001');
  assert.equal(nearestTideStation({ latitude: 95, longitude: 139 }, stations), null);
  assert.equal(nearestTideStation(spots[0], []), null);
  assert.ok(spots.every(spot => Number.isFinite(spot.latitude) && Number.isFinite(spot.longitude) &&
    spot.latitude > 35 && spot.latitude < 36 && spot.longitude > 139 && spot.longitude < 141 &&
    spot.name.trim() && spot.nearestTideStation.trim()));
  for (const invalid of [[features[0], features[0]], [feature('0001', '東京', [35.62, 139.8])], []]) {
    assert.throws(() => parseMSILTideStations(JSON.stringify({ features: invalid })));
  }
});

test('parses the bundled sample with one height for each hour', () => {
  const table = parseTideTable(readSample());
  assert.equal(table.day, day);
  assert.equal(table.spotName, '東京湾・東京港');
  assert.deepEqual(table.hourly.map(row => row.minute), Array.from({ length: 24 }, (_, hour) => hour * 60));
  assert.equal(table.hourly[9].heightCm, 90);
  assert.equal(nextTurn(table, day, 9 * 60).minute, 699);
});

test('maps knot ranges to four arrow lengths and colors', () => {
  assert.deepEqual([0, 0.49, 0.5, 0.99, 1, 1.99, 2, 6].map(currentMapSpeedStep),
    [0, 0, 1, 1, 2, 2, 3, 3]);
  assert.ok(parseCurrent(readCurrentSample()).every(point => Number.isInteger(currentMapSpeedStep(point.speedKt))));
});

test('requests each Tokyo Bay hour once on the selected Japanese calendar day', () => {
  const times = currentMapHourlyTimes('2028-02-29');
  assert.equal(times.length, 24);
  assert.equal(new Set(times).size, 24);
  times.forEach((time, hour) => {
    assert.equal(time, String(202802290000 + hour * 100));
  });
  assert.equal(currentMapHourlyTimes('2028-03-01')[0], '202803010000');
  for (const invalidDay of ['2026-02-29', '2026-11-26\n', '../2026-11-26']) {
    assert.throws(() => currentMapHourlyTimes(invalidDay));
    assert.throws(() => currentMapCacheKey(invalidDay));
  }
});

test('uses distinct persistent cache files for adjacent Tokyo Bay days', () => {
  assert.equal(currentMapCacheKey(day), 'msil-v3-01-2026-11-26.json');
  assert.equal(currentMapCacheKey('2026-11-27'), 'msil-v3-01-2026-11-27.json');
});

test('places slack and turn marks at their hour fractions and omits marks for the sample hour', () => {
  const predictions = currentMapHourlyTimes(day).map((time, hour) => ({
    time,
    points: [{
      location: tokyoBaySpot,
      direction: hour === 23 ? 0 : hour < 5 ? 0 : 180,
      speedKt: [0, 11, 19].includes(hour) ? 0 : 1,
    }],
  }));
  assert.deepEqual(currentMapMarks(tokyoBaySpot, [...predictions].reverse()), [
    { hour: 0, position: 0, isSlack: true, isTurn: false },
    { hour: 5, position: 5 / 23, isSlack: true, isTurn: true },
    { hour: 11, position: 11 / 23, isSlack: true, isTurn: false },
    { hour: 19, position: 19 / 23, isSlack: true, isTurn: false },
    { hour: 23, position: 1, isSlack: true, isTurn: true },
  ]);
  const coincident = predictions.map(({ time, points: [point] }, hour) => ({
    time, points: [{ ...point, speedKt: hour === 23 ? 0 : 1 }],
  }));
  assert.deepEqual(currentMapMarks(tokyoBaySpot, coincident).at(-1),
    { hour: 23, position: 1, isSlack: true, isTurn: true });
  assert.deepEqual(currentMapMarks(tokyoBaySpot, [predictions[6]]), []);
});

test('marks each slack in a semidiurnal day, including minima before a sampled turn', () => {
  const predictions = currentMapHourlyTimes(day).map((time, hour) => {
    const speed = 1.5 * Math.sin(2 * Math.PI * hour / 12.42);
    return { time, points: [{ location: tokyoBaySpot, direction: speed < 0 ? 180 : 0, speedKt: Math.abs(speed) }] };
  });
  const marks = currentMapMarks(tokyoBaySpot, predictions);
  assert.deepEqual(marks.filter(mark => mark.isSlack).map(mark => mark.hour), [0, 6, 7, 12, 13, 19, 23]);
  assert.deepEqual(marks.filter(mark => mark.isTurn).map(mark => mark.hour), [7, 13, 19]);
});

test('lists the selected day’s high and low events in chronological order', () => {
  const high = { minute: 250, kind: 'high', heightCm: 189 };
  const low = { minute: 699, kind: 'low', heightCm: -2.5 };
  const table = encode({ ...empty, events: [low, high] });
  assert.deepEqual(dailyHighLow(table, day), [high, low]);
  assert.deepEqual(dailyHighLow(table, '2026-11-27'), []);
});

test('selects the first event strictly after the given minute', () => {
  const table = parseTideTable(readSample());
  assert.equal(nextTurn(table, day, 249).kind, 'high');
  assert.equal(nextTurn(table, day, 250).minute, 699);
  assert.equal(nextTurn(table, day, 699).minute, 1092);
  assert.equal(nextTurn(table, day, 1092), null);
  assert.equal(nextTurn(table, '2026-11-27', 0), null);
});

test('snapshots the tide before and at a turn on the catch day', () => {
  const table = parseTideTable(readSample());
  for (const [minute, trend, turn] of [
    [249, 'rising', 'high'], [250, 'falling', 'low'],
    [698, 'falling', 'low'], [699, 'rising', 'high'],
  ]) {
    assert.deepEqual(tideState(table, day, minute), {
      trend, nextTurn: nextTurn(table, day, minute),
    });
    assert.equal(tideState(table, day, minute).nextTurn.kind, turn);
  }
  assert.deepEqual(tideState(table, day, 1092), { trend: 'falling', nextTurn: null });
  assert.equal(tideState(table, day, 1380), null);
  assert.equal(tideState(table, day, -1), null);
  assert.equal(tideState(table, '2026-11-27', 360), null);
  const hourly = [{ minute: 0, heightCm: 10 }, { minute: 120, heightCm: 5 }];
  assert.equal(tideState(encode({ ...empty, hourly }), day, 60), null);
});

test('rounds different Tokyo Bay positions to the same approximate kilometre cell', () => {
  const location = roundedCatchLocation(tokyoBaySpot);
  assert.equal(location.latitude, 35.28);
  assert.deepEqual(roundedCatchLocation({ latitude: 35.283, longitude: 139.738 }), location);
  assert.notEqual(location.longitude, tokyoBaySpot.longitude);
  const nextCell = roundedCatchLocation({ latitude: 35.282, longitude: 139.751 });
  const kilometres = Math.abs(nextCell.longitude - location.longitude) * 111.2 *
    Math.cos(location.latitude * Math.PI / 180);
  assert.ok(kilometres >= 1 && kilometres <= 1.2);
  assert.deepEqual(roundedCatchLocation({ latitude: 0, longitude: 180 }), { latitude: 0, longitude: -180 });
  assert.deepEqual(roundedCatchLocation({ latitude: 90, longitude: 160 }), { latitude: 90, longitude: 0 });
  assert.equal(roundedCatchLocation({ latitude: 91, longitude: 0 }), null);
});

test('validates required catch fields and accepts fixed or custom species', () => {
  const now = Date.UTC(2026, 10, 27);
  const entry = { date: now, now, spot: tokyoBaySpot, species: 'アジ', size: 22.5, count: 1 };
  assert.equal(validateCatchEntry(entry), 'アジ');
  assert.equal(validateCatchEntry({ ...entry, species: '　オオモンハタ  ', size: 0.1, count: 999 }), 'オオモンハタ');
  for (const [field, values] of Object.entries({
    date: [NaN, Infinity, now + 1],
    spot: [null, { latitude: 0, longitude: -181 }],
    species: ['', '　', 'ア\nジ', '魚'.repeat(25)],
    size: [undefined, NaN, Infinity, 0, 1000, '12'],
    count: [undefined, 0, 2.5, 1000, '2'],
  })) {
    for (const value of values) {
      assert.throws(() => validateCatchEntry({ ...entry, [field]: value }), { message: field });
    }
  }
});

test('handles empty series and rejects invalid reference minutes', () => {
  assert.deepEqual(dailyHighLow(encode(empty), day), []);
  assert.equal(nextTurn(encode(empty), day, 0), null);
  const table = parseTideTable(readSample());
  for (const minute of [-1, 1440, 0.5, NaN, '540']) {
    assert.equal(nextTurn(table, day, minute), null);
  }
});

test('rejects malformed tables, duplicate times and invalid readings', () => {
  for (const json of ['', '{', 'null', '{}']) assert.throws(() => parseTideTable(json));
  const height = { minute: 0, heightCm: 10 };
  const event = { ...height, kind: 'high' };
  for (const invalid of [
    { spotName: '　' },
    { day: '2026-11-26\n' },
    { day: '2026-02-29' },
    { day: '0000-01-01' },
    { hourly: null },
    { hourly: [height, height] },
    { hourly: [{ ...height, minute: 2 }] },
    { hourly: [{ ...height, heightCm: '10' }] },
    { events: [{ ...event, kind: 'unknown' }] },
    { events: [{ ...event, minute: 1440 }] },
    { events: [event, { ...event, kind: 'low' }] },
  ]) {
    assert.throws(() => encode({ ...empty, ...invalid }));
  }
  assert.equal(encode({ ...empty, day: '2028-02-29' }).day, '2028-02-29');
});

test('parses all 41 bundled MSIL points using the real currentSpeedMs field', () => {
  const points = parseCurrent(readCurrentSample());
  assert.equal(points.length, 41);
  assert.equal(new Set(points.map(point => JSON.stringify(point.location))).size, 41);
  assert.deepEqual(points.at(-1), {
    location: { longitude: 139.736667, latitude: 35.281667 },
    direction: 321.96,
    speedMs: 0.84,
    speedKt: 1.64,
  });
});

test('selects the nearest MSIL point using geographic distance', () => {
  const points = parseCurrent(readCurrentSample());
  assert.equal(nearestCurrentPoint(tokyoBaySpot, points), points.at(-1));
  assert.equal(nearestCurrentPoint(points[2].location, points), points[2]);
  const acrossDateLine = { location: { latitude: 0, longitude: -179 } };
  assert.equal(nearestCurrentPoint({ latitude: 0, longitude: 179 }, [
    { location: { latitude: 0, longitude: 170 } }, acrossDateLine,
  ]), acrossDateLine);
  assert.equal(nearestCurrentPoint(tokyoBaySpot, []), null);
  assert.equal(nearestCurrentPoint({ latitude: 91, longitude: 0 }, points), null);
});

test('orders readings, marks the start of a flat minimum and detects turns over 90 degrees', () => {
  const directions = [350, 10, 100, 200, 200];
  const speeds = [0.5, 0.1, 0.1, 0.4, 0.5];
  const predictions = directions.map((direction, index) => ({
    time: `202611270${index + 4}00`,
    points: [
      { location: { latitude: 35.6, longitude: 139.9 }, direction: 0, speedKt: 0 },
      { location: tokyoBaySpot, direction, speedKt: speeds[index] },
    ],
  }));
  const rows = currentTimeStrip(tokyoBaySpot, [...predictions].reverse());
  assert.deepEqual(rows.map(row => row.time), predictions.map(item => item.time));
  assert.deepEqual(rows.map(row => row.point.direction), directions);
  assert.deepEqual(rows.map(row => row.point.speedKt), speeds);
  assert.deepEqual(rows.map(row => row.isSlack), [false, true, false, true, false]);
  assert.deepEqual(rows.map(row => row.isTurn), [false, false, false, true, false]);
  assert.deepEqual(currentTimeStrip(tokyoBaySpot, []), []);
  assert.throws(() => currentTimeStrip(tokyoBaySpot, [predictions[0], predictions[0]]));
  assert.throws(() => currentTimeStrip(tokyoBaySpot, [{ ...predictions[0], time: 'invalid' }]));
  assert.throws(() => currentTimeStrip(tokyoBaySpot, [{ ...predictions[0], points: [] }]));
});

test('marks only the low hour of a three-reading window with a flat shoulder', () => {
  const times = ['202611262330', '202611270030', '202611270130'];
  const predictions = times.map((time, index) => ({
    time,
    points: [{ location: tokyoBaySpot, direction: 10, speedKt: index === 2 ? 0.1 : 1 }],
  }));
  const rows = currentTimeStrip(tokyoBaySpot, predictions);
  assert.deepEqual(rows.filter(row => row.isSlack).map(row => row.time), [times[2]]);
  const steady = predictions.map(({ time, points: [point] }) => ({
    time, points: [{ ...point, speedKt: 1 }],
  }));
  assert.equal(currentTimeStrip(tokyoBaySpot, steady).some(row => row.isSlack), false);
});

test('rejects invalid MSIL collections, point geometry and properties', () => {
  for (const json of ['{', 'null', '{}', '{"type":"FeatureCollection","features":[]}']) {
    assert.throws(() => parseCurrent(json));
  }
  const collection = JSON.parse(readCurrentSample());
  const feature = collection.features[0];
  const { geometry, properties } = feature;
  for (const invalid of [
    { ...feature, type: 'Point' },
    { ...feature, geometry: { ...geometry, type: 'LineString' } },
    { ...feature, geometry: { ...geometry, coordinates: [35.6, 139.8] } },
    { ...feature, geometry: { ...geometry, coordinates: [139.8] } },
    { ...feature, properties: { ...properties, currentDirection: 361 } },
    { ...feature, properties: { ...properties, currentSpeedKt: -0.1 } },
    { ...feature, properties: { ...properties, currentSpeedMs: '0.04' } },
    { ...feature, properties: { ...properties, currentSpeedMs: undefined, currentSpeedMS: 0.04 } },
  ]) {
    assert.throws(() => parseCurrent(JSON.stringify({ ...collection, features: [invalid] })));
  }
});
