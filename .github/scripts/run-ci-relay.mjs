import { writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { resolve } from 'node:path';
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

function main() {
  const key = process.env.MSIL_SUBSCRIPTION_KEY ?? '';
  if (!key) {
    console.error('MSIL_SUBSCRIPTION_KEY is required');
    process.exit(1);
  }

  const portFile = process.argv[2];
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

  const relay = new CurrentRelay(
    ctx,
    { MSIL_SUBSCRIPTION_KEY: key, MSIL_DAILY_CAP: process.env.MSIL_DAILY_CAP ?? '1000' },
    fetch,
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
    });
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  main();
}
