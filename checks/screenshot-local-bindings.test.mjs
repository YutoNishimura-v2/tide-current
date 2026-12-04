import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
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

function swiftSources(directory) {
  return readdirSync(directory, { withFileTypes: true }).flatMap(entry => {
    const path = new URL(entry.name + (entry.isDirectory() ? '/' : ''), directory);
    if (entry.isDirectory()) return swiftSources(path);
    if (!entry.name.endsWith('.swift')) return [];
    return [readFileSync(path, 'utf8').replace(/^\s*\/\/[^\n]*/gm, '')];
  });
}

test('screenshot queries reference identifiers declared in the app', () => {
  const app = swiftSources(new URL('../Sources/TideCurrent/', import.meta.url)).join('\n');
  const screenshots = swiftSources(new URL('../Tests/TideCurrentScreenshots/', import.meta.url)).join('\n');
  const interpolation = /\\\([^)]+\)/g;
  const normalize = id => id.replace(interpolation, '*');
  const windInfo = app.slice(app.indexOf('struct WindForecastInfo:'), app.indexOf('func windCredit('));
  assert.match(windInfo, /\.accessibilityIdentifier\(identifier\)/);
  const declared = new Set([
    ...app.matchAll(/\.accessibilityIdentifier\(\s*"([^"]+)"/g),
    // The map annotation passes its pin and label identifiers into the view builder.
    ...app.matchAll(/landmarkLabel\([^)]*?\bpinID:\s*"([^"]+)"/g),
    ...app.matchAll(/landmarkLabel\([^)]*?\blabelID:\s*"([^"]+)"/g),
    ...app.matchAll(/WindForecastInfo\([^)]*?\bidentifier:\s*"([^"]+)"/g),
  ].map(match => normalize(match[1])));
  const queried = new Set([
    ...screenshots.matchAll(/\b(?:element|labelledElement)\(\s*"([^"]+)"/g),
    ...screenshots.matchAll(/\.matching\(\s*identifier:\s*"([^"]+)"/g),
    ...screenshots.matchAll(/NSPredicate\(\s*format:\s*"identifier == %@[^"]*"\s*,\s*"([^"]+)"/g),
    // XCUI subscripts also accept visible Japanese titles.
    ...[...screenshots.matchAll(/\bapp\.\w+\[\s*"([^"]+)"\s*\]/g)]
      .filter(match => /^[a-z][a-z0-9-]*$/.test(match[1].replace(interpolation, '0'))),
  ].map(match => normalize(match[1])));
  assert.ok(queried.size > 0, 'Expected screenshot identifier queries');

  const families = [...declared].filter(id => id.endsWith('*')).map(id => id.slice(0, -1));
  const missing = [...queried].filter(id => !declared.has(id) &&
    (id.includes('*') || !families.some(prefix => id.startsWith(prefix) && id.length > prefix.length)));
  assert.deepEqual(missing.sort(), [], 'Undeclared screenshot identifiers');
});

test('map symbols remain accessible outside the MapKit view', () => {
  const source = readFileSync(new URL('../Sources/TideCurrent/CurrentMapScreen.swift', import.meta.url), 'utf8');
  const mapLayout = source.split('private struct TokyoBayCurrentMap: View {')[1]?.split('private func landmarkLabel(')[0];
  assert.ok(mapLayout, 'Expected the live map and its projected symbols');
  assert.doesNotMatch(mapLayout, /\.allowsHitTesting\(\s*false\s*\)|\.accessibilityHidden\(\s*true\s*\)/);
  assert.match(mapLayout, /ZStack \{\s*MapReader \{ proxy in\s*map\b/);
});

test('hourly map readings update outside the MapReader content closure', () => {
  const source = readFileSync(new URL('../Sources/TideCurrent/CurrentMapScreen.swift', import.meta.url), 'utf8');
  const code = source.replace(/^\s*\/\/[^\n]*/gm, '');
  // Run #80 exposed 09:00 arrow values at 11:00. Keep the reader responsible for
  // projection only. The SwiftUI sibling takes the current forecast on every update.
  assert.match(code, /MapReader \{ proxy in\s*map[\s\S]*?\n {16}\}\s*if let projection \{\s*mapSymbols\(using: projection\.proxy, size: geometry\.size\)/);
  assert.match(code, /GeometryReader \{ viewport in\s*let day[\s\S]*?let slot = [^\r\n]+, hour\)\s*let prediction = [^\r\n]+\.time == slot/);
  assert.match(source, /mapReading\(prediction, reference: reference,[^\r\n]+\s+timeControls\(hourMarks: hourMarks, reference: reference\)/);
  assert.match(source, /liveMap\(points: prediction\.points, reference: reference\)/);
  assert.match(source, /Text\(title\)[\s\S]*?\.accessibilityElement\(children: \.ignore\)\s*\.accessibilityLabel\(title\)\s*\.accessibilityIdentifier\("map-reference-reading"\)/);
});
