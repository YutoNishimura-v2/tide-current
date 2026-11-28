import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { join, relative } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

function implicitModelDefaults(source) {
  // Preserve line numbers and keep braces in comments and strings out of the scope stack.
  const code = source.replace(/\/\/[^\n]*|\/\*[\s\S]*?\*\/|"""[\s\S]*?"""|"(?:\\.|[^"\\\r\n])*"/g,
    text => text.replace(/[^\r\n]/g, ' '));
  const tokens = /@(?:SwiftData\.)?Model\b\s+(?:@[\w.]+(?:\([^()\n]*\))?\s+)*(?:(?:final|public|private|fileprivate|internal|package|open|nonisolated)\s+)*class\s+\w+[^{]*\{|\b(?:var|let)\s+(\w+)\s*:\s*[^={};\r\n]+?\s*=\s*\.\s*(?:\w+|`[^`]+`)|[{}]/g;
  const scopes = [];
  const defaults = [];
  for (const { 0: token, 1: property, index } of code.matchAll(tokens)) {
    if (property) {
      if (scopes.at(-1)) {
        const line = code.slice(0, index).split('\n').length;
        defaults.push({ property, line });
      }
    } else if (token === '}') {
      scopes.pop();
    } else {
      scopes.push(token.startsWith('@'));
    }
  }
  return defaults;
}

test('SwiftData model properties qualify member defaults in every Swift target', () => {
  const root = fileURLToPath(new URL('../', import.meta.url));
  const violations = [];
  for (const directory of ['Sources', 'Tests']) {
    for (const file of readdirSync(join(root, directory), { recursive: true, withFileTypes: true })) {
      if (!file.isFile() || !file.name.endsWith('.swift')) continue;
      const path = join(file.parentPath, file.name);
      for (const { property, line } of implicitModelDefaults(readFileSync(path, 'utf8'))) {
        violations.push(relative(root, path).replaceAll('\\', '/') + ':' + line + ' (' + property + ')');
      }
    }
  }
  assert.deepEqual(violations.sort(), [], 'Use a type name before the default member in each listed @Model property');
});

test('SwiftData default check detects multiline defaults and scopes them to model properties', () => {
  const source = [
    '@SwiftData.Model final class Sample {',
    '  var date: Date =',
    '    .now',
    '  var created: Date = Date.now',
    '  var note: String = "}"',
    '  var count: Int = 0',
    '  // var ignored: Date = .now',
    '  func update() {',
    '    let date: Date = .now',
    '  }',
    '  var optional: Date?',
    '  var other: Date = .now',
    '}',
    'struct Plain { var date: Date = .now }',
  ].join('\n');
  assert.deepEqual(implicitModelDefaults(source), [
    { property: 'date', line: 2 },
    { property: 'other', line: 12 },
  ]);
});
