# 潮見表アプリ 第6回の批評（詳細）

2026年12月2日。前回は [第5回の詳細](real-r5-detail.md)（57/70）。月額 ¥350・年額 ¥3,500 を釣り人が継続して払いたいか・人に勧めたくなるかの独立基準で採点した。左右に並べた比較画像（他社の画像を含む）は公開リポジトリに入れず、ローカルの `C:\ws\app-dev\review\tide-current\` に置いた（`r6-home-sw.png` など5枚）。

## 1. 撮影の結果と収録コミット

- **使用した最新の成功撮影（`iOS screenshots`）**：**成功**。`bfaf7f17ee00148f168596ac391fd2653d935853` に対する `iOS screenshots #25`（<https://github.com/YutoNishimura-v2/tide-current/actions/runs/46741493961>）。
- **画像コミット SHA**：`37a209ad2d2531100f1384d36d22382058eccc03`（第5回と同一）。
- **最新の失敗実行（赤）**：
  - **`2b7d2a6`（`iOS screenshots #30`）**：<https://github.com/YutoNishimura-v2/tide-current/actions/runs/46772593083>（`Status: Failure`、4m 23s）。失敗注記：`Build and capture screens` / `Process completed with exit code 1.`（`iOS simulator build #30` は成功）。
  - **`ff4944b`（`iOS screenshots #31`）**：<https://github.com/YutoNishimura-v2/tide-current/actions/runs/46774941851>（`Status: Failure`、4m 52s）。失敗注記：`Build and capture screens` / `Process completed with exit code 1.`。
  - **`ci-shots` ブランチ先端（`index.md`）の引用**：
    - `失敗 ff4944b193565778db3d8f7c72609dafefd347ff`
    - `- 実行URL: https://github.com/YutoNishimura-v2/tide-current/actions/runs/46774941851`
    - `- 失敗ステップ: Build and capture screens`
    - `## エラー行` → `(該当行なし)`（`01-select-simulator.txt`〜`03-generate-xcode-project.txt` のみ保存、詳細ログは GitHub ログイン必須のため非公開）。
- **結果として**：MSIL 実データ修正・`ci-shots`/クリップ修正（`2b7d2a6`）・ペイウォール/無料風速修正（`ff4944b`）はいずれも `main` に存在するが、**撮影画像はすべて未収録（赤）**。

## 2. 開いた画像

本アプリ：`37a209ad2d2531100f1384d36d22382058eccc03` の比較画像5組（`r6-home-bi.png`・`r6-home-sw.png`・`r6-hourly-sw.png`・`r6-map-bi.png`・`r6-paywall-sw.png`）を目視確認。

競合（日本の App Store）：
- タイドグラフBI（id1431593126）：グラフと天気の表、風レーダー
- 魚スイッチ（id6776638654）：Today、釣れやすさグラフ、週末ベストプラン

## 3. 第5回の指摘6件と「仮のデータ」の再確認

| 第5回順位 | 指摘内容 | 撮影画像上の判定（`37a209ad`） | `main` コード上の状況（`ff4944b`） |
| --- | --- | --- | --- |
| 1 | 撮影CI復旧＋`仮のデータ`解消 | **未解消（赤）** | `ScreenshotDemo.swift` は潮汐・潮流・JMAを実データ化（`isSample: false`）したが、`WeatherKitWindClient.swift` L28-30 が `ScreenshotDemo.enabled` 時に `isSample: true` を返すため `風：仮のデータ` が残る。CIも #26〜#31 連続失敗 |
| 2 | 毎時ストリップ左右端のクリップ修正 | **未収録（赤）** | `TideCurrentApp.swift` L840 で `slotWidth` を `48` → `56`、L992 で `.padding(.horizontal, 2)` 済み |
| 3 | 潮流マップ凡例の下端クリップ修正 | **未収録（赤）** | `CurrentMapScreen.swift` L345-349 で `ViewThatFits` による1行横並び `HStack` を実装済み |
| 4 | 有料プランの訴求改善 | **未収録（赤）** | `Subscriptions.swift` L158 を「風と潮が合う釣れる時間帯を1画面で」、L190-191 を「今日の潮流（1時間ごと）」「30日先の週末釣行を先読み」へ改訂済み |
| 5 | ホーム天気カードに無料現在風速表示 | **未収録（赤）** | `TideCurrentApp.swift` L1135-1137 で無料ホームにも現在風向・風速（`m/s`）を表示し、L1096「1時間ごとの風予報はPro」と対比済み |
| 6 | 潮流詳細・釣果入力の重複ラベル整理 | **未収録（赤）** | `CatchEntryView.swift` L90-104 で `（任意）` を見出しへ集約済み。`TideCurrentApp.swift` L1349-1351 も `09:00 時点` へ短縮済み（サンプル/エラー時のみ） |

**「仮のデータ」の有無**：撮影画像（`37a209ad`）上は `light-home.png`・`light-hourly-wind.png`（`風：仮のデータ`）・`light-map-plus-3h.png` に依然残存。コード上も `WeatherKitWindClient.swift` L28-30 に `isSample: true` が残っている。

## 4. 7軸の採点（10点満点）

※ 最新の緑 `ci-shots` が第5回と同じ `46741493961`（`37a209ad`）のため、実画面評価は第5回から変動なし。

