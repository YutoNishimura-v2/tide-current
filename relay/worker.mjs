import stationCatalog from '../Resources/jma-tide-stations.json' with { type: 'json' };

const AREA_CODES = new Set(['01']);
const UPSTREAM = 'https://api.msil.go.jp/tidal-current-prediction/v3/data';
const JMA = 'https://www.data.jma.go.jp/kaiyou/db/tide/suisan';
const JMA_TEXT = 'https://www.data.jma.go.jp/kaiyou/data/db/tide/suisan/txt';
const TIDE_PORTS = new Map(Object.entries(stationCatalog.stations).map(([code, station]) => [code, station.name]));
const MINUTE = 60_000;
const HOUR = 60 * MINUTE;
const DAY = 24 * HOUR;
const JST = 9 * HOUR;
const CLIENT_LIMIT = 60;
const MAX_IN_FLIGHT = 16;
const MAX_BODY_BYTES = 1024 * 1024;
const SOURCE = {
  name: '海上保安庁 海洋状況表示システム（海しる）',
  url: 'https://portal.msil.go.jp/',
  notice: 'サービスの内容は、海上保安庁が保証したものではありません。',
};

function error(status, code, message, headers = {}) {
  return Response.json({ code, message }, {
    status, headers: { 'Cache-Control': 'no-store', ...headers },
  });
}

function unavailable() {
  return error(503, 'RELAY_UNAVAILABLE', '予測データを現在取得できません。');
}

function validate(request, now) {
  const url = new URL(request.url);
  if (!['/current', '/tide'].includes(url.pathname)) return error(404, 'NOT_FOUND', '指定の経路はありません。');
  if (request.method !== 'GET') {
    return error(405, 'METHOD_NOT_ALLOWED', 'GETで指定してください。', { Allow: 'GET' });
  }
  if (url.pathname === '/tide') return validateTide(url.searchParams, now);
  const areaCode = url.searchParams.get('areaCode');
  const time = url.searchParams.get('time');
  if (url.searchParams.size !== 2 || areaCode === null || time === null) {
    return error(400, 'INVALID_QUERY', '海域と時刻をそれぞれ1つ指定してください。');
  }
  if (!AREA_CODES.has(areaCode)) return error(400, 'INVALID_AREA', '対象外の海域です。');
  const match = /^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})$/.exec(time);
  if (time.length !== 12 || !match) return error(400, 'INVALID_TIME', '時刻の形式が正しくありません。');
  const [, year, month, day, hour, minute] = match;
  const iso = `${year}-${month}-${day}T${hour}:${minute}:00.000Z`;
  const wallTime = Date.parse(iso);
  if (!Number.isFinite(wallTime) || new Date(wallTime).toISOString() !== iso) {
    return error(400, 'INVALID_TIME', '時刻の形式が正しくありません。');
  }
  const timeMs = wallTime - JST;
  if (timeMs < now - DAY || timeMs > now + 31 * DAY) {
    return error(400, 'TIME_OUT_OF_RANGE', '過去24時間から31日先までの時刻を指定してください。');
  }
  return { areaCode, hour: time.slice(0, 10) + '00' };
}

function validateTide(params, now) {
  const port = params.get('port');
  const year = params.get('year');
  if (params.size !== 2 || port === null || year === null) {
    return error(400, 'INVALID_QUERY', '地点と年をそれぞれ1つ指定してください。');
  }
  if (!TIDE_PORTS.has(port)) return error(400, 'INVALID_AREA', '対象外の地点です。');
  if (year.length !== 4 || !/^\d{4}$/.test(year)) {
    return error(400, 'INVALID_TIME', '年は西暦4桁で指定してください。');
  }
  const currentYear = new Date(now + JST).getUTCFullYear();
  if (+year < Math.max(2011, currentYear - 1) || +year > currentYear + 1) {
    return error(400, 'TIME_OUT_OF_RANGE', '前年から翌年までの年を指定してください。');
  }
  return { port, year: Number(year) };
}

export default {
  async fetch(request, env) {
    const target = validate(request, Date.now());
    if (target instanceof Response) return target;
    // Cloudflare supplies this header at ingress. Forward only this identity.
    const client = request.headers.get('CF-Connecting-IP');
    if (!client || !/^[\da-fA-F:.]{1,45}$/.test(client)) return unavailable();
    try {
      return await env.RELAY.getByName('global').fetch(new Request(request.url, {
        headers: { 'CF-Connecting-IP': client },
      }));
    } catch {
      console.error('RELAY_UNAVAILABLE');
      return unavailable();
    }
  },
};

