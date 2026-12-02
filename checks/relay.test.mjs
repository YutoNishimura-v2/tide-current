import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdtempSync, readFileSync, readdirSync, rmSync } from 'node:fs';
import { get as httpGet } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import worker, { CurrentRelay } from '../relay/worker.mjs';
import { createRelayClock, createRelayHandler } from '../.github/scripts/run-ci-relay.mjs';
import { readCurrentSample } from '../test/helpers/no-real-root.mjs';

const now = Date.parse('2026-11-26T00:00:00Z');
const key = 'mock-secret-for-test-only';
const fixture = JSON.parse(readCurrentSample());

function harness(t, { cap = 100, upstream = () => Response.json(fixture) } = {}) {
  t.mock.timers.enable({ apis: ['Date'], now });
  const database = new DatabaseSync(':memory:');
  t.after(() => database.close());
  const ctx = {
    storage: {
      sql: {
        exec(statement, ...params) {
          const prepared = database.prepare(statement);
          if (statement.startsWith('SELECT')) return { toArray: () => prepared.all(...params) };
          prepared.run(...params);
        },
      },
    },
    waitUntil() {},
  };
  const requests = [];
  const env = { MSIL_DAILY_CAP: String(cap), MSIL_SUBSCRIPTION_KEY: key };
  const fakeFetch = (url, init) => {
    requests.push({ url, init });
    return upstream(url, init);
  };
  let relay = new CurrentRelay(ctx, env, fakeFetch);
  function send(query, { path = '/current', method = 'GET', client = '192.0.2.1' } = {}) {
    return worker.fetch(new Request(`https://relay.example${path}?${query}`, {
      method, headers: { 'CF-Connecting-IP': client, 'X-Forwarded-For': '192.0.2.250' },
    }), { RELAY: { getByName(name) { assert.equal(name, 'global'); return relay; } } });
  }
  return {
    send, requests, env,
    restart() { relay = new CurrentRelay(ctx, env, fakeFetch); },
  };
}

const at = time => `areaCode=01&time=${time}`;

async function expectError(response, status, code) {
  assert.equal(response.status, status);
  const body = await response.json();
  assert.equal(body.code, code);
  assert.match(body.message, /[ぁ-ん]/);
}

test('current route admits only GET with an allow-listed area and exactly two parameters', async t => {
  const { send, requests } = harness(t);
  await expectError(await send(at('202611260900'), { path: '/area' }), 404, 'NOT_FOUND');
  await expectError(await send(at('202611260900'), { method: 'POST' }), 405, 'METHOD_NOT_ALLOWED');
  await expectError(await send('areaCode=02&time=202611260900'), 400, 'INVALID_AREA');
  await expectError(await send('areaCode=01&areaCode=01'), 400, 'INVALID_QUERY');
  await expectError(await send(at('202611260900') + '&extra=1'), 400, 'INVALID_QUERY');
  assert.equal(requests.length, 0);
});

test('relay validates calendar dates and the inclusive Japan-time window', async t => {
  const { send, requests } = harness(t);
  for (const time of ['202611310900', '202611262400', '202611260960', '202611260900%0A']) {
    await expectError(await send(at(time)), 400, 'INVALID_TIME');
  }
  for (const time of ['202611250859', '202612270901']) {
    await expectError(await send(at(time)), 400, 'TIME_OUT_OF_RANGE');
  }
  assert.equal(requests.length, 0);
  for (const time of ['202611250900', '202612270900']) {
    assert.equal((await send(at(time))).status, 200);
  }
  assert.equal(requests.length, 2);
});

test('relay coalesces the same area and hour across clients and keeps the cache on restart', async t => {
  const { send, requests, restart } = harness(t);
  const [first, second] = await Promise.all([
    send(at('202611260919')), send(at('202611260930'), { client: '192.0.2.2' }),
  ]);
  restart();
  const third = await send(at('202611260945'));
  for (const response of [first, second, third]) {
    assert.equal(response.status, 200);
    const { source, ...body } = await response.json();
    assert.deepEqual(body, fixture);
    assert.match(source.name, /海上保安庁/);
    assert.match(source.notice, /保証/);
  }
  assert.equal(requests.length, 1);
  assert.equal(requests[0].url.href,
    'https://api.msil.go.jp/tidal-current-prediction/v3/data?areaCode=01&time=202611260900');
  assert.deepEqual(requests[0].init.headers, { 'Ocp-Apim-Subscription-Key': key });
  assert.equal(requests[0].init.redirect, 'manual');
  t.mock.timers.tick(3_600_000);
  assert.equal((await send(at('202611260900'))).status, 200);
  assert.equal(requests.length, 2);
});

