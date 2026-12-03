# 地図の基準点表示修正後の Mac 撮影結果

**失敗。** 2026-12-04 03:23 JST、`main` の `a9834e4cf24108fc33465fca5f72ec224b5388f0` の結果を確認した。撮影テストは4件中2件成功、2件失敗。ライト・ダークとも、時刻スライダー上端の座標が地図下端より約64.3ポイント上にあり、基準点表示の確認に進む前に停止した。[公開結果](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/ci-shots/index.md?watch=0323) · [実行 #77](https://github.com/YutoNishimura-v2/tide-current/actions/runs/47170236685)

同じ SHA のソースに対象の修正が含まれる。差分で地図シンボルを MapKit ビューと同じ `ZStack` の別要素に移したことを確認し、SHA を指定した生ソースで、撮影テストが `map-reference-reading` の表示を11時と12時に待つ処理と、地図シンボルの配置を確認する回帰テストを確認した。[修正差分](https://github.com/YutoNishimura-v2/tide-current/commit/a9834e4cf24108fc33465fca5f72ec224b5388f0.patch) · [撮影テストの生ソース](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/a9834e4cf24108fc33465fca5f72ec224b5388f0/Tests/TideCurrentScreenshots/ScreenshotTests.swift) · [回帰テストの生ソース](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/a9834e4cf24108fc33465fca5f72ec224b5388f0/checks/screenshot-local-bindings.test.mjs)

## ステップの結果

| ステップ | 結果 |
| --- | --- |
| リポジトリ取得・Node.js 準備 | 成功。後続の撮影ステップまで進行 |
| シミュレーター選択・起動 | 成功 |
| XcodeGen のインストール | 成功 |
| Xcode プロジェクト生成 | 成功 |
| 海しるの再生データ準備 | 成功。31件を検証 |
| ビルドと撮影 | ビルド成功。撮影テストはライト・ダークとも失敗。終了コード65 |
| 画像の書き出しと検証 | `.xcresult` の添付ファイルをライト・ダーク各13件書き出し。完成画像の検証はスキップ |
| 成果物のアップロード | 成功。途中までの画像を含む `Tide-screenshots`（1.08 MB） |
| 完成画像の公開 | スキップ |
| 失敗ログの公開 | 成功。`ci-shots/index.md` に対象 SHA を掲載 |

## 撮影ログのエラー原文

```text
/Users/runner/work/tide-current/tide-current/Tests/TideCurrentScreenshots/ScreenshotTests.swift:562: error: -[TideCurrentScreenshots.ScreenshotTests testDarkScreens] : XCTAssertGreaterThanOrEqual failed: ("660.6666870117188") is less than ("725.0") - Slider must be below the bay map
/Users/runner/work/tide-current/tide-current/Tests/TideCurrentScreenshots/ScreenshotTests.swift:562: error: -[TideCurrentScreenshots.ScreenshotTests testLightScreens] : XCTAssertGreaterThanOrEqual failed: ("660.6666870117188") is less than ("725.0") - Slider must be below the bay map
```

出典は公開インデックスに収録された `04-build-and-capture.log`。
