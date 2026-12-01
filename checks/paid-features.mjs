import { currentMapSpeedStep, currentTimeStrip } from './tide-table.mjs';

const dayLength = 86_400_000;
const japanOffset = 9 * 3_600_000;
const japanDay = date => new Date(date + japanOffset).toISOString().slice(0, 10);

export function currentHourSlot(now) {
  if (!Number.isFinite(now)) return null;
  const iso = new Date(now + japanOffset).toISOString();
  return `${iso.slice(0, 4)}${iso.slice(5, 7)}${iso.slice(8, 10)}${iso.slice(11, 13)}00`;
}

export function currentHeadlineRow(rows, now) {
  if (!rows.length) return null;
  const sorted = [...rows].sort((a, b) => a.time.localeCompare(b.time));
  const slot = currentHourSlot(now);
  if (slot == null) return sorted[0];
  return sorted.find(row => row.time >= slot) ?? sorted.at(-1);
}

function currentDate(time) {
  const day = time.replace(/^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})$/, '$1-$2-$3T$4:$5:00+09:00');
  return Date.parse(day);
}

export function cachedCurrentEvents(spot, predictions) {
  const runs = [];
  let previous;
  for (const prediction of [...predictions].sort((a, b) => a.time.localeCompare(b.time))) {
    const date = currentDate(prediction.time);
    if (!Number.isFinite(date) || date === previous) continue;
    if (date - previous === 3_600_000) runs.at(-1).push(prediction);
    else runs.push([prediction]);
    previous = date;
  }

  return runs.filter(run => run.length > 1).flatMap(run => {
    const rows = currentTimeStrip(spot, run);
    return rows.flatMap((row, index) => {
      const followingSpeed = rows.slice(index).some(next => next.point.speedKt !== row.point.speedKt);
      const turn = row.isTurn;
      const slack = turn || (row.isSlack && index > 0 && followingSpeed);
      const date = currentDate(row.time);
      return turn || slack ? [{ id: 'current-alert.' + spot.id + '.' + date / 1000, date, turn, slack }] : [];
    });
  });
}

export function notificationPlan(events, now, expires, otherPending) {
  const capacity = Math.max(0, 64 - Math.max(0, otherPending));
  const seen = new Set();
  return events.filter(event => event.date - 30 * 60_000 > now && event.date < expires)
    .sort((a, b) => a.date - b.date || (a.id < b.id ? -1 : Number(a.id > b.id)))
    .filter(event => {
      if (seen.has(event.id)) return false;
      seen.add(event.id);
      return true;
    })
    .slice(0, capacity);
}

export function countdownText(kind, remainingMinutes) {
  const clamped = Math.max(0, Math.trunc(remainingMinutes));
  const hours = Math.floor(clamped / 60);
  const minutes = clamped % 60;
  let duration;
  if (hours > 0 && minutes > 0) duration = `${hours}時間${minutes}分`;
  else if (hours > 0) duration = `${hours}時間`;
  else duration = `${minutes}分`;
  const label = kind === 'turn' ? '転流' : '潮止まり';
  return `次の${label}まで ${duration}`;
}

export function nextCurrentCountdownFromEvents(events, now, limit = Infinity) {
  const next = [...events]
    .sort((a, b) => a.date - b.date)
    .find(event => (event.turn || event.slack) && event.date > now && event.date < limit);
  if (!next) return null;
  const remainingMinutes = Math.max(1, Math.ceil((next.date - now) / 60_000));
  const kind = next.turn ? 'turn' : 'slack';
  return { event: next, kind, remainingMinutes, text: countdownText(kind, remainingMinutes) };
}

export function nextCurrentCountdown(spot, predictions, now, limit = Infinity) {
  return nextCurrentCountdownFromEvents(cachedCurrentEvents(spot, predictions), now, limit);
}

export function widgetCountdownTimeline({ expires, tables, events }, now, minuteUpdates = 60) {
  const eventDates = events.filter(event => (event.turn || event.slack) && event.date < expires).map(event => event.date);
  const midnight = (Math.floor((now + japanOffset) / dayLength) + 1) * dayLength - japanOffset;
  const nextMinute = (Math.floor(now / 60_000) + 1) * 60_000;
  const minuteTicks = Array.from({ length: Math.max(0, minuteUpdates) }, (_, offset) => nextMinute + offset * 60_000);
  const dates = expires > now
    ? [...new Set([now, midnight, midnight + dayLength, expires, ...eventDates, ...minuteTicks])]
        .filter(date => date >= now && date <= expires).sort((a, b) => a - b)
    : [now];

  return dates.map(date => ({
    date,
    tides: date < expires ? tables.find(table => table.day === japanDay(date))?.events ?? null : null,
    countdown: date < expires ? nextCurrentCountdownFromEvents(events, date, expires) : null,
  }));
}

