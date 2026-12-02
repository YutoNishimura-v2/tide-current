const AREA_CODES = new Set(['01']);
const UPSTREAM = 'https://api.msil.go.jp/tidal-current-prediction/v3/data';
const TIDE_STATION_UPSTREAM = 'https://api.msil.go.jp/tide-prediction/v3/station';
const TIDE_DATA_UPSTREAM = 'https://api.msil.go.jp/tide-prediction/v3/data';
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

const errorCodes = new WeakMap();

function error(status, code, message, headers = {}) {
  const response = Response.json({ code, message }, {
    status, headers: { 'Cache-Control': 'no-store', ...headers },
  });
  errorCodes.set(response, code);
  return response;
}

function logOutcome(request, status, startedAt, key, extra = '') {
  const url = new URL(request.url);
  const safePath = sanitizeForLog(`${url.pathname}${url.search}`, key);
  const durationMs = Math.round(performance.now() - startedAt);
  console.log(`${request.method} ${safePath} status=${status}${extra ? ` ${extra}` : ''} duration=${durationMs}ms`);
}

function logErrorResponse(request, response, startedAt, key) {
  const code = errorCodes.get(response);
  logOutcome(request, response.status, startedAt, key, code ? `code=${code}` : '');
  return response;
}

function unavailable() {
  return error(503, 'RELAY_UNAVAILABLE', '予測データを現在取得できません。');
}

