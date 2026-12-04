import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';

const map = readFileSync(new URL('../Sources/TideCurrent/CurrentMapScreen.swift', import.meta.url), 'utf8');
const pins = readFileSync(new URL('../Sources/TideCurrent/DemoBayMap.swift', import.meta.url), 'utf8');
const app = readFileSync(new URL('../Sources/TideCurrent/TideCurrentApp.swift', import.meta.url), 'utf8');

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
const footnoteLine = 17;

for (const device of devices) {
  test(`${device.name} fits the map and the full selected-time controls row`, (t) => {
    const viewport = device.height - device.topSafeArea - inlineNavigation - device.bottomSafeArea;
    const header = value(map, /private var forecastDatePicker:[\s\S]+?\.frame\(minHeight: (\d+)\)/);
    const track = value(map, /private var track:[\s\S]+?\.frame\(height: (\d+)\)/);
    const readingGap = value(map, /let time = String\(format: "%02d:00", hour\)\s*return VStack\(alignment: \.leading, spacing: (\d+)\)/);
    // Allow three lines for spot tide and two for the reference name and current.
    const readings = headlineLine + 3 * captionLine + 2 * captionLine + 2 * readingGap;
    const slider = track + captionLine;
    const legendGap = value(map, /VStack\(alignment: \.leading, spacing: (\d+)\) \{\s*adjustableTrack/);
    const sliderAndLegend = slider + legendGap + captionLine;
    const gap = constant('mapSectionSpacing');
    const wind = value(app, /Label\("\\\(batch\.sourceName\)の予報情報"[^\n]+\)\s*\.frame\(minHeight: (\d+)\)/);
    const mapTop = constant('topPadding') + header + constant('sectionSpacing');
    const row = /HStackLayout\(alignment: \.center, spacing: Self\.mapSectionSpacing\)/.test(map)
      ? Math.max(readings, sliderAndLegend) : readings + gap + sliderAndLegend;
    const pin = value(pins, /static let size: CGFloat = (\d+)/);
    const clearance = pin + value(map, /let landmarkClearance = CurrentMapPin\.size \+ (\d+)/);
    const panelPadding = [...map.slice(map.indexOf('.overlay(alignment: .topLeading)'), map.indexOf('private var mapWindCredit'))
      .matchAll(/\.padding\((\d+)\)/g)].reduce((sum, [, padding]) => sum + 2 * Number(padding), 0);
    // Wind and source, marker names, and the speed legend including an allowance for wrapping.
    const infoPanel = 6 * captionLine + panelPadding;
    const landmarkMinimum = infoPanel + 2 * clearance
      + value(map, /let landmarkMinimum = infoPanelHeight \+ 2 \* Self\.landmarkClearance \+ (\d+)/);
    assert.equal(constant('mapMinimumHeight'), 540);
    const minimum = Math.max(constant('mapMinimumHeight'), landmarkMinimum);
    const credit = 3 * footnoteLine;
    const bottomPadding = constant('creditBottomPadding');
    const available = viewport - mapTop - 2 * gap - row - wind - credit - bottomPadding;
    const mapHeight = Math.max(minimum, available);
    const mapBottom = mapTop + mapHeight;
    const rowTop = mapBottom + gap;
    const sliderTop = rowTop + (row - sliderAndLegend) / 2;
    const rowBottom = rowTop + row;
    const footerTop = rowBottom + gap;
    const contentBottom = footerTop + wind + credit + bottomPadding;
    const contentWidth = device.width - 2 * value(map, /\.padding\(\.horizontal, (\d+)\)\s*\.padding\(\.top, Self\.topPadding\)/);
    const sliderWidth = contentWidth - constant('tideColumnWidth') - gap;
    const trackInset = value(map, /private let inset: CGFloat = (\d+)/);
    t.diagnostic(`viewport=${viewport}, map=${mapHeight}, map bottom=${mapBottom}, slider top=${sliderTop}, controls bottom=${rowBottom}, footer scroll=${Math.max(0, contentBottom - viewport)} pt`);
    assert.ok(mapHeight >= 540);
    assert.ok(rowTop >= mapBottom && sliderTop >= mapBottom);
    // The narrowest gap is from 18h to 23h. Reserve 26 pt per default caption tick.
    assert.ok((sliderWidth - 2 * trackInset) * 5 / 23 >= 26, 'Time tick labels would collide');
    assert.ok(rowBottom <= viewport, 'The complete map controls must fit before scrolling');
    // The existing screenshot flow scrolls once from the side gutter for the MSIL credit.
    assert.ok(contentBottom - viewport <= viewport * (0.94 - 0.72), 'MSIL credit is too far below the viewport');
    assert.ok(bottomPadding >= 12, 'MSIL credit needs the screenshot test’s bottom inset');
  });
}

test('run 47203119323 legacy layout in window coordinates (calibrated to XCTest frames)', (t) => {
  const { topSafeArea, height, bottomSafeArea } = devices[0];
  const origin = topSafeArea + inlineNavigation;
  // b4327e3 CurrentMapScreen.swift:376–408: 44 is a floor for the compact date
  // picker. Its enclosing date/playback row may size above that intrinsic floor.
  const headerFloor = value(map, /private var forecastDatePicker:[\s\S]+?\.frame\(minHeight: (\d+)\)/);
  const modeledMapTop = origin + constant('topPadding') + headerFloor + constant('sectionSpacing');
  const gap = constant('mapSectionSpacing');
  const legacyMinimum = 542;
  const legacyMaximum = 560;
  // The old budget included credits. Even before subtracting their padding and
  // gaps, the estimated available height is below the map's old minimum.
  const available = height - bottomSafeArea - modeledMapTop - 60 - 52 - 3 * footnoteLine;
  const legacyHeight = Math.max(legacyMinimum, Math.min(legacyMaximum, Math.floor(available)));
  const logicalBottom = modeledMapTop + legacyHeight;
  // XCTest exposed two edges, not individual header frames. The common 10 pt
  // residual at the controls is unallocated. The remaining discrepancy is
  // specific to comparing the native Map's accessibility edge with the slider.
  const controlsResidual = 10;
  const sliderTop = logicalBottom + controlsResidual + gap;
  assert.equal(sliderTop, 714);
  for (const [appearance, nativeMapResidual, observedBottom] of [
    ['light', 13, 723],
    ['dark', 18, 728],
  ]) {
    const mapBottom = logicalBottom + controlsResidual + nativeMapResidual;
    t.diagnostic(`${appearance}: map bottom=${mapBottom}, slider top=${sliderTop} pt`);
    assert.ok(Math.abs(mapBottom - observedBottom) <= 2);
    assert.ok(sliderTop < mapBottom);
  }
});

test('map credits leave a scrollable gutter after the last line', () => {
  assert.ok(constant('creditBottomPadding') >= 40);
  assert.match(map, /ScrollView \{[\s\S]+?\.padding\(\.bottom, Self\.creditBottomPadding\)\s*\}\s*\.background/);
  const footer = map.slice(map.indexOf('private var mapFooter'), map.indexOf('private var mapWindCredit'));
  assert.match(footer, /MSILPredictionCredit[\s\S]+?\.fixedSize\(horizontal: false, vertical: true\)/);
});

test('slider legend shares the time marks and each consecutive slack period draws one stroke', () => {
  const slider = map.slice(map.indexOf('private struct CurrentHourSlider'), map.indexOf('struct CurrentMapPreview'));
  assert.match(slider, /adjustableTrack\s+if !marks\.isEmpty \{ timeBarLegend \}/);
  assert.match(slider, /Text\("潮止まり"\) \} icon: \{ MapTimeSymbol\.slack\.icon \}/);
  assert.match(slider, /Text\("転流"\) \} icon: \{ MapTimeSymbol\.turn\.icon \}/);
  assert.match(slider, /guard !slackHours\.contains\(start - 1\) else \{ return nil \}[\s\S]+?while slackHours\.contains\(end \+ 1\)/);
  assert.match(slider, /ForEach\(slackRuns,[\s\S]+?Capsule\(\)[\s\S]+?ForEach\(marks\.filter\(\\\.isTurn\)\)[\s\S]+?MapTimeSymbol\.turn\.icon/);
});

