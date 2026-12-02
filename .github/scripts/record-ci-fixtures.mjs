import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

export const DEMO_DAY = '2026-11-26';
export const DEMO_FOLLOWING_DAY = '2026-11-27';
export const DEMO_AREA_CODE = '01';
export const UPSTREAM_BASE = 'https://api.msil.go.jp';
export const SOURCE = {
  name: '海上保安庁 海洋状況表示システム（海しる）',
  url: 'https://portal.msil.go.jp/',
  notice: 'サービスの内容は、海上保安庁が保証したものではありません。',
};

export function loadDefaultDemoSpot(spotsPath = new URL('../../Resources/tokyo-bay-fishing-spots.json', import.meta.url)) {
  const groups = JSON.parse(readFileSync(spotsPath, 'utf8'));
  const spot = groups?.[0]?.spots?.[0];
  if (!spot || typeof spot.latitude !== 'number' || typeof spot.longitude !== 'number') {
    throw new Error('Default demo spot missing from tokyo-bay-fishing-spots.json');
  }
  return spot;
}

export function demoCurrentTimes() {
  const times = [];
  const dayPrefix = DEMO_DAY.replaceAll('-', '');
  for (let hour = 0; hour < 24; hour += 1) {
    times.push(`${dayPrefix}${String(hour).padStart(2, '0')}00`);
  }
  const nextPrefix = DEMO_FOLLOWING_DAY.replaceAll('-', '');
  for (let hour = 0; hour < 3; hour += 1) {
    times.push(`${nextPrefix}${String(hour).padStart(2, '0')}00`);
  }
  return times;
}

export function demoRequiredRequests(stationCode) {
  if (!/^\d{4}$/.test(stationCode)) {
    throw new Error(`Invalid stationCode: ${stationCode}`);
  }
  const dayCompact = DEMO_DAY.replaceAll('-', '');
  const nextCompact = DEMO_FOLLOWING_DAY.replaceAll('-', '');
  const requests = [
    {
      kind: 'tide-station',
      relayPath: '/tide/station',
      upstreamPath: '/tide-prediction/v3/station',
      file: 'tide-station.json',
    },
    {
      kind: 'tide',
      relayPath: `/tide?stationCode=${stationCode}&date=${dayCompact}`,
      upstreamPath: `/tide-prediction/v3/data?stationCode=${stationCode}&date=${dayCompact}`,
      file: `tide-${stationCode}-${dayCompact}.json`,
    },
    {
      kind: 'tide',
      relayPath: `/tide?stationCode=${stationCode}&date=${nextCompact}`,
      upstreamPath: `/tide-prediction/v3/data?stationCode=${stationCode}&date=${nextCompact}`,
      file: `tide-${stationCode}-${nextCompact}.json`,
    },
  ];
  for (const time of demoCurrentTimes()) {
    requests.push({
      kind: 'current',
      relayPath: `/current?areaCode=${DEMO_AREA_CODE}&time=${time}`,
      upstreamPath: `/tidal-current-prediction/v3/data?areaCode=${DEMO_AREA_CODE}&time=${time}`,
      file: `current-${DEMO_AREA_CODE}-${time}.json`,
    });
  }
  return requests;
}

function distanceIndex(a, b) {
  const radians = Math.PI / 180;
  const latSin = Math.sin(((b.latitude - a.latitude) * radians) / 2);
  const lonSin = Math.sin(((b.longitude - a.longitude) * radians) / 2);
  return latSin * latSin + Math.cos(a.latitude * radians) * Math.cos(b.latitude * radians) * lonSin * lonSin;
}

export function findNearestStation(stationGeoJson, spot) {
  if (stationGeoJson?.type !== 'FeatureCollection' || !Array.isArray(stationGeoJson.features)) {
    throw new Error('Invalid tide station FeatureCollection');
  }
  let best = null;
  for (const feature of stationGeoJson.features) {
    const coords = feature?.geometry?.coordinates;
    const code = feature?.properties?.stationCode;
    const name = feature?.properties?.nameJa;
    if (!Array.isArray(coords) || coords.length !== 2 || !/^\d{4}$/.test(code ?? '') || !name) continue;
    const candidate = {
      code,
      name,
      dist: distanceIndex(spot, { latitude: coords[1], longitude: coords[0] }),
    };
    if (!best || candidate.dist < best.dist || (candidate.dist === best.dist && candidate.code < best.code)) {
      best = candidate;
    }
  }
  if (!best) throw new Error('No valid tide stations found in station response');
  return best;
}