test('relay strips upstream headers and rejects secret echoes and upstream errors without logging details', async t => {
  const log = t.mock.method(console, 'error', () => {});
  const headers = { 'X-Upstream-Secret': key, Location: `https://upstream.example/${key}` };
  const outcomes = [
    () => Response.json(fixture, { headers }),
    () => Response.json({ ...fixture, details: key }, { headers }),
    () => new Response(JSON.stringify({ ...fixture, details: key }).replace(key, '\\u006d' + key.slice(1)), { headers }),
    () => new Response('{"details":"\\u006d' + key.slice(1) + '","details":null,' +
      JSON.stringify(fixture).slice(1), { headers }),
    () => new Response(key, { status: 302, headers }),
    () => { throw new Error(key); },
  ];
  const { send } = harness(t, { upstream: () => outcomes.shift()() });
  for (const [hour, status] of [[9, 200], [10, 502], [11, 502], [12, 502], [13, 502], [14, 502]]) {
    const response = await send(at(`20261126${String(hour).padStart(2, '0')}00`));
    assert.equal(response.status, status);
    assert.equal(response.headers.get('location'), null);
    assert.equal(response.headers.get('x-upstream-secret'), null);
    assert.ok(!(await response.text()).includes(key));
  }
  assert.deepEqual(log.mock.calls.map(call => call.arguments), Array.from({ length: 5 }, () => ['UPSTREAM_UNAVAILABLE']));
});

test('global daily cap reserves concurrent misses and survives restart while serving cached responses', async t => {
  const { send, requests, restart, env } = harness(t, { cap: 1 });
  delete env.MSIL_DAILY_CAP;
  await expectError(await send(at('202611260900')), 503, 'RELAY_UNAVAILABLE');
  assert.equal(requests.length, 0);
  env.MSIL_DAILY_CAP = '1';
  const [first, second] = await Promise.all([
    send(at('202611260900')), send(at('202611261000'), { client: '192.0.2.2' }),
  ]);
  assert.equal(first.status, 200);
  await expectError(second, 429, 'DAILY_CAP');
  restart();
  assert.equal((await send(at('202611260900'))).status, 200);
  await expectError(await send(at('202611261100')), 429, 'DAILY_CAP');
  assert.equal(requests.length, 1);
  t.mock.timers.tick(15 * 3_600_000); // midnight JST
  assert.equal((await send(at('202611270000'))).status, 200);
  assert.equal(requests.length, 2);
});

test('client limit includes cached hits and resets in the next minute', async t => {
  const { send, requests } = harness(t);
  const query = at('202611260900');
  for (let i = 0; i < 60; i += 1) assert.equal((await send(query)).status, 200);
  await expectError(await send('stationCode=0114&date=20261126', { path: '/tide' }), 429, 'CLIENT_RATE_LIMIT');
  assert.equal((await send(query, { client: '192.0.2.2' })).status, 200);
  t.mock.timers.tick(60_000);
  assert.equal((await send(query)).status, 200);
  assert.equal(requests.length, 1);
});

