# 地図の配置修正後の Mac スクリーンショット CI

**失敗。** `main` の `ad9feeb7931ca1b3f947f0a9af6b0bb1ace56859` を使った Mac 実行 #80 で、ダーク・ライト両方のテストが11:00の地図の基準点の読み値を検出できなかった。4件中2件が成功、2件が失敗し、終了コードは65だった。実行時間は8分44秒。 [GitHub Actions](https://github.com/YutoNishimura-v2/tide-current/actions/runs/47221082781) · [公開ログ](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/ci-shots/index.md?r=202612032302)

同じ完全 SHA の `CurrentMapScreen.swift` を取得し、修正を確認した。`BayMapLayout` に画面内の利用可能な高さを渡し、ヘッダー・操作部・出典の高さを引いて地図の高さを決め、地図の直後に時刻操作部を配置する。 [SHA 固定のソース](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/ad9feeb7931ca1b3f947f0a9af6b0bb1ace56859/Sources/TideCurrent/CurrentMapScreen.swift?r=202612032302) · [コミット差分](https://github.com/YutoNishimura-v2/tide-current/commit/ad9feeb)

## ステップ結果

| ステップ | 結果 |
| --- | --- |
| ソース取得 | 成功。後続のステップが実行された。 |
| Node.js セットアップ | 成功。後続のステップが実行された。 |
| iPhone シミュレータの選択・起動 | 成功。07:48:10 JST に終了。 |
| XcodeGen のインストール | 成功。07:48:43 JST に終了。 |
| Xcode プロジェクトの生成 | 成功。07:48:44 JST に終了。 |
| 海しるの記録データの準備 | 成功。31件を検証。 |
| ビルドと撮影 | ビルド成功。撮影テストは4件中2件が失敗。 |
| 書き出しと検証 | 失敗時の添付書き出しは成功。ダーク・ライト各27件。通常のスクリーンショット検証はスキップ。 |
| 成果物アップロード | 成功。診断用の `Tide-screenshots`（2.87 MB）を確認。 |
| スクリーンショットの公開 | スキップ。 |
| 失敗ログの公開 | 成功。`ci-shots` で対象 SHA の結果を確認。 |

[書き出しログ](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/ci-shots/05-export-and-validate.txt?r=202612032302) · [撮影ログ](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/ci-shots/04-build-and-capture.txt?r=202612032302)

## 撮影ログのエラー原文

```text
/Users/runner/work/tide-current/tide-current/Tests/TideCurrentScreenshots/ScreenshotTests.swift:668: error: -[TideCurrentScreenshots.ScreenshotTests testDarkScreens] : failed - 11:00 map reference reading missing: "map-reference-reading" Any on screen '潮汐・潮流'
/Users/runner/work/tide-current/tide-current/Tests/TideCurrentScreenshots/ScreenshotTests.swift:668: error: -[TideCurrentScreenshots.ScreenshotTests testLightScreens] : failed - 11:00 map reference reading missing: "map-reference-reading" Any on screen '潮汐・潮流'
```

2026年12月4日 07:30 JST に監視を開始し、08:02 JST に対象結果を確認した。07:30、07:31、07:34、07:39、07:43、07:49、07:55、07:57、07:59 JST に取得した結果は、監視対象外の `b4327e3448d6e0d0990622aabe74bb5a31e08e60` だった。
