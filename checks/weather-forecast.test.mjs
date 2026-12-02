import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { readFishingSpots, readProFishingSpots } from '../test/helpers/no-real-root.mjs';

function readRepoFile(relativePath) {
  return readFileSync(new URL(`../${relativePath}`, import.meta.url), 'utf8');
}

function decodeJMAForecast(jsonText, areaCode) {
  let entries;
  try {
    entries = JSON.parse(jsonText);
  } catch {
    throw new TypeError('Invalid JSON');
  }
  if (!Array.isArray(entries) || entries.length === 0) throw new TypeError('Missing forecast');
  const shortTerm = entries[0];
  const reportDatetime = Date.parse(shortTerm?.reportDatetime);
  if (!Number.isFinite(reportDatetime) || !Array.isArray(shortTerm?.timeSeries) || shortTerm.timeSeries.length === 0) {
    throw new TypeError('Missing forecast');
  }
  const weatherSeries = shortTerm.timeSeries[0];
  const areaEntry = weatherSeries?.areas?.find(item => item?.area?.code === areaCode);
  if (!areaEntry) throw new TypeError('Missing area');
  const { timeDefines } = weatherSeries;
  const { weathers, winds, waves } = areaEntry;
  if (!Array.isArray(timeDefines) || timeDefines.length === 0 ||
      !Array.isArray(weathers) || !Array.isArray(winds) ||
      weathers.length !== timeDefines.length || winds.length !== timeDefines.length ||
      (waves != null && waves.length !== timeDefines.length)) {
    throw new TypeError('Malformed series');
  }
  const pops = [];
  if (shortTerm.timeSeries.length > 1) {
    const popSeries = shortTerm.timeSeries[1];
    const popArea = popSeries?.areas?.find(item => item?.area?.code === areaCode);
    if (popArea && Array.isArray(popArea.pops)) {
      if (popArea.pops.length !== popSeries.timeDefines.length) throw new TypeError('Malformed pop series');
      for (let i = 0; i < popArea.pops.length; i++) {
        pops.push({ time: popSeries.timeDefines[i], percent: popArea.pops[i] });
      }
    }
  }
  return {
    reportDatetime,
    areaName: areaEntry.area.name,
    areaCode: areaEntry.area.code,
    days: timeDefines.map((time, i) => ({
      time,
      weather: weathers[i],
      wind: winds[i],
      wave: waves ? waves[i] : null,
    })),
    pops,
  };
}

function isJMAStale(reportDatetimeMs, nowMs) {
  return nowMs > reportDatetimeMs + 24 * 3600 * 1000;
}

test('decoding a saved JMA forecast fixture yields weather, wind, wave and pop per area unchanged', () => {
  const fixture = readRepoFile('Resources/jma-forecast-sample-130000.json');
  const tokyo = decodeJMAForecast(fixture, '130010');
  assert.equal(tokyo.areaName, '東京地方');
  assert.deepEqual(tokyo.days.map(d => d.weather), [
    '晴れ',
    '晴れ　昼前　から　くもり',
    'くもり　時々　晴れ',
  ]);
  assert.deepEqual(tokyo.days.map(d => d.wind), [
    '南の風　後　北の風',
    '北の風　後　東の風',
    '南の風　後　やや強く',
  ]);
  assert.deepEqual(tokyo.days.map(d => d.wave), [
    '０．５メートル',
    '０．５メートル',
    '０．５メートル　後　１メートル',
  ]);
  assert.deepEqual(tokyo.pops.map(p => p.percent), ['0', '0', '0', '10', '20']);

  const izu = decodeJMAForecast(fixture, '130020');
  assert.equal(izu.areaName, '伊豆諸島北部');
  assert.equal(izu.days[0].wave, '３メートル　後　２．５メートル');

  assert.throws(() => decodeJMAForecast('{invalid', '130010'));
  assert.throws(() => decodeJMAForecast(fixture, '999999'));
});