export function widgetTimeline({ expires, tables, events }, now) {
  const turns = events.filter(event => event.turn && event.date < expires)
    .map(event => event.date).sort((a, b) => a - b);
  const midnight = (Math.floor((now + japanOffset) / dayLength) + 1) * dayLength - japanOffset;
  const dates = expires > now
    ? [...new Set([now, midnight, midnight + dayLength, expires, ...turns])]
        .filter(date => date >= now && date <= expires).sort((a, b) => a - b)
    : [now];

  return dates.map(date => ({
    date,
    tides: date < expires ? tables.find(table => table.day === japanDay(date))?.events ?? null : null,
    nextTurn: date < expires ? turns.find(turn => turn > date) ?? null : null,
  }));
}

export function opensPaywall(plan, trigger, enabled) {
  return plan === 'free' && (trigger === 'lockedMap' || (trigger === 'notificationToggle' && enabled === true));
}

export function personalCatchStatistics(records) {
  const tide = { rising: 0, falling: 0 };
  const speed = [0, 0, 0, 0];
  for (const { count, trend, sampleTide, knots, sample } of records) {
    if (!Number.isInteger(count) || count <= 0) continue;
    if (!sampleTide && Object.hasOwn(tide, trend)) tide[trend] += count;
    if (!sample && Number.isFinite(knots) && knots >= 0) speed[currentMapSpeedStep(knots)] += count;
  }
  const most = Math.max(...Object.values(tide));
  return { tide, speed, topTides: Object.keys(tide).filter(stage => most > 0 && tide[stage] === most) };
}

function ringContains(longitude, latitude, ring) {
  let inside = false;
  for (let index = 1; index < ring.length; index++) {
    const [ax, ay] = ring[index - 1];
    const [bx, by] = ring[index];
    const cross = (longitude - ax) * (by - ay) - (latitude - ay) * (bx - ax);
    if (Math.abs(cross) < 1e-10 &&
        Math.min(ax, bx) <= longitude && longitude <= Math.max(ax, bx) &&
        Math.min(ay, by) <= latitude && latitude <= Math.max(ay, by)) return true;
    if ((ay > latitude) !== (by > latitude) &&
        longitude < ax + (latitude - ay) * (bx - ax) / (by - ay)) inside = !inside;
  }
  return inside;
}

export function currentAreaAt({ longitude, latitude }, areas) {
  if (!Number.isFinite(longitude) || Math.abs(longitude) > 180 ||
      !Number.isFinite(latitude) || Math.abs(latitude) > 90) return undefined;
  const containing = areas.find(area => area.polygons.some(([outer, ...holes]) =>
    ringContains(longitude, latitude, outer) &&
    !holes.some(hole => ringContains(longitude, latitude, hole))));
  if (containing) return containing;

  let nearest;
  let minimum = Infinity;
  for (const area of areas) {
    for (const polygon of area.polygons) {
      for (const ring of polygon) {
        for (let index = 1; index < ring.length; index++) {
          const [ax, ay] = ring[index - 1];
          const [bx, by] = ring[index];
          const dx = bx - ax;
          const dy = by - ay;
          const length = dx * dx + dy * dy;
          const x = longitude - ax;
          const y = latitude - ay;
          const fraction = length > 0 ? Math.max(0, Math.min(1, (x * dx + y * dy) / length)) : 0;
          const distance = (x - fraction * dx) ** 2 + (y - fraction * dy) ** 2;
          if (distance < minimum) {
            minimum = distance;
            nearest = area;
          }
        }
      }
    }
  }
  return minimum <= 0.1 ** 2 ? nearest : undefined;
}

export function parseCurrentAreas(collection) {
  const areas = new Map();
  if (collection?.type !== 'FeatureCollection' || !Array.isArray(collection.features)) {
    throw new Error('Invalid area collection');
  }
  for (const feature of collection.features) {
    const { areaCode, nameJa, areaNameJa, areaName } = feature?.properties ?? {};
    const { type, coordinates } = feature?.geometry ?? {};
    if (typeof areaCode !== 'string' || areaCode.length !== 2 || !/^[0-9]{2}$/.test(areaCode) ||
        [nameJa, areaNameJa, areaName].some(name => name != null && typeof name !== 'string')) continue;
    const polygons = type === 'Polygon' ? [coordinates] : type === 'MultiPolygon' ? coordinates : [];
    if (!Array.isArray(polygons) || !polygons.length || !polygons.every(polygon =>
      Array.isArray(polygon) && polygon.length && polygon.every(validAreaRing))) continue;

    const existing = areas.get(areaCode);
    if (existing) existing.polygons = existing.polygons.concat(polygons);
    else areas.set(areaCode, {
      id: areaCode, name: nameJa ?? areaNameJa ?? areaName ?? `海域 ${areas.size + 1}`, polygons,
    });
  }
  if (!areas.size) throw new Error('No usable current areas');
  return [...areas.values()];
}