export class CurrentRelay {
  constructor(ctx, env, upstreamFetch = fetch, clock = Date.now) {
    this.ctx = ctx;
    this.env = env;
    this.upstreamFetch = upstreamFetch;
    this.clock = clock;
    this.inFlight = new Map();
    this.sweptMinute = -1;
    this.sql = ctx.storage.sql;
    this.sql.exec('CREATE TABLE IF NOT EXISTS clients (id TEXT PRIMARY KEY, minute INTEGER, hits INTEGER)');
    this.sql.exec('CREATE TABLE IF NOT EXISTS budget (id INTEGER PRIMARY KEY, day INTEGER, hits INTEGER)');
    this.sql.exec('CREATE TABLE IF NOT EXISTS cache (id TEXT PRIMARY KEY, expires INTEGER, body TEXT)');
  }

  async fetch(request) {
    try {
      return await this.serve(request);
    } catch {
      console.error('RELAY_UNAVAILABLE');
      return unavailable();
    }
  }

  async serve(request) {
    const now = this.clock();
    const target = validate(request, now);
    if (target instanceof Response) return target;
    const client = request.headers.get('CF-Connecting-IP');
    if (!client) return unavailable();
    const bucket = Math.floor(now / MINUTE);
    if (this.sweptMinute !== bucket) {
      this.sql.exec('DELETE FROM clients WHERE minute < ?', bucket);
      this.sql.exec('DELETE FROM cache WHERE expires <= ?', now);
      this.sweptMinute = bucket;
    }
    const [usage] = this.sql.exec('SELECT hits FROM clients WHERE id = ?', client).toArray();
    if (usage?.hits >= CLIENT_LIMIT) {
      return error(429, 'CLIENT_RATE_LIMIT', 'アクセスが集中しています。少し待って再試行してください。',
        { 'Retry-After': String(Math.ceil((MINUTE - now % MINUTE) / 1000)) });
    }
    this.sql.exec(`INSERT INTO clients VALUES (?, ?, 1)
      ON CONFLICT(id) DO UPDATE SET hits = hits + 1`, client, bucket);

    const key = this.env.MSIL_SUBSCRIPTION_KEY;
    const cap = Number(this.env.MSIL_DAILY_CAP);
    if ((!target.port && (typeof key !== 'string' || !/^[!-~]+$/.test(key))) ||
        !Number.isSafeInteger(cap) || cap < 1) {
      return unavailable();
    }
    const id = target.port ? `tide:${target.port}:${target.year}` : `${target.areaCode}:${target.hour}`;
    const [cached] = this.sql.exec('SELECT body FROM cache WHERE id = ? AND expires > ?', id, now).toArray();
    if (cached) return jsonResponse(cached.body);

    let flight = this.inFlight.get(id);
    if (!flight) {
      const day = Math.floor((now + JST) / DAY);
      const [budget] = this.sql.exec('SELECT hits FROM budget WHERE id = 1 AND day = ?', day).toArray();
      if (budget?.hits >= cap) {
        return error(429, 'DAILY_CAP', '予測データの本日分の取得上限に達しました。日本時間の午前0時以降に再試行してください。',
          { 'Retry-After': String(Math.ceil((DAY - (now + JST) % DAY) / 1000)) });
      }
      if (this.inFlight.size >= MAX_IN_FLIGHT) {
        return error(503, 'RELAY_BUSY', 'アクセスが集中しています。少し待って再試行してください。',
          { 'Retry-After': '5' });
      }
      // All reservations run synchronously in one Durable Object. Count every attempt.
      this.sql.exec(`INSERT INTO budget VALUES (1, ?, 1) ON CONFLICT(id) DO UPDATE SET
        hits = CASE WHEN day = excluded.day THEN hits + 1 ELSE 1 END, day = excluded.day`, day);
      flight = this.load(target, key, id).finally(() => this.inFlight.delete(id));
      this.inFlight.set(id, flight);
      this.ctx.waitUntil(flight);
    }
    const body = await flight;
    return body === null ? error(502, 'UPSTREAM_UNAVAILABLE', target.port
      ? '気象庁の潮位表を取得できません。' : '海しるの潮流データを取得できません。') : jsonResponse(body);
  }

