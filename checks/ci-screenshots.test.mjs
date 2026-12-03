import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';
import { DEMO_DAY, SOURCE, demoRequiredRequests } from '../.github/scripts/record-ci-fixtures.mjs';

const repoRoot = fileURLToPath(new URL('..', import.meta.url));
const workflowPath = new URL('../.github/workflows/screenshots.yml', import.meta.url);
const pushScriptPath = new URL('../.github/scripts/push-ci-shots.sh', import.meta.url);
const failureIndexScriptPath = fileURLToPath(new URL('../.github/scripts/build-ci-failure-index.py', import.meta.url));
const prependStatusScriptPath = fileURLToPath(new URL('../.github/scripts/prepend-ci-status.py', import.meta.url));

function makeScratch(prefix) {
  const scratch = join(repoRoot, 'tmp');
  mkdirSync(scratch, { recursive: true });
  return mkdtempSync(join(scratch, prefix));
}

function parseWorkflowSteps(yamlText) {
  const lines = yamlText.split(/\r?\n/);
  const stepsIndex = lines.findIndex(line => /^ {4}steps:\s*$/.test(line));
  assert.ok(stepsIndex >= 0, 'screenshots.yml must declare jobs.screenshots.steps');

  const steps = [];
  let current = null;
  let blockKey = null;
  let blockIndent = 0;

  const finalizeBlock = () => {
    if (current && blockKey && Array.isArray(current[blockKey])) {
      current[blockKey] = current[blockKey].join('\n');
    }
    blockKey = null;
  };

  for (const line of lines.slice(stepsIndex + 1)) {
    if (/^\S|^ {2}\S/.test(line)) break;

    if (/^ {6}- /.test(line)) {
      finalizeBlock();
      current = {};
      steps.push(current);
      const inline = line.slice(8).match(/^([A-Za-z0-9_-]+):\s*(.*)$/);
      if (inline) current[inline[1]] = inline[2];
      continue;
    }

    if (!current) continue;

    if (blockKey) {
      if (line.trim() === '') {
        current[blockKey].push('');
        continue;
      }
      const indent = line.match(/^ */)[0].length;
      if (indent >= blockIndent) {
        current[blockKey].push(line.slice(blockIndent));
        continue;
      }
      finalizeBlock();
    }

    const field = line.match(/^ {8}([A-Za-z0-9_-]+):\s*(.*)$/);
    if (!field) continue;
    const [, key, rawValue] = field;
    if (rawValue === '|' || rawValue === '|-') {
      blockKey = key;
      blockIndent = 10;
      current[key] = [];
    } else {
      current[key] = rawValue;
    }
  }

  finalizeBlock();
  return steps;
}

function findPython3() {
  const candidates = process.platform === 'win32' ? ['python', 'python3'] : ['python3', 'python'];
  for (const cmd of candidates) {
    try {
      const version = execFileSync(cmd, ['--version'], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });
      if (/^Python 3\./.test(version.trim())) return cmd;
    } catch {
      // Try next candidate
    }
  }
  throw new Error('Python 3 executable is required to run CI script checks');
}

test('screenshots.yml gates ci-shots publishing and cancels older runs only on the same ref', () => {
  const workflowText = readFileSync(workflowPath, 'utf8');
  const dispatchInputs = workflowText.match(
    /^ {2}workflow_dispatch:\r?\n {4}inputs:\r?\n((?: {6,}[^\r\n]*\r?\n)+)/m,
  )?.[1];
  const publishInput = dispatchInputs?.match(/^ {6}publish:\r?\n((?: {8,}[^\r\n]*\r?\n)+)/m)?.[1];
  assert.ok(publishInput, 'workflow_dispatch must declare a publish input');
  assert.match(publishInput, /^ {8}type: boolean\r?$/m);
  assert.match(publishInput, /^ {8}default: true\r?$/m);

  const steps = parseWorkflowSteps(workflowText);
  const publishCondition = "github.event_name == 'push' || inputs.publish";
  assert.equal(steps.find(step => step.id === 'publish')?.if, publishCondition);
  assert.equal(steps.find(step => step.id === 'publish_failure')?.if, `failure() && (${publishCondition})`);

  const concurrency = workflowText.match(/^concurrency:\r?\n((?: {2}[^\r\n]*\r?\n)+)/m)?.[1];
  assert.ok(concurrency, 'screenshots.yml must declare workflow concurrency');
  assert.match(concurrency, /^ {2}group: [^\r\n]*\$\{\{\s*github\.ref\s*\}\}[^\r\n]*$/m);
  assert.match(concurrency, /^ {2}cancel-in-progress: true\r?$/m);
});