function containsSecret(raw, key) {
  if (!key) return false;
  if (raw.includes(key)) return true;
  if (!raw.includes('\\')) return false;
  for (const [literal] of raw.matchAll(/"(?:[^"\\]|\\.)*"/gs)) {
    if (literal.includes('\\') && JSON.parse(literal).includes(key)) return true;
  }
  return false;
}

function validateUpstreamShape(kind, data) {
  if (kind === 'tide') {
    if (typeof data?.stationCode !== 'string' || !Array.isArray(data.tide)) {
      throw new Error('INVALID_TIDE_SHAPE');
    }
    return;
  }
  if (data?.type !== 'FeatureCollection' || !Array.isArray(data.features)) {
    throw new Error('INVALID_GEOJSON_SHAPE');
  }
}

export const DEFAULT_TIMEOUT_MS = 45_000;
export const DEFAULT_MAX_ATTEMPTS = 3;
export const DEFAULT_BACKOFF_MS = [2_000, 8_000];

function redactKey(text, key) {
  const str = String(text ?? '');
  if (!key) return str;
  return str.replaceAll(key, '[REDACTED]');
}

function defaultSleep(ms) {
  return new Promise(resolve => setTimeout(resolve, ms));
}

export async function recordFixtures({
  outDir,
  key,
  upstreamBase = UPSTREAM_BASE,
  fetchImpl = fetch,
  spot = loadDefaultDemoSpot(),
  now = () => new Date().toISOString(),
  log = line => console.log(line),
  timeoutMs = DEFAULT_TIMEOUT_MS,
  maxAttempts = DEFAULT_MAX_ATTEMPTS,
  backoffMs = DEFAULT_BACKOFF_MS,
  sleep = defaultSleep,
}) {
  if (!key) {
    throw new Error('MSIL_SUBSCRIPTION_KEY is required');
  }
  mkdirSync(outDir, { recursive: true });

  async function fetchAndSave(entry) {
    const url = `${upstreamBase}${entry.upstreamPath}`;
    let lastError;
    for (let attempt = 1; attempt <= maxAttempts; attempt += 1) {
      const startedAt = Date.now();
      let response;
      let raw = '';
      try {
        response = await fetchImpl(url, {
          method: 'GET',
          redirect: 'manual',
          signal: AbortSignal.timeout(timeoutMs),
          headers: { 'Ocp-Apim-Subscription-Key': key },
        });
        raw = await response.text();
      } catch (error) {
        const durationMs = Date.now() - startedAt;
        const errorName = redactKey(error?.name || 'Error', key);
        const errorMessage = redactKey(error?.message ?? error, key);
        log(`GET ${entry.upstreamPath} attempt=${attempt}/${maxAttempts} error=${errorName} duration=${durationMs}ms`);
        lastError = new Error(`Upstream ${entry.upstreamPath} failed (${errorName}: ${errorMessage})`);
        if (attempt < maxAttempts) {
          const delayMs = backoffMs[attempt - 1] ?? backoffMs[backoffMs.length - 1] ?? 0;
          if (delayMs > 0) await sleep(delayMs);
          continue;
        }
        throw lastError;
      }

      const durationMs = Date.now() - startedAt;
      const bytes = Buffer.byteLength(raw, 'utf8');
      log(`GET ${entry.upstreamPath} attempt=${attempt}/${maxAttempts} status=${response.status} bytes=${bytes} duration=${durationMs}ms`);

      if (!response.ok) {
        lastError = new Error(`Upstream ${entry.upstreamPath} failed with status=${response.status}`);
        const retryableStatus = response.status === 429 || (response.status >= 500 && response.status < 600);
        if (retryableStatus && attempt < maxAttempts) {
          const delayMs = backoffMs[attempt - 1] ?? backoffMs[backoffMs.length - 1] ?? 0;
          if (delayMs > 0) await sleep(delayMs);
          continue;
        }
        throw lastError;
      }

      if (containsSecret(raw, key)) {
        throw new Error(`Upstream ${entry.upstreamPath} echoed subscription key`);
      }
      const data = JSON.parse(raw.trim());
      validateUpstreamShape(entry.kind, data);
      writeFileSync(join(outDir, entry.file), raw, 'utf8');
      const sha256 = createHash('sha256').update(raw, 'utf8').digest('hex');
      return {
        data,
        manifestEntry: {
          relayPath: entry.relayPath,
          upstreamPath: entry.upstreamPath,
          file: entry.file,
          fetchedAt: now(),
          sha256,
        },
      };
    }
    throw lastError;
  }

  const entries = [];
  let stationCode = null;
  let remaining = [];
  let currentReq = null;

  try {
    const stationReq = {
      kind: 'tide-station',
      relayPath: '/tide/station',
      upstreamPath: '/tide-prediction/v3/station',
      file: 'tide-station.json',
    };
    currentReq = stationReq;
    const stationResult = await fetchAndSave(stationReq);
    entries.push(stationResult.manifestEntry);

    const nearest = findNearestStation(stationResult.data, spot);
    stationCode = nearest.code;

    remaining = demoRequiredRequests(nearest.code).filter(req => req.kind !== 'tide-station');
    for (const req of remaining) {
      currentReq = req;
      const result = await fetchAndSave(req);
      entries.push(result.manifestEntry);
    }
  } catch (error) {
    const fetchedPaths = new Set(entries.map(e => e.upstreamPath));
    const missing = currentReq?.kind === 'tide-station'
      ? ['/tide-prediction/v3/station']
      : remaining.map(r => r.upstreamPath).filter(p => !fetchedPaths.has(p));
    const failedPath = currentReq?.upstreamPath ?? 'unknown';
    const safeMessage = redactKey(error?.message ?? error, key);
    const partialManifest = {
      version: 1,
      partial: true,
      demoDayJST: DEMO_DAY,
      spotId: spot.id,
      stationCode,
      source: SOURCE,
      entries,
      missing,
      failed: {
        upstreamPath: failedPath,
        error: safeMessage,
      },
    };
    const partialJson = `${JSON.stringify(partialManifest, null, 2)}\n`;
    if (!containsSecret(partialJson, key)) {
      writeFileSync(join(outDir, 'manifest-partial.json'), partialJson, 'utf8');
    }
    log(`FAIL ${failedPath} ${safeMessage}; missing=${missing.length} [${missing.join(', ')}]`);
    error.loggedByRecorder = true;
    throw error;
  }

  const manifest = {
    version: 1,
    demoDayJST: DEMO_DAY,
    spotId: spot.id,
    stationCode,
    source: SOURCE,
    entries,
  };
  const manifestJson = `${JSON.stringify(manifest, null, 2)}\n`;
  if (containsSecret(manifestJson, key)) {
    throw new Error('Manifest echoed subscription key');
  }
  writeFileSync(join(outDir, 'manifest.json'), manifestJson, 'utf8');
  return manifest;
}

