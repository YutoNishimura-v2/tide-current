import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import test from 'node:test';

test('TideDomain Swift files using CG geometry explicitly import CoreGraphics', () => {
  const directory = fileURLToPath(new URL('../Sources/TideDomain/', import.meta.url));
  const geometry = /\b(?:CGRect|CGPoint|CGSize)\b/;
  const coreGraphicsImport = /^[ \t]*import[ \t]+CoreGraphics[ \t]*;?[ \t]*\r?$/m;
  const missingImports = [];

  for (const entry of readdirSync(directory, { recursive: true, withFileTypes: true })) {
    if (!entry.isFile() || !entry.name.endsWith('.swift')) continue;
    const path = join(entry.parentPath, entry.name);
    const source = readFileSync(path, 'utf8').replace(/\/\*[\s\S]*?\*\/|\/\/[^\r\n]*/g, ' ');
    if (geometry.test(source) && !coreGraphicsImport.test(source)) missingImports.push(path);
  }

  assert.deepEqual(missingImports, [], 'Add import CoreGraphics to the Swift files listed below');
});
