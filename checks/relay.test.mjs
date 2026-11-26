import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import test from 'node:test';
import worker, { CurrentRelay, parseJMATide } from '../relay/worker.mjs';
import { readCurrentSample } from '../test/helpers/no-real-root.mjs';

const now = Date.parse('2026-11-26T00:00:00Z');
const key = 'mock-secret-for-test-only';
const fixture = JSON.parse(readCurrentSample());
// JMA's 2027-01-01 Tokyo example, with fixture values for fields the guide omits.
const tideRow = '125118109101 96 97105120137153162162154140123106 90 77 70 70 77 8910311527 1 1TK1034163999999999999999999999 421 951830 6999999999999999';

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

function tideYear(year, port) {
  const lines = [];
  for (const date = new Date(Date.UTC(year, 0)); date.getUTCFullYear() === year; date.setUTCDate(date.getUTCDate() + 1)) {
    const field = value => String(value).padStart(2, ' ');
    lines.push(tideRow.slice(0, 72) + field(year % 100) + field(date.getUTCMonth() + 1) +
      field(date.getUTCDate()) + port + tideRow.slice(80));
  }
  return lines.join('\n') + '\n';
}

async function expectError(response, status, code) {
  assert.equal(response.status, status);
  const body = await response.json();
  assert.equal(body.code, code);
  assert.match(body.message, /[ぁ-ん]/);
}

test('parses JMA fixed-width tide heights and both no-value markers', () => {
  const [day] = parseJMATide(tideRow + '\n', 'TK', 2027);
  assert.equal(day.day, '2027-01-01');
  assert.equal(day.spotName, '東京');
  assert.deepEqual(day.hourly.map(({ heightCm }) => heightCm), [
    125, 118, 109, 101, 96, 97, 105, 120, 137, 153, 162, 162,
    154, 140, 123, 106, 90, 77, 70, 70, 77, 89, 103, 115,
  ]);
  assert.deepEqual(day.events, [
    { minute: 261, heightCm: 95, kind: 'low' },
    { minute: 634, heightCm: 163, kind: 'high' },
    { minute: 1110, heightCm: 69, kind: 'low' },
  ]);
  const alternate = ' -2999' + tideRow.slice(6, 80) +
    ' 4 8 -19999 12 146999' + tideRow.slice(101);
  const [missing] = parseJMATide(alternate + '\r\n', 'TK', 2027);
  assert.deepEqual(missing.hourly.slice(0, 2), [{ minute: 0, heightCm: -2 }, { minute: 120, heightCm: 109 }]);
  assert.deepEqual(missing.events.filter(event => event.kind === 'high'), [{ minute: 248, heightCm: -1, kind: 'high' }]);
  for (const invalid of [tideRow.slice(1), tideRow.replace('27 1 1', '27 230'), tideRow + '\n' + tideRow]) {
    assert.throws(() => parseJMATide(invalid, 'TK', 2027));
  }
});

test('rejects invalid tide stations, years, duplicate parameters and methods before upstream', async t => {
  const { send, requests } = harness(t);
  const path = '/tide';
  for (const [query, code] of [
    ['port=ZZ&year=2026', 'INVALID_AREA'],
    ['port=tk&year=2026', 'INVALID_AREA'],
    ['port=TK&year=2026%0A', 'INVALID_TIME'],
    ['port=TK&year=26', 'INVALID_TIME'],
    ['port=TK&year=2024', 'TIME_OUT_OF_RANGE'],
    ['port=TK&year=2028', 'TIME_OUT_OF_RANGE'],
    ['port=TK&port=CB', 'INVALID_QUERY'],
    ['port=TK&year=2026&extra=1', 'INVALID_QUERY'],
  ]) {
    await expectError(await send(query, { path }), 400, code);
  }
  await expectError(await send('port=TK&year=2026', { path, method: 'POST' }), 405, 'METHOD_NOT_ALLOWED');
  assert.equal(requests.length, 0);
});

test('caches JMA by station and year, with attribution on fresh and cached responses', async t => {
  const { send, requests, restart } = harness(t, {
    cap: 3,
    upstream: url => {
      const [, year, port] = /\/(\d{4})\/([A-Z0-9]{2})\.txt$/.exec(url.pathname);
      return new Response(tideYear(Number(year), port));
    },
  });
  const get = (port, year) => send('port=' + port + '&year=' + year, { path: '/tide' });
  const verify = async (response, port, year) => {
    assert.equal(response.status, 200);
    const body = await response.json();
    assert.equal(body.port, port);
    assert.equal(body.year, year);
    assert.equal(body.days.length, 365);
    assert.equal(body.days[0].hourly[0].heightCm, 125);
    assert.equal(body.days[0].events[1].minute, 634);
    assert.equal(body.source.name, '気象庁 潮位表');
    assert.equal(body.source.url, 'https://www.data.jma.go.jp/kaiyou/data/db/tide/suisan/txt/' + year + '/' + port + '.txt');
    assert.match(body.attribution, /出典.*気象庁.*加工/);
  };
  await verify(await get('TK', 2027), 'TK', 2027);
  restart();
  await verify(await get('TK', 2027), 'TK', 2027);
  assert.equal(requests.length, 1);
  await verify(await get('TK', 2026), 'TK', 2026);
  await verify(await get('CB', 2026), 'CB', 2026);
  await expectError(await get('CB', 2027), 429, 'DAILY_CAP');
  // The same shared daily budget gates new current requests.
  await expectError(await send(at('202611260900')), 429, 'DAILY_CAP');
  await verify(await get('TK', 2027), 'TK', 2027);
  assert.equal(requests.length, 3);
  for (const { url, init } of requests) {
    assert.equal(url.hostname, 'www.data.jma.go.jp');
    assert.equal(init.headers, undefined);
    assert.equal(init.redirect, 'manual');
  }
});

