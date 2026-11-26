# ベンチマーク到達状況（Round 4）

国内上位の釣り向け潮見表アプリの水準に対し、本アプリが扱うデータ範囲（海しる潮流予測・気象庁推算潮位。アプリ独自の天気予報は実装しない仕様）で以下を達成した。

## 4項目の状態

| 項目 | 状態 | 根拠（`file:line`） |
| --- | --- | --- |
| 1. Countdown | 実装完了（既存イベント抽出を拡張） | 既存: 転流・潮止まり抽出 `Sources/TideDomain/PaidPredictions.swift:79-119`<br>実装: 純粋関数 `nextCurrentCountdown` / `countdownText` `Sources/TideDomain/PaidPredictions.swift:121-170`、画面最上部表示と毎分更新・画面離脱停止 `Sources/TideCurrent/TideCurrentApp.swift:65-66,196-197,303-309,344-358,395-424`、ウィジェット同一関数・同一書式と毎分更新 `Sources/TideDomain/PaidPredictions.swift:237-255`・`Sources/TideWidget/TideWidget.swift:20-31,48-52,96-115` |
| 2. One screen | 実装完了（既存グラフ・時系列を統合） | 既存: 潮位グラフと潮流時系列 `Sources/TideCurrent/TideCurrentApp.swift:955-975`・`Sources/TideDomain/MSILCurrent.swift:90-123`<br>実装: 同一時間軸での潮位曲線（満干潮ラベル・現在時刻マーカー）と毎時ストリップ統合 `Sources/TideCurrent/TideCurrentApp.swift:227-236,528-699`、24時間潮流取得と現在時刻見出しの分離 `Sources/TideCurrent/TideCurrentApp.swift:143-161,460-525,701-725`、`Sources/TideDomain/PaidPredictions.swift:15-25` |
| 3. Hourly strip | 実装完了（既存矢印・出典を活用） | 既存: 流向矢印 `Sources/TideCurrent/TideCurrentApp.swift:1080-1084`、毎時潮位 `Sources/TideDomain/TideTable.swift:26,61-63`、気象庁公式リンク `Sources/TideCurrent/TideCurrentApp.swift:940-953`<br>実装: 毎時列の矢印・流速ノット・潮位並列表示（天気予報なし） `Sources/TideCurrent/TideCurrentApp.swift:587-596,650-694` |
| 4. First run | 実装完了（既存ピッカー・空キーを活用） | 既存: 初期選択キー空文字・ピッカー `Sources/TideCurrent/TideCurrentApp.swift:53,810-860`<br>実装: デフォルト地点への自動フォールバック削除 `Sources/TideCurrent/TideCurrentApp.swift:98-104`・`Sources/TideCurrent/PaidUpdates.swift:38-42`、未保存時は空チャートを出さずピッカーを表示 `Sources/TideCurrent/TideCurrentApp.swift:257-271` |

## 検証と未確認事項

- Node による純粋関数テスト・SwiftUI/Widget ソース検証: `checks/round4.test.mjs` および `checks/paid-features.mjs` にて検証。
- Xcode / iOS 実機・シミュレータでのビルドおよび画面レンダリング・WidgetKit 実機表示は Windows 環境のため未実施（macOS 側の `Tests/TideDomainTests/CurrentCountdownTests.swift` と CI スクリーンショットで確認対象）。
