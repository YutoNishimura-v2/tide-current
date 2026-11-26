import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

test('publication allowlist contains documented lowercase SHA-256 fingerprints', () => {
  const land = JSON.parse(readFileSync(new URL('../land.json', import.meta.url), 'utf8'));
  const review = readFileSync(new URL('../docs/publish-review.md', import.meta.url), 'utf8');
  const lines = review.split(/\r?\n/);
  const heading = lines.indexOf('## Publication allowlist');
  assert.ok(heading >= 0, 'Missing Publication allowlist section in docs/publish-review.md');

  const documented = new Set();
  for (const line of lines.slice(heading + 1)) {
    if (/^#{1,2}\s/.test(line)) break;
    const row = line.match(/^\|\s*`([a-f0-9]{64})`\s*\|/);
    if (row) documented.add(row[1]);
  }

  const allow = land.publish?.allow;
  assert.ok(Array.isArray(allow), 'land.json publish.allow must be an array');
  for (const [index, fingerprint] of allow.entries()) {
    assert.ok(typeof fingerprint === 'string' && /^[a-f0-9]{64}$/.test(fingerprint),
      `publish.allow[${index}] must be a lowercase SHA-256 fingerprint`);
    assert.ok(documented.has(fingerprint), `publish.allow[${index}] has no Publication allowlist review row`);
  }
});