| 軸 | 第5回 | 今回 | 増減 | 根拠 |
| --- | ---: | ---: | ---: | --- |
| 初めの1分 | 9 | **9** | 0 | `37a209ad` の `light-home.png` では無料風速・天気・降水確率が未収録で `仮のデータ` も残る（`ff4944b` コード修正は未撮影） |
| 地点画面 | 9 | **9** | 0 | `light-hourly-wind.png` 左右端の風速切れが撮影上未解消（`slotWidth = 56` は未撮影） |
| メイン画面：潮流マップと毎時ストリップ | 9 | **9** | 0 | `light-map-plus-3h.png` の凡例下端切れと地図風表示が撮影上未収録 |
| 課金導線・ペイウォール | 9 | **9** | 0 | `light-paywall.png` に「潮流の表示例」が残り、無料側 `hourly-free` 導線も未撮影 |
| 2〜7日目の継続利用 | 7 | **7** | 0 | 釣果パターン要約（`CatchLogView.swift`）は `ScreenshotTests` に入ったが CI 失敗で未撮影 |
| ストア提出準備 | 7 | **7** | 0 | #26〜#31 まで6連続失敗で実データ版・クリップ修正版が1枚も撮れていない |
| アクセシビリティ | 7 | **7** | 0 | `37a209ad` の実画面上に左右端・下端の文字切れが残ったまま |
| 合計 | 57/70 | **57/70（8.1/10）** | **0** | 推移 41 → 44 → 47 → 50 → 55 → 57 → **57** |

## 5. 新たに見つかった直せる改善点（6件・お金を払う人への効き目順）

| 順位 | 画面 | ファイルと変更内容 | 確かめ方 |
| --- | --- | --- | --- |
| 1 | 撮影CI全般・毎時風潮流（`hourly-wind`） | `Sources/TideCurrent/WeatherKitWindClient.swift` L28-30 の `ScreenshotDemo.enabled` 分岐で `isSample: true` を返すのをやめ、東京・実測/予報ベースのスナップショットを `isSample: false` で返す。あわせてローカル Xcode で `ScreenshotTests` を実行し #30・#31 が `Build and capture screens` で落ちる原因を修正する | `iOS screenshots` が緑になり、全画面から `仮のデータ` と `風：仮のデータ` が消える |
| 2 | ホーム（`home`） | `Sources/TideCurrent/TideCurrentApp.swift` L641-680 `countdownCard()` 内に、潮位変化＋潮流＋風から算出した「今日の狙い目時間帯（例：次の時合 13:00〜15:30・上げ始め）」を1行ハイライト表示し、魚スイッチ `Today` の「おすすめ時間帯」に対抗する | ホームを開いて3秒で「今日何時に行くべきか」が分かり、Pro（30日先・風連動）の価値が伝わる |
| 3 | ホーム・潮汐グラフ（`TideDayChart`） | `Sources/TideCurrent/TideCurrentApp.swift` L1160-1280 の `TideDayChart` 時間軸に沿って、転流マーク（◆）と主要時間帯の風アイコン・風速を重ね、タイドグラフBI・魚スイッチのように「潮と風と時合」を1つのグラフで読めるようにする | 折りたたみを開かなくても、1日の潮・流れ・風の重なりをグラフ上で視認できる |
| 4 | 釣果記録（`catch-log`） | `Sources/TideCurrent/CatchLogView.swift` L36-41 の無料向け `釣果統計` セクションを「表示例：上げ潮で 6 匹」の1行から、プレビュー2行（よく釣れる潮回り・時間帯）＋「自分の記録で時合を自動分析（Pro）」CTAへ強化する | 釣果を2件以上つけた無料ユーザーが統計・CSVのために年額 ¥3,500 へ進みやすくなる |
| 5 | 有料プラン（`paywall`） | `Sources/TideCurrent/Subscriptions.swift` L157-161 の見出し直下に、Proの3大価値（`1時間ごとの風`・`潮流マップ`・`30日先予測`）をアイコン付き横並び3列の1行カードで配置し、スクロール不要のファーストビューで視覚的に価値を伝える | `light-paywall.png` の文字中心のFormから、魚スイッチ型の一目でわかるPro訴求に近づく |
| 6 | App Store 提出用画像（6.9インチ） | `tools/` 配下に `ci-shots` のライト5枚を `1320×2868`（または `1290×2796`）枠＋上部日本語キャッチコピー＋背景付きで合成するスクリプトを追加する | タイドグラフBI・魚スイッチと並べて遜色のない6.9インチ用ストア画像5枚が生成できる |

## 6. 6.9インチ App Store スクリーンショット完成までにまだ足りないもの

1. **`iOS screenshots` の緑化（最優先）**：`#26`〜`#31` の失敗を止め、`2b7d2a6`（クリップ修正）と `ff4944b`（無料風速・ペイウォール）および `catch-log` を収録した緑の `ci-shots` を得ること。
2. **`WeatherKitWindClient.swift` の `風：仮のデータ` 解消**：`ScreenshotDemo.enabled` 時も `isSample: false` にして、ストア画像に「仮のデータ」が一切写らない状態にすること。
3. **6.9インチ（`1320×2868` / `1290×2796`）端末枠＋上部キャプション合成**：素のシミュレータ画面から、競合2社と同等の上部コピー入りストア画像5枚へ仕上げること。
