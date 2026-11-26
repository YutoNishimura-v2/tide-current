import { readFileSync, realpathSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = realpathSync(fileURLToPath(new URL('../../', import.meta.url)));

export function readSample() {
  return readBundledFixture('tide-sample-tokyo-bay.json');
}

export function readCurrentSample() {
  return readBundledFixture('current-sample-tokyo-bay.json');
}

export function readFishingSpots() {
  return readBundledFixture('tokyo-bay-fishing-spots.json');
}

export function readProFishingSpots() {
  return readBundledFixture('pro-fishing-spots.json');
}

export function readStoreKitConfig() {
  return readBundledFixture('TideCurrent.storekit');
}

// Keep fixture reads inside this workspace, including after link resolution.
function readBundledFixture(filename) {
  const expected = resolve(root, 'Resources', filename);
  const actual = realpathSync(expected);
  if (actual !== expected) throw new Error('Bundled sample must be a file inside the test workspace');
  return readFileSync(actual, 'utf8');
}