function validAreaRing(ring) {
  if (!Array.isArray(ring) || ring.length < 4 || !ring.every(point =>
    Array.isArray(point) && point.length >= 2 && point.every(Number.isFinite) &&
    Math.abs(point[0]) <= 180 && Math.abs(point[1]) <= 90)) return false;
  const first = ring[0];
  const last = ring.at(-1);
  return first.length === last.length && first.every((value, index) => value === last[index]);
}

const catchColumns = [
  '日時（日本時間）', '釣り場', '緯度', '経度', '魚種', 'サイズ（cm）', '匹数', 'メモ',
  '潮汐推算地点', '潮汐', '次の満潮・干潮', '次の時刻（日本時間）',
  '潮流予測時刻（日本時間）', '流速（ノット）', '流向（度）', '潮流の種類', '潮汐の種類',
];

export function catchCSV(rows) {
  function encode(value) {
    if (typeof value === 'number') return String(value);
    if (value == null) return '';
    const prefix = /^[=+@-]/.test(value.trimStart()) || /^[\t\r\n]/.test(value) ? "'" : '';
    return '"' + prefix + value.replaceAll('"', '""') + '"';
  }
  return Buffer.from('\uFEFF' + [catchColumns, ...rows].map(row => row.map(encode).join(',') + '\r\n').join(''));
}

const phaseOrder = ['rising', 'falling', 'slack'];
const phaseLabels = { rising: '上げ', falling: '下げ', slack: '潮止まり' };
const tideNameOrder = ['大潮', '中潮', '小潮', '長潮', '若潮'];

export function summarizeCatchPatterns(catches) {
  if (!Array.isArray(catches) || catches.length < 2) return null;
  const phaseCounts = new Map();
  const tideNameCounts = new Map();
  const bandCounts = new Map();

  for (const item of catches) {
    const jst = new Date(item.date + japanOffset);
    const hour = jst.getUTCHours();
    const minuteOfDay = hour * 60 + jst.getUTCMinutes();
    const bandIndex = Math.floor((((hour % 24) + 24) % 24) / 3);
    bandCounts.set(bandIndex, (bandCounts.get(bandIndex) ?? 0) + 1);

    if (item.tideName) {
      tideNameCounts.set(item.tideName, (tideNameCounts.get(item.tideName) ?? 0) + 1);
    }

    let phase = null;
    if (Number.isFinite(item.currentSpeed) && item.currentSpeed >= 0 && item.currentSpeed < 0.3) {
      phase = 'slack';
    } else if (Number.isInteger(item.nextTurnMinute) && Math.abs(item.nextTurnMinute - minuteOfDay) <= 30) {
      phase = 'slack';
    } else if (item.tideTrend === 'rising' || item.tideTrend === 'falling') {
      phase = item.tideTrend;
    }
    if (phase) {
      phaseCounts.set(phase, (phaseCounts.get(phase) ?? 0) + 1);
    }
  }

  const maxPhase = phaseCounts.size ? Math.max(...phaseCounts.values()) : 0;
  const topPhase = maxPhase > 0 ? phaseOrder.find(p => phaseCounts.get(p) === maxPhase) ?? null : null;
  const maxName = tideNameCounts.size ? Math.max(...tideNameCounts.values()) : 0;
  const topTideName = maxName > 0 ? tideNameOrder.find(n => tideNameCounts.get(n) === maxName) ?? null : null;
  const maxBand = Math.max(...bandCounts.values());
  const topBandIndex = Array.from({ length: 8 }, (_, i) => i).find(i => bandCounts.get(i) === maxBand) ?? 0;
  const topBandLabel = `${topBandIndex * 3}〜${topBandIndex * 3 + 3}時`;
  const topCount = topPhase ? phaseCounts.get(topPhase) : maxBand;
  const headline = [topTideName, topPhase ? phaseLabels[topPhase] : null, topBandLabel].filter(Boolean).join('・');

  return {
    tidePhase: topPhase,
    tideName: topTideName,
    timeBand: topBandLabel,
    total: catches.length,
    topCount,
    headline,
    countText: `${catches.length}件中${topCount}件`,
  };
}
