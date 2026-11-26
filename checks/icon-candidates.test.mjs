import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

const svgAttributes = {
  svg: ['xmlns', 'width', 'height', 'viewBox'],
  rect: ['width', 'height', 'fill'],
  path: ['d', 'fill', 'fill-rule', 'stroke', 'stroke-width', 'stroke-linecap'],
  text: ['x', 'y', 'fill', 'font-size'],
};

// Parse the flat XML subset used by the hand-drawn icons. The element and
// attribute allowlists exclude image, href, styles, entities, and URL paints.
function parseAttributes(element, source) {
  const attribute = /[ \t\r\n]+([A-Za-z][\w-]*)[ \t\r\n]*=[ \t\r\n]*(?:"([^"<&]*)"|'([^'<&]*)')/y;
  const attributes = new Map();
  let end = 0;
  for (let match; (match = attribute.exec(source));) {
    const [, name, doubleQuoted, singleQuoted] = match;
    assert.ok(svgAttributes[element].includes(name), 'Unexpected attribute: ' + name);
    assert.ok(!attributes.has(name), 'Duplicate attribute: ' + name);
    attributes.set(name, doubleQuoted ?? singleQuoted);
    end = attribute.lastIndex;
  }
  assert.match(source.slice(end), /^[ \t\r\n]*$/, 'Malformed XML attributes');
  for (const name of ['fill', 'stroke']) {
    if (attributes.has(name)) assert.match(attributes.get(name), /^(?:none|#[0-9a-f]{6})$/i);
  }
  return attributes;
}

function parseIcon(source) {
  assert.doesNotMatch(source, /[^\t\n\r\u0020-\uD7FF\uE000-\uFFFD\u{10000}-\u{10FFFF}]/u);
  const root = /^[ \t\r\n]*<svg(?=[ \t\r\n>])([^<>]*)>([\s\S]*)<\/svg[ \t\r\n]*>[ \t\r\n]*$/.exec(source);
  assert.ok(root, 'Expected one SVG root');
  const attributes = parseAttributes('svg', root[1]);
  const children = [];
  let body = root[2].replace(/^[ \t\r\n]+/, '');

  while (body.length > 0) {
    const shape = /^<(rect|path)(?=[ \t\r\n/])([^<>]*)\/>/.exec(body);
    const label = shape ? null : /^<(text)(?=[ \t\r\n>])([^<>]*)>([^<&]*)<\/text[ \t\r\n]*>/.exec(body);
    const child = shape ?? label;
    assert.ok(child, 'Expected a vector shape or a plain text element');
    const [, element, rawAttributes, content] = child;
    children.push({ element, attributes: parseAttributes(element, rawAttributes), content });
    body = body.slice(child[0].length).replace(/^[ \t\r\n]+/, '');
  }
  return { attributes, children };
}

for (const candidate of ['a', 'b', 'c']) {
  test('validates App Store icon candidate ' + candidate.toUpperCase(), () => {
    const file = new URL('../docs/icon/candidates/' + candidate + '.svg', import.meta.url);
    const { attributes, children } = parseIcon(readFileSync(file, 'utf8'));
    assert.equal(attributes.get('xmlns'), 'http://www.w3.org/2000/svg');
    assert.equal(attributes.get('viewBox'), '0 0 1024 1024');
    assert.equal(attributes.get('width'), '1024');
    assert.equal(attributes.get('height'), '1024');

    const background = children[0];
    assert.equal(background?.element, 'rect', 'Expected an opaque square background');
    assert.equal(background.attributes.get('width'), '1024');
    assert.equal(background.attributes.get('height'), '1024');
    assert.match(background.attributes.get('fill'), /^#[0-9a-f]{6}$/i);
    assert.ok(children.some(child => child.element === 'path'), 'Expected a vector mark');
    for (const child of children) {
      if (child.element === 'text') {
        assert.ok([...child.content].length <= 1, 'At most one character per text element');
      }
    }
  });
}