test('screenshots.yml saves every step log under tmp/ci-logs/ and publishes failure logs to ci-shots', () => {
  const workflowText = readFileSync(workflowPath, 'utf8');
  const pushScript = readFileSync(pushScriptPath, 'utf8');
  const failureScript = readFileSync(failureIndexScriptPath, 'utf8');

  assert.equal(pushScript.includes('\r'), false, 'push-ci-shots.sh must use LF line endings');

  const steps = parseWorkflowSteps(workflowText);
  assert.ok(steps.length >= 7, 'Expected checkout, simulator, install, xcodegen, build, export, publish, failure steps');

  const failureStep = steps.at(-1);
  assert.equal(failureStep.id, 'publish_failure');
  const failureRun = failureStep.run.replace(/\\\r?\n\s*/g, ' ');
  assert.match(failureRun, /python3\s+\.github\/scripts\/build-ci-failure-index\.py/);
  assert.match(failureRun, /bash\s+\.github\/scripts\/push-ci-shots\.sh\s+tmp\/ci-shots\b/);

  const normalRunSteps = steps.slice(0, -1).filter(step => typeof step.run === 'string');
  assert.ok(normalRunSteps.length >= 5, 'Expected run steps for simulator, xcodegen, build, export, publish');

  for (const step of normalRunSteps) {
    assert.ok(step.id, `Step "${step.name}" must declare an id for failure attribution`);
    const normalizedRun = step.run.replace(/\\\r?\n\s*/g, ' ');
    assert.match(normalizedRun, /set -eo pipefail|set -o pipefail/, `Step "${step.name}" must enable pipefail before tee`);
    assert.match(normalizedRun, /\btee\s+tmp\/ci-logs\/[^\s]+\.log\b/, `Step "${step.name}" must tee output under tmp/ci-logs/`);
  }

  const exportStep = steps.find(step => step.id === 'export');
  assert.ok(exportStep, 'Expected export step');
  assert.match(exportStep.run.replace(/\\\r?\n\s*/g, ' '), /prepend-ci-status\.py.*成功 \$GITHUB_SHA/);

  const publishStep = steps.find(step => step.id === 'publish');
  assert.ok(publishStep, 'Expected publish step');
  assert.match(publishStep.run.replace(/\\\r?\n\s*/g, ' '), /bash\s+\.github\/scripts\/push-ci-shots\.sh\b/);

  // Branch push token/force-push logic must live in one shared script, not duplicated in screenshots.yml.
  assert.equal(workflowText.includes('x-access-token'), false, 'Token header logic must not be duplicated in screenshots.yml');
  assert.equal(workflowText.includes('git init --initial-branch=ci-shots'), false, 'Branch push logic must not be duplicated in screenshots.yml');
  assert.match(pushScript, /git init --initial-branch=ci-shots/);
  assert.equal(pushScript.includes('::add-mask::'), false, 'push-ci-shots.sh must not emit ::add-mask:: into teed logs');
  for (const line of pushScript.split('\n')) {
    if (/^\s*(?:echo|printf)\b/.test(line)) {
      assert.equal(
        /\$(?:\{?encodedBasic\}?|\{?GH_TOKEN\}?)/.test(line),
        false,
        `push-ci-shots.sh must not print credentials in line: ${line}`,
      );
    }
  }
  assert.match(pushScript, /push --force "\$GITHUB_SERVER_URL\/\$GITHUB_REPOSITORY\.git" HEAD:refs\/heads\/ci-shots/);

  for (const step of steps.slice(0, -1)) {
    assert.ok(step.id, `Step "${step.name}" must have an id`);
    assert.ok(failureScript.includes(`("${step.id}",`), `build-ci-failure-index.py STEP_ORDER must include "${step.id}"`);
  }
});

test('screenshots.yml uploads Tide-screenshots after export, including PNGs from failed captures', () => {
  const workflowText = readFileSync(workflowPath, 'utf8');
  const steps = parseWorkflowSteps(workflowText);
  const exportIndex = steps.findIndex(step => step.id === 'export');
  const uploadIndex = steps.findIndex(step => step.uses?.startsWith('actions/upload-artifact@'));
  const publishIndex = steps.findIndex(step => step.id === 'publish');
  assert.ok(exportIndex >= 0 && exportIndex < uploadIndex && uploadIndex < publishIndex);

  const exportStep = steps[exportIndex];
  assert.equal(exportStep.if, "success() || (failure() && steps.build.outcome == 'failure')");
  assert.match(exportStep.run, /xcresulttool export attachments[\s\S]*--output-path "\$RUNNER_TEMP\/tide-attachments"/);
  assert.match(exportStep.run, /"\$RUNNER_TEMP\/tide-publish\/index\.md"/);

  const uploadStep = steps[uploadIndex];
  assert.equal(uploadStep.if, '${{ !cancelled() }}');
  assert.equal(uploadStep['continue-on-error'], 'true');
  const uploadDefinition = workflowText.split(/\r?\n {6}- /)
    .find(step => /\r?\n {8}id: upload_screenshots\r?\n/.test(step));
  assert.match(uploadDefinition, /^ {10}name: Tide-screenshots$/m);
  assert.match(uploadDefinition, /^ {10}path: \$\{\{ runner\.temp \}\}\/\$\{\{ steps\.build\.outcome == 'success' && steps\.export\.outcome == 'success' && 'tide-publish' \|\| 'tide-attachments\/\*\*\/\*\.png' \}\}$/m);
  assert.match(uploadDefinition, /^ {10}retention-days: 14$/m);
  assert.match(uploadDefinition, /^ {10}if-no-files-found: ignore$/m);
});