test('rejects an incomplete JMA year without caching it and can retry without an MSIL key', async t => {
  t.mock.method(console, 'error', () => {});
  const { send, requests, env } = harness(t, {
    upstream: () => new Response(requests.length === 1 ? tideRow : tideYear(2027, 'TK')),
  });
  delete env.MSIL_SUBSCRIPTION_KEY;
  const get = () => send('port=TK&year=2027', { path: '/tide' });
  await expectError(await get(), 502, 'UPSTREAM_UNAVAILABLE');
  const success = await get();
  assert.equal(success.status, 200);
  assert.match((await success.json()).attribution, /出典.*気象庁.*加工/);
  assert.equal(requests.length, 2);
});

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
  await expectError(await send('port=TK&year=2026', { path: '/tide' }), 429, 'CLIENT_RATE_LIMIT');
  assert.equal((await send(query, { client: '192.0.2.2' })).status, 200);
  t.mock.timers.tick(60_000);
  assert.equal((await send(query)).status, 200);
  assert.equal(requests.length, 1);
});

test('maps all 60 bundled fishing spots to the nearest supported JMA station with a distance', () => {
  const read = name => JSON.parse(readFileSync(new URL('../Resources/' + name + '.json', import.meta.url), 'utf8'));
  const { stations, spots } = read('jma-tide-stations');
  const locations = [...read('tokyo-bay-fishing-spots'), ...read('pro-fishing-spots')].flatMap(group => group.spots);
  assert.equal(locations.length, 60);
  assert.deepEqual(Object.keys(spots).sort(), locations.map(({ id }) => id).sort());
  const radians = value => value * Math.PI / 180;
  for (const spot of locations) {
    const [[port, distance]] = Object.entries(stations).map(([port, station]) => {
      const a = Math.sin(radians(station.latitude - spot.latitude) / 2) ** 2 +
        Math.cos(radians(station.latitude)) * Math.cos(radians(spot.latitude)) *
        Math.sin(radians(station.longitude - spot.longitude) / 2) ** 2;
      return [port, 6371 * 2 * Math.asin(Math.sqrt(a))];
    }).sort((a, b) => a[1] - b[1]);
    assert.equal(spots[spot.id].code, port, spot.id);
    assert.ok(Math.abs(spots[spot.id].distanceKm - distance) <= 0.005, spot.id);
    const row = tideRow.slice(0, 78) + port + tideRow.slice(80);
    assert.equal(parseJMATide(row, port, 2027)[0].spotName, stations[port].name);
  }
});

test('iOS sources use the relay build setting without a direct MSIL key or endpoint', () => {
  const root = new URL('../', import.meta.url);
  const project = readFileSync(new URL('project.yml', root), 'utf8');
  assert.match(project, /MSILRelayBaseURL: "\$\(MSIL_RELAY_BASE_URL\)"/);
  assert.doesNotMatch(project, /MSILSubscriptionKey|MSIL_SUBSCRIPTION_KEY/);
  assert.match(readFileSync(new URL('Sources/TideDomain/MSILCurrentClient.swift', root), 'utf8'),
    /object\(forInfoDictionaryKey: "MSILRelayBaseURL"\)/);
  const tideClient = readFileSync(new URL('Sources/TideDomain/MSILTideClient.swift', root), 'utf8');
  assert.match(tideClient, /object\(forInfoDictionaryKey: "MSILRelayBaseURL"\)/);
  assert.match(tideClient, /path: "\/tide"/);
  assert.match(project, /Resources\/jma-tide-stations\.json/);
  for (const folder of ['TideCurrent', 'TideDomain', 'TideWidget']) {
    const dir = new URL(`Sources/${folder}/`, root);
    for (const file of readdirSync(dir).filter(name => name.endsWith('.swift'))) {
      assert.doesNotMatch(readFileSync(new URL(file, dir), 'utf8'),
        /MSILSubscriptionKey|subscriptionKey|Ocp-Apim-Subscription-Key|api\.msil\.go\.jp/, file);
    }
  }
});