export function verifyManifestCoverage(manifest) {
  if (manifest?.version !== 1) throw new Error('Manifest version must be 1');
  if (manifest?.demoDayJST !== DEMO_DAY) throw new Error(`Manifest demoDayJST must be ${DEMO_DAY}`);
  if (!manifest?.source?.notice?.includes('海上保安庁')) throw new Error('Manifest must keep MSIL source notice');
  const required = demoRequiredRequests(manifest.stationCode);
  const byUpstream = new Map((manifest.entries ?? []).map(entry => [entry.upstreamPath, entry]));
  for (const req of required) {
    const entry = byUpstream.get(req.upstreamPath);
    if (!entry) throw new Error(`Manifest missing upstreamPath: ${req.upstreamPath}`);
    if (entry.relayPath !== req.relayPath) throw new Error(`Manifest relayPath mismatch for ${req.upstreamPath}`);
    if (!entry.file || typeof entry.file !== 'string') throw new Error(`Manifest missing file for ${req.upstreamPath}`);
    if (!entry.fetchedAt || !Number.isFinite(Date.parse(entry.fetchedAt))) {
      throw new Error(`Manifest invalid fetchedAt for ${req.upstreamPath}`);
    }
    if (!/^[a-f0-9]{64}$/.test(entry.sha256 ?? '')) {
      throw new Error(`Manifest invalid sha256 for ${req.upstreamPath}`);
    }
  }
  return required.length;
}

async function main() {
  const key = process.env.MSIL_SUBSCRIPTION_KEY ?? '';
  if (!key) {
    console.error('MSIL_SUBSCRIPTION_KEY is required');
    process.exit(1);
  }
  const outDir = resolve(process.argv[2] ?? 'tmp/ci-fixtures');
  const manifest = await recordFixtures({ outDir, key });
  console.log(`Recorded ${manifest.entries.length} MSIL fixtures for station ${manifest.stationCode} into ${outDir}`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  main().catch(error => {
    if (!error?.loggedByRecorder) {
      console.error(`FAIL ${error?.message ?? error}`);
    }
    process.exit(1);
  });
}
