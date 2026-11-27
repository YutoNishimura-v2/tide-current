import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import { findMissingPreviewStrings, loadAppStringSpecs } from './preview.mjs';

const rootDir = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const specs = loadAppStringSpecs(rootDir);

test('all visible Japanese strings in the 390px HTML previews exist in the Swift source or bundled data', () => {
  for (const screen of ['home', 'paywall']) {
    const html = readFileSync(join(rootDir, 'tools', 'preview', `${screen}.html`), 'utf8');
    const missing = findMissingPreviewStrings(html, specs);
    assert.deepEqual(missing, [], `Preview ${screen}.html contains strings missing from Swift/resources: ${missing.join(', ')}`);
  }
});

test('preview source check fails when a visible Japanese string in HTML is missing from the Swift source', () => {
  const driftedHtml = `<!DOCTYPE html><html lang="ja"><body>
    <h1>潮見表</h1>
    <button>今すぐ無料登録する</button>
    <p>存在しない天気予報テスト</p>
  </body></html>`;
  const missing = findMissingPreviewStrings(driftedHtml, specs);
  assert.deepEqual(missing, ['今すぐ無料登録する', '存在しない天気予報テスト']);
});

test('docs/preview contains 390px PNG renders, 推測 disclaimer, regenerate command, and no competitor names', () => {
  const readme = readFileSync(join(rootDir, 'docs', 'preview', 'README.md'), 'utf8');
  assert.match(readme, /推測/);
  assert.match(readme, /node tools\/preview\/render\.mjs/);
  assert.doesNotMatch(readme, /タイドグラフ|アングラーズ|魚スイッチ|釣り天気|TideGraph|ANGLERS/i);

  const signature = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  for (const screen of ['home', 'paywall']) {
    const html = readFileSync(join(rootDir, 'tools', 'preview', `${screen}.html`), 'utf8');
    assert.doesNotMatch(html, /タイドグラフ|アングラーズ|魚スイッチ|釣り天気|TideGraph|ANGLERS/i);
    const pngPath = join(rootDir, 'docs', 'preview', `${screen}-390.png`);
    assert.ok(existsSync(pngPath), `Missing rendered preview ${pngPath}`);
    const png = readFileSync(pngPath);
    assert.ok(png.subarray(0, 8).equals(signature), `${screen}-390.png must be a valid PNG`);
    assert.equal(png.readUInt32BE(16), 390, `${screen}-390.png width must be 390px`);
    assert.ok(png.readUInt32BE(20) >= 390, `${screen}-390.png height must be non-empty`);
  }
});