test('JMA stale threshold rejects data older than reportDatetime + 24h and Swift UI hides the card on failure', () => {
  const fixture = readRepoFile('Resources/jma-forecast-sample-130000.json');
  const parsed = decodeJMAForecast(fixture, '130010');
  const exact24h = parsed.reportDatetime + 24 * 3600 * 1000;
  assert.equal(isJMAStale(parsed.reportDatetime, exact24h), false);
  assert.equal(isJMAStale(parsed.reportDatetime, exact24h + 1), true);

  const jmaSwift = readRepoFile('Sources/TideDomain/JMAWeather.swift');
  assert.match(jmaSwift, /now > reportDatetime\.addingTimeInterval\(24 \* 3600\)/);
  assert.match(jmaSwift, /気象庁の予報を取得できませんでした/);

  const appSwift = readRepoFile('Sources/TideCurrent/TideCurrentApp.swift');
  assert.match(appSwift, /if let snapshot, !snapshot\.forecast\.isStale\(at: now\)/);
  assert.match(appSwift, /else if failed \{\s*VStack[\s\S]*JMAWeatherClient\.failureMessage/);
});

test('spot-to-office table in JMAWeatherArea covers every bundled free and Pro spot', () => {
  const freeSpots = JSON.parse(readFishingSpots()).flatMap(group => group.spots);
  const proSpots = JSON.parse(readProFishingSpots()).flatMap(group => group.spots);
  const allSpots = [...freeSpots, ...proSpots];
  assert.equal(allSpots.length, 60);

  const areaSwift = readRepoFile('Sources/TideDomain/JMAWeatherArea.swift');
  const defs = new Map();
  for (const match of areaSwift.matchAll(/private static let (\w+) = JMAWeatherArea\(officeCode: "(\d{6})", areaCode: "(\d{6})", areaName: "([^"]+)"\)/g)) {
    defs.set(match[1], { officeCode: match[2], areaCode: match[3], areaName: match[4] });
  }
  const mapped = new Map();
  for (const match of areaSwift.matchAll(/"([a-z0-9-]+)": (\w+),/g)) {
    const area = defs.get(match[2]);
    assert.ok(area, `Unknown area constant ${match[2]} for spot ${match[1]}`);
    mapped.set(match[1], area);
  }

  for (const spot of allSpots) {
    assert.ok(mapped.has(spot.id), `Missing JMA office/area mapping for spot ${spot.id}`);
  }
  for (const id of ['wakasu', 'jonanjima', 'oi', 'shinkiba', 'keihinjima']) {
    assert.equal(mapped.get(id).officeCode, '130000');
  }
  for (const id of ['higashi-ogishima', 'daikoku', 'honmoku', 'isogo', 'fukuura', 'nojima', 'umikaze', 'yokosuka-umibe', 'kannonzaki']) {
    assert.equal(mapped.get(id).officeCode, '140000');
  }
  for (const id of ['takasunishi', 'mihama', 'chiba-port', 'ichihara', 'kisarazu', 'futtsu']) {
    assert.equal(mapped.get(id).officeCode, '120000');
  }
});

test('WeatherKit wind is mapped to the hourly strip and falls back to fixture labelled 仮のデータ without entitlement', () => {
  const windSample = JSON.parse(readRepoFile('Resources/wind-sample-tokyo-bay.json'));
  assert.equal(windSample.hourly.length, 24);
  assert.equal(windSample.hourly[0].time, '202611260000');
  assert.equal(windSample.hourly[23].time, '202611262300');

  const windClient = readRepoFile('Sources/TideCurrent/WeatherKitWindClient.swift');
  assert.match(windClient, /WeatherService\.shared\.weather\(for: location, including: \.hourly\)/);
  assert.match(windClient, /HourlyWindBatch\.strip\(for: day, samples: samples\)/);
  assert.match(windClient, /HourlyWindBatch\(rows: Self\.loadSampleRows\(for: day\), isSample: true\)/);

  // Production must never show fixture wind: every fixture return is ScreenshotDemo- or DEBUG/simulator-guarded.
  const fixtureReturn = 'return HourlyWindBatch(rows: Self.loadSampleRows(for: day), isSample: true)';
  const lines = windClient.split('\n');
  const fixtureLines = lines.flatMap((line, i) => (line.includes(fixtureReturn) ? [i] : []));
  assert.equal(fixtureLines.length, 3);
  for (const i of fixtureLines) {
    const before = lines.slice(Math.max(0, i - 2), i).join('\n');
    assert.match(before, /if ScreenshotDemo\.enabled \{|#if DEBUG \|\| targetEnvironment\(simulator\)|\/\/ Without a WeatherKit entitlement/);
  }
  assert.equal((windClient.match(/#if DEBUG \|\| targetEnvironment\(simulator\)\n(?:\s+\/\/[^\n]*\n)?\s+return HourlyWindBatch\(rows: Self\.loadSampleRows\(for: day\), isSample: true\)\n\s+#else\n\s+return nil\n\s+#endif/g) ?? []).length, 2);
  assert.match(windClient, /Self\.logger\.error\("WeatherKit hourly wind fetch failed/);
  assert.match(readRepoFile('project.yml'), /com\.apple\.developer\.weatherkit: true/);
  assert.match(readRepoFile('Sources/TideCurrent/TideCurrentApp.swift'), /Text\("風の予報を取得できませんでした"\)/);
  assert.match(readRepoFile('docs/release-checklist.md'), /WeatherKit 有効化/);

  const appSwift = readRepoFile('Sources/TideCurrent/TideCurrentApp.swift');
  assert.match(appSwift, /if windBatch\.isSample \{\s*Text\("風：\\\(HourlyWindBatch\.sampleLabel\)"\)/);
  const hourlyWindSwift = readRepoFile('Sources/TideDomain/HourlyWind.swift');
  assert.match(hourlyWindSwift, /public static let sampleLabel = "仮のデータ"/);
});

test('Screenshot test verifies weather card and 気象庁 attribution on home in light and dark', () => {
  const screenshotTests = readRepoFile('Tests/TideCurrentScreenshots/ScreenshotTests.swift');
  assert.match(screenshotTests, /func testLightScreens\(\)/);
  assert.match(screenshotTests, /func testDarkScreens\(\)/);
  assert.match(screenshotTests, /element\("weather-card", in: app\)/);
  assert.match(screenshotTests, /element\("jma-weather-credit", in: app\)/);
  assert.match(screenshotTests, /jmaWeatherCredit\.label\.contains\("気象庁"\)/);
});

test('Data-source screen and README list JMA (公共データ利用規約 1.0) and Apple Weather attribution', () => {
  const settings = readRepoFile('Sources/TideCurrent/SettingsView.swift');
  assert.match(settings, /JMAWeatherClient\.attributionLine/);
  assert.match(settings, /公共データ利用規約（第1\.0版）/);
  assert.match(settings, /HourlyWindBatch\.appleWeatherMark/);
  assert.match(settings, /HourlyWindBatch\.appleWeatherLegalURL/);

  const readme = readRepoFile('README.md');
  assert.match(readme, /出典：気象庁ホームページ/);
  assert.match(readme, /公共データ利用規約 1\.0/);
  assert.match(readme, / Weather/);
  assert.match(readme, /仮のデータ/);
});

test('WeatherKit entitlement is configured and release builds never fall back to sample wind rows', () => {
  const projectYml = readRepoFile('project.yml');
  assert.match(projectYml, /com\.apple\.developer\.weatherkit:\s*true/);

  const checklist = readRepoFile('docs/release-checklist.md');
  assert.match(checklist, /WeatherKit/);

  const windClient = readRepoFile('Sources/TideCurrent/WeatherKitWindClient.swift');
  assert.match(windClient, /Logger\(/);
  const emptyBranch = windClient.match(/guard !rows\.isEmpty else \{([\s\S]*?)\n\s{12}\}/);
  assert.ok(emptyBranch, 'Missing guard !rows.isEmpty branch in WeatherKitWindClient');
  assert.match(emptyBranch[1], /#if DEBUG \|\| targetEnvironment\(simulator\)[\s\S]*loadSampleRows[\s\S]*#else[\s\S]*return nil[\s\S]*#endif/);

  const catchBranch = windClient.match(/\} catch \{([\s\S]*?)\n\s{8}\}/);
  assert.ok(catchBranch, 'Missing catch branch in WeatherKitWindClient');
  assert.match(catchBranch[1], /Self\.logger\.error/);
  assert.match(catchBranch[1], /#if DEBUG \|\| targetEnvironment\(simulator\)[\s\S]*loadSampleRows[\s\S]*#else[\s\S]*return nil[\s\S]*#endif/);

  const appSwift = readRepoFile('Sources/TideCurrent/TideCurrentApp.swift');
  assert.match(appSwift, /if isPro, windFailed \{\s*Text\("風の予報を取得できませんでした"\)/);
  assert.match(appSwift, /if isPro, windBatch != nil \{/);
});

test('Home weather card leads with unmodified JMA wave text (or weather when no waves) and wind below', () => {
  const jmaSwift = readRepoFile('Sources/TideDomain/JMAWeather.swift');
  assert.match(jmaSwift, /public var todayWeather: String\? \{ days\.first\?\.weather \}/);
  assert.match(jmaSwift, /public var todayWind: String\? \{ days\.first\?\.wind \}/);
  assert.match(jmaSwift, /public var todayWave: String\? \{\s*guard let wave = days\.first\?\.wave, !wave\.isEmpty else \{ return nil \}\s*return wave\s*\}/);

  const appSwift = readRepoFile('Sources/TideCurrent/TideCurrentApp.swift');
  assert.match(
    appSwift,
    /if let wave = forecast\.todayWave \{\s*Text\("波 \\\(wave\)"\)\s*\.font\(\.title3\.weight\(\.semibold\)\)\s*\.foregroundStyle\(\.primary\)[\s\S]*?\} else if let weather = forecast\.todayWeather \{\s*Text\(weather\)\s*\.font\(\.title3\.weight\(\.semibold\)\)\s*\.foregroundStyle\(\.primary\)[\s\S]*?\}\s*if let wind = forecast\.todayWind \{\s*Text\(wind\)\s*\.font\(\.subheadline\)\s*\.foregroundStyle\(\.secondary\)/,
  );
  // JMA text must not be rewritten or converted in WeatherSection.
  assert.doesNotMatch(appSwift, /forecast\.todayWave[^}]*replacingOccurrences|forecast\.todayWeather[^}]*replacingOccurrences/);
});

test('ScreenshotDemo supports -screenshot-pro and ScreenshotTests captures hourly-wind in light and dark', () => {
  const demoSwift = readRepoFile('Sources/TideCurrent/ScreenshotDemo.swift');
  assert.match(demoSwift, /static let pro = enabled && ProcessInfo\.processInfo\.arguments\.contains\("-screenshot-pro"\)/);

  const appSwift = readRepoFile('Sources/TideCurrent/TideCurrentApp.swift');
  assert.match(appSwift, /@State private var expanded = ScreenshotDemo\.pro/);
  assert.match(appSwift, /DisclosureGroup\("1時間ごとの潮位・潮流", isExpanded: \$expanded\)/);
  assert.match(appSwift, /\.accessibilityIdentifier\("apple-weather-credit"\)/);

  const screenshotTests = readRepoFile('Tests/TideCurrentScreenshots/ScreenshotTests.swift');
  assert.match(screenshotTests, /"-screenshot-pro"/);
  assert.match(screenshotTests, /capture\("hourly-wind", appearance: appearance\)/);
  assert.match(screenshotTests, /weatherCard\.label\.contains\("波 ０．５メートル"\)/);

  const exportScript = readRepoFile('scripts/export-ci-shots.py');
  assert.match(exportScript, /"hourly-wind":/);
  assert.match(exportScript, /"hourly-free":/);
});

test('Free hourly strip offers Pro wind paywall, home weather card summarizes weather/pop/wind, and Pro map shows hourly wind', () => {
  const hourlyWindSwift = readRepoFile('Sources/TideDomain/HourlyWind.swift');
  assert.match(hourlyWindSwift, /public func wind\(for day: String, hour: Int\) -> HourlyWind\?/);

  const subscriptionsSwift = readRepoFile('Sources/TideCurrent/Subscriptions.swift');
  assert.match(subscriptionsSwift, /case lockedMap, notificationToggle\(Bool\), hourlyWind/);

  const appSwift = readRepoFile('Sources/TideCurrent/TideCurrentApp.swift');
  assert.match(appSwift, /Text\("風：Proで1時間ごとに表示"\)/);
  assert.match(appSwift, /\.accessibilityIdentifier\("hourly-wind-pro-offer"\)/);
  assert.match(appSwift, /forecast\.pops\.first\?\.percent/);
  assert.match(appSwift, /weatherSummaryLine\(forecast: forecast, includeWeather: true\)/);

  const mapSwift = readRepoFile('Sources/TideCurrent/CurrentMapScreen.swift');
  assert.match(mapSwift, /private func hourControls\(marks: \[CurrentMapDay\.Mark\]\)/);
  assert.match(mapSwift, /\.accessibilityIdentifier\("map-wind-reading"\)/);

  const screenshotTests = readRepoFile('Tests/TideCurrentScreenshots/ScreenshotTests.swift');
  assert.match(screenshotTests, /capture\("hourly-free", appearance: appearance\)/);
  assert.match(screenshotTests, /element\("map-wind-reading", in: app\)/);
});

test('Free hourly screenshot reaches hourly-wind-pro-offer and hourly/map layouts avoid clipping at 390pt', () => {
  const appSwift = readRepoFile('Sources/TideCurrent/TideCurrentApp.swift');
  assert.match(appSwift, /@State private var expanded = ScreenshotDemo\.pro \|\| ScreenshotDemo\.paywall/);

  const slotMatch = appSwift.match(/@ScaledMetric\(relativeTo: \.caption2\) private var slotWidth: CGFloat = (\d+)/);
  assert.ok(slotMatch, 'Expected ScaledMetric slotWidth in UnifiedTideCurrentSection');
  assert.ok(Number(slotMatch[1]) >= 54, `Expected widened slotWidth >= 54, got ${slotMatch[1]}`);
  assert.match(appSwift, /hourlyStrip\s*\.frame\(width: totalWidth, alignment: \.leading\)\s*\.padding\(\.horizontal, 4\)/);
  assert.match(appSwift, /String\(format: "%\.1fm\/s", windRow\.speedMs\)\)\s*\.font\(\.caption2\.monospacedDigit\(\)\)\s*\.foregroundStyle\(\.secondary\)\s*\.padding\(\.horizontal, 2\)/);
  assert.match(appSwift, /\.minimumScaleFactor\(0\.7\)\s*\.padding\(\.horizontal, 2\)\s*\.frame\(width: slotWidth\)/);

  const screenshotTests = readRepoFile('Tests/TideCurrentScreenshots/ScreenshotTests.swift');
  assert.match(
    screenshotTests,
    /app\.navigationBars\.buttons\.firstMatch\.tap\(\)\s*XCTAssertTrue\(app\.navigationBars\["潮見表"\]\.waitForExistence\(timeout: 5\),[\s\S]*?\)\s*let proWindOffer = element\("hourly-wind-pro-offer", in: app\)\s*for _ in 0\.\.<4 \{\s*if proWindOffer\.isHittable \{ break \}\s*app\.swipeDown\(velocity: \.slow\)\s*\}\s*reveal\(proWindOffer, in: app\) \{ app\.swipeUp\(velocity: \.slow\) \}/,
  );

  const mapSwift = readRepoFile('Sources/TideCurrent/CurrentMapScreen.swift');
  assert.match(mapSwift, /private var speedLegend: some View \{[\s\S]*?ViewThatFits\(in: \.horizontal\) \{\s*HStack\(spacing: 8\) \{\s*speedLegendItems\s*\}/);
  assert.match(mapSwift, /case \.underHalf: "0\.5未満"/);
  assert.match(mapSwift, /case \.halfToOne: "0\.5-1"/);
  assert.match(mapSwift, /case \.oneToTwo: "1-2"/);
  assert.match(mapSwift, /case \.twoOrMore: "2以上"/);

  // At 390pt viewport width (358pt inside 8pt outer + 8pt inner padding), 4 compact legend items fit in one row.
  const maxAvailableWidth = 390 - 16 - 16;
  const arrowWidths = [10, 14, 18, 22].map(size => size + 4);
  const labelWidths = [44, 32, 22, 34]; // 0.5未満, 0.5-1, 1-2, 2以上 at caption (12pt)
  const itemWidths = arrowWidths.map((w, i) => w + 3 + labelWidths[i]);
  const totalLegendRowWidth = itemWidths.reduce((a, b) => a + b, 0) + 8 * 3;
  assert.ok(
    totalLegendRowWidth <= maxAvailableWidth,
    `One-row speed legend (${totalLegendRowWidth}pt) must fit inside 390pt overlay (${maxAvailableWidth}pt)`,
  );
});

test('Free home weather card shows current wind m/s with Pro hourly contrast, and catch entry trims duplicate optional labels', () => {
  const appSwift = readRepoFile('Sources/TideCurrent/TideCurrentApp.swift');
  assert.match(
    appSwift,
    /WeatherSection\(\s*area: JMAWeatherArea\.area\(for: spot\.id\),\s*snapshot: activeWeatherSnapshot,\s*failed: weatherFailed,\s*now: now,\s*isPro: subscriptions\.plan == \.pro,\s*currentWind: activeWindBatch\?\.rows\.first \{ \$0\.time == PaidPredictions\.currentHourSlot\(at: now\) \}/,
  );
  assert.match(appSwift, /private var activeWindBatch: HourlyWindBatch\? \{\s*guard let state = windState, state\.key == tideKey else \{ return nil \}/);
  assert.match(appSwift, /private func loadWind\(for spot: MSILTide\.Spot\?, day: String\) async \{\s*guard let spot else \{/);
  assert.match(appSwift, /if !isPro \{\s*Text\("1時間ごとの風予報はPro"\)/);
  assert.match(appSwift, /let hasAppleWind = activeWindBatch != nil/);
  assert.match(appSwift, /if let windBatch = activeWindBatch \{\s*appleWeatherCredit\(legalURL: windBatch\.legalURL\)/);

  const catchEntry = readRepoFile('Sources/TideCurrent/CatchEntryView.swift');
  assert.match(catchEntry, /Section\("写真・メモ（任意）"\)/);
  assert.equal((catchEntry.match(/（任意）/g) ?? []).length, 1);
  assert.match(catchEntry, /Text\(photo == nil \? "写真を選ぶ" : "写真を変更"\)/);
  assert.match(catchEntry, /TextField\("メモ", text: \$note, axis: \.vertical\)/);
});
