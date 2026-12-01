# 潮見表アプリ 第4回の批評（詳細）

2026年12月2日。前回は [第3回の詳細](real-r3-detail.md)（50/70）。左右に並べた比較画像（他社の画像を含む）は公開リポジトリに入れず、ローカルの `C:\ws\app-dev\review\tide-current\` に置いた（`r4-home-sw.png` など5枚）。

## 1. 撮影の結果と収録コミット

- **使用した撮影実行（iOS screenshots）**：**成功**。`6f830d7ecd253a06f5a3bb5c7d89ddd5275123b4` の実行 <https://github.com/YutoNishimura-v2/tide-current/actions/runs/46731514189>（`iOS simulator build` <https://github.com/YutoNishimura-v2/tide-current/actions/runs/46731514221> も成功）。
- **`ci-shots` ブランチ先端**：`8636dabe41ba04cb772d7f52b870fba24eee2b5e`（<https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/ci-shots/index.md> にライト・ダーク各6枚、計12枚）。
- **今回の修正3件の収録状況**：
  1. 有料プランの風訴求・枠修正（GitHub `52f4082` / 作業 `95b1098`）：**収録済み**
  2. ホーム天気カード・Pro毎時風の撮影追加（GitHub `6f830d7` / 作業 `fb66aa0`）：**収録済み**
  3. 地図拡大・潮流行の日付整理・釣果潮位（作業 `b16d0cb`）：**この撮影には未収録**（GitHub 未反映のため、撮影上の地図・潮流詳細・釣果入力は第3回と同じ見た目）

## 2. 開いた画像

本アプリ：`8636dabe41ba04cb772d7f52b870fba24eee2b5e` のライト6枚・ダーク（ホーム・有料プラン）を目視確認。
- <https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/8636dabe41ba04cb772d7f52b870fba24eee2b5e/light-home.png>
- <https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/8636dabe41ba04cb772d7f52b870fba24eee2b5e/light-hourly-wind.png>
- <https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/8636dabe41ba04cb772d7f52b870fba24eee2b5e/light-current-detail.png>
- <https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/8636dabe41ba04cb772d7f52b870fba24eee2b5e/light-map-plus-3h.png>
- <https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/8636dabe41ba04cb772d7f52b870fba24eee2b5e/light-catch-entry.png>
- <https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/8636dabe41ba04cb772d7f52b870fba24eee2b5e/light-paywall.png>

競合（日本の App Store、iTunes Lookup で 12/02 に再確認）：
- タイドグラフBI（id1431593126、版 2.1.19、評価 4.65 / 55,590件）：3枚目 グラフと天気の表、7枚目 風レーダー
- 魚スイッチ（id6776638654、版 1.7.9、評価 4.40 / 639件）：1枚目 Today、3枚目 釣れやすさグラフ、5枚目 週末ベストプラン

## 3. 第3回の指摘7件の再確認

| 第3回順位 | 指摘内容 | 今回の判定（`6f830d7` 撮影） | 根拠 |
| --- | --- | --- | --- |
| 1 | 有料プラン見出し・一覧に「風」 | **直った** | `light-paywall.png` に見出し「釣り場の風と潮流を、1時間ごとに同じ帯で」と一覧1行目「釣り場ごとの1時間ごとの風（Apple Weather）」が出る |
| 2 | 有料プランの枠割れ・重複行・ボタン固定 | **直った** | `light-paywall.png`・`dark-paywall.png` で料金枠が1枚につながり、「契約期間」重複行が消え、購入ボタンが下端に固定された |
| 3 | ホーム天気カードに波・天気を大きく出す | **直った** | `light-home.png`・`dark-home.png` で「波 ０．５メートル」が太字で大きく表示され、下に天気と風が出る |
| 4 | Pro毎時の風の撮影 `hourly-wind` 追加 | **直った** | `light-hourly-wind.png` で1時間ごとの風速（m/s）・風向矢印・Apple Weather 表記が撮影された |
| 5 | 潮流マップ拡大・凡例重ね・ピンずらし | **撮影上は未反映** | 作業 `b16d0cb` でコード修正済みだが、`6f830d7` 撮影では地図が画面下43%のまま |
| 6 | 潮流詳細の日付くり返し・0.00kt矢印削除 | **撮影上は未反映** | 作業 `b16d0cb` でコード修正済みだが、`6f830d7` 撮影では「2026/11/26 09:00（日本時間）」のまま |
| 7 | 釣果入力の潮位表示・サイズ必須表示 | **撮影上は未反映** | 作業 `b16d0cb` でコード修正済みだが、`6f830d7` 撮影では未反映 |

## 4. 7軸の採点（10点満点）

| 軸 | 第3回 | 今回 | 増減 | 根拠 |
| --- | ---: | ---: | ---: | --- |
| 初めの1分 | 8 | 9 | +1 | 「現在 90cm ↓ 下げ」と「波 ０．５メートル」が最初の画面で読める。風速の数字（m/s）が無料ホームにない分 -1 |
| 地点画面 | 8 | 9 | +1 | 波高の見出し化と、Pro毎時帯（潮位＋潮流＋風）の実現で情報密度が大幅向上。潮流詳細の日付重複は `b16d0cb` の撮影待ち |
| メイン画面：潮流マップと毎時ストリップ | 8 | 8 | 0 | 毎時ストリップは大きく前進したが、`6f830d7` 撮影では地図拡大（`b16d0cb`）が未反映のため据え置き |
| 課金導線・ペイウォール | 7 | 9 | +2 | 枠割れ・ボタン固定・Pro風の訴求がすべて解消。魚スイッチのような「週末どこ行く？」型の釣行メリット訴求があるとさらに強い |
| 2〜7日目の継続利用 | 6 | 6 | 0 | 釣果入力の改善（`b16d0cb`）が撮影未反映。毎朝の通知や釣れた潮の振り返りまとめがまだない |
| ストア提出準備 | 6 | 7 | +1 | 12枚撮影成功・有料画面の崩れ解消。ただし「仮のデータ」表示が残っており、実データ撮影が必要 |
| アクセシビリティ | 7 | 7 | 0 | 明暗とも視認性良好。文字最大拡大・VoiceOver は実機未計測 |
| 合計 | 50/70 | **55/70（7.9/10）** | **+5** | 推移 41 → 44 → 47 → 50 → 55 |

## 5. 新たに見つかった直せる改善点（5件・お金を払う人への効き目順）

| 順位 | 画面 | ファイルと変更内容 | 確かめ方 |
| --- | --- | --- | --- |
| 1 | 毎時の潮位・潮流（無料→Pro導線） | `Sources/TideCurrent/TideCurrentApp.swift` L856 の `DisclosureGroup("1時間ごとの潮位・潮流")` を初期展開にするか見出しに「風（Pro）」を含め、L946-960 の `if isPro` の `else` に「風：Proで1時間ごとに表示」行（タップで `SubscriptionsView` を開く）を足す | 無料状態で `hourlyStrip` 内に風のPro案内が出て、タップで課金画面が開く |
| 2 | ホームの天気カード（初めの1分） | `Sources/TideCurrent/TideCurrentApp.swift` L1035-1051 で、`波` があるときも `天気`・`降水確率`（`forecast.pops.first?.percent`）を1行に要約表示し、Proで風データがあるときは現在時刻の風速（`m/s`）も併記する | `light-home.png` の天気カードに波・天気・降水確率が1画面で読める |
| 3 | ストア用スクリーンショット（`仮のデータ` 解消） | 作業 `b16d0cb` を `ci-shots` に反映したうえで、`Sources/TideCurrent/ScreenshotDemo.swift` と `WeatherKitWindClient.swift` の撮影用に実データ取得経路（実機 + WeatherKit entitlement 有効環境、または実測/実推算スナップショット）を用意し、`isSample == false` で撮る | ストア提出用の全画像から「仮のデータ」「風：仮のデータ」が消える |
| 4 | 潮流マップ（風と潮流の統合） | `Sources/TideCurrent/CurrentMapScreen.swift` L283-300（`hourControls`）に、選択中の釣り場のPro1時間ごとの風（向き・`m/s`）を現在選択時刻 `hour` に連動させて1行表示する | 地図で時間を動かすと同じ時刻の風速・風向が読め、BIの風レーダーに対抗できる |
| 5 | 釣果記録・入力（2〜7日目の継続） | `Sources/TideCurrent/CatchLogView.swift` 上部に「これまでの釣果で多い潮回り・時間帯」集計カードを1件追加し、`Sources/TideCurrent/CatchEntryView.swift` L77-81 のサイズ欄によく使うサイズ目安や入力補助を付ける | 1件記録すると振り返り理由ができ、現場での入力が短時間で終わる |

## 6. ストア準備に入るか：YES

第3回で定めた着手条件をすべて満たした。
- **第3回 1〜4位の修正**：すべて修正済み（`52f4082`・`6f830d7` で確認）
- **`ci-shots` 撮影成功**：実行 `46731514189` でライト・ダーク12枚が成功
- **合計点 55/70 以上**：55/70（+5）

よって **ストア掲載文・スクリーンショット構成の準備に着手してよい**。

## 7. 「仮のデータ」表示とストア画像に必要な本物データ

現在の撮影（`light-home.png`・`light-hourly-wind.png`・`light-map-plus-3h.png`）には `TideCurrentApp.swift:631` / `CurrentMapScreen.swift:65` / `HourlyWind.swift:26` 由来の **「仮のデータ」「風：仮のデータ」** が写っている。これは審査・ユーザーの信頼の両面でストア画像にそのまま使えない。ストア提出用の本番スクリーンショットを撮るには、以下の本物データが必要。

1. **潮位（`TideTable`）**：実在地点（例：若洲海浜公園・東京など）の海上保安庁（MSIL）推算潮位APIの実レスポンス（`isSample == false`）。
2. **潮流（`MSILCurrent`）**：海上保安庁（MSIL）東京湾潮流推算APIの実データ（`batch.isSample == false`）。
3. **天気・波・風（`JMAWeather` + `WeatherKit`）**：気象庁の最新予報JSONと、WeatherKit entitlement が有効な実機環境で取得した Apple Weather の1時間ごとの風（`windBatch.isSample == false`）。
