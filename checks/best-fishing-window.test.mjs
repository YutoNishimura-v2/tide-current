import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

function readRepoFile(relativePath) {
  return readFileSync(new URL(`../${relativePath}`, import.meta.url), 'utf8');
}

// Deterministic mirror of Sources/TideDomain/BestFishingWindow.swift
function evaluateBestFishingWindow({ day, tideTable, currentRows = [], windBatch = null, isPro = false }) {
  if (!tideTable || tideTable.day !== day || !Array.isArray(tideTable.hourly) || tideTable.hourly.length < 2) {
    return null;
  }

  const heightByHour = new Map();
  for (const row of tideTable.hourly) {
    const hour = Math.floor(row.minute / 60);
    if (!heightByHour.has(hour)) heightByHour.set(hour, row.heightCm);
  }

  const dayPrefix = day.replaceAll('-', '');
  const currentByHour = new Map();
  for (const reading of currentRows) {
    if (!reading.time.startsWith(dayPrefix)) continue;
    const hour = Number(reading.time.slice(8, 10));
    if (!currentByHour.has(hour)) currentByHour.set(hour, reading);
  }

  const windExcludedAsSample = isPro && windBatch?.isSample === true;
  const effectiveWind = isPro && windBatch && windBatch.isSample === false ? windBatch : null;
  const windByHour = new Map();
  if (effectiveWind?.rows) {
    for (const row of effectiveWind.rows) {
      if (!row.time.startsWith(dayPrefix)) continue;
      const hour = Number(row.time.slice(8, 10));
      if (!windByHour.has(hour)) windByHour.set(hour, row.speedMs);
    }
  }

  const slots = [];
  for (let hour = 0; hour < 24; hour++) {
    let delta;
    let trend;
    if (heightByHour.has(hour) && heightByHour.has(hour + 1)) {
      const h0 = heightByHour.get(hour);
      const h1 = heightByHour.get(hour + 1);
      delta = Math.abs(h1 - h0);
      trend = h1 >= h0 ? 'rising' : 'falling';
    } else if (hour === 23 && heightByHour.has(22) && heightByHour.has(23)) {
      const h22 = heightByHour.get(22);
      const h23 = heightByHour.get(23);
      delta = Math.abs(h23 - h22);
      trend = h23 >= h22 ? 'rising' : 'falling';
    } else {
      continue;
    }

    if (delta < 10.0) continue;

    const speedKt = currentByHour.get(hour)?.point?.speedKt ?? null;
    if (speedKt !== null && (speedKt < 0.2 || speedKt > 2.5)) continue;

    const windMs = windByHour.get(hour) ?? null;
    if (windMs !== null && windMs > 6.0) continue;

    let score = Math.min(delta, 40.0);
    if (speedKt !== null && speedKt >= 0.4 && speedKt <= 1.5) score += 10.0;
    if (windMs !== null && windMs <= 4.0) score += 5.0;

    slots.push({ hour, delta, trend, speedKt, windMs, score });
  }

  if (slots.length === 0) return null;

  const runs = [];
  for (const slot of slots) {
    const lastRun = runs.at(-1);
    if (lastRun && slot.hour === lastRun.at(-1).hour + 1) {
      lastRun.push(slot);
    } else {
      runs.push([slot]);
    }
  }

  runs.sort((a, b) => {
    const scoreA = a.reduce((sum, s) => sum + s.score, 0);
    const scoreB = b.reduce((sum, s) => sum + s.score, 0);
    if (scoreB !== scoreA) return scoreB - scoreA;
    if (b.length !== a.length) return b.length - a.length;
    return a[0].hour - b[0].hour;
  });

  const best = runs[0];
  const startHour = best[0].hour;
  const endHour = best.at(-1).hour + 1;
  const risingCount = best.filter(s => s.trend === 'rising').length;
  const trend = risingCount >= best.length - risingCount ? 'rising' : 'falling';
  const windSpeeds = best.map(s => s.windMs).filter(v => v !== null);
  const pad = n => String(n).padStart(2, '0');

  return {
    startHour,
    endHour,
    trend,
    headline: `今日の狙い目 ${pad(startHour)}:00〜${pad(endHour)}:00`,
    maxWindMs: windSpeeds.length ? Math.max(...windSpeeds) : null,
    windExcludedAsSample,
  };
}

const day = '2026-11-26';

function makeTide(heights) {
  return {
    day,
    hourly: heights.map((heightCm, hour) => ({ minute: hour * 60, heightCm })),
  };
}

function makeCurrents(speedsKt) {
  return speedsKt.map((speedKt, hour) => ({
    time: `20261126${String(hour).padStart(2, '0')}00`,
    point: { speedKt },
  }));
}

function makeWind(speedsMs, isSample = false) {
  return {
    isSample,
    rows: speedsMs.map((speedMs, hour) => ({
      time: `20261126${String(hour).padStart(2, '0')}00`,
      speedMs,
    })),
  };
}

