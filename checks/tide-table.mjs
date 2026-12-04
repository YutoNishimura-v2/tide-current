function validDay(day) {
  if (typeof day !== 'string' || day.length !== 10 || !/^\d{4}-\d{2}-\d{2}$/.test(day)) return false;
  const [year, month, dayOfMonth] = day.split('-').map(Number);
  if (year === 0 || month < 1 || month > 12) return false;
  const leapYear = year % 4 === 0 && (year % 100 !== 0 || year % 400 === 0);
  const monthLengths = [31, leapYear ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
  return dayOfMonth >= 1 && dayOfMonth <= monthLengths[month - 1];
}

function validMinute(minute) {
  return Number.isInteger(minute) && minute >= 0 && minute < 1440;
}

function validRows(rows, validRow) {
  return Array.isArray(rows) && rows.every(row =>
    row !== null && typeof row === 'object' && validMinute(row.minute) &&
    Number.isFinite(row.heightCm) && validRow(row)
  ) && new Set(rows.map(row => row.minute)).size === rows.length;
}

export function parseTideTable(json) {
  const input = JSON.parse(json);
  if (input === null || typeof input.spotName !== 'string' ||
      !/[^\p{White_Space}]/u.test(input.spotName) || !validDay(input.day) ||
      !validRows(input.hourly, row => row.minute % 60 === 0) ||
      !validRows(input.events, row => row.kind === 'high' || row.kind === 'low')) {
    throw new TypeError('Invalid tide table');
  }

  const { spotName, day, hourly, events } = input;
  const byTime = (left, right) => left.minute - right.minute;
  return { spotName, day, hourly: hourly.sort(byTime), events: events.sort(byTime) };
}

export function dailyHighLow(table, day) {
  return day === table.day ? table.events : [];
}

export function nextTurn(table, day, minute) {
  if (!validMinute(minute)) return null;
  return dailyHighLow(table, day).find(event => event.minute > minute) ?? null;
}

export function nextTideCountdown(table, followingDay, nowMinute) {
  if (!validMinute(nowMinute)) return null;
  let event = nextTurn(table, table.day, nowMinute);
  let dayOffset = 0;
  if (!event && followingDay) {
    const nextDay = new Date(Date.parse(table.day + 'T00:00:00Z') + 86_400_000);
    if (nextDay.toISOString().slice(0, 10) !== followingDay.day) return null;
    event = followingDay.events[0];
    dayOffset = 1440;
  }
  if (!event) return null;
  const remaining = dayOffset + event.minute - nowMinute;
  const hours = Math.floor(remaining / 60);
  const minutes = remaining % 60;
  const duration = hours > 0 ? hours + '時間' + minutes + '分' : minutes + '分';
  const hour = String(Math.floor(event.minute / 60)).padStart(2, '0');
  const minute = String(event.minute % 60).padStart(2, '0');
  const time = `${dayOffset ? '明日 ' : ''}${hour}:${minute}`;
  return `次の${event.kind === 'high' ? '満潮' : '干潮'} ${time}（あと${duration}）`;
}

function validLocation(location) {
  return Number.isFinite(location?.latitude) && Math.abs(location.latitude) <= 90 &&
    Number.isFinite(location?.longitude) && Math.abs(location.longitude) <= 180;
}

export function parseMSILTide(json, station, day) {
  const response = JSON.parse(json);
  if (response?.stationCode !== station.code || !validDay(day) ||
      (response.interval != null && response.interval !== 60) ||
      !Array.isArray(response.tide) || response.tide.length !== 1440 ||
      !response.tide.every(Number.isSafeInteger)) {
    throw new TypeError('Invalid MSIL tide prediction');
  }
  const heights = response.tide;
  const hourly = Array.from({ length: 24 }, (_, hour) => ({
    minute: hour * 60, heightCm: heights[hour * 60],
  }));
  const events = [];
  let start = 0;
  for (const [end, heightCm] of heights.entries()) {
    const next = end + 1;
    if (heights[next] === heightCm) continue;
    const before = heights[start - 1];
    const after = heights[next];
    const minute = start + Math.floor((end - start) / 2);
    if (heightCm > before && heightCm > after) events.push({ minute, heightCm, kind: 'high' });
    if (heightCm < before && heightCm < after) events.push({ minute, heightCm, kind: 'low' });
    start = next;
  }
  return { spotName: station.name, day, hourly, events };
}

export function parseMSILTideStations(json) {
  const input = JSON.parse(json);
  if (!Array.isArray(input?.features) || !input.features.length) throw new TypeError('Missing stations');
  const stations = input.features.map(feature => {
    const geometry = feature?.geometry;
    const { stationCode: code, nameJa: name } = feature?.properties ?? {};
    if ((geometry?.type != null && geometry.type !== 'Point') ||
        !Array.isArray(geometry?.coordinates) || geometry.coordinates.length !== 2 ||
        typeof code !== 'string' || !/^[0-9]{4}$/.test(code) || code.length !== 4 ||
        typeof name !== 'string' || !name.trim()) throw new TypeError('Invalid station');
    const [longitude, latitude] = geometry.coordinates;
    const location = { latitude, longitude };
    if (!validLocation(location)) throw new TypeError('Invalid station coordinates');
    return { code, name, location };
  });
  if (new Set(stations.map(station => station.code)).size !== stations.length) {
    throw new TypeError('Duplicate station code');
  }
  return stations;
}

export function nearestTideStation(spot, stations) {
  const ordered = [...stations].sort((left, right) => left.code < right.code ? -1 : 1);
  return nearestCurrentPoint(spot, ordered);
}

export function tideState(table, day, minute) {
  if (day !== table.day || !validMinute(minute)) return null;
  const next = nextTurn(table, day, minute);
  if (next) return { trend: next.kind === 'high' ? 'rising' : 'falling', nextTurn: next };
  const before = table.hourly.findLast(row => row.minute <= minute);
  const after = table.hourly.find(row => row.minute > minute);
  if (!before || !after || after.minute - before.minute !== 60 || before.heightCm === after.heightCm) return null;
  return { trend: after.heightCm > before.heightCm ? 'rising' : 'falling', nextTurn: null };
}

function roundAwayFromZero(value) {
  return Math.sign(value) * Math.round(Math.abs(value));
}

export function roundedCatchLocation(location) {
  if (!validLocation(location)) return null;
  const latitude = roundAwayFromZero(location.latitude * 100) / 100;
  const cells = Math.max(1, Math.round(36000 * Math.cos(latitude * Math.PI / 180)));
  const longitude = roundAwayFromZero(location.longitude / 360 * cells) * 360 / cells;
  const wrapped = longitude >= 180 ? longitude - 360 : longitude < -180 ? longitude + 360 : longitude;
  return { latitude: latitude || 0, longitude: wrapped || 0 };
}

const graphemes = new Intl.Segmenter('ja', { granularity: 'grapheme' });

export function validateCatchEntry({ date, now, spot, species, size, count }) {
  if (!Number.isFinite(date) || !Number.isFinite(now) || date > now) throw new TypeError('date');
  if (!validLocation(spot)) throw new TypeError('spot');
  const name = typeof species === 'string' ? species.trim() : '';
  if (!name || [...graphemes.segment(name)].length > 24 || /[\n\r\v\f\u0085\u2028\u2029]/u.test(name)) {
    throw new TypeError('species');
  }
  if (!Number.isFinite(size) || size < 0.1 || size > 999.9) throw new TypeError('size');
  if (!Number.isInteger(count) || count < 1 || count > 999) throw new TypeError('count');
  return name;
}

function validCurrentTime(time) {
  return typeof time === 'string' && time.length === 12 && /^\d{12}$/.test(time) &&
    validDay(`${time.slice(0, 4)}-${time.slice(4, 6)}-${time.slice(6, 8)}`) &&
    time.slice(8, 10) < '24' && time.slice(10) < '60';
}

export function parseCurrent(json) {
  const input = JSON.parse(json);
  if (input?.type !== 'FeatureCollection' || !Array.isArray(input.features) || input.features.length === 0) {
    throw new TypeError('Invalid current response');
  }
  return input.features.map(feature => {
    const coordinates = feature?.geometry?.coordinates;
    if (feature?.type !== 'Feature' || feature.geometry?.type !== 'Point' ||
        !Array.isArray(coordinates) || coordinates.length !== 2) {
      throw new TypeError('Invalid current geometry');
    }
    const [longitude, latitude] = coordinates;
    const location = { latitude, longitude };
    const { currentDirection: direction, currentSpeedMs: speedMs, currentSpeedKt: speedKt } =
      feature.properties ?? {};
    if (!validLocation(location) || !Number.isFinite(direction) || direction < 0 || direction > 360 ||
        !Number.isFinite(speedMs) || speedMs < 0 || !Number.isFinite(speedKt) || speedKt < 0) {
      throw new TypeError('Invalid current point');
    }
    return { location, direction, speedMs, speedKt };
  });
}

export function nearestCurrentPoint(location, points) {
  if (!validLocation(location)) return null;
  const radians = Math.PI / 180;
  let nearest = null;
  let shortest = Infinity;
  for (const point of points) {
    const other = point.location;
    const distance = Math.sin((other.latitude - location.latitude) * radians / 2) ** 2 +
      Math.cos(location.latitude * radians) * Math.cos(other.latitude * radians) *
      Math.sin((other.longitude - location.longitude) * radians / 2) ** 2;
    if (distance < shortest) {
      nearest = point;
      shortest = distance;
    }
  }
  return nearest;
}

export function currentPredictionDate(time) {
  const iso = time.replace(/^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})$/, '$1-$2-$3T$4:$5:00+09:00');
  return Date.parse(iso);
}