test('msil tide v3 routes validate input, pin upstream URL and key header, cache across restarts, reject echoes, and enforce DAILY_CAP', async t => {
  const log = t.mock.method(console, 'error', () => {});
  const stationFixture = {
    type: 'FeatureCollection',
    features: [{
      type: 'Feature',
      geometry: { type: 'Point', coordinates: [145.58, 43.35] },
      properties: { stationCode: '0114', nameJa: '根室', nameEn: 'NEMURO' },
    }],
  };
  const tideFixture = {
    stationCode: '0114',
    interval: 60,
    tide: Array.from({ length: 1440 }, (_, i) => i % 200),
  };

  const { send, requests, restart } = harness(t, {
    cap: 2,
    upstream: url => {
      if (url.pathname === '/tide-prediction/v3/station') {
        return Response.json(stationFixture);
      }
      if (url.pathname === '/tide-prediction/v3/data') {
        const code = url.searchParams.get('stationCode');
        if (code === '9999') return Response.json({ ...tideFixture, stationCode: '9999', details: key });
        return Response.json({ ...tideFixture, stationCode: code });
      }
      return Response.json(fixture);
    },
  });

  // Validation rejects invalid /tide/station and /tide?stationCode=... before upstream
  await expectError(await send('extra=1', { path: '/tide/station' }), 400, 'INVALID_QUERY');
  await expectError(await send('', { path: '/tide/station', method: 'POST' }), 405, 'METHOD_NOT_ALLOWED');
  for (const [query, code] of [
    ['stationCode=011&date=20261126', 'INVALID_AREA'],
    ['stationCode=0114&date=2026112', 'INVALID_TIME'],
    ['stationCode=0114&date=20261131', 'INVALID_TIME'],
    ['stationCode=0114&date=20241231', 'TIME_OUT_OF_RANGE'],
    ['stationCode=0114&date=20261228', 'TIME_OUT_OF_RANGE'],
    ['stationCode=0114', 'INVALID_QUERY'],
    ['stationCode=0114&date=20261126&extra=1', 'INVALID_QUERY'],
  ]) {
    await expectError(await send(query, { path: '/tide' }), 400, code);
  }
  assert.equal(requests.length, 0);

  // /tide/station pins exact upstream URL and header, appends source, and caches across restart
  const stationRes1 = await send('', { path: '/tide/station' });
  assert.equal(stationRes1.status, 200);
  const { source: stSource, ...stBody } = await stationRes1.json();
  assert.deepEqual(stBody, stationFixture);
  assert.match(stSource.name, /海上保安庁/);
  assert.match(stSource.notice, /保証/);
  assert.equal(requests[0].url.href, 'https://api.msil.go.jp/tide-prediction/v3/station');
  assert.deepEqual(requests[0].init.headers, { 'Ocp-Apim-Subscription-Key': key });
  assert.equal(requests[0].init.redirect, 'manual');

  restart();
  assert.equal((await send('', { path: '/tide/station' })).status, 200);
  assert.equal(requests.length, 1);

  // /tide?stationCode=...&date=... pins exact upstream URL and header, appends source, and caches across restart
  const tideRes1 = await send('stationCode=0114&date=20261126', { path: '/tide' });
  assert.equal(tideRes1.status, 200);
  const { source: tdSource, ...tdBody } = await tideRes1.json();
  assert.deepEqual(tdBody, tideFixture);
  assert.match(tdSource.name, /海上保安庁/);
  assert.match(tdSource.notice, /保証/);
  assert.equal(requests[1].url.href, 'https://api.msil.go.jp/tide-prediction/v3/data?stationCode=0114&date=20261126');
  assert.deepEqual(requests[1].init.headers, { 'Ocp-Apim-Subscription-Key': key });
  assert.equal(requests[1].init.redirect, 'manual');

  restart();
  assert.equal((await send('stationCode=0114&date=20261126', { path: '/tide' })).status, 200);
  assert.equal(requests.length, 2);

  // cap=2 is now exhausted (1 for /tide/station + 1 for /tide?stationCode=0114&date=20261126) -> 429 DAILY_CAP
  await expectError(await send('stationCode=0114&date=20261127', { path: '/tide' }), 429, 'DAILY_CAP');
  assert.equal(requests.length, 2);

  // Next JST day resets budget; secret echo in /tide response is rejected with 502 without leaking key
  t.mock.timers.tick(24 * 3_600_000);
  const echoRes = await send('stationCode=9999&date=20261127', { path: '/tide' });
  await expectError(echoRes, 502, 'UPSTREAM_UNAVAILABLE');
  assert.equal(log.mock.calls.length, 1);
});

