import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { join, relative } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

function swiftCode(source) {
  const code = source.split('');
  const stringOpening = /#*(?:"""|")/y;

  function mask(start, end) {
    for (let index = start; index < end; index++) {
      if (code[index] !== '\n' && code[index] !== '\r') code[index] = ' ';
    }
  }

  function skipBlockComment(index) {
    let depth = 1;
    index += 2;
    while (index < source.length && depth > 0) {
      if (source.startsWith('/*', index)) {
        depth++;
        index += 2;
      } else if (source.startsWith('*/', index)) {
        depth--;
        index += 2;
      } else {
        index++;
      }
    }
    return index;
  }

  function scanString(start, opening) {
    const quotes = opening.endsWith('"""') ? '"""' : '"';
    const hashes = opening.slice(0, -quotes.length);
    const closing = quotes + hashes;
    const escape = '\\' + hashes;
    let segment = start;
    let index = start + opening.length;

    while (index < source.length && !source.startsWith(closing, index)) {
      if (!source.startsWith(escape, index)) {
        index++;
        continue;
      }
      index += escape.length;
      if (source[index] === '(') {
        // Interpolation contains Swift code, including any nested string literals.
        mask(segment, index);
        index = scanCode(index + 1, 1);
        segment = index;
      } else {
        index = Math.min(index + 1, source.length);
      }
    }
    const end = Math.min(index + closing.length, source.length);
    mask(segment, end);
    code[start] = '"'; // Keep the literal from acting like whitespace between tokens.
    return end;
  }

  function scanCode(index, interpolationDepth = 0) {
    while (index < source.length) {
      if (source.startsWith('//', index)) {
        const start = index;
        while (index < source.length && source[index] !== '\r' && source[index] !== '\n') index++;
        mask(start, index);
        continue;
      }
      if (source.startsWith('/*', index)) {
        const end = skipBlockComment(index);
        mask(index, end);
        index = end;
        continue;
      }
      if (source[index] === '"' || source[index] === '#') {
        stringOpening.lastIndex = index;
        const opening = stringOpening.exec(source);
        if (opening) {
          index = scanString(index, opening[0]);
          continue;
        }
      }
      if (interpolationDepth > 0) {
        if (source[index] === '(') interpolationDepth++;
        if (source[index] === ')') {
          interpolationDepth--;
          if (interpolationDepth === 0) return index + 1;
        }
      }
      index++;
    }
    return index;
  }

  scanCode(0);
  return code.join('');
}

function implicitFormatStyles(source) {
  const code = swiftCode(source);
  const calls = /\.\s*formatted\s*\(\s*\.\s*init\s*\(/g;
  let line = 1;
  let previousIndex = 0;
  return Array.from(code.matchAll(calls), ({ index }) => {
    line += code.slice(previousIndex, index).split(/\r\n|\n|\r/).length - 1;
    previousIndex = index;
    return line;
  });
}

test('Swift formatted calls name the format style when using an initializer', () => {
  const root = fileURLToPath(new URL('../', import.meta.url));
  const violations = [];
  for (const directory of ['Sources', 'Tests']) {
    for (const file of readdirSync(join(root, directory), { recursive: true, withFileTypes: true })) {
      if (!file.isFile() || !file.name.endsWith('.swift')) continue;
      const path = join(file.parentPath, file.name);
      for (const line of implicitFormatStyles(readFileSync(path, 'utf8'))) {
        violations.push(relative(root, path).replaceAll('\\', '/') + ':' + line);
      }
    }
  }
  assert.deepEqual(violations.sort(), [], 'Name the format style explicitly at the listed calls');
});

test('format style check detects multiline calls and skips comments and string text', () => {
  const source = [
    'let time = date.formatted(.init(date: .omitted, time: .shortened))',
    'let explicit = date.formatted(Date.FormatStyle(date: .omitted, time: .shortened))',
    'let shorthand = date.formatted(.dateTime)',
    '// date.formatted(.init())',
    '/* /* nested comment */ date.formatted(.init()) */',
    'let string = "escaped \\" .formatted(.init())"',
    'let multiline = """',
    '  .formatted(.init())',
    '  """',
    'let raw = ##"internal " and "# .formatted(.init())"##',
    'date',
    '  .formatted(',
    '    /* comment */ .init(',
    '      date: .omitted, time: .shortened))',
    'let nested = "\\(String(describing: ".formatted(.init())"))"',
    'let interpolation = #"Time: \\#(date.formatted(.init()))"#',
  ].join('\n');

  assert.deepEqual(implicitFormatStyles(source), [1, 12, 16]);
});
