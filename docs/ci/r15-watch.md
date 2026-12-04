# r15 修正後の Mac スクリーンショット

**成功。** r15 の修正を含む最初の main コミット `bac7c0ef9f56b1d4459c7ca657fd76e8747d77d2`（親 be6ad3e、修正元 89a650e）で、iOS screenshots の実行 #87 が完了し、結論は success（所要 9分53秒）。

- 実行: iOS screenshots #87（Actions の一覧表示の番号。数値の実行 ID は一覧ページからは取得できず未確認）
- 先頭コミット: bac7c0e「fix(ui): map footer padding, slack/turn legend by time bar, home slack time wrap, high/low labels, saved-catch highlight (Codex)」、2026-12-04、main
- 確認した index.md（ci-shots、`?r=` 付き再取得）の1行目: `成功 bac7c0ef9f56b1d4459c7ca657fd76e8747d77d2`。表は11画面（ライト・ダーク）を掲載
- 差分に修正内容を確認: 地図の下余白 16→24、潮止まり／転流の凡例、ホームの潮止まり表示の折り返し、満潮・干潮ラベル、保存した釣果の強調表示（CatchLogView）、`ScreenshotTests.swift` の風の出典確認（496–498 行付近）
- 直前の #86（be6ad3e）も success。古い実行・古い index は対象外
- 失敗なし。エラー行の引用は不要
