import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

test('SwiftUI view getters with local bindings declare a result builder', () => {
  const source = readFileSync(new URL('../Sources/TideCurrent/TideCurrentApp.swift', import.meta.url), 'utf8');
  const getters = /^[\t ]*((?:@\w+\s+)*)(?:(?:private|fileprivate|internal)\s+)?var (\w+): some View\s*\{\s*let\b/gm;
  const missingBuilders = [...source.matchAll(getters)]
    .filter(([, attributes, name]) => name !== 'body' && !attributes.includes('@ViewBuilder'))
    .map(([, , name]) => name);

  assert.deepEqual(missingBuilders, [], 'Add @ViewBuilder to the listed getters');
});