test('best-fishing-window rule computes expected windows for rising, falling, strong current, high wind, sample wind, and no data', () => {
  // 1. Rising tide 06:00..10:00
  const rising = Array(24).fill(100);
  for (let h = 7; h <= 10; h++) rising[h] = rising[h - 1] + 25;
  for (let h = 11; h < 24; h++) rising[h] = rising[10];
  const risingWin = evaluateBestFishingWindow({ day, tideTable: makeTide(rising) });
  assert.equal(risingWin.headline, '今日の狙い目 06:00〜10:00');
  assert.equal(risingWin.trend, 'rising');

  // 2. Falling tide 13:00..16:00
  const falling = Array(24).fill(160);
  for (let h = 14; h <= 16; h++) falling[h] = falling[h - 1] - 20;
  for (let h = 17; h < 24; h++) falling[h] = falling[16];
  const fallingWin = evaluateBestFishingWindow({ day, tideTable: makeTide(falling) });
  assert.equal(fallingWin.headline, '今日の狙い目 13:00〜16:00');
  assert.equal(fallingWin.trend, 'falling');

  // 3. Strong current (> 2.5kt) at 06:00, 07:00 trims window to 08:00〜10:00
  const speeds = Array(24).fill(0.8);
  speeds[6] = 3.0;
  speeds[7] = 2.8;
  const currentWin = evaluateBestFishingWindow({
    day, tideTable: makeTide(rising), currentRows: makeCurrents(speeds),
  });
  assert.equal(currentWin.headline, '今日の狙い目 08:00〜10:00');

  // All hours strong current -> null
  assert.equal(evaluateBestFishingWindow({
    day, tideTable: makeTide(rising), currentRows: makeCurrents(Array(24).fill(3.2)),
  }), null);

  // 4. High wind (> 6.0m/s) at 09:00 for Pro trims window to 08:00〜09:00
  const winds = Array(24).fill(3.0);
  winds[9] = 7.5;
  const windWin = evaluateBestFishingWindow({
    day,
    tideTable: makeTide(rising),
    currentRows: makeCurrents(speeds),
    windBatch: makeWind(winds, false),
    isPro: true,
  });
  assert.equal(windWin.headline, '今日の狙い目 08:00〜09:00');

  // All hours high wind for Pro -> null
  assert.equal(evaluateBestFishingWindow({
    day,
    tideTable: makeTide(rising),
    windBatch: makeWind(Array(24).fill(8.5), false),
    isPro: true,
  }), null);

  // 5. Sample wind is excluded even when high, and never presented as real
  const sampleWin = evaluateBestFishingWindow({
    day,
    tideTable: makeTide(rising),
    windBatch: makeWind(Array(24).fill(9.0), true),
    isPro: true,
  });
  assert.equal(sampleWin.headline, '今日の狙い目 06:00〜10:00');
  assert.equal(sampleWin.windExcludedAsSample, true);
  assert.equal(sampleWin.maxWindMs, null);

  // 6. No data -> null
  assert.equal(evaluateBestFishingWindow({ day, tideTable: null }), null);
  assert.equal(evaluateBestFishingWindow({ day, tideTable: { day, hourly: [] } }), null);
});

test('home line, slack/wind chart marks, rule docs, and sample-wind exclusion are pinned in source', () => {
  const doc = readRepoFile('docs/best-fishing-window.md');
  assert.match(doc, /今日の狙い目/);
  assert.match(doc, /10 cm/);
  assert.match(doc, /0\.2 kt <= speedKt <= 2\.5 kt/);
  assert.match(doc, /6\.0 m\/s/);
  assert.match(doc, /isSample/);

  const domain = readRepoFile('Sources/TideDomain/BestFishingWindow.swift');
  assert.match(domain, /今日の狙い目/);
  assert.match(domain, /windBatch\?\.isSample == false/);
  assert.match(domain, /shortReason[\s\S]*?潮位変化/);

  const app = readRepoFile('Sources/TideCurrent/TideCurrentApp.swift');
  const spotBranch = app.match(/\} else if let spot \{([\s\S]+?)\n\s+\} else \{/)?.[1];
  assert.ok(spotBranch, 'Spot screen branch must exist');
  assert.ok(spotBranch.indexOf('BestFishingWindowLine(') > spotBranch.indexOf('countdownCard()'));
  assert.ok(spotBranch.indexOf('BestFishingWindowLine(') < spotBranch.indexOf('homeHeader(for: spot)'));
  assert.match(app, /struct BestFishingWindowLine: View/);
  assert.match(app, /\.accessibilityIdentifier\("best-fishing-window"\)/);
  assert.match(app, /\.accessibilityIdentifier\("best-fishing-window-reason"\)/);
  assert.match(app, /Text\(window\.headline\(isToday: isToday\)\)[\s\S]*?Text\(window\.shortReason\)/);
  const reason = app.match(/Text\(window\.shortReason\)([\s\S]+?)\n\s+\}/)?.[1];
  assert.match(reason, /\.lineLimit\(nil\)\s*\.fixedSize\(horizontal: false, vertical: true\)/);
  assert.doesNotMatch(reason, /\.lineLimit\(\d/);

  const chart = app.match(/private struct TideDayChart: View \{[\s\S]+?\n\}/)?.[0];
  assert.ok(chart, 'TideDayChart must exist');
  assert.match(chart, /ForEach\(slackTurns\) \{ turn in\s*PointMark\(x: \.value\("時刻", Double\(turn\.hour\)\),\s*y: \.value\("潮位", turn\.heightCm\)\)\s*\.symbol \{[\s\S]+?Image\(systemName: "diamond\.fill"\)\s*\.font\(\.system\(size: 9\)\)\s*\.foregroundStyle\(Color\.orange\)\s*\.offset\(y: turn\.heightCm >= \(yMin \+ yMax\) \/ 2 \? 14 : -14\)/);
  assert.match(chart, /HStack\(spacing: 4\) \{\s*Image\(systemName: "diamond\.fill"\)\s*\.foregroundStyle\(Color\.orange\)\s*\.accessibilityHidden\(true\)[\s\S]+?\} else \{\s*Text\("転流"\)/);
  assert.equal((chart.match(/Text\("転流"\)/g) ?? []).length, 1);
  assert.doesNotMatch(chart, /\.annotation\(/);
  assert.match(chart, /guard isPro, let windBatch, !windBatch\.isSample else \{ return \[\] \}/);
  assert.match(chart, /\.accessibilityIdentifier\("chart-wind-change"\)/);
  assert.doesNotMatch(chart, /仮のデータ/);
});
