import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { isAbsolute, join, relative, resolve } from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import { pathToFileURL } from 'node:url';
import { CurrentRelay } from '../../relay/worker.mjs';

export function createRelayClock(clockIso = '2026-11-26T00:00:00Z', nowFn = () => Date.now()) {
  const fixedNow = Date.parse(clockIso);
  if (!Number.isFinite(fixedNow)) {
    throw new Error(`Invalid RELAY_CLOCK_ISO: ${clockIso}`);
  }
  const startedAt = nowFn();
  return () => fixedNow + (nowFn() - startedAt);
}

export function createRelayHandler(relay, logError = console.error) {
  return async (req, res) => {
    try {
      const url = `http://127.0.0.1${req.url ?? '/'}`;
      const response = await relay.fetch(new Request(url, {
        method: req.method,
        headers: { 'CF-Connecting-IP': '127.0.0.1' },
      }));
      res.statusCode = response.status;
      response.headers.forEach((value, name) => res.setHeader(name, value));
      res.end(Buffer.from(await response.arrayBuffer()));
    } catch (error) {
      logError(error);
      res.statusCode = 500;
      res.end();
    }
  };
}

export function createFixtureFetch(fixturesDir, log = console.log) {
  const root = resolve(fixturesDir);
  const manifestPath = join(root, 'manifest.json');
  const byUpstream = new Map();
  if (existsSync(manifestPath)) {
    const manifest = JSON.parse(readFileSync(manifestPath, 'utf8'));
    for (const entry of manifest?.entries ?? []) {
      if (!entry?.upstreamPath || !entry?.file) continue;
      const target = resolve(root, entry.file);
      const rel = relative(root, target);
      if (!rel || rel.startsWith('..') || isAbsolute(rel)) continue;
      byUpstream.set(entry.upstreamPath, target);
    }
  }
  return async url => {
    const parsed = url instanceof URL ? url : new URL(String(url));
    const upstreamPath = `${parsed.pathname}${parsed.search}`;
    const filePath = byUpstream.get(upstreamPath);
    if (!filePath || !existsSync(filePath)) {
      log(`GET ${upstreamPath} status=MISSING fixture=${filePath ?? upstreamPath}`);
      return new Response(null, { status: 502 });
    }
    return new Response(readFileSync(filePath, 'utf8'), {
      status: 200,
      headers: { 'Content-Type': 'application/json; charset=utf-8' },
    });
  };
}

export function parseRelayArgs(argv = process.argv.slice(2), env = process.env) {
  let replayDir = env.RELAY_REPLAY_DIR ?? env.RELAY_FIXTURES_DIR ?? '';
  let portFile;
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === '--replay') {
      replayDir = argv[i + 1] ?? '';
      if (!replayDir) throw new Error('--replay requires a directory path');
      i += 1;
    } else if (arg.startsWith('--replay=')) {
      replayDir = arg.slice('--replay='.length);
      if (!replayDir) throw new Error('--replay requires a directory path');
    } else if (!portFile) {
      portFile = arg;
    }
  }
  return { replayDir, portFile };
}

function main() {
  let parsedArgs;
  try {
    parsedArgs = parseRelayArgs();
  } catch (error) {
    console.error(error.message);
    process.exit(1);
  }
  const { replayDir, portFile } = parsedArgs;
  const key = process.env.MSIL_SUBSCRIPTION_KEY ?? '';
  if (!replayDir && !key) {
    console.error('MSIL_SUBSCRIPTION_KEY is required');
    process.exit(1);
  }

  const clockIso = process.env.RELAY_CLOCK_ISO ?? '2026-11-26T00:00:00Z';
  let clock;
  try {
    clock = createRelayClock(clockIso);
  } catch (error) {
    console.error(error.message);
    process.exit(1);
  }

  const database = new DatabaseSync(':memory:');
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

  const upstreamFetch = replayDir ? createFixtureFetch(replayDir) : fetch;
  const relay = new CurrentRelay(
    ctx,
    {
      MSIL_SUBSCRIPTION_KEY: key || 'replay-mode-no-key',
      MSIL_DAILY_CAP: process.env.MSIL_DAILY_CAP ?? '1000',
    },
    upstreamFetch,
    clock,
  );

  const server = createServer(createRelayHandler(relay));

  server.listen(0, '127.0.0.1', () => {
    const { port } = server.address();
    if (portFile) writeFileSync(portFile, `${port}\n`, 'utf8');
  });

  for (const signal of ['SIGINT', 'SIGTERM']) {
    process.on(signal, () => {
      server.close(() => {
        database.close();
        process.exit(0);
      });
      server.closeAllConnections();
    });
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  main();
}