test('screenshot simulator receives the supported status bar time and battery state', () => {
  const steps = parseWorkflowSteps(readFileSync(workflowPath, 'utf8'));
  const buildStep = steps.find(step => step.id === 'build');
  assert.ok(buildStep, 'Expected build step');
  const statusBarOverride = buildStep.run.replace(/\\\r?\n\s*/g, ' ').split('\n')
    .find(line => /\bxcrun simctl status_bar\b.*\boverride\b/.test(line));
  assert.ok(statusBarOverride, 'Expected a simulator status bar override');
  assert.match(statusBarOverride, /--time '9:41'\s/);
  assert.match(statusBarOverride, /--batteryState discharging\s+--batteryLevel 100\b/);
});

test('failure index builder and success status helper produce the required index.md output', () => {
  const python = findPython3();
  const sandbox = makeScratch('ci-shots-test-');

  try {
    const logsDir = join(sandbox, 'ci-logs');
    const shotsDir = join(sandbox, 'ci-shots');
    mkdirSync(logsDir, { recursive: true });

    const twoHundredLines = Array.from({ length: 200 }, (_, i) => `sim line ${i + 1}`).join('\n');
    writeFileSync(join(logsDir, '01-select-simulator.log'), `${twoHundredLines}\n`, 'utf8');
    writeFileSync(
      join(logsDir, '02-generate-xcode-project.log'),
      'xcodegen generate\nSpec validation error: missing target TideCurrentScreenshots\n',
      'utf8',
    );
    writeFileSync(
      join(logsDir, '03-build-and-capture.log'),
      [
        'Compiling TideCurrentApp.swift',
        "Sources/TideCurrentApp.swift:12:5: error: cannot find 'MissingSymbol' in scope",
        '** BUILD FAILED **',
        'Testing failed:',
        '    Test failure detail',
      ].join('\n') + '\n',
      'utf8',
    );

    const sha = '00b938f1234567890abcdef1234567890abcdef1';
    execFileSync(
      python,
      [failureIndexScriptPath, '--logs-dir', logsDir, '--output-dir', shotsDir],
      {
        cwd: repoRoot,
        env: {
          ...process.env,
          GITHUB_SHA: sha,
          GITHUB_SERVER_URL: 'https://github.com',
          GITHUB_REPOSITORY: 'YutoNishimura-v2/tide-current',
          GITHUB_RUN_ID: '123456789',
          STEPS_JSON: JSON.stringify({
            checkout: { outcome: 'success' },
            simulator: { outcome: 'success' },
            xcodegen: { outcome: 'success' },
            build: { outcome: 'failure' },
          }),
        },
        encoding: 'utf8',
      },
    );

    const failureIndex = readFileSync(join(shotsDir, 'index.md'), 'utf8');
    const lines = failureIndex.split(/\r?\n/);
    assert.equal(lines[0], `失敗 ${sha}`);
    assert.match(failureIndex, /https:\/\/github\.com\/YutoNishimura-v2\/tide-current\/actions\/runs\/123456789/);
    assert.match(failureIndex, /Build and capture screens/);
    assert.match(failureIndex, /Spec validation error: missing target TideCurrentScreenshots/);
    assert.match(failureIndex, /error: cannot find 'MissingSymbol' in scope/);
    assert.match(failureIndex, /\*\* BUILD FAILED \*\*/);
    assert.match(failureIndex, /Testing failed:/);
    assert.equal(failureIndex.includes('sim line 50\n'), false, 'Only the last 150 lines should be embedded in index.md');
    assert.match(failureIndex, /sim line 51/);
    assert.match(failureIndex, /sim line 200/);

    assert.equal(readFileSync(join(shotsDir, '01-select-simulator.txt'), 'utf8'), `${twoHundredLines}\n`);
    assert.match(readFileSync(join(shotsDir, '03-build-and-capture.txt'), 'utf8'), /\*\* BUILD FAILED \*\*/);

    const successIndex = join(sandbox, 'success-index.md');
    const table = '# 潮見表のデモ画面\n\n| 画面 | ライト | ダーク |\n| --- | --- | --- |\n| ホーム | [画像](light-home.png) | [画像](dark-home.png) |\n';
    writeFileSync(successIndex, table, 'utf8');
    execFileSync(
      python,
      [prependStatusScriptPath, successIndex, `成功 ${sha}`],
      { encoding: 'utf8' },
    );
    const updatedSuccess = readFileSync(successIndex, 'utf8');
    assert.equal(updatedSuccess.split(/\r?\n/)[0], `成功 ${sha}`);
    assert.ok(updatedSuccess.includes('| ホーム | [画像](light-home.png) | [画像](dark-home.png) |'));
  } finally {
    rmSync(sandbox, { recursive: true, force: true });
  }
});

