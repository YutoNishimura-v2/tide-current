# r13 修正後の Mac スクリーンショット

**失敗。** main の `2011f4b9d477c523a7865f1166c73b1c85d90595` で撮影テストを4件実行し、2件成功、2件失敗。ライト・ダークとも地図を開いて時刻を進めた後、基準点表示 `map-reference-reading` を取得できなかった。[実行記録](https://github.com/YutoNishimura-v2/tide-current/actions/runs/47131872839)

この SHA のソースに両方の修正を確認した。地図は基準点名と流向を渡し、時間スライダーの直上に選択時刻の釣り場の潮位を表示する。続くホーム・時間別・天気・釣果の修正はこのコミット自体で入り、ホームの次の潮止まり表示と釣果の「cm で入力、または候補を選択」も確認した。[地図](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/2011f4b9d477c523a7865f1166c73b1c85d90595/Sources/TideCurrent/CurrentMapScreen.swift)・[ホーム](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/2011f4b9d477c523a7865f1166c73b1c85d90595/Sources/TideCurrent/TideCurrentApp.swift)・[釣果](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/2011f4b9d477c523a7865f1166c73b1c85d90595/Sources/TideCurrent/CatchEntryView.swift)・[修正差分](https://github.com/YutoNishimura-v2/tide-current/commit/2011f4b9d477c523a7865f1166c73b1c85d90595)

| 工程 | 結果 |
|---|---|
| チェックアウト・Node.js 準備 | 通過。後続工程が開始 |
| 01 シミュレーター起動 | 成功 |
| 02 XcodeGen 導入 | 成功 |
| 03 Xcode プロジェクト生成 | 成功 |
| 03b MSIL テストデータ準備 | 成功。31件を検証 |
| 04 ビルド・撮影 | 撮影テストで失敗 |
| 05 書き出し・検証 | 添付書き出しは完了。ライト・ダーク各21件。画像一式の検証は撮影失敗のためスキップ |
| 成果物アップロード | 部分画像が対象。公開ステップログからは成否未確認 |
| 結果公開 | 成功画像の公開はスキップ。失敗ログは ci-shots に掲載済み |

**撮影ログのエラー原文**（ログが示した位置は両方とも `<unknown>:0`）。[ci-shots の工程ログ](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/ci-shots/04-build-and-capture.txt)

```text
<unknown>:0: error: -[TideCurrentScreenshots.ScreenshotTests testDarkScreens] : Failed to get matching snapshot: No matches found for first query match sequence: `Descendants matching type Any` -> `Elements matching predicate '"map-reference-reading" IN identifiers'`, given input App element pid: 10451
<unknown>:0: error: -[TideCurrentScreenshots.ScreenshotTests testLightScreens] : Failed to get matching snapshot: No matches found for first query match sequence: `Descendants matching type Any` -> `Elements matching predicate '"map-reference-reading" IN identifiers'`, given input App element pid: 12679
```