function validate(request, now) {
  const url = new URL(request.url);
  if (!['/current', '/tide', '/tide/station'].includes(url.pathname)) return error(404, 'NOT_FOUND', '指定の経路はありません。');
  if (request.method !== 'GET') {
    return error(405, 'METHOD_NOT_ALLOWED', 'GETで指定してください。', { Allow: 'GET' });
  }
  if (url.pathname === '/tide/station') {
    if (url.searchParams.size !== 0) {
      return error(400, 'INVALID_QUERY', 'パラメーターは不要です。');
    }
    return { tideStation: true };
  }
  if (url.pathname === '/tide') {
    return validateMsilTide(url.searchParams, now);
  }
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

function validateMsilTide(params, now) {
  const stationCode = params.get('stationCode');
  const date = params.get('date');
  if (params.size !== 2 || stationCode === null || date === null) {
    return error(400, 'INVALID_QUERY', '地点コードと日付をそれぞれ1つ指定してください。');
  }
  if (!/^\d{4}$/.test(stationCode)) return error(400, 'INVALID_AREA', '対象外の地点です。');
  const match = /^(\d{4})(\d{2})(\d{2})$/.exec(date);
  if (date.length !== 8 || !match) return error(400, 'INVALID_TIME', '日付の形式が正しくありません。');
  const [, year, month, day] = match;
  const iso = `${year}-${month}-${day}T00:00:00.000Z`;
  const wallTime = Date.parse(iso);
  if (!Number.isFinite(wallTime) || new Date(wallTime).toISOString() !== iso) {
    return error(400, 'INVALID_TIME', '日付の形式が正しくありません。');
  }
  const timeMs = wallTime - JST;
  const currentYear = new Date(now + JST).getUTCFullYear();
  const minTimeMs = Date.UTC(Math.max(2011, currentYear - 1), 0, 1) - JST;
  if (timeMs < minTimeMs || timeMs > now + 31 * DAY) {
    return error(400, 'TIME_OUT_OF_RANGE', '前年の1月1日から31日先までの日付を指定してください。');
  }
  return { stationCode, date };
}

export default {
  async fetch(request, env) {
    const startedAt = performance.now();
    const target = validate(request, Date.now());
    if (target instanceof Response) return logErrorResponse(request, target, startedAt, env?.MSIL_SUBSCRIPTION_KEY);
    // Cloudflare supplies this header at ingress. Forward only this identity.
    const client = request.headers.get('CF-Connecting-IP');
    if (!client || !/^[\da-fA-F:.]{1,45}$/.test(client)) {
      return logErrorResponse(request, unavailable(), startedAt, env?.MSIL_SUBSCRIPTION_KEY);
    }
    try {
      return await env.RELAY.getByName('global').fetch(new Request(request.url, {
        headers: { 'CF-Connecting-IP': client },
      }));
    } catch {
      console.error('RELAY_UNAVAILABLE');
      return logErrorResponse(request, unavailable(), startedAt, env?.MSIL_SUBSCRIPTION_KEY);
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
    const startedAt = performance.now();
    try {
      return await this.serve(request, startedAt);
    } catch {
      console.error('RELAY_UNAVAILABLE');
      return logErrorResponse(request, unavailable(), startedAt, this.env?.MSIL_SUBSCRIPTION_KEY);
    }
  }

  async serve(request, startedAt = performance.now()) {
    const key = this.env.MSIL_SUBSCRIPTION_KEY;
    const now = this.clock();
    const target = validate(request, now);
    if (target instanceof Response) return logErrorResponse(request, target, startedAt, key);
    const client = request.headers.get('CF-Connecting-IP');
    if (!client) return logErrorResponse(request, unavailable(), startedAt, key);
    const bucket = Math.floor(now / MINUTE);
    if (this.sweptMinute !== bucket) {
      this.sql.exec('DELETE FROM clients WHERE minute < ?', bucket);
      this.sql.exec('DELETE FROM cache WHERE expires <= ?', now);
      this.sweptMinute = bucket;
    }
    const [usage] = this.sql.exec('SELECT hits FROM clients WHERE id = ?', client).toArray();
    if (usage?.hits >= CLIENT_LIMIT) {
      return logErrorResponse(request, error(429, 'CLIENT_RATE_LIMIT', 'アクセスが集中しています。少し待って再試行してください。',
        { 'Retry-After': String(Math.ceil((MINUTE - now % MINUTE) / 1000)) }), startedAt, key);
    }
    this.sql.exec(`INSERT INTO clients VALUES (?, ?, 1)
      ON CONFLICT(id) DO UPDATE SET hits = hits + 1`, client, bucket);

    const cap = Number(this.env.MSIL_DAILY_CAP);
    if (typeof key !== 'string' || !/^[!-~]+$/.test(key) || !Number.isSafeInteger(cap) || cap < 1) {
      return logErrorResponse(request, unavailable(), startedAt, key);
    }
    const id = target.tideStation
      ? 'msil-tide:station'
      : target.stationCode
        ? `msil-tide:${target.stationCode}:${target.date}`
        : `${target.areaCode}:${target.hour}`;
    const [cached] = this.sql.exec('SELECT body FROM cache WHERE id = ? AND expires > ?', id, now).toArray();
    if (cached) {
      logOutcome(request, 200, startedAt, key, 'cache=hit');
      return jsonResponse(cached.body);
    }

    let flight = this.inFlight.get(id);
    const coalesced = Boolean(flight);
    if (!flight) {
      const day = Math.floor((now + JST) / DAY);
      const [budget] = this.sql.exec('SELECT hits FROM budget WHERE id = 1 AND day = ?', day).toArray();
      if (budget?.hits >= cap) {
        return logErrorResponse(request, error(429, 'DAILY_CAP', '予測データの本日分の取得上限に達しました。日本時間の午前0時以降に再試行してください。',
          { 'Retry-After': String(Math.ceil((DAY - (now + JST) % DAY) / 1000)) }), startedAt, key);
      }
      if (this.inFlight.size >= MAX_IN_FLIGHT) {
        return logErrorResponse(request, error(503, 'RELAY_BUSY', 'アクセスが集中しています。少し待って再試行してください。',
          { 'Retry-After': '5' }), startedAt, key);
      }
      // All reservations run synchronously in one Durable Object. Count every attempt.
      this.sql.exec(`INSERT INTO budget VALUES (1, ?, 1) ON CONFLICT(id) DO UPDATE SET
        hits = CASE WHEN day = excluded.day THEN hits + 1 ELSE 1 END, day = excluded.day`, day);
      flight = this.load(target, key, id).finally(() => this.inFlight.delete(id));
      this.inFlight.set(id, flight);
      this.ctx.waitUntil(flight);
    }
    const body = await flight;
    const unavailableMessage = target.tideStation || target.stationCode
      ? '海しるの潮汐データを取得できません。'
      : '海しるの潮流データを取得できません。';
    if (body === null) {
      const res = error(502, 'UPSTREAM_UNAVAILABLE', unavailableMessage);
      if (coalesced) logOutcome(request, 502, startedAt, key, 'code=UPSTREAM_UNAVAILABLE coalesced=true');
      return res;
    }
    if (coalesced) logOutcome(request, 200, startedAt, key, 'coalesced=true');
    return jsonResponse(body);
  }

  async load({ areaCode, hour, tideStation, stationCode, date }, key, id) {
    const method = 'GET';
    const url = new URL(
      tideStation
        ? TIDE_STATION_UPSTREAM
        : stationCode
          ? TIDE_DATA_UPSTREAM
          : UPSTREAM,
    );
    if (stationCode) url.search = new URLSearchParams({ stationCode, date });
    else if (areaCode) url.search = new URLSearchParams({ areaCode, time: hour });
    const safePath = sanitizeForLog(`${url.pathname}${url.search}`, key);
    const startedAt = performance.now();
    try {
      const response = await this.upstreamFetch(url, {
        method,
        redirect: 'manual',
        signal: AbortSignal.timeout(10_000),
        headers: { 'Ocp-Apim-Subscription-Key': key },
      });
      if (!response.ok) {
        const rawError = response.body ? await boundedText(response).catch(() => '') : '';
        const durationMs = Math.round(performance.now() - startedAt);
        const snippet = sanitizeForLog(rawError, key).slice(0, 200);
        console.log(`${method} ${safePath} status=${response.status} duration=${durationMs}ms${snippet ? ` body=${snippet}` : ''}`);
        throw new Error();
      }
      const raw = await boundedText(response);
      const trimmed = raw.trim();
      const data = JSON.parse(trimmed);
      const validShape = stationCode
        ? typeof data?.stationCode === 'string' && Array.isArray(data.tide)
        : data?.type === 'FeatureCollection' && Array.isArray(data.features);
      if (!validShape || Object.hasOwn(data, 'source')) {
        throw new Error('INVALID_UPSTREAM_SHAPE');
      }
      if (containsSecret(trimmed, key)) {
        throw new Error('SECRET_IN_UPSTREAM');
      }
      const durationMs = Math.round(performance.now() - startedAt);
      console.log(`${method} ${safePath} status=${response.status} duration=${durationMs}ms`);
      // Keep the original JSON members and number literals intact.
      const body = trimmed.slice(0, -1) + ',"source":' + JSON.stringify(SOURCE) + '}';
      const ttl = tideStation || stationCode ? DAY : HOUR;
      this.sql.exec('INSERT OR REPLACE INTO cache VALUES (?, ?, ?)', id, this.clock() + ttl, body);
      return body;
    } catch (err) {
      if (err?.message) {
        const durationMs = Math.round(performance.now() - startedAt);
        const snippet = sanitizeForLog(err.message, key).slice(0, 200);
        console.log(`${method} ${safePath} status=ERR duration=${durationMs}ms${snippet ? ` body=${snippet}` : ''}`);
      }
      console.error('UPSTREAM_UNAVAILABLE');
      return null;
    }
  }
}

function sanitizeForLog(text, key) {
  if (!text) return '';
  const singleLine = String(text).replace(/[\r\n]+/g, ' ').trim();
  if (!key) return singleLine;
  const clean = singleLine.replaceAll(key, '[REDACTED]');
  try {
    if (containsSecret(clean, key)) return '[REDACTED]';
  } catch {
    return '[REDACTED]';
  }
  return clean;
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
      if (bytes > MAX_BODY_BYTES) throw new Error('BODY_TOO_LARGE');
      text += decoder.decode(value, { stream: true });
    }
  } catch (error) {
    await reader.cancel().catch(() => {});
    throw error;
  } finally {
    reader.releaseLock();
  }
}
