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

test('Hourly wind uses WeatherKit or the single recorded screenshot response', () => {
  const recording = JSON.parse(readRepoFile('Resources/wind-replay-wakasu.json'));
  const { hourly, hourly_units, timezone } = recording.response;
  assert.equal(timezone, 'Asia/Tokyo');
  assert.equal(hourly_units.wind_speed_10m, 'm/s');
  assert.equal(hourly.time.length, 24);
  assert.equal(hourly.time[9], '2026-11-26T09:00');
  assert.equal(hourly.wind_speed_10m[9], 1.8);
  assert.equal(hourly.wind_direction_10m[9], 341);
  assert.ok(Date.parse(recording.fetchedAt));
  assert.equal(new URL(recording.requestURL).hostname, 'historical-forecast-api.open-meteo.com');

  const client = readRepoFile('Sources/TideCurrent/WeatherKitWindClient.swift');
  assert.match(client, /if ScreenshotDemo\.enabled \{[\s\S]*?wind-replay-wakasu[\s\S]*?replayOpenMeteo/);
  assert.match(client, /WeatherService\.shared\.weather\(for: location, including: \.hourly\)/);
  assert.match(client, /let hourly = try await WeatherService\.shared\.weather[^\n]+\s+let fetchedAt = Date\.now/);
  assert.match(client, /HourlyWindBatch\.strip\(for: day, samples: samples, fetchedAt: fetchedAt\)/);
  assert.match(client, /HourlyWindBatch\(rows: rows, isSample: false, legalURL: legalURL, fetchedAt: fetchedAt\)/);
  const windDomain = readRepoFile('Sources/TideDomain/HourlyWind.swift');
  assert.match(windDomain, /dateInterval\(of: \.hour, for: sample\.date\)\?\.start,\s+start > fetchedAt else \{ continue \}/);
  assert.match(windDomain, /sourceName: "Open-Meteo", fetchedAt: recording\.fetchedAt, isReplay: true/);
  assert.ok(Date.parse(recording.fetchedAt) > Date.parse(hourly.time.at(-1) + ':00+09:00'));
  const app = readRepoFile('Sources/TideCurrent/TideCurrentApp.swift');
  assert.match(app, /batch\.isReplay \? "記録した予報を表示中\\n" : ""/);
  assert.match(app, /batch\.liveTargetHours/);
  const project = readRepoFile('project.yml');
  assert.match(project, /Resources\/wind-replay-wakasu\.json/);
  assert.doesNotMatch(project, /wind-sample/);

  for (const path of ['Sources/TideCurrent/TideCurrentApp.swift', 'Sources/TideCurrent/CurrentMapScreen.swift',
    'Sources/TideDomain/HourlyWind.swift', 'Sources/TideDomain/BestFishingWindow.swift']) {
    assert.doesNotMatch(readRepoFile(path), /wind-sample-label|HourlyWindBatch\.sampleLabel|風[：:].*仮のデータ/);
  }
  assert.doesNotMatch(client, /loadSampleRows|isSample: true/);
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

test('WeatherKit entitlement is configured and missing rows or failed requests report unavailable wind', () => {
  assert.match(readRepoFile('project.yml'), /com\.apple\.developer\.weatherkit:\s*true/);
  assert.match(readRepoFile('docs/release-checklist.md'), /WeatherKit/);
  const windClient = readRepoFile('Sources/TideCurrent/WeatherKitWindClient.swift');
  assert.match(windClient, /guard !rows\.isEmpty else \{[^}]*return nil/);
  assert.match(windClient, /catch \{\s*Self\.logger\.error\("WeatherKit hourly wind fetch failed[^}]*return nil/);
  const app = readRepoFile('Sources/TideCurrent/TideCurrentApp.swift');
  assert.match(app, /if isPro, windFailed \{\s*Text\(HourlyWindBatch\.failureMessage\)/);
  assert.match(app, /if isPro, let windBatch \{\s*WindForecastInfo\(batch: windBatch, day: day, identifier: "hourly-wind-source"\)/);
});

test('Home weather card labels JMA values and hourly wind with their own dates', () => {
  const jmaSwift = readRepoFile('Sources/TideDomain/JMAWeather.swift');
  assert.match(jmaSwift, /public var todayWeather: String\? \{ days\.first\?\.weather \}/);
  assert.match(jmaSwift, /public var todayWind: String\? \{ days\.first\?\.wind \}/);
  assert.match(jmaSwift, /public var todayWave: String\? \{\s*guard let wave = days\.first\?\.wave, !wave\.isEmpty else \{ return nil \}\s*return wave\s*\}/);

  const appSwift = readRepoFile('Sources/TideCurrent/TideCurrentApp.swift');
  assert.match(appSwift, /WeatherSection\([\s\S]*?tideDay: selectedDay/);
  const card = appSwift.match(/private struct WeatherSection: View \{[\s\S]+?\n\}/)[0];
  const summary = card.slice(card.indexOf('} label: {'), card.indexOf('"weather-card"'));
  assert.match(summary, /if selectedWave == nil \{\s*Text\("選択日の波予報はありません"\)[\s\S]+?Text\("波 \\\(displayWave\(wave\)\)"\)/);
  assert.match(summary, /else if let waveDay = forecast\.days\.first\(where: \{ \$0\.wave\?\.isEmpty == false \}\),\s*let wave = waveDay\.wave \{\s*Text\("\\\(targetDate\(waveDay\.date\)\) 波 \\\(displayWave\(wave\)\)"\)\s*\.font\(\.subheadline\)/);
  assert.match(card, /windBatch\?\.wind\(for: tideDay, hour: hour\)[\s\S]*?Text\("\\\(targetDate\(now\)\) \\\(hour\)時の予報・\\\(windBatch\.sourceName\)"\)[\s\S]*?Text\("\\\(spotName\)の風：/);
  assert.match(card, /let date = JMAWeatherForecast\.targetDateLabel\(day\.date, comparedToTideDay: tideDay\)\s*Text\("\\\(date\) \\\(area\.areaName\)・気象庁"\)[\s\S]*?Text\("波 \\\(displayWave\(wave\)\)"\)[\s\S]*?Text\(day\.weather\)[\s\S]*?Text\("降水確率 [\s\S]*?Text\(day\.wind\)/);
  assert.match(card, /forecast\.pops\.first\(where: \{\s*PaidPredictions\.day\(\$0\.date\) == forecastDay/);
  assert.equal([...card.matchAll(/comparedToTideDay: tideDay/g)].length, 1);
  assert.match(jmaSwift, /let targetDay = PaidPredictions\.day\(date\)[\s\S]*?targetDay == tideDay \? "" : "（別の日の予報）"/);
  // Raw JMA values remain available to consumers outside the display formatter.
  assert.doesNotMatch(appSwift, /forecast\.todayWave[^}]*replacingOccurrences|forecast\.todayWeather[^}]*replacingOccurrences/);
});

test('the wave display uses ASCII digits and a decimal dot with a nonbreaking space before m', () => {
  const app = readRepoFile('Sources/TideCurrent/TideCurrentApp.swift');
  const formatter = app.match(/private func displayWave[\s\S]+?\n    \}/)?.[0];
  assert.ok(formatter);
  const digits = formatter.match(/case (0x[\dA-F]+)\.\.\.(0x[\dA-F]+): return String\(scalar\.value - (0x[\dA-F]+)\)/);
  const dot = formatter.match(/case (0x[\dA-F]+): return "(\.)"/);
  const unit = formatter.match(/of: #"(.*?)"#, with: "(.*?)",/);
  assert.ok(digits && dot && unit);
  const unitReplacement = unit[2].replace(String.raw`\u{00A0}`, '\u00A0');
  const display = wave => Array.from(wave, char => {
    const scalar = char.codePointAt(0);
    if (scalar >= Number(digits[1]) && scalar <= Number(digits[2])) return String(scalar - Number(digits[3]));
    return scalar === Number(dot[1]) ? dot[2] : char;
  }).join('').replace(new RegExp(unit[1], 'gu'), unitReplacement);
  assert.equal(display('０．５メートル'), '0.5\u00A0m');
  assert.equal(display('０．５メートル　後　１メートル'), '0.5\u00A0m　後　1\u00A0m');
});

test('ScreenshotDemo supports -screenshot-pro and ScreenshotTests captures hourly-wind in light and dark', () => {
  const demoSwift = readRepoFile('Sources/TideCurrent/ScreenshotDemo.swift');
  assert.match(demoSwift, /static let pro = enabled && ProcessInfo\.processInfo\.arguments\.contains\("-screenshot-pro"\)/);

  const appSwift = readRepoFile('Sources/TideCurrent/TideCurrentApp.swift');
  assert.match(appSwift, /@State private var expanded = ScreenshotDemo\.pro/);
  assert.match(appSwift, /DisclosureGroup\("1時間ごとの潮位・潮流", isExpanded: \$expanded\)/);
  assert.match(appSwift, /\.accessibilityIdentifier\("wind-source-time"\)/);

  const screenshotTests = readRepoFile('Tests/TideCurrentScreenshots/ScreenshotTests.swift');
  assert.match(screenshotTests, /"-screenshot-pro"/);
  assert.match(screenshotTests, /capture\("hourly-wind", appearance: appearance\)/);
  assert.match(screenshotTests, /weatherCard\.label[^\n]+\.contains\("波 0\.5 m"\)/);

  const exportScript = readRepoFile('scripts/export-ci-shots.py');
  assert.match(exportScript, /"hourly-wind":/);
});

test('Free hourly strip offers Pro wind paywall, home weather card summarizes weather/pop/wind, and Pro map shows hourly wind', () => {
  const hourlyWindSwift = readRepoFile('Sources/TideDomain/HourlyWind.swift');
  assert.match(hourlyWindSwift, /public func wind\(for day: String, hour: Int\) -> HourlyWind\?/);

  const subscriptionsSwift = readRepoFile('Sources/TideCurrent/Subscriptions.swift');
  assert.match(subscriptionsSwift, /case lockedMap, notificationToggle\(Bool\), hourlyWind/);

  const appSwift = readRepoFile('Sources/TideCurrent/TideCurrentApp.swift');
  assert.match(appSwift, /Text\("風：Proで1時間ごとに表示"\)/);
  assert.match(appSwift, /\.accessibilityIdentifier\("hourly-wind-pro-offer"\)/);
  assert.match(appSwift, /Text\("降水確率 \\\(pop\.percent\)%（\\\(popHour\)時〜）"\)/);

  const mapSwift = readRepoFile('Sources/TideCurrent/CurrentMapScreen.swift');
  assert.match(mapSwift, /private func hourControls\(marks: \[CurrentMapDay\.Mark\]\)/);
  assert.match(mapSwift, /\.accessibilityIdentifier\("map-wind-reading"\)/);
  assert.match(mapSwift, /let wind = windBatch\?\.wind\(for: dayString, hour: hour\)/);
  assert.match(mapSwift, /if let wind \{\s*Text\("風：[\s\S]*?if wind != nil, let fishingSpot, let windBatch \{\s*Text\("\\\(fishingSpot\.name\) \\\(hour\)時の予報・\\\(windBatch\.sourceName\)"\)/);
   assert.match(mapSwift, /mapReading\(prediction,[^\n]+\)\s*timeControls\(hourMarks: hourMarks, reference: reference\)\s*mapFooter/);
  assert.doesNotMatch(mapSwift, /\.overlay\(alignment: \.bottomTrailing\)/);
  assert.match(mapSwift, /private var mapWindCredit: some View \{\s*let day = PaidPredictions\.day\(date\)\s*if windResult\?\.key == loadKey, let batch = windResult\?\.batch,\s*batch\.wind\(for: day, hour: hour\) != nil \{\s*WindForecastInfo\(batch: batch, day: day, foreground: captionColor,\s*identifier: "map-wind-source"\) \{\s*isPlaying = false/);
  assert.match(appSwift, /struct WindForecastInfo:[\s\S]+?Button \{\s*onOpen\(\)\s*showsDetails = true[\s\S]+?\.sheet\(isPresented: \$showsDetails\) \{[\s\S]+?windCredit\(for: batch, day: day, foreground: foreground\)/);

  const screenshotTests = readRepoFile('Tests/TideCurrentScreenshots/ScreenshotTests.swift');
  assert.match(screenshotTests, /element\("map-wind-reading", in: app\)/);
});

test('Hourly and map layouts avoid clipping at 390pt', () => {
  const appSwift = readRepoFile('Sources/TideCurrent/TideCurrentApp.swift');
  assert.match(appSwift, /@State private var expanded = ScreenshotDemo\.pro \|\| ScreenshotDemo\.paywall/);

  const slotMatch = appSwift.match(/@ScaledMetric\(relativeTo: \.caption2\) private var slotWidth: CGFloat = (\d+)/);
  assert.ok(slotMatch, 'Expected ScaledMetric slotWidth in UnifiedTideCurrentSection');
  assert.ok(Number(slotMatch[1]) >= 54, `Expected widened slotWidth >= 54, got ${slotMatch[1]}`);
  assert.match(appSwift, /private let stripPadding: CGFloat = 4/);
  assert.match(appSwift, /ScrollView\(\.horizontal\) \{\s*hourlyStrip\s*\.padding\(\.vertical, stripPadding\)\s*\}\s*\.scrollTargetBehavior\(\.viewAligned\)/);
  assert.match(appSwift, /\.scrollPosition\(id: \$leadingHour, anchor: \.leading\)\s*\.contentMargins\(\.horizontal, 0, for: \.scrollContent\)/);
  assert.match(appSwift, /Label\("横にスクロール", systemImage: "arrow\.left\.and\.right"\)/);
  assert.match(appSwift, /private var hourlyStrip:[\s\S]*?\.scrollTargetLayout\(\)/);
  assert.match(appSwift, /String\(format: "%\.1fm\/s", windRow\.speedMs\)\)\s*\.font\(\.caption2\.monospacedDigit\(\)\)\s*\.foregroundStyle\(\.secondary\)\s*\.padding\(\.horizontal, 2\)/);
  assert.match(appSwift, /@ScaledMetric\(relativeTo: \.caption2\) private var windSlotWidth: CGFloat = 52/);
  assert.match(appSwift, /\.minimumScaleFactor\(0\.7\)\s*\.padding\(\.horizontal, 2\)\s*\.containerRelativeFrame\(\.horizontal\)[\s\S]*?let minimumWidth = showsWindRows \? windSlotWidth : slotWidth\s*let visibleCount = max\(1, floor\(width \/ minimumWidth\)\)\s*return width \/ visibleCount/);

  const mapSwift = readRepoFile('Sources/TideCurrent/CurrentMapScreen.swift');
  assert.match(mapSwift, /if hasMap && dynamicTypeSize\.isAccessibilitySize \{ speedLegend \}[\s\S]+?if hasMap, let prediction \{[\s\S]+?mapReading\(prediction, reference: reference, overlayMarks: showsHourControlsOnMap \? hourMarks : nil\)/);
  assert.match(mapSwift, /private var speedLegend: some View \{\s*ViewThatFits\(in: \.horizontal\) \{\s*HStack\(spacing: 6\) \{\s*speedLegendTitle\s*speedLegendItems\s*\}\s*VStack\(alignment: \.leading, spacing: 4\) \{\s*speedLegendTitle\s*WrappingRow\(spacing: 8\) \{ speedLegendItems \}/);
  assert.match(mapSwift, /Text\("流速（ノット）"\)/);
  assert.match(mapSwift, /ForEach\(CurrentMapDay\.SpeedStep\.allCases/);
  assert.match(mapSwift, /case \.underHalf: "0\.5未満"/);
  assert.match(mapSwift, /case \.halfToOne: "0\.5-1"/);
  assert.match(mapSwift, /case \.oneToTwo: "1-2"/);
  assert.match(mapSwift, /case \.twoOrMore: "2以上"/);

  // Estimate the width of the title and all four classes at default text size.
  const maxAvailableWidth = 390 - 16 - 16;
  const titleWidth = 7 * 12; // Seven full-width characters at caption (12pt).
  const arrowWidths = [8, 10, 12, 14].map(size => size + 4);
  const labelWidths = [44, 32, 22, 34]; // 0.5未満, 0.5-1, 1-2, 2以上 at caption (12pt)
  const itemWidths = arrowWidths.map((w, i) => w + 3 + labelWidths[i]);
  const totalLegendRowWidth = titleWidth + itemWidths.reduce((a, b) => a + b, 0) + 6 * 4;
  assert.ok(
    totalLegendRowWidth <= maxAvailableWidth,
    `Estimated speed legend width (${totalLegendRowWidth}pt) must fit within ${maxAvailableWidth}pt`,
  );
});

test('hourly strip opens at the shown day’s anchor and reapplies it after a station or date change', () => {
  const source = readRepoFile('Sources/TideCurrent/TideCurrentApp.swift');
  const section = source.match(/private struct UnifiedTideCurrentSection: View \{[\s\S]+?\n\}/)?.[0];
  assert.ok(section, 'Expected the hourly section');
  assert.match(section, /private var currentHour: Int \{ max\(0, min\(23, referenceMinute \/ 60\)\) \}/);
  assert.match(section, /private var startHour: Int \{ PaidPredictions\.hourlyStart\(isToday: isToday, currentHour: currentHour\) \}/);
  assert.match(readRepoFile('Sources/TideDomain/PaidPredictions.swift'), /func hourlyStart\(isToday: Bool, currentHour: Int\) -> Int \{\s*isToday \? currentHour : 9\s*\}/);
  assert.match(section, /private var stripSelection: String \{ "\\\(spot\.id\)-\\\(day\)" \}/);
  assert.match(section, /ScrollViewReader \{ proxy in\s*ScrollView\(\.horizontal\) \{\s*hourlyStrip/);
  assert.match(section, /\.onAppear \{ \[hour = anchoredSelection == stripSelection \? leadingHour \?\? startHour : startHour\] in\s*anchoredSelection = stripSelection\s*leadingHour = hour\s*proxy\.scrollTo\(hour, anchor: \.leading\)/);
  assert.match(section, /\.onChange\(of: stripSelection\) \{ _, selection in\s*anchoredSelection = selection\s*leadingHour = startHour\s*proxy\.scrollTo\(startHour, anchor: \.leading\)/);
  assert.match(section, /ForEach\(0\.\.<24, id: \\.self\) \{ hour in[\s\S]+?\.id\(hour\)/);
  assert.match(section, /if isToday \{[^}]*?width - hourSlotWidth\(in: width\)/);
  assert.match(source, /ScreenshotDemo\.enabled \? ScreenshotDemo\.now : currentTime/);
  assert.match(source, /private var activeTideMinute: Int \{\s*isToday \? minute : 0/);
  assert.match(source, /UnifiedTideCurrentSection\(\s*spot: spot,\s*day: selectedDay,\s*isToday: isToday,\s*referenceMinute: activeTideMinute,/);
  const demo = readRepoFile('Sources/TideCurrent/ScreenshotDemo.swift');
  const fixedTime = demo.match(/static let now = Date\(timeIntervalSince1970: ([\d_]+)\)/);
  assert.ok(fixedTime);
  assert.equal(new Date(Number(fixedTime[1].replaceAll('_', '')) * 1000).toISOString(), '2026-11-26T00:00:00.000Z');
});

test('hourly columns reserve the same event row for turns, slack water, and unmarked hours', () => {
  const source = readRepoFile('Sources/TideCurrent/TideCurrentApp.swift');
  const strip = source.match(/private var hourlyStrip: some View \{[\s\S]+?\.scrollTargetLayout\(\)/)?.[0];
  assert.ok(strip);
  assert.match(source, /@ScaledMetric\(relativeTo: \.caption2\) private var textRowHeight: CGFloat = \d+/);
  assert.match(strip, /Color\.clear\.frame\(height: textRowHeight\)\s*\.overlay \{\s*if let row, row\.isTurn \|\| row\.isSlack \{\s*Text\(row\.isSlack \? "潮止まり" : "転流"\)\s*\.font\(\.caption2\)\s*\.lineLimit\(1\)\s*\.minimumScaleFactor\(0\.8\)/);
  assert.doesNotMatch(strip, /"潮止"/);
  assert.match(strip, /Text\(height\.map[\s\S]+?\.frame\(height: textRowHeight\)/);
});

test('hourly accessibility frames use the same top and height as the visible columns', () => {
  const source = readRepoFile('Sources/TideCurrent/TideCurrentApp.swift');
  const strip = source.match(/private var hourlyStrip: some View \{[\s\S]+?\.scrollTargetLayout\(\)/)?.[0];
  assert.ok(strip);
  assert.match(strip, /HStack\(alignment: \.top, spacing: 0\)/);
  const tideRowCount = source.match(/private var tideRowsHeight: CGFloat \{ (\d+) \* \(textRowHeight \+ rowSpacing\) \+ directionRowHeight \}/);
  assert.ok(tideRowCount);
  assert.match(source, /private var windDirectionHeight: CGFloat \{ 2 \* textRowHeight \+ rowSpacing \}/);
  assert.match(strip, /let columnHeight = tideRowsHeight \+ \(showsWindRows \? windDirectionHeight \+ textRowHeight \+ 2 \* rowSpacing : 0\)/);
  assert.match(strip, /VStack\(spacing: rowSpacing\)/);
  const [baseRows, windRows] = strip.split('if showsWindRows {');
  assert.match(windRows, /^\s*VStack\(spacing: rowSpacing\) \{\s*if let windRow/);
  const [recordedWindRows, missingWindRows] = windRows.split('} else {');
  const countTextRows = part => [...part.matchAll(/\.frame\(height: textRowHeight\)/g)].length;
  assert.equal([...baseRows.matchAll(/\.frame\(height: directionRowHeight\)/g)].length, 1);
  assert.equal(Number(tideRowCount[1]), countTextRows(baseRows));
  assert.equal(countTextRows(recordedWindRows), 3);
  assert.match(recordedWindRows, /Text\(windDirection\)[\s\S]*?Image\(systemName: "arrow\.down"\)\s*\.rotationEffect\(\.degrees\(windRow\.directionDegrees\)\)[\s\S]*?Text\(String\(format: "%\.1fm\/s", windRow\.speedMs\)\)/);
  assert.match(strip, /let windDirection = windRow\.map \{ HourlyWind\.directionLabel[\s\S]*?windDirection\.map \{ "、風 \\\(\$0\)[\s\S]*?\.accessibilityLabel\("[^"]*\\\(windVoice\)/);
  assert.match(missingWindRows, /Color\.clear\.frame\(height: windDirectionHeight\)/);
  assert.equal(countTextRows(missingWindRows), 1);
  const labels = source.match(/private var hourlyRowLabels: some View \{[\s\S]+?\n    \}/)?.[0];
  assert.ok(labels);
  assert.match(labels, /VStack\(alignment: \.trailing, spacing: rowSpacing\) \{\s*Color\.clear\.frame\(width: 0, height: textRowHeight\)/);
  assert.match(labels, /潮流の向き\\n（流れる先）"\)[\s\S]+?\.frame\(height: directionRowHeight\)[\s\S]+?Text\("流速（kt）"\)\.frame\(height: textRowHeight\)\s*Color\.clear\.frame\(width: 0, height: textRowHeight\)\s*\.accessibilityHidden\(true\)\s*Text\("潮位（cm）"\)\.frame\(height: textRowHeight\)/);
  const [baseLabels, windLabels] = labels.split('if showsWindRows {');
  assert.equal((baseLabels.match(/height: textRowHeight/g) ?? []).length, Number(tideRowCount[1]));
  assert.match(windLabels, /Text\("風向（来る方角）\\n矢印は進む先"\)[\s\S]+?\.frame\(height: windDirectionHeight\)/);
  assert.equal(countTextRows(windLabels), 1);
  assert.match(labels, /\.padding\(\.top, columnPadding \+ stripPadding\)/);
  assert.match(source, /private let columnPadding: CGFloat = 6/);
  assert.match(strip, /\.frame\(height: columnHeight, alignment: \.top\)\s*\.padding\(\.vertical, columnPadding\)/);
  assert.match(strip, /\.contentShape\(Rectangle\(\)\)\s*\.id\(hour\)\s*\.accessibilityElement\(children: \.combine\)\s*\.contentShape\(\.accessibility, Rectangle\(\)\)/);

  const uiTest = readRepoFile('Tests/TideCurrentScreenshots/ScreenshotTests.swift');
  assert.match(uiTest, /XCTAssertLessThanOrEqual\(windSpeed\.frame\.maxX, currentSlot\.frame\.minX\)\s*XCTAssertTrue\(currentSlot\.isHittable,/);
  assert.match(uiTest, /stripViewport\.insetBy\(dx: -1, dy: -1\)\.contains\(currentSlot\.frame\)/);
  assert.match(uiTest, /XCTAssertEqual\(slotFrame\.minY, currentFrame\.minY, accuracy: 1,/);
  assert.match(uiTest, /XCTAssertEqual\(slotFrame\.height, currentFrame\.height, accuracy: 1,/);
});

test('Free home weather card shows current wind m/s with Pro hourly contrast, and catch entry trims duplicate optional labels', () => {
  const appSwift = readRepoFile('Sources/TideCurrent/TideCurrentApp.swift');
  assert.match(
    appSwift,
    /WeatherSection\(\s*area: JMAWeatherArea\.area\(for: spot\.id\),\s*spotName: spot\.name,\s*snapshot: activeWeatherSnapshot,\s*failed: weatherFailed,\s*now: now,\s*tideDay: selectedDay,\s*isPro: subscriptions\.plan == \.pro,\s*windBatch: activeWindBatch/,
  );
  assert.match(appSwift, /private var activeWindBatch: HourlyWindBatch\? \{\s*guard let state = windState, state\.key == tideKey else \{ return nil \}/);
  assert.match(appSwift, /private func loadWind\(for spot: MSILTide\.Spot\?, day: String\) async \{\s*guard let spot else \{/);
  assert.match(appSwift, /if !isPro \{\s*Text\("1時間ごとの風予報はPro"\)/);
  assert.match(appSwift, /let hasAppleWind = activeWindBatch != nil/);
  assert.match(appSwift, /if let windBatch = activeWindBatch \{\s*windCredit\(for: windBatch, day: selectedDay\)/);

  const catchEntry = readRepoFile('Sources/TideCurrent/CatchEntryView.swift');
  assert.match(catchEntry, /Section\("写真・メモ（任意）"\)/);
  assert.equal((catchEntry.match(/（任意）/g) ?? []).length, 1);
  assert.match(catchEntry, /Text\(photo == nil \? "写真を選ぶ" : "写真を変更"\)/);
  assert.match(catchEntry, /TextField\("メモ", text: \$note, axis: \.vertical\)/);
});
