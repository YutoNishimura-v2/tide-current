import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

test('captureScreens does not redeclare top-level local bindings', () => {
  const source = readFileSync(new URL('../Tests/TideCurrentScreenshots/ScreenshotTests.swift', import.meta.url), 'utf8');
  const body = /^ {4}private func captureScreens\([^\r\n]*\) \{\r?\n([\s\S]*?)^ {4}\}/m.exec(source);
  assert.ok(body, 'Expected the captureScreens method');

  // The method uses four spaces per level. Nested blocks may reuse names.
  const declarations = /^ {8}(?:let|var)\s+(`?\w+`?)\s*(?=[:=])/gm;
  const firstLines = new Map();
  const duplicates = [];
  const signatureLine = source.slice(0, body.index).split('\n').length;
  for (const match of body[1].matchAll(declarations)) {
    const name = match[1].replaceAll('`', '');
    const line = signatureLine + body[1].slice(0, match.index).split('\n').length;
    if (firstLines.has(name)) {
      duplicates.push(`${name} at lines ${firstLines.get(name)} and ${line}`);
    } else {
      firstLines.set(name, line);
    }
  }
  assert.deepEqual(duplicates, [], 'Repeated local bindings in ScreenshotTests.swift');
});