export function currentTimeStrip(location, predictions) {
  if (!validLocation(location) || !predictions.every(({ time }) => validCurrentTime(time)) ||
      new Set(predictions.map(({ time }) => time)).size !== predictions.length) {
    throw new TypeError('Invalid current series');
  }
  const sorted = [...predictions].sort((left, right) => left.time < right.time ? -1 : 1);
  const rows = sorted.map(({ time, points }) => {
    const point = nearestCurrentPoint(location, points);
    if (point === null) throw new TypeError('Missing current points');
    return { time, point, isSlack: false, isTurn: false };
  });
  const dates = sorted.map(({ time }) => currentPredictionDate(time));
  const hasPreviousHour = dates.map((date, index) => date - dates[index - 1] === 3_600_000);
  let start = 0;
  for (const [index, row] of rows.entries()) {
    const previous = hasPreviousHour[index] ? rows[index - 1].point : undefined;
    const change = previous ? Math.abs(row.point.direction - previous.direction) : 0;
    row.isTurn = Math.min(change, 360 - change) > 90;
    row.isSlack ||= row.isTurn;

    const speed = row.point.speedKt;
    const nextSpeed = hasPreviousHour[index + 1] ? rows[index + 1].point.speedKt : undefined;
    if (nextSpeed === speed) continue;
    const previousSpeed = hasPreviousHour[start] ? rows[start - 1].point.speedKt : undefined;
    if ((previousSpeed ?? Infinity) > speed && (nextSpeed ?? Infinity) > speed &&
        (speed === 0 || (previousSpeed !== undefined && nextSpeed !== undefined))) {
      rows[start].isSlack = true;
    }
    start = index + 1;
  }
  return rows;
}

export function currentMapSpeedStep(knots) {
  if (knots < 0.5) return 0;
  if (knots < 1) return 1;
  if (knots < 2) return 2;
  return 3;
}

export function currentMapHourlyTimes(day) {
  if (!validDay(day)) throw new TypeError('Invalid current day');
  const prefix = day.replaceAll('-', '');
  return Array.from({ length: 24 }, (_, hour) => `${prefix}${String(hour).padStart(2, '0')}00`);
}

export function currentMapCacheKey(day, areaCode = '01') {
  if (!validDay(day) || typeof areaCode !== 'string' || !/^[0-9]{2}$/.test(areaCode)) {
    throw new TypeError('Invalid current cache key');
  }
  return `msil-v3-${areaCode}-${day}.json`;
}

export function currentMapMarks(location, predictions) {
  return currentTimeStrip(location, predictions)
    .filter(({ isSlack, isTurn }) => isSlack || isTurn)
    .map(({ time, isSlack, isTurn }) => {
      const hour = Number(time.slice(8, 10));
      return { hour, position: hour / 23, isSlack, isTurn };
    });
}
