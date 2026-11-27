import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

const JAPANESE_CHAR = /[\u3040-\u309F\u30A0-\u30FF\u4E00-\u9FFF々ヶー]/;
const HTML_ENTITIES = {
  '&amp;': '&',
  '&lt;': '<',
  '&gt;': '>',
  '&quot;': '"',
  '&#39;': "'",
  '&nbsp;': ' ',
};

function decodeEntities(text) {
  return text.replace(/&(amp|lt|gt|quot|#39|nbsp);/g, entity => HTML_ENTITIES[entity] ?? entity);
}

function escapeRegex(text) {
  return text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

function buildFormatRegex(literal) {
  const formatToken = /%(?:\d+\$)?[0#+\- ]*\d*(?:\.\d+)?(?:ll|l)?[diuoxXfFeEgGaAcCsSp@]/g;
  if (!formatToken.test(literal)) return null;
  formatToken.lastIndex = 0;
  let pattern = '^';
  let lastIndex = 0;
  let staticLength = 0;
  for (const match of literal.matchAll(formatToken)) {
    const chunk = literal.slice(lastIndex, match.index);
    staticLength += chunk.trim().length;
    pattern += escapeRegex(chunk);
    const spec = match[0];
    if (/[diu]$/.test(spec)) pattern += '(\\d+)';
    else if (/[fFeEgG]$/.test(spec)) pattern += '([\\d.]+)';
    else pattern += '([\\s\\S]+?)';
    lastIndex = match.index + spec.length;
  }
  const tail = literal.slice(lastIndex);
  staticLength += tail.trim().length;
  pattern += `${escapeRegex(tail)}$`;
  return staticLength > 0 ? new RegExp(pattern) : null;
}

function decodeEscape(char) {
  switch (char) {
    case 'n': return '\n';
    case 'r': return '\r';
    case 't': return '\t';
    case '\\': return '\\';
    case '"': return '"';
    case "'": return "'";
    default: return char;
  }
}

export function extractSwiftStringSpecs(swiftSource) {
  const exactStrings = new Set();
  const templateRegexes = [];

  function scan(source, start = 0, end = source.length) {
    let i = start;
    while (i < end) {
      const ch = source[i];
      if (ch === '/' && source[i + 1] === '/') {
        const nl = source.indexOf('\n', i + 2);
        i = nl === -1 ? end : nl + 1;
        continue;
      }
      if (ch === '/' && source[i + 1] === '*') {
        const close = source.indexOf('*/', i + 2);
        i = close === -1 ? end : close + 2;
        continue;
      }
      if (ch !== '"') {
        i += 1;
        continue;
      }
      if (source.slice(i, i + 3) === '"""') {
        const close = source.indexOf('"""', i + 3);
        i = close === -1 ? end : close + 3;
        continue;
      }

      i += 1;
      const parts = [''];
      while (i < end && source[i] !== '"') {
        if (source[i] === '\\') {
          const next = source[i + 1];
          if (next === '(') {
            const exprStart = i + 2;
            let depth = 1;
            let j = exprStart;
            while (j < end && depth > 0) {
              if (source[j] === '"') {
                j += 1;
                while (j < end && source[j] !== '"') {
                  if (source[j] === '\\') j += 2;
                  else j += 1;
                }
                j += 1;
                continue;
              }
              if (source[j] === '(') depth += 1;
              else if (source[j] === ')') depth -= 1;
              j += 1;
            }
            scan(source, exprStart, j - 1);
            parts.push('');
            i = j;
            continue;
          }
          if (next !== undefined) {
            parts[parts.length - 1] += decodeEscape(next);
            i += 2;
            continue;
          }
        }
        parts[parts.length - 1] += source[i];
        i += 1;
      }
      i += 1;

      if (parts.length === 1) {
        const literal = parts[0].replace(/\s+/g, ' ').trim();
        if (literal) exactStrings.add(literal);
        const formatRegex = buildFormatRegex(parts[0].replace(/\s+/g, ' '));
        if (formatRegex) templateRegexes.push(formatRegex);
      } else {
        const normalizedParts = parts.map(part => part.replace(/\s+/g, ' '));
        const staticChars = normalizedParts.join('').trim();
        if (staticChars.length > 0 && normalizedParts.some(part => JAPANESE_CHAR.test(part))) {
          const pattern = `^${normalizedParts.map(escapeRegex).join('([\\s\\S]+?)')}$`;
          templateRegexes.push(new RegExp(pattern));
        }
      }
    }
  }

  scan(swiftSource);
  return { exactStrings, templateRegexes };
}

function collectSwiftFiles(dir) {
  const files = [];
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    const full = join(dir, entry.name);
    if (entry.isDirectory()) files.push(...collectSwiftFiles(full));
    else if (entry.name.endsWith('.swift')) files.push(full);
  }
  return files;
}

export function loadAppStringSpecs(rootDir) {
  const exactStrings = new Set();
  const templateRegexes = [];

  for (const file of collectSwiftFiles(join(rootDir, 'Sources'))) {
    const specs = extractSwiftStringSpecs(readFileSync(file, 'utf8'));
    for (const s of specs.exactStrings) exactStrings.add(s);
    templateRegexes.push(...specs.templateRegexes);
  }

  for (const file of ['tokyo-bay-fishing-spots.json', 'pro-fishing-spots.json']) {
    const groups = JSON.parse(readFileSync(join(rootDir, 'Resources', file), 'utf8'));
    for (const group of groups) {
      if (group.area) exactStrings.add(group.area);
      for (const spot of group.spots ?? []) {
        if (spot.name) exactStrings.add(spot.name);
      }
    }
  }
  const tideSample = JSON.parse(readFileSync(join(rootDir, 'Resources', 'tide-sample-tokyo-bay.json'), 'utf8'));
  if (tideSample.spotName) exactStrings.add(tideSample.spotName);

  return { exactStrings, templateRegexes };
}

export function extractVisibleJapaneseStrings(html) {
  const bodyMatch = html.match(/<body\b[^>]*>([\s\S]*?)<\/body>/i);
  const content = bodyMatch ? bodyMatch[1] : html;
  const cleaned = content
    .replace(/<!--[\s\S]*?-->/g, '\n')
    .replace(/<style\b[^>]*>[\s\S]*?<\/style>/gi, '\n')
    .replace(/<script\b[^>]*>[\s\S]*?<\/script>/gi, '\n');

  const segments = [];
  for (const raw of cleaned.split(/<[^>]+>/)) {
    const text = decodeEntities(raw).replace(/\s+/g, ' ').trim();
    if (text && JAPANESE_CHAR.test(text)) {
      segments.push(text);
    }
  }
  return segments;
}

export function findMissingPreviewStrings(html, specs) {
  const { exactStrings, templateRegexes } = specs;

  function isAllowed(text, seen = new Set()) {
    if (!JAPANESE_CHAR.test(text)) return true;
    if (exactStrings.has(text)) return true;
    if (seen.has(text)) return false;
    const nextSeen = new Set(seen);
    nextSeen.add(text);

    for (const regex of templateRegexes) {
      const match = text.match(regex);
      if (!match) continue;
      const groups = match.slice(1).filter(Boolean);
      if (groups.every(group => group.length < text.length && isAllowed(group, nextSeen))) {
        return true;
      }
    }
    return false;
  }

  return extractVisibleJapaneseStrings(html).filter(segment => !isAllowed(segment));
}