test('failure index builder strips ::add-mask:: credential lines from index.md and .txt copies', () => {
  const python = findPython3();
  const sandbox = makeScratch('ci-shots-redact-test-');

  try {
    const logsDir = join(sandbox, 'ci-logs');
    const shotsDir = join(sandbox, 'ci-shots');
    mkdirSync(logsDir, { recursive: true });

    const leakedMask = '::add-mask::eC1hY2Nlc3MtdG9rZW46RkFLRQ==';
    writeFileSync(
      join(logsDir, '05-publish.log'),
      [
        leakedMask,
        'remote: error: GH006: Protected branch update failed',
        'fatal: failed to push some refs',
      ].join('\n') + '\n',
      'utf8',
    );

    execFileSync(
      python,
      [failureIndexScriptPath, '--logs-dir', logsDir, '--output-dir', shotsDir],
      {
        cwd: repoRoot,
        env: {
          ...process.env,
          GITHUB_SHA: '00b938f1234567890abcdef1234567890abcdef1',
          GITHUB_SERVER_URL: 'https://github.com',
          GITHUB_REPOSITORY: 'YutoNishimura-v2/tide-current',
          GITHUB_RUN_ID: '987654321',
          STEPS_JSON: JSON.stringify({
            publish: { outcome: 'failure' },
          }),
        },
        encoding: 'utf8',
      },
    );

    const failureIndex = readFileSync(join(shotsDir, 'index.md'), 'utf8');
    const publishTxt = readFileSync(join(shotsDir, '05-publish.txt'), 'utf8');

    assert.equal(failureIndex.includes(leakedMask), false, 'index.md must not contain ::add-mask:: line');
    assert.equal(failureIndex.includes('eC1hY2Nlc3MtdG9rZW46RkFLRQ=='), false, 'index.md must not contain masked credential');
    assert.equal(publishTxt.includes(leakedMask), false, '05-publish.txt must not contain ::add-mask:: line');
    assert.equal(publishTxt.includes('eC1hY2Nlc3MtdG9rZW46RkFLRQ=='), false, '05-publish.txt must not contain masked credential');
    assert.match(failureIndex, /remote: error: GH006/);
    assert.match(publishTxt, /fatal: failed to push some refs/);
  } finally {
    rmSync(sandbox, { recursive: true, force: true });
  }
});

function assertNoKeyForwarding(workflowText) {
  const keyName = 'MSIL_SUBSCRIPTION_KEY';
  const forwardedKeyPattern = new RegExp(`${keyName}\\s*=\\s*["']?\\$${keyName}\\b`);
  assert.doesNotMatch(workflowText, forwardedKeyPattern);
}

