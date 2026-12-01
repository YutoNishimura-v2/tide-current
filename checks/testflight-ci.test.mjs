import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

const readText = relativePath => readFileSync(new URL(`../${relativePath}`, import.meta.url), 'utf8');

test('testflight.yml triggers only on workflow_dispatch and validates secrets in the first step', () => {
  const yml = readText('.github/workflows/testflight.yml');

  const onSection = yml.match(/^on:\r?\n(?<body>(?:[ \t]+[^\r\n]*\r?\n)+)/m)?.groups.body;
  assert.ok(onSection, 'testflight.yml must define an on: block');
  assert.match(onSection, /^\s+workflow_dispatch:/m);
  assert.doesNotMatch(onSection, /^\s+(?:push|pull_request|schedule|workflow_call):/m);

  const stepsSection = yml.split(/^    steps:\r?\n/m)[1];
  assert.ok(stepsSection, 'testflight.yml must define job steps');
  const firstStep = stepsSection.split(/\r?\n      - name: /)[0];
  for (const secretName of ['ASC_KEY_ID', 'ASC_ISSUER_ID', 'ASC_KEY_P8_BASE64']) {
    assert.match(firstStep, new RegExp(`\\$\\{\\{\\s*secrets\\.${secretName}\\s*\\}\\}`));
    assert.match(firstStep, new RegExp(`\\b${secretName}\\b`));
  }
  assert.match(firstStep, /exit 1/);
  assert.doesNotMatch(firstStep, /actions\/checkout/);

  assert.match(yml, /xcode-select/);
  assert.match(yml, /xcodegen generate/);
  assert.match(yml, /BUILD_NUMBER:\s*\$\{\{\s*github\.run_number\s*\}\}/);
  assert.match(yml, /bundle exec fastlane ios beta/);
  assert.doesNotMatch(yml, /\b(?:deliver|submit_for_review)\b/);
});

test('fastlane files configure API-key signing and internal-only TestFlight upload', () => {
  const project = readText('project.yml');
  const bundleId = project.match(/PRODUCT_BUNDLE_IDENTIFIER:\s*(io\.github\.yutonishimura-v2\.tidecurrent)\b/)?.[1];
  assert.ok(bundleId, 'project.yml must define the main app bundle identifier');

  const gemfile = readText('Gemfile');
  assert.match(gemfile, /gem\s+["']fastlane["']/);

  const appfile = readText('fastlane/Appfile');
  assert.match(appfile, new RegExp(`app_identifier\\(["']${bundleId.replace(/\./g, '\\.')}["']\\)`));

  const fastfile = readText('fastlane/Fastfile');
  assert.match(fastfile, /app_store_connect_api_key\(/);
  assert.match(fastfile, /ENV\.fetch\(["']ASC_KEY_ID["']\)/);
  assert.match(fastfile, /ENV\.fetch\(["']ASC_ISSUER_ID["']\)/);
  assert.match(fastfile, /ENV\.fetch\(["']ASC_KEY_P8_BASE64["']\)/);
  assert.match(fastfile, /cert\(api_key:\s*api_key\)/);
  assert.match(fastfile, /sigh\(api_key:\s*api_key/);
  assert.doesNotMatch(fastfile, /\bmatch\(/);
  assert.match(fastfile, /increment_build_number\(/);
  assert.match(fastfile, /ENV\.fetch\(["']BUILD_NUMBER["']\)/);
  assert.match(fastfile, /upload_to_testflight\(/);
  assert.match(fastfile, /distribute_external:\s*false/);
  assert.doesNotMatch(fastfile, /\b(?:deliver|upload_to_app_store|submit_for_review)\b/);
});

test('docs/testflight.md documents the 3 owner steps, URLs, secret names, and app record fields', () => {
  const doc = readText('docs/testflight.md');

  for (const secretName of ['ASC_KEY_ID', 'ASC_ISSUER_ID', 'ASC_KEY_P8_BASE64']) {
    assert.match(doc, new RegExp(`\`${secretName}\``));
  }
  assert.match(doc, /https:\/\/developer\.apple\.com\/jp\/programs\/enroll\//);
  assert.match(doc, /https:\/\/appstoreconnect\.apple\.com\/access\/integrations\/api/);
  assert.match(doc, /App Manager/);
  assert.match(doc, /https:\/\/github\.com\/YutoNishimura-v2\/tide-current\/settings\/secrets\/actions/);
  assert.match(doc, /https:\/\/github\.com\/YutoNishimura-v2\/tide-current\/actions\/workflows\/testflight\.yml/);
  assert.match(doc, /https:\/\/appstoreconnect\.apple\.com\/apps/);
  assert.match(doc, /io\.github\.yutonishimura-v2\.tidecurrent/);
  assert.match(doc, /WeatherKit/);
  assert.match(doc, /SKU/);
  assert.match(doc, /プライマリ言語/);
  assert.match(doc, /workflow_dispatch/);
});