test('home slack time has its own line and a nonbreaking space before the time', () => {
  const current = app.slice(app.indexOf('private struct HomeCurrentLine'), app.indexOf('private struct FishingSpotSections'));
  assert.match(current, /String\(format: "次の潮止まり %02d:%02d", hour, minute\)/);
  assert.match(current, /VStack\(alignment: \.leading,[^\n]+\{\s*Text\(reading\)\s*if let slack \{\s*Text\(slack\.replacingOccurrences\(of: " ", with: "\\u\{00A0\}"\)\)/);
});

test('visible tide event labels include the event kind in measured bands outside the plot', () => {
  const chart = app.slice(app.indexOf('private struct TideDayChart'), app.indexOf('private struct CurrentSection'));
  assert.match(chart, /TideChartLabelBand\([\s\S]+?Text\("現在"\)[\s\S]+?eventLabels\(highs\)[\s\S]+?tidePlot\(events:[^\n]+\s*if !lows\.isEmpty \{\s*TideChartLabelBand\([\s\S]+?eventLabels\(lows\)/);
  assert.match(chart, /private func eventLabels[\s\S]+?let kind = event\.kind == \.high \? "満潮" : "干潮"\s*Text\("\\\(kind\) \\\(clock\(event\.minute\)\) \\\(Int\(event\.heightCm\.rounded\(\)\)\)cm"\)/);
  assert.match(chart, /let sizes = subviews\.map \{ \$0\.sizeThatFits[\s\S]+?TideChartLabelPlacement\.frames\(minutes: minutes, sizes: sizes, width: width\)/);
});

test('the Swift layout gives the map the height remaining after measuring the other rows', () => {
  assert.match(map, /GeometryReader \{ viewport in[\s\S]+?ScrollView \{[\s\S]+?BayMapLayout\(\s*availableHeight: viewport\.size\.height - Self\.topPadding - Self\.creditBottomPadding,\s*minimumMapHeight: max\(Self\.mapMinimumHeight, landmarkMinimum\)/);
  assert.match(map, /private let mapIndex = 1/);
  assert.match(map, /\{\s*header\s*mapReading\([^\n]+\)\s*timeControls\(hourMarks: hourMarks, reference: reference\)\s*mapFooter\s*\}/);
  assert.match(map, /index == mapIndex \? 0 : subviews\[index\]\.sizeThatFits\(intrinsic\)\.height/);
  assert.match(map, /let intrinsic = ProposedViewSize\(width: width, height: nil\)/);
  assert.match(map, /let remaining = availableHeight - heights\.reduce\(0, \+\) - gaps\s*heights\[mapIndex\] = max\(minimumMapHeight, remaining\)/);
  assert.match(map, /func sizeThatFits\([\s\S]+?let heights = rowHeights\(width: width, subviews: subviews\)\s*return CGSize\(width: width, height: heights\.reduce\(0, \+\) \+ CGFloat\(heights\.count - 1\) \* spacing\)/);
  assert.match(map, /func placeSubviews\([\s\S]+?let heights = rowHeights\(width: bounds\.width, subviews: subviews\)[\s\S]+?proposal: ProposedViewSize\(width: bounds\.width, height: height\)\)\s*y \+= height \+ spacing/);
  const liveMap = map.slice(map.indexOf('private func mapReading'), map.indexOf('private var mapWindCredit'));
  assert.doesNotMatch(liveMap, /\.frame\(height:/);
  assert.match(map, /\.clipped\(\)\s*\.accessibilityElement\(children: \.contain\)\s*\.contentShape\(\.accessibility, Rectangle\(\)\)\s*\.accessibilityIdentifier\("current-map-view"\)/);

  const gap = constant('mapSectionSpacing');
  const minimum = constant('mapMinimumHeight');
  const header = 60;
  const wind = 52;
  const credit = 51;
  const normalControls = 106;
  const exactFit = minimum + header + normalControls + wind + credit + 3 * gap;
  for (const { viewport, controls, expectedMap, expectedScroll } of [
    { viewport: exactFit, controls: normalControls, expectedMap: minimum, expectedScroll: 0 },
    { viewport: exactFit + 100, controls: normalControls, expectedMap: minimum + 100, expectedScroll: 0 },
    { viewport: exactFit + 100, controls: normalControls + 70, expectedMap: minimum + 30, expectedScroll: 0 },
    { viewport: exactFit - 1, controls: normalControls, expectedMap: minimum, expectedScroll: 1 },
    { viewport: exactFit - 120, controls: normalControls + 70, expectedMap: minimum, expectedScroll: 190 },
  ]) {
    const reserved = header + controls + wind + credit + 3 * gap;
    const mapHeight = Math.max(minimum, viewport - reserved);
    const mapBottom = header + gap + mapHeight;
    const sliderTop = mapBottom + gap;
    assert.equal(mapHeight, expectedMap);
    assert.equal(reserved + mapHeight - viewport, expectedScroll);
    assert.ok(sliderTop >= mapBottom);
  }
});