test('no shipped Info.plist carries MSILSubscriptionKey, clients use MSILRelayBaseURL only, and relay uses MSIL v3 without key literals', () => {
  const root = new URL('../', import.meta.url);
  const project = readFileSync(new URL('project.yml', root), 'utf8');
  assert.doesNotMatch(project, /MSILSubscriptionKey/, 'Shipped Info.plist must not carry MSILSubscriptionKey');
  assert.doesNotMatch(project, /MSIL_SUBSCRIPTION_KEY/, 'project.yml must not carry MSIL_SUBSCRIPTION_KEY');
  assert.match(project, /MSILRelayBaseURL: "\$\(MSIL_RELAY_BASE_URL\)"/);
  assert.match(project, /MSIL_RELAY_BASE_URL: ""/);

  const current = readFileSync(new URL('Sources/TideDomain/MSILCurrent.swift', root), 'utf8');
  const currentClient = readFileSync(new URL('Sources/TideDomain/MSILCurrentClient.swift', root), 'utf8');
  const tideClient = readFileSync(new URL('Sources/TideDomain/MSILTideClient.swift', root), 'utf8');
  assert.match(current, /static func relayRequest\(/);
  assert.match(currentClient, /object\(forInfoDictionaryKey: "MSILRelayBaseURL"\)/);
  assert.match(currentClient, /MSILCurrent\.request\(areaCode:/);
  assert.match(tideClient, /object\(forInfoDictionaryKey: "MSILRelayBaseURL"\)/);
  assert.match(tideClient, /MSILCurrent\.relayRequest\(baseURL: relayBaseURL, path: "\/tide\/station"/);
  assert.match(tideClient, /MSILCurrent\.relayRequest\(baseURL: relayBaseURL, path: "\/tide"/);

  const worker = readFileSync(new URL('relay/worker.mjs', root), 'utf8');
  assert.match(worker, /https:\/\/api\.msil\.go\.jp\/tidal-current-prediction\/v3\/data/);
  assert.match(worker, /https:\/\/api\.msil\.go\.jp\/tide-prediction\/v3\/station/);
  assert.match(worker, /https:\/\/api\.msil\.go\.jp\/tide-prediction\/v3\/data/);
  assert.match(worker, /this\.env\.MSIL_SUBSCRIPTION_KEY/);

  for (const folder of ['TideCurrent', 'TideDomain', 'TideWidget']) {
    const dir = new URL(`Sources/${folder}/`, root);
    for (const file of readdirSync(dir).filter(name => name.endsWith('.swift'))) {
      const text = readFileSync(new URL(file, dir), 'utf8');
      assert.doesNotMatch(text, /\b[0-9a-f]{32}\b/i, `${file} must not hard-code an MSIL subscription key`);
      assert.doesNotMatch(text, /\/tide-prediction\/v2\/|\/tidal-current-prediction\/v2\//, `${file} must not use v2 paths`);
      assert.doesNotMatch(text, /api\.msil\.go\.jp|Ocp-Apim-Subscription-Key|MSILSubscriptionKey/,
        `${file} must route MSIL requests through MSILRelayBaseURL, not call MSIL directly`);
    }
  }
});

test('msil tide v3 allows past dates back to Jan 1 of previous JST year for catches', async t => {
  const clockNow = Date.parse('2026-12-02T00:00:00Z'); // 2026-12-02 09:00 JST
  const database = new DatabaseSync(':memory:');
  t.after(() => database.close());
  const ctx = {
    storage: {
      sql: {
        exec(statement, ...params) {
          const prepared = database.prepare(statement);
          if (statement.startsWith('SELECT')) return { toArray: () => prepared.all(...params) };
          prepared.run(...params);
        },
      },
    },
    waitUntil() {},
  };
  const requests = [];
  const tideFixture = {
    stationCode: '0114',
    interval: 60,
    tide: Array.from({ length: 1440 }, (_, i) => i % 200),
  };
  const relay = new CurrentRelay(
    ctx,
    { MSIL_DAILY_CAP: '10', MSIL_SUBSCRIPTION_KEY: key },
    url => {
      requests.push(url.href);
      return Response.json(tideFixture);
    },
    () => clockNow,
  );
  const sendTide = date => relay.fetch(new Request(`https://relay.example/tide?stationCode=0114&date=${date}`, {
    headers: { 'CF-Connecting-IP': '192.0.2.1' },
  }));

  for (const [date, index] of [['20261201', 0], ['20261023', 1], ['20250101', 2]]) {
    const res = await sendTide(date);
    assert.equal(res.status, 200);
    assert.equal(requests[index], `https://api.msil.go.jp/tide-prediction/v3/data?stationCode=0114&date=${date}`);
  }
  await expectError(await sendTide('20241231'), 400, 'TIME_OUT_OF_RANGE');
  assert.equal(requests.length, 3);
});

test('CI relay clock advances with elapsed time so client rate limit resets after 61 seconds', async t => {
  t.mock.timers.enable({ apis: ['Date'], now: Date.parse('2026-12-02T00:00:00Z') });
  const database = new DatabaseSync(':memory:');
  t.after(() => database.close());
  const ctx = {
    storage: {
      sql: {
        exec(statement, ...params) {
          const prepared = database.prepare(statement);
          if (statement.startsWith('SELECT')) return { toArray: () => prepared.all(...params) };
          prepared.run(...params);
        },
      },
    },
    waitUntil() {},
  };
  const clock = createRelayClock('2026-11-26T00:00:00Z');
  const relay = new CurrentRelay(
    ctx,
    { MSIL_DAILY_CAP: '1000', MSIL_SUBSCRIPTION_KEY: key },
    () => Response.json(fixture),
    clock,
  );
  const sendCurrent = () => relay.fetch(new Request('https://relay.example/current?areaCode=01&time=202611260900', {
    headers: { 'CF-Connecting-IP': '127.0.0.1' },
  }));

  for (let i = 0; i < 60; i += 1) {
    assert.equal((await sendCurrent()).status, 200);
  }
  await expectError(await sendCurrent(), 429, 'CLIENT_RATE_LIMIT');
  t.mock.timers.tick(61_000);
  assert.equal((await sendCurrent()).status, 200);
});

test('no JMA tide route, jma-tide-stations.json import or jmaTideCredit remains and docs/relay.md documents new routes', () => {
  const root = new URL('../', import.meta.url);
  const files = [
    readFileSync(new URL('relay/worker.mjs', root), 'utf8'),
    readFileSync(new URL('docs/relay.md', root), 'utf8'),
  ];
  for (const folder of ['TideCurrent', 'TideDomain', 'TideWidget']) {
    const dir = new URL(`Sources/${folder}/`, root);
    for (const file of readdirSync(dir).filter(name => name.endsWith('.swift'))) {
      files.push(readFileSync(new URL(file, dir), 'utf8'));
    }
  }
  for (const text of files) {
    assert.doesNotMatch(text, /\/tide\?port\b|data\.jma\.go\.jp\/kaiyou\/data\/db\/tide|parseJMATide/);
    assert.doesNotMatch(text, /jma-tide-stations(?:\.json)?/);
    assert.doesNotMatch(text, /jmaTideCredit/);
  }
  const relayDoc = readFileSync(new URL('docs/relay.md', root), 'utf8');
  assert.match(relayDoc, /\/tide\/station\b/);
  assert.match(relayDoc, /\/tide\?stationCode\b/);
});

test('CI relay handler logs handler errors before returning 500', async () => {
  const boom = new Error('boom');
  const logged = [];
  const handler = createRelayHandler(
    {
      fetch() {
        throw boom;
      },
    },
    err => logged.push(err),
  );
  let ended = false;
  const res = {
    statusCode: 200,
    setHeader() {},
    end() {
      assert.equal(logged.length, 1, 'error must be logged before response ends');
      assert.equal(this.statusCode, 500, 'statusCode must be 500 before response ends');
      ended = true;
    },
  };
  await handler({ url: '/current?areaCode=01&time=202611260900', method: 'GET' }, res);
  assert.equal(ended, true);
  assert.deepEqual(logged, [boom]);
});

test('relay logs method, key-free path, upstream status, duration and up to 200 chars of error body without ever printing the key', async t => {
  const stdout = t.mock.method(console, 'log', () => {});
  t.mock.method(console, 'error', () => {});
  const longError = `upstream error ${key} ` + 'x'.repeat(250);
  const escapedError = JSON.stringify({ message: `secret ${key}` }).replace(key, '\\u006d' + key.slice(1));
  const outcomes = [
    () => Response.json(fixture, { status: 200 }),
    () => new Response(longError, { status: 401 }),
    () => new Response(escapedError, { status: 403 }),
    () => { throw new Error(`fetch failed with ${key}`); },
  ];
  const { send } = harness(t, { upstream: () => outcomes.shift()() });

  assert.equal((await send(at('202611260900'))).status, 200);
  assert.equal((await send(at('202611261000'))).status, 502);
  assert.equal((await send(at('202611261100'))).status, 502);
  assert.equal((await send(at('202611261200'))).status, 502);

  const lines = stdout.mock.calls.map(call => call.arguments.join(' '));
  assert.equal(lines.length, 4);
  for (const line of lines) {
    assert.ok(!line.includes(key), `Key must never appear in relay log: ${line}`);
    assert.match(line, /^GET \/tidal-current-prediction\/v3\/data\?areaCode=01&time=20261126\d{2}00 status=(?:200|401|403|ERR) duration=\d+ms/);
  }
  assert.match(lines[0], /status=200 duration=\d+ms$/);
  const body1 = lines[1].split(' body=')[1];
  assert.ok(body1 && body1.length === 200, `Expected 200-char truncated error body, got ${body1?.length}`);
  assert.ok(body1.includes('[REDACTED]'));
  assert.match(lines[2], /status=403 duration=\d+ms body=\[REDACTED\]$/);
  assert.match(lines[3], /status=ERR duration=\d+ms body=fetch failed with \[REDACTED\]$/);
});

test('current fetch matches MSIL 潮流推算 v3 spec and home shows Japanese error state without sample fallback', () => {
  const root = new URL('../', import.meta.url);
  const currentSwift = readFileSync(new URL('Sources/TideDomain/MSILCurrent.swift', root), 'utf8');
  const currentClientSwift = readFileSync(new URL('Sources/TideDomain/MSILCurrentClient.swift', root), 'utf8');
  const appSwift = readFileSync(new URL('Sources/TideCurrent/TideCurrentApp.swift', root), 'utf8');
  const uiTest = readFileSync(new URL('Tests/TideCurrentScreenshots/ScreenshotTests.swift', root), 'utf8');

  assert.match(currentSwift, /path:\s*"\/current"/);
  assert.match(currentSwift, /URLQueryItem\(name:\s*"areaCode"/);
  assert.match(currentSwift, /URLQueryItem\(name:\s*"time"/);
  assert.match(currentSwift, /currentSpeedMs/);
  assert.match(currentSwift, /currentSpeedMS/);
  assert.match(currentClientSwift, /formatter\.dateFormat\s*=\s*"yyyyMMddHH'00'"/);

  assert.doesNotMatch(appSwift, /sampleCurrent/);
  assert.match(appSwift, /topic == "潮流"[\s\S]+?accessibilityIdentifier\("current-error"\)/);
  assert.match(appSwift, /accessibilityIdentifier\("current-loading"\)/);
  assert.match(appSwift, /accessibilityIdentifier\("current-unsupported"\)/);
  assert.match(uiTest, /element\("current-error", in: app\)/);
  assert.match(uiTest, /debugDescription/);
});

test('relay logs one key-free line per validation rejection, cache hit, and upstream shape failure', async t => {
  const stdout = t.mock.method(console, 'log', () => {});
  t.mock.method(console, 'error', () => {});
  const outcomes = [
    () => Response.json(fixture, { status: 200 }),
    () => Response.json({ type: 'WrongShape', features: [] }, { status: 200 }),
    () => Response.json({ ...fixture, details: key }, { status: 200 }),
  ];
  const { send } = harness(t, { upstream: () => outcomes.shift()() });

  await expectError(await send(at('202611250859')), 400, 'TIME_OUT_OF_RANGE');
  await expectError(await send('areaCode=02&time=202611260900'), 400, 'INVALID_AREA');
  await expectError(await send(at('202611260900'), { path: '/unknown' }), 404, 'NOT_FOUND');
  await expectError(await send(at('202611260900'), { method: 'POST' }), 405, 'METHOD_NOT_ALLOWED');
  assert.equal((await send(at('202611260900'))).status, 200);
  assert.equal((await send(at('202611260900'))).status, 200);
  await expectError(await send(at('202611261000')), 502, 'UPSTREAM_UNAVAILABLE');
  await expectError(await send(at('202611261100')), 502, 'UPSTREAM_UNAVAILABLE');

  const lines = stdout.mock.calls.map(call => call.arguments.join(' '));
  assert.equal(lines.length, 8);
  for (const line of lines) {
    assert.ok(!line.includes(key), `Key must never appear in relay log: ${line}`);
  }
  assert.match(lines[0], /^GET \/current\?areaCode=01&time=202611250859 status=400 code=TIME_OUT_OF_RANGE duration=\d+ms$/);
  assert.match(lines[1], /^GET \/current\?areaCode=02&time=202611260900 status=400 code=INVALID_AREA duration=\d+ms$/);
  assert.match(lines[2], /^GET \/unknown\?areaCode=01&time=202611260900 status=404 code=NOT_FOUND duration=\d+ms$/);
  assert.match(lines[3], /^POST \/current\?areaCode=01&time=202611260900 status=405 code=METHOD_NOT_ALLOWED duration=\d+ms$/);
  assert.match(lines[4], /^GET \/tidal-current-prediction\/v3\/data\?areaCode=01&time=202611260900 status=200 duration=\d+ms$/);
  assert.match(lines[5], /^GET \/current\?areaCode=01&time=202611260900 status=200 cache=hit duration=\d+ms$/);
  assert.match(lines[6], /^GET \/tidal-current-prediction\/v3\/data\?areaCode=01&time=202611261000 status=ERR duration=\d+ms body=INVALID_UPSTREAM_SHAPE$/);
  assert.match(lines[7], /^GET \/tidal-current-prediction\/v3\/data\?areaCode=01&time=202611261100 status=ERR duration=\d+ms body=SECRET_IN_UPSTREAM$/);
});

test('run-ci-relay.mjs starts with a dummy key, writes port file, and serves a JSON error for GET /current', async t => {
  const sandbox = mkdtempSync(join(tmpdir(), 'ci-relay-test-'));
  const portFile = join(sandbox, 'relay-port.txt');
  const scriptPath = fileURLToPath(new URL('../.github/scripts/run-ci-relay.mjs', import.meta.url));
  const dummyKey = 'dummy-ci-relay-key';
  const child = spawn(process.execPath, [scriptPath, portFile], {
    env: { ...process.env, MSIL_SUBSCRIPTION_KEY: dummyKey },
    stdio: ['ignore', 'pipe', 'pipe'],
  });
  let stdout = '';
  let stderr = '';
  child.stdout.on('data', chunk => { stdout += chunk; });
  child.stderr.on('data', chunk => { stderr += chunk; });
  let exited = false;
  let exitCode = null;
  const exitPromise = new Promise(resolve => {
    child.once('exit', code => {
      exited = true;
      exitCode = code;
      resolve(code);
    });
  });

  t.after(async () => {
    if (!exited) {
      child.kill();
      await Promise.race([exitPromise, new Promise(resolve => setTimeout(resolve, 2000))]);
    }
    rmSync(sandbox, { recursive: true, force: true });
  });

  const deadline = Date.now() + 10_000;
  let port = '';
  while (Date.now() < deadline) {
    try {
      port = readFileSync(portFile, 'utf8').trim();
      if (port) break;
    } catch {
      // Wait for relay-port.txt
    }
    if (exited) break;
    await new Promise(resolve => setTimeout(resolve, 50));
  }
  assert.match(port, /^\d+$/, `Expected port file, exited=${exited} code=${exitCode} stdout=${stdout} stderr=${stderr}`);

  const { status, bodyText } = await new Promise((resolve, reject) => {
    const req = httpGet(`http://127.0.0.1:${port}/current?areaCode=01&time=202611260900`, res => {
      let data = '';
      res.setEncoding('utf8');
      res.on('data', chunk => { data += chunk; });
      res.on('end', () => resolve({ status: res.statusCode, bodyText: data }));
    });
    req.on('error', reject);
  });

  assert.equal(status, 502);
  const body = JSON.parse(bodyText);
  assert.equal(body.code, 'UPSTREAM_UNAVAILABLE');
  assert.equal(typeof body.message, 'string');
  assert.ok(!bodyText.includes(dummyKey), 'Dummy key must not appear in response');
  assert.ok(!stdout.includes(dummyKey), 'Dummy key must not appear in stdout');
  assert.ok(!stderr.includes(dummyKey), 'Dummy key must not appear in stderr');

  child.kill('SIGTERM');
  await Promise.race([exitPromise, new Promise(resolve => setTimeout(resolve, 2000))]);
});
