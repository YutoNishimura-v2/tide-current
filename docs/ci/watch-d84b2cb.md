# Mac スクリーンショット CI の結果

2026-12-03 12:39 UTC、修正後の最初の実行（`main` の `f474b40416e8d27fad40cc8449ffac00548f76ae`、iOS screenshots #72）は成功。公開インデックスは同じ SHA に対して `成功` と表示し、ライト・ダーク各10枚の画像にリンクしている。GitHub Actions のジョブ結果も成功（21分31秒）。[公開インデックス](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/ci-shots/index.md) · [GitHub Actions のジョブ結果](https://github.com/YutoNishimura-v2/tide-current/commit/f474b40416e8d27fad40cc8449ffac00548f76ae/checks)

公開コミットの差分には取り込み元 `d84b2cb68e4796a0cefeb504163b3724ed70ef87` が記載されている。`ScreenshotTests.swift` の489・490・496行で、予報カードの表示範囲を `forecastViewport` に改名し、宣言と2か所の参照を更新している。SHA を指定して取得したソースはツールの出力上限で該当箇所の手前までだったため、この3行は同じ SHA の公開差分で照合した。[ソース](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/f474b40416e8d27fad40cc8449ffac00548f76ae/Tests/TideCurrentScreenshots/ScreenshotTests.swift) · [公開差分](https://github.com/YutoNishimura-v2/tide-current/commit/f474b40416e8d27fad40cc8449ffac00548f76ae.patch)

成功時のインデックスはステップ別ログを掲載しない。ワークフローの実行条件と公開結果から、チェックアウト・Node.js のセットアップ、シミュレータ起動、XcodeGen の導入とプロジェクト生成、MSIL フィクスチャ準備、ビルドと撮影、PNG の書き出しと検証、`ci-shots` への公開まで成功したと判断した。`Tide-screenshots` のアップロード結果はインデックスから確認できない。失敗ログの公開は成功時には実行されない。[ワークフロー](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/f474b40416e8d27fad40cc8449ffac00548f76ae/.github/workflows/screenshots.yml)
