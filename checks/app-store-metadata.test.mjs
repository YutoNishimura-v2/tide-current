import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import test from 'node:test';
import { metadataURL, validateMetadata } from './app-store-metadata.mjs';

const metadata = JSON.parse(readFileSync(metadataURL, 'utf8'));

test('App Store metadata fits all field limits', () => {
  assert.deepEqual(validateMetadata(metadata), []);
});

test('metadata check rejects an overlong subtitle or keyword list independently', () => {
  assert.deepEqual(validateMetadata({ ...metadata, subtitle: '潮'.repeat(30), searchTerms: 'a'.repeat(100) }), []);
  assert.match(validateMetadata({ ...metadata, subtitle: '潮'.repeat(31) }).join(), /subtitle.*31/);
  assert.match(validateMetadata({ ...metadata, searchTerms: 'a'.repeat(101) }).join(), /searchTerms.*101 字/);
});

test('keyword limit also applies to UTF-8 bytes', () => {
  assert.deepEqual(validateMetadata({ ...metadata, searchTerms: `${'潮'.repeat(32)},abc` }), []);
  assert.match(validateMetadata({ ...metadata, searchTerms: `${'潮'.repeat(32)},abcd` }).join(), /searchTerms.*101 バイト/);
});

test('the launch asset catalog can compile with or without an approved app icon', () => {
  const project = readFileSync(new URL('../project.yml', import.meta.url), 'utf8');
  const appTarget = project.match(/^  TideCurrent:\r?\n(?<body>(?:^ {4,}[^\r\n]*\r?\n)+)/m)?.groups.body;
  assert.ok(appTarget, 'TideCurrent must have an application target');

  const iconSet = new URL('../Sources/TideCurrent/Assets.xcassets/AppIcon.appiconset/Contents.json', import.meta.url);
  const iconName = appTarget.match(/^        ASSETCATALOG_COMPILER_APPICON_NAME: ([^\r\n]+)$/m)?.[1];
  assert.ok(
    iconName === '""' || ((iconName === undefined || iconName === 'AppIcon') && existsSync(iconSet)),
    'The app target must clear the AppIcon setting until the AppIcon asset is present',
  );
});