  async load({ areaCode, hour, port, year }, key, id) {
    try {
      const url = new URL(port ? `${JMA_TEXT}/${year}/${port}.txt` : UPSTREAM);
      if (!port) url.search = new URLSearchParams({ areaCode, time: hour });
      const response = await this.upstreamFetch(url, {
        redirect: 'manual',
        signal: AbortSignal.timeout(5_000),
        ...(port ? {} : { headers: { 'Ocp-Apim-Subscription-Key': key } }),
      });
      if (!response.ok) {
        await response.body?.cancel();
        throw new Error();
      }
      const raw = await boundedText(response);
      if (port) {
        const days = parseJMATide(raw, port, year);
        if (days.length !== (Date.UTC(year + 1, 0) - Date.UTC(year, 0)) / DAY) throw new Error();
        const source = { name: '気象庁 潮位表', url: url.href, format: `${JMA}/readme.html` };
        const attribution = '出典：気象庁「潮位表」を加工して作成';
        const body = JSON.stringify({ port, year, source, attribution, days });
        this.sql.exec('INSERT OR REPLACE INTO cache VALUES (?, ?, ?)', id, Date.UTC(year + 2, 0) - JST, body);
        return body;
      }
      const trimmed = raw.trim();
      const data = JSON.parse(trimmed);
      if (data?.type !== 'FeatureCollection' || !Array.isArray(data.features) ||
          Object.hasOwn(data, 'source') || containsSecret(trimmed, key)) {
        throw new Error();
      }
      // Keep the original JSON members and number literals intact.
      const body = trimmed.slice(0, -1) + ',"source":' + JSON.stringify(SOURCE) + '}';
      this.sql.exec('INSERT OR REPLACE INTO cache VALUES (?, ?, ?)', id, this.clock() + HOUR, body);
      return body;
    } catch {
      console.error('UPSTREAM_UNAVAILABLE');
      return null;
    }
  }
}

function containsSecret(raw, key) {
  if (raw.includes(key)) return true;
  if (!raw.includes('\\')) return false;
  // JSON escapes can hide the key in a field name or value, even in duplicate members.
  for (const [literal] of raw.matchAll(/"(?:[^"\\]|\\.)*"/gs)) {
    if (literal.includes('\\') && JSON.parse(literal).includes(key)) return true;
  }
  return false;
}

function jsonResponse(body) {
  return new Response(body, {
    headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' },
  });
}

// https://www.data.jma.go.jp/kaiyou/db/tide/suisan/readme.html
export function parseJMATide(raw, port, year) {
  const spotName = TIDE_PORTS.get(port);
  if (!spotName) throw new Error();
  const lines = raw.replace(/\r?\n$/, '').split(/\r?\n/);
  const seen = new Set();
  return lines.map(line => {
    if (line.length !== 136 || line.slice(78, 80) !== port || numberField(line, 72, 2) !== year % 100) {
      throw new Error();
    }
    const month = numberField(line, 74, 2);
    const date = numberField(line, 76, 2);
    const day = `${year}-${String(month).padStart(2, '0')}-${String(date).padStart(2, '0')}`;
    if (new Date(Date.UTC(year, month - 1, date)).toISOString().slice(0, 10) !== day || seen.has(day)) {
      throw new Error();
    }
    seen.add(day);
    const hourly = [];
    for (let hour = 0; hour < 24; hour++) {
      const heightCm = numberField(line, hour * 3, 3);
      if (heightCm !== 999) hourly.push({ minute: hour * 60, heightCm });
    }
    const events = [];
    for (let index = 0; index < 8; index++) {
      const offset = 80 + 7 * index;
      const time = line.slice(offset, offset + 4);
      const heightCm = numberField(line, offset + 4, 3);
      if (time === '9999' || heightCm === 999) continue;
      const hour = numberField(line, offset, 2);
      const minute = numberField(line, offset + 2, 2);
      if (hour < 0 || hour >= 24 || minute < 0 || minute >= 60) throw new Error();
      events.push({ minute: hour * 60 + minute, heightCm, kind: index < 4 ? 'high' : 'low' });
    }
    return { spotName, day, hourly, events: events.sort((a, b) => a.minute - b.minute) };
  });
}

function numberField(line, offset, length) {
  const value = line.slice(offset, offset + length).trim();
  if (!/^-?\d+$/.test(value)) throw new Error();
  return Number(value);
}

async function boundedText(response) {
  const reader = response.body.getReader();
  const decoder = new TextDecoder('utf-8', { fatal: true });
  let bytes = 0;
  let text = '';
  try {
    for (;;) {
      const { done, value } = await reader.read();
      if (done) return text + decoder.decode();
      bytes += value.byteLength;
      if (bytes > MAX_BODY_BYTES) throw new Error();
      text += decoder.decode(value, { stream: true });
    }
  } catch (error) {
    await reader.cancel().catch(() => {});
    throw error;
  } finally {
    reader.releaseLock();
  }
}
