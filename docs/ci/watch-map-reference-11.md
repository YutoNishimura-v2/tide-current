# 11:00 地図の基準点修正後の Mac スクリーンショット CI

**結果: 修正を含む実行はまだ現れていない（判定保留）。**

- 最後に見た結果: `ab6c4836ec340317f0e083428a35f8e9a8d1c49c`（実行 #47226745570、失敗、ログ時刻 2026-12-03 23:22〜23:37 UTC）。
- この SHA のソース（`Sources/TideCurrent/CurrentMapScreen.swift`、キャッシュ回避付き）は修正を含まない。`body` の先頭で `current` / `prediction` / `hasMap` を `GeometryReader` の外で計算している旧い形のままで、`updateProjection` を使う新しい `TokyoBayCurrentMap` もない。ad9feeb 系の旧い結果として扱う。
- 確認時刻（JST、`?r=` 付き）: 2026-12-04 09:00 頃、09:14 頃。いずれも同じ SHA。

- 09:16 頃: GitHub の `main` の `CurrentMapScreen.swift` は、修正の一部（`GeometryReader` 内での値計算）を含む形になっていた。ただし `ci-shots` の最新はまだ ab6c483 のままで、修正後の実行結果は未着。

## 参考: ab6c483 の失敗（修正前のため対象外）

失敗ステップは「ビルドと撮影」。

```text
Tests/TideCurrentScreenshots/ScreenshotTests.swift:668: error: -[TideCurrentScreenshots.ScreenshotTests testDarkScreens] : failed - 11:00 map reference reading missing: "map-reference-reading" Any on screen '潮汐・潮流'
Tests/TideCurrentScreenshots/ScreenshotTests.swift:668: error: -[TideCurrentScreenshots.ScreenshotTests testLightScreens] : failed - 11:00 map reference reading missing: "map-reference-reading" Any on screen '潮汐・潮流'
```

## 次の手

修正（ローカル 065ef09、`updateProjection` を含む）が GitHub の main に載り、`ci-shots/index.md` に新しい SHA が出たら、ソースに `updateProjection` があることを確認してから結果を判定する。