test('screenshots.yml requires MSIL_SUBSCRIPTION_KEY secret for the local relay and ScreenshotTests forbids sample tide/current labels', () => {
  const workflowText = readFileSync(workflowPath, 'utf8');
  assert.match(workflowText, /MSIL_SUBSCRIPTION_KEY:\s*\$\{\{\s*secrets\.MSIL_SUBSCRIPTION_KEY\s*\}\}/);
  assert.doesNotMatch(workflowText, /\b[0-9a-f]{32}\b/i, 'screenshots.yml must not contain a key literal');
  assert.match(workflowText, /if \[ -z "\$MSIL_SUBSCRIPTION_KEY" \]; then[\s\S]*exit 1/);
  assert.match(workflowText, /run-ci-relay\.mjs/);
  assert.match(workflowText, /MSIL_RELAY_BASE_URL="http:\/\/127\.0\.0\.1:\$RELAY_PORT"/);
  assertNoKeyForwarding(workflowText);

  const uiTest = readFileSync(new URL('../Tests/TideCurrentScreenshots/ScreenshotTests.swift', import.meta.url), 'utf8');
  assert.match(uiTest, /XCTAssertFalse\(element\("sample-data-label", in: app\)\.exists/);
  assert.match(uiTest, /XCTAssertFalse\(app\.staticTexts\["仮のデータ"\]\.exists/);
  assert.match(uiTest, /サービスの内容は、海上保安庁が保証したものではありません。/);
});

test('no-key-forwarding check rejects injected key assignment in workflow text', () => {
  const keyName = 'MSIL_SUBSCRIPTION_KEY';
  const injected = ['xcodebuild test', `${keyName}="$` + `${keyName}"`].join(' ');
  assert.throws(() => assertNoKeyForwarding(injected), assert.AssertionError);
});

test('ScreenshotTests waits for sample-data-label non-existence before every no-sample assertion and screenshots.yml pins Node >= 22.13', () => {
  const uiTest = readFileSync(new URL('../Tests/TideCurrentScreenshots/ScreenshotTests.swift', import.meta.url), 'utf8');
  assert.match(
    uiTest,
    /element\("sample-data-label", in: app\)\.waitForNonExistence\(timeout:\s*\d+\)[\s\S]*?XCTAssertFalse\(element\("sample-data-label", in: app\)\.exists/,
    'Home must wait for sample-data-label non-existence before asserting it is absent',
  );
  assert.match(
    uiTest,
    /app\.staticTexts\["仮のデータ"\]\.waitForNonExistence\(timeout:\s*\d+\)[\s\S]*?XCTAssertFalse\(app\.staticTexts\["仮のデータ"\]\.exists/,
    'Map+3h must wait for 仮のデータ non-existence before asserting it is absent',
  );

  const workflowText = readFileSync(workflowPath, 'utf8');
  const nodeMatch = /uses:\s*actions\/setup-node@[^\r\n]+[\s\S]*?node-version:\s*['"]?(?:>=)?(\d+)\.(\d+)/.exec(workflowText);
  assert.ok(nodeMatch, 'screenshots.yml must configure actions/setup-node with node-version');
  const [, major, minor] = nodeMatch.map(Number);
  assert.ok(major > 22 || (major === 22 && minor >= 13), `screenshots.yml must pin Node >= 22.13, got ${major}.${minor}`);
});

test('screenshots assert the recorded wind source, speed and missing placeholder label', () => {
  const uiTest = readFileSync(new URL('../Tests/TideCurrentScreenshots/ScreenshotTests.swift', import.meta.url), 'utf8');
  assert.match(uiTest, /XCTAssertFalse\(element\("sample-data-label", in: app\)\.exists/);

  const appSwift = readFileSync(new URL('../Sources/TideCurrent/TideCurrentApp.swift', import.meta.url), 'utf8');
  const showsSampleMatch = /private var showsSampleLabel: Bool \{([\s\S]*?)\n    \}/.exec(appSwift);
  assert.ok(showsSampleMatch, 'showsSampleLabel must exist in TideCurrentApp.swift');
  assert.doesNotMatch(showsSampleMatch[1], /activeWindBatch/);
  assert.match(uiTest, /assertReplayWindCredit\(windSource, in: app\)/);
  assert.match(uiTest, /private func assertReplayWindCredit\(_ credit:[\s\S]+?credit\.label\.contains\("Open-Meteo"\)/);
  assert.match(uiTest, /currentSlot\.label\.contains\("北北西 1\.8"\)/);
  assert.match(uiTest, /XCTAssertFalse\(app\.staticTexts\["風：仮のデータ"\]\.exists\)/);
});

test('Build and capture screens runs replay relay start inside the tee block with pipefail and fixtures step checks secret', () => {
  const steps = parseWorkflowSteps(readFileSync(workflowPath, 'utf8'));
  const fixturesStep = steps.find(step => step.id === 'fixtures');
  assert.ok(fixturesStep, 'Expected fixtures step');
  const fixturesTeeMatch = /\{\r?\n([\s\S]*?)\n\}\s*2>&1\s*\|\s*tee\s+tmp\/ci-logs\/03b-prepare-fixtures\.log\b/.exec(fixturesStep.run);
  assert.ok(fixturesTeeMatch, 'Prepare MSIL replay fixtures must wrap its commands in { ... } 2>&1 | tee tmp/ci-logs/03b-prepare-fixtures.log');
  assert.match(fixturesTeeMatch[1], /if \[ -z "\$MSIL_SUBSCRIPTION_KEY" \]; then[\s\S]*?MSIL_SUBSCRIPTION_KEY secret is required[\s\S]*?exit 1/);
  assert.match(fixturesTeeMatch[1], /record-ci-fixtures\.mjs/);
  assert.match(fixturesTeeMatch[1], /git archive --format=tar --output="\$archive" FETCH_HEAD \|\| fail /);
  assert.match(fixturesTeeMatch[1], /tar -xf "\$archive" -C "\$fixtures" \|\| fail /);
  assert.match(fixturesTeeMatch[1], /--verify "\$fixtures" \|\| fail /);

  const buildStep = steps.find(step => step.id === 'build');
  assert.ok(buildStep, 'Expected build step');

  const teeBlockMatch = /\{\r?\n([\s\S]*?)\n\}\s*2>&1\s*\|\s*tee\s+tmp\/ci-logs\/04-build-and-capture\.log\b/.exec(buildStep.run);
  assert.ok(teeBlockMatch, 'Build and capture screens must wrap its commands in { ... } 2>&1 | tee tmp/ci-logs/04-build-and-capture.log');

  const preamble = buildStep.run.slice(0, teeBlockMatch.index);
  assert.match(preamble, /\bset -eo pipefail\b/, 'Build step must enable pipefail before the tee pipeline');
  assert.doesNotMatch(preamble, /MSIL_SUBSCRIPTION_KEY/, 'Secret check must not run before the tee block');
  assert.doesNotMatch(preamble, /run-ci-relay\.mjs/, 'Relay start must not run before the tee block');

  const teedBody = teeBlockMatch[1];
  assert.match(teedBody, /node \.github\/scripts\/run-ci-relay\.mjs --replay [^\n]*>"\$RUNNER_TEMP\/relay\.log" 2>&1 &/);
  assert.match(teedBody, /seq 1 300/);
  assert.match(teedBody, /kill -0 "\$relay_pid"/);
  assert.match(teedBody, /if \[ -z "\$RELAY_PORT" \]; then[\s\S]*?Local MSIL relay failed to start[\s\S]*?cat "\$RUNNER_TEMP\/relay\.log"[\s\S]*?exit 1/);
});

test('fixture verifier prints the manifest file and missing tide date on one line', () => {
  const scratch = join(repoRoot, 'tmp');
  mkdirSync(scratch, { recursive: true });
  const sandbox = mkdtempSync(join(scratch, 'verify-msil-'));
  const manifestPath = join(sandbox, 'manifest.json');
  const payload = '{}';
  const sha256 = createHash('sha256').update(payload).digest('hex');
  const stationCode = '1314';
  const required = demoRequiredRequests(stationCode);
  const tripTide = required.find(request => request.file === 'tide-1314-20261212.json');
  assert.ok(tripTide);

  try {
    const entries = required.slice(0, required.indexOf(tripTide)).map(request => {
      writeFileSync(join(sandbox, request.file), payload);
      return { ...request, sha256, fetchedAt: '2026-12-02T19:25:24Z' };
    });
    writeFileSync(manifestPath, JSON.stringify({ version: 1, demoDayJST: DEMO_DAY, source: SOURCE, stationCode, entries }));
    const result = spawnSync(process.execPath, ['.github/scripts/record-ci-fixtures.mjs', '--verify', sandbox], {
      cwd: repoRoot,
      encoding: 'utf8',
    });
    assert.ifError(result.error);
    assert.equal(result.status, 1);
    assert.equal(result.stderr.trimEnd(), `FAIL Cannot verify ${manifestPath}: Manifest missing upstreamPath: ${tripTide.upstreamPath}`);
  } finally {
    rmSync(sandbox, { recursive: true, force: true });
  }
});

test('screenshots.yml bounds each step and reserves job time for publishing and cleanup', () => {
  const workflowText = readFileSync(workflowPath, 'utf8');
  const jobMinutes = Number(/^ {4}timeout-minutes: (\d+)$/m.exec(workflowText)?.[1]);
  assert.match(workflowText, /shell: python3 -u \.github\/scripts\/run-ci-step\.py \{0\}/);
  const steps = parseWorkflowSteps(workflowText);
  for (const step of steps) {
    if (step.uses) {
      assert.ok(Number(step['timeout-minutes']) > 0);
    } else {
      const definition = workflowText.split(`        id: ${step.id}\n`)[1].split('\n      - name:')[0];
      assert.match(definition, /CI_STEP_NAME: \S/);
      assert.match(definition, /CI_STEP_TIMEOUT_SECONDS: /);
    }
  }
  const captureSeconds = Number(/id: build\n[\s\S]+?CI_STEP_TIMEOUT_SECONDS: '(\d+)'/.exec(workflowText)?.[1]);
  assert.ok(captureSeconds > 22 * 60 + 16, 'Allow a capture as slow as run #66');
  assert.ok(jobMinutes * 60 - captureSeconds >= 10 * 60, 'Reserve time for the other steps and cleanup');
  assert.match(workflowText, /run-ci-relay\.mjs\s+--replay\s+"\$RUNNER_TEMP\/msil-fixtures"/);

  const pushFixturesScript = readFileSync(new URL('../.github/scripts/push-ci-fixtures.sh', import.meta.url), 'utf8');
  assert.equal(pushFixturesScript.includes('\r'), false, 'push-ci-fixtures.sh must use LF line endings');
  assert.match(pushFixturesScript, /HEAD:refs\/heads\/ci-msil-fixtures/);

  for (const stage of ['simulator boot', 'fixtures', 'relay start', 'simulator readiness', 'build', 'test', 'export', 'publish']) {
    assert.match(workflowText, new RegExp(`START ${stage}`), `Missing START timestamp for ${stage}`);
    assert.match(workflowText, new RegExp(`END ${stage}`), `Missing END timestamp for ${stage}`);
  }
  assert.match(workflowText, /Test Case '/, 'screenshots.yml must timestamp each XCTest case');
});

test('failure index builder lists missing secret and relay start failures under エラー行', () => {
  const python = findPython3();
  const sandbox = makeScratch('ci-shots-early-exit-test-');

  try {
    const logsDir = join(sandbox, 'ci-logs');
    const shotsDir = join(sandbox, 'ci-shots');
    mkdirSync(logsDir, { recursive: true });

    writeFileSync(
      join(logsDir, '04-build-and-capture.log'),
      [
        'MSIL_SUBSCRIPTION_KEY secret is required',
        'Local MSIL relay failed to start',
      ].join('\n') + '\n',
      'utf8',
    );

    execFileSync(
      python,
      [failureIndexScriptPath, '--logs-dir', logsDir, '--output-dir', shotsDir],
      {
        cwd: repoRoot,
        env: {
          ...process.env,
          GITHUB_SHA: '00b938f1234567890abcdef1234567890abcdef1',
          GITHUB_SERVER_URL: 'https://github.com',
          GITHUB_REPOSITORY: 'YutoNishimura-v2/tide-current',
          GITHUB_RUN_ID: '123456790',
          STEPS_JSON: JSON.stringify({
            build: { outcome: 'failure' },
          }),
        },
        encoding: 'utf8',
      },
    );

    const failureIndex = readFileSync(join(shotsDir, 'index.md'), 'utf8');
    const errorSectionMatch = /## エラー行\r?\n([\s\S]*?)\r?\n## ステップログ/.exec(failureIndex);
    assert.ok(errorSectionMatch, 'index.md must contain エラー行 section');
    assert.doesNotMatch(errorSectionMatch[1], /\(該当行なし\)/);
    assert.match(errorSectionMatch[1], /\[04-build-and-capture\.log\] MSIL_SUBSCRIPTION_KEY secret is required/);
    assert.match(errorSectionMatch[1], /\[04-build-and-capture\.log\] Local MSIL relay failed to start/);
  } finally {
    rmSync(sandbox, { recursive: true, force: true });
  }
});

function evaluateJobIf(expr, github) {
  const stripped = expr
    .replace(/'[^']*'/g, '')
    .replace(/\bgithub(?:\.[A-Za-z0-9_]+)+\b/g, '')
    .replace(/&&|\|\||==|[()\s]/g, '');
  assert.equal(stripped, '', `Unexpected tokens in screenshots job if condition: ${expr}`);
  return Boolean(new Function('github', `return (${expr});`)(github));
}

test('screenshots.yml runs workflow_dispatch on any branch while limiting push to the default branch', () => {
  const workflowText = readFileSync(workflowPath, 'utf8');
  const match = /^  screenshots:\r?\n    if:\s*(.+)$/m.exec(workflowText);
  assert.ok(match, 'screenshots.yml must declare jobs.screenshots.if');
  const expr = match[1].trim();
  const repo = { default_branch: 'main' };

  assert.equal(
    evaluateJobIf(expr, {
      event_name: 'workflow_dispatch',
      ref_type: 'branch',
      ref_name: 'aegis-build/ee93981-pr_mx5l3p0vea41bba8',
      event: { repository: repo },
    }),
    true,
    'workflow_dispatch must run on a pinned build branch',
  );
  assert.equal(
    evaluateJobIf(expr, {
      event_name: 'workflow_dispatch',
      ref_type: 'branch',
      ref_name: 'main',
      event: { repository: repo },
    }),
    true,
    'workflow_dispatch must run on the default branch',
  );
  assert.equal(
    evaluateJobIf(expr, {
      event_name: 'push',
      ref_type: 'branch',
      ref_name: 'main',
      event: { repository: repo },
    }),
    true,
    'push must run on the default branch',
  );
  assert.equal(
    evaluateJobIf(expr, {
      event_name: 'push',
      ref_type: 'branch',
      ref_name: 'aegis-build/ee93981-pr_mx5l3p0vea41bba8',
      event: { repository: repo },
    }),
    false,
    'push must be skipped on non-default branches',
  );
  assert.equal(
    evaluateJobIf(expr, {
      event_name: 'push',
      ref_type: 'tag',
      ref_name: 'main',
      event: { repository: repo },
    }),
    false,
    'push must be skipped for tags',
  );
});

test('xcodebuild build-for-testing receives MSIL_RELAY_BASE_URL because Info.plist bakes it at build time', () => {
  const steps = parseWorkflowSteps(readFileSync(workflowPath, 'utf8'));
  const buildStep = steps.find(step => step.id === 'build');
  assert.ok(buildStep, 'Expected build step');

  const normalizedCommands = buildStep.run.replace(/\\\r?\n\s*/g, ' ').split(/\r?\n/);
  const buildForTestingCmd = normalizedCommands.find(line => /\bxcodebuild\s+build-for-testing\b/.test(line));
  assert.ok(buildForTestingCmd, 'Expected xcodebuild build-for-testing command in build step');
  assert.match(
    buildForTestingCmd,
    /MSIL_RELAY_BASE_URL="http:\/\/127\.0\.0\.1:\$RELAY_PORT"/,
    'xcodebuild build-for-testing must pass MSIL_RELAY_BASE_URL so Info.plist embeds the relay URL',
  );

  const projectYml = readFileSync(new URL('../project.yml', import.meta.url), 'utf8');
  assert.match(
    projectYml,
    /MSILRelayBaseURL:\s*"\$\(MSIL_RELAY_BASE_URL\)"/,
    'project.yml must map Info.plist MSILRelayBaseURL to $(MSIL_RELAY_BASE_URL)',
  );
});

test('failure index builder lists fixture recorder FAIL and timeout lines under エラー行', () => {
  const python = findPython3();
  const sandbox = makeScratch('ci-shots-recorder-fail-test-');

  try {
    const logsDir = join(sandbox, 'tmp', 'ci-logs');
    const shotsDir = join(sandbox, 'ci-shots');
    mkdirSync(logsDir, { recursive: true });
    const stepScript = fileURLToPath(new URL('../.github/scripts/run-ci-step.py', import.meta.url));
    const hungStep = join(sandbox, 'hung-step.sh');
    writeFileSync(hungStep, 'sleep 30 | cat\n', 'utf8');
    const timeoutEnv = {
      ...process.env,
      CI_STEP_NAME: 'Fixture preparation',
      CI_STEP_TIMEOUT_SECONDS: '1',
      PYTHONIOENCODING: 'utf-8',
    };
    // Windows lacks POSIX process groups. Exercise the same deadline and logging branch
    // with an isolated process stub there. Unix runs the actual hung pipeline.
    const windowsProbe = [
      'import runpy, subprocess, sys',
      'from unittest.mock import Mock, patch',
      'process = Mock(returncode=None, pid=1)',
      'process.wait.side_effect = [subprocess.TimeoutExpired("bash", 1), 0]',
      'with patch("subprocess.Popen", return_value=process), patch("os.killpg", create=True) as signal_group, patch("signal.SIGKILL", 9, create=True), patch("time.sleep"):',
      '    sys.argv = sys.argv[1:]',
      '    try:',
      '        runpy.run_path(sys.argv[0], run_name="__main__")',
      '    finally:',
      '        assert signal_group.call_count == 2',
    ].join('\n');
    const args = process.platform === 'win32'
      ? ['-c', windowsProbe, stepScript, hungStep]
      : [stepScript, hungStep];
    const timedOut = spawnSync(python, args, { cwd: sandbox, env: timeoutEnv, encoding: 'utf8', timeout: 10_000 });
    const timeoutReason = 'FAIL Fixture preparation — 1秒でタイムアウト';
    assert.equal(timedOut.status, 124, timedOut.stderr);
    assert.ok(timedOut.stderr.includes(timeoutReason));

    writeFileSync(
      join(logsDir, '03b-prepare-fixtures.log'),
      [
        '[08:45:43Z] START fixtures',
        'GET /tide-prediction/v3/station attempt=1/3 error=TimeoutError duration=45001ms',
        'The operation was aborted due to timeout',
        'FAIL /tide-prediction/v3/station Upstream /tide-prediction/v3/station failed (TimeoutError: The operation was aborted due to timeout); missing=1 [/tide-prediction/v3/station]',
      ].join('\n') + '\n',
      'utf8',
    );

    execFileSync(
      python,
      [failureIndexScriptPath, '--logs-dir', logsDir, '--output-dir', shotsDir],
      {
        cwd: repoRoot,
        env: {
          ...process.env,
          GITHUB_SHA: 'aed36cb1234567890abcdef1234567890abcdef1',
          GITHUB_SERVER_URL: 'https://github.com',
          GITHUB_REPOSITORY: 'YutoNishimura-v2/tide-current',
          GITHUB_RUN_ID: '46844154434',
          STEPS_JSON: JSON.stringify({
            fixtures: { outcome: 'failure' },
          }),
        },
        encoding: 'utf8',
      },
    );

    const failureIndex = readFileSync(join(shotsDir, 'index.md'), 'utf8');
    const errorSectionMatch = /## エラー行\r?\n([\s\S]*?)\r?\n## ステップログ/.exec(failureIndex);
    assert.ok(errorSectionMatch, 'index.md must contain エラー行 section');
    assert.doesNotMatch(errorSectionMatch[1], /\(該当行なし\)/);
    assert.ok(errorSectionMatch[1].includes(`[00-timeouts.log] ${timeoutReason}`));
    assert.match(errorSectionMatch[1], /\[03b-prepare-fixtures\.log\] GET \/tide-prediction\/v3\/station attempt=1\/3 error=TimeoutError/);
    assert.match(errorSectionMatch[1], /\[03b-prepare-fixtures\.log\] The operation was aborted due to timeout/);
    assert.match(errorSectionMatch[1], /\[03b-prepare-fixtures\.log\] FAIL \/tide-prediction\/v3\/station /);
  } finally {
    rmSync(sandbox, { recursive: true, force: true });
  }
});
