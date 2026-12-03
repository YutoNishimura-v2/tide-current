import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

const map = readFileSync(new URL('../Sources/TideCurrent/CurrentMapScreen.swift', import.meta.url), 'utf8');
const app = readFileSync(new URL('../Sources/TideCurrent/TideCurrentApp.swift', import.meta.url), 'utf8');
const pins = readFileSync(new URL('../Sources/TideCurrent/DemoBayMap.swift', import.meta.url), 'utf8');

function value(source, pattern) {
  const match = source.match(pattern);
  assert.ok(match, `Missing Swift layout value ${pattern}`);
  return Number(match[1]);
}

function constant(name) {
  return value(map, new RegExp(`let ${name}: CGFloat = (\\d+)`));
}

// Portrait, default Dynamic Type, inline navigation, with the screenshot wind replay.
// iPhone 17 is run #77's destination. iPhone 15 is the README's reproduction size.
const devices = [
  { name: 'iPhone 17', width: 402, height: 874, topSafeArea: 62, bottomSafeArea: 34 },
  { name: 'iPhone 15', width: 393, height: 852, topSafeArea: 59, bottomSafeArea: 34 },
];
const inlineNavigation = 44;
// Conservative default-size line boxes for the SwiftUI text that has no fixed frame.
const headlineLine = 22;
const captionLine = 16;
const caption2Line = 14;
const footnoteLine = 17;

for (const device of devices) {
  test(`${device.name} fits the map, selected tide, slider and wind credit`, (t) => {
    const viewport = device.height - device.topSafeArea - inlineNavigation - device.bottomSafeArea;
    const header = value(map, /private var forecastDatePicker:[\s\S]+?\.frame\(minHeight: (\d+)\)/);
    const track = value(map, /private var track:[\s\S]+?\.frame\(height: (\d+)\)/);
    const tide = headlineLine + value(map, /let time = String\(format: "%02d:00", hour\)\s*return VStack\(alignment: \.leading, spacing: (\d+)\)/)
      + 2 * captionLine;
    const slider = track + captionLine;
    const gap = constant('mapSectionSpacing');
    const wind = Math.max(3 * caption2Line,
      value(app, /Link\(source, destination: batch\.sourceURL\)[\s\S]+?\.frame\(minHeight: (\d+)\)/))
      + 2 * value(map, /windCredit\(for: batch, day: day, foreground: captionColor\)[\s\S]+?\.padding\(\.vertical, (\d+)\)/);
    const mapTop = constant('topPadding') + header + constant('sectionSpacing');
    const row = /HStackLayout\(alignment: \.center, spacing: Self\.mapSectionSpacing\)/.test(map)
      ? Math.max(tide, slider) : tide + gap + slider;
    const mapBudget = viewport - mapTop - gap - row - gap - wind;
    assert.ok(mapBudget > 540,
      `Selected tide, slider and wind credit leave ${mapBudget} pt for the map (requires >540 pt)`);

    const pin = value(pins, /static let size: CGFloat = (\d+)/);
    const clearance = pin + value(map, /let landmarkClearance = CurrentMapPin\.size \+ (\d+)/);
    const panelPadding = [...map.slice(map.indexOf('.overlay(alignment: .topLeading)'), map.indexOf('private var mapWindCredit'))
      .matchAll(/\.padding\((\d+)\)/g)].reduce((sum, [, padding]) => sum + 2 * Number(padding), 0);
    // Wind and source, marker names, and the speed legend including an allowance for wrapping.
    const infoPanel = 6 * captionLine + panelPadding;
    const landmarkMinimum = infoPanel + 2 * clearance
      + value(map, /let landmarkMinimum = infoPanelHeight \+ 2 \* Self\.landmarkClearance \+ (\d+)/);
    const minimum = Math.max(constant('compactMapMinimumHeight'), landmarkMinimum);
    const maximum = constant('mapMaximumHeight');
    const credit = 3 * footnoteLine;
    const bottomPadding = constant('creditBottomPadding');
    const available = mapBudget - gap - credit - bottomPadding;
    const mapHeight = Math.max(minimum, Math.min(maximum, Math.floor(available)));
    const mapBottom = mapTop + mapHeight;
    const rowTop = mapBottom + gap;
    const sliderTop = rowTop + (row - slider) / 2;
    const windBottom = rowTop + row + gap + wind;
    const creditTop = windBottom + gap;
    const contentBottom = creditTop + credit + bottomPadding;
    const contentWidth = device.width - 2 * value(map, /\.padding\(\.horizontal, (\d+)\)\s*\.padding\(\.top, Self\.topPadding\)/);
    const sliderWidth = contentWidth - constant('tideColumnWidth') - gap;
    const trackInset = value(map, /private let inset: CGFloat = (\d+)/);
    t.diagnostic(`viewport=${viewport}, map=${mapHeight}, map bottom=${mapBottom}, slider top=${sliderTop}, wind bottom=${windBottom}, MSIL scroll=${Math.max(0, contentBottom - viewport)} pt`);
    assert.ok(mapHeight > 540);
    assert.ok(rowTop >= mapBottom && sliderTop >= mapBottom);
    // The narrowest gap is from 18h to 23h. Reserve 26 pt per default caption tick.
    assert.ok((sliderWidth - 2 * trackInset) * 5 / 23 >= 26, 'Time tick labels would collide');
    assert.ok(windBottom <= viewport, 'Map controls and the wind credit must fit before scrolling');
    // The existing screenshot flow scrolls once from the side gutter for the MSIL credit.
    assert.ok(contentBottom - viewport <= viewport * (0.94 - 0.72), 'MSIL credit is too far below the viewport');
    assert.ok(bottomPadding >= 12, 'MSIL credit needs the screenshot test’s bottom inset');
  });
}
