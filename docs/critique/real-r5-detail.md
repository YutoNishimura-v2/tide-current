# 潮見表アプリ 第5回の批評（詳細）

2026年12月2日。前回は [第4回の詳細](real-r4-detail.md)（55/70）。月額 ¥350・年額 ¥3,500 を釣り人が継続して払いたいか・人に勧めたくなるかの独立基準で採点した。左右に並べた比較画像（他社の画像を含む）は公開リポジトリに入れず、ローカルの `C:\ws\app-dev\review\tide-current\` に置いた（`r5-home-sw.png` など5枚）。

## 1. 撮影の結果と収録コミット

- **使用した最新の成功撮影（`iOS screenshots`）**：**成功**。`bfaf7f17ee00148f168596ac391fd2653d935853`（第4回批評コミット）に対する実行 <https://github.com/YutoNishimura-v2/tide-current/actions/runs/46741493961>。
- **画像コミット SHA**：`37a209ad2d2531100f1384d36d22382058eccc03`（ライト・ダーク各6枚、計12枚）。
  - 補足：後続の `fb1525d5a7ee8f755e7bd8178efae893f9499111` に対する実行 <https://github.com/YutoNishimura-v2/tide-current/actions/runs/46750338334> は `ScreenshotTests.swift:165`（`Missing control: "hourly-wind-pro-offer" Button`）で失敗し、`ci-shots` 先端が失敗ログ `b9b3edd27eac2f1446e25030df80d3a617418d5b` で上書きされている。
- **対象変更の収録状況**：
  1. **地図拡大・潮流行の日付整理・釣果潮位（`9d1bf03` / 作業 `b16d0cb`）**：**収録済み**（第4回では未収録だったものが今回の撮影に反映）。
  2. **MSIL v3 実データ対応**：クライアント実装（`CurrentMapDay.swift` 等）は収録済みだが、`ScreenshotDemo.swift` が `-screenshot-demo` で固定デモデータを返すため、**撮影画像上は依然として `仮のデータ` のまま**。
  3. **無料Pro風案内・ホーム天気要約・地図風表示（GitHub `fb1525d` / 作業 `521cdbc`）**：**未収録**（`46750338334` 失敗のため）。
  4. **釣果の潮回り集計・サイズ目安（作業 `4e662c3`）**：**未収録**（GitHub 未反映）。

## 2. 開いた画像

本アプリ：`37a209ad2d2531100f1384d36d22382058eccc03` のライト6枚およびダーク（ホーム・有料プラン）を目視確認。
- <https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/37a209ad2d2531100f1384d36d22382058eccc03/light-home.png>
- <https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/37a209ad2d2531100f1384d36d22382058eccc03/light-hourly-wind.png>
- <https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/37a209ad2d2531100f1384d36d22382058eccc03/light-current-detail.png>
- <https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/37a209ad2d2531100f1384d36d22382058eccc03/light-map-plus-3h.png>
- <https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/37a209ad2d2531100f1384d36d22382058eccc03/light-catch-entry.png>
- <https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/37a209ad2d2531100f1384d36d22382058eccc03/light-paywall.png>

競合（日本の App Store、iTunes Lookup で 12/02 に再確認）：
- タイドグラフBI（id1431593126、版 2.1.19、評価 4.65 / 55,590件）：3枚目 グラフと天気の表、7枚目 風レーダー
- 魚スイッチ（id6776638654、版 1.7.9、評価 4.40 / 642件）：1枚目 Today、3枚目 釣れやすさグラフ、5枚目 週末ベストプラン

## 3. 第4回の指摘5件と「仮のデータ」の再確認

| 第4回順位 | 指摘内容 | 今回の判定（`46741493961` 撮影） | 根拠 |
| --- | --- | --- | --- |
| 1 | 毎時の潮位・潮流（無料→Pro導線） | **撮影上は未収録** | コードは `fb1525d` で実装済みだが、CI `46750338334` が失敗し `46741493961` には未収録 |
| 2 | ホームの天気カード（天気・降水確率・Pro風速） | **撮影上は未収録** | `light-home.png` は `波 ０．５メートル` と `南の風 後 北の風` のみ（`fb1525d` 未収録） |
| 3 | ストア用撮影の `仮のデータ` 解消 | **未解消** | `light-home.png`（`仮のデータ`）、`light-hourly-wind.png`（`風：仮のデータ`）、`light-map-plus-3h.png`（`仮のデータ`）に残存 |
| 4 | 潮流マップへのPro風速・風向表示 | **撮影上は未収録** | `light-map-plus-3h.png` に風表示なし（`fb1525d` 未収録） |
| 5 | 釣果記録の集計カード・サイズ目安 | **撮影上は未収録** | 作業 `4e662c3` は GitHub 未反映 |

補足：第4回時点で未収録だった `9d1bf03`（`b16d0cb`）の3件は今回すべて撮影に反映され、**潮流マップの拡大**・**潮流詳細の日付重複削除と `0.00` 矢印削除**・**釣果入力の `潮位 90cm 下げ` と `必須` 表示**を確認した。

## 4. 7軸の採点（10点満点）

| 軸 | 第4回 | 今回 | 増減 | 根拠 |
| --- | ---: | ---: | ---: | --- |
| 初めの1分 | 9 | 9 | 0 | `現在 90cm ↓ 下げ` と `波 ０．５メートル` は即読めるが、無料ホームに風速(m/s)・天気・降水確率がなく `仮のデータ` も残る |
| 地点画面 | 9 | 9 | 0 | `light-current-detail.png` の日付重複と `0.00` 矢印が解消。一方、下端の `2026/11/26 09:00（日本時間）` 重複と `hourly-wind` 左右端の文字切れが残る |
| メイン画面：潮流マップと毎時ストリップ | 8 | **9** | **+1** | `b16d0cb` 反映で `light-map-plus-3h.png` の地図面積が大幅拡大し凡例重ね・ピン分離も良好。ただし凡例下端のクリップと風表示未収録が惜しい |
| 課金導線・ペイウォール | 9 | 9 | 0 | `light-paywall.png` の枠・ボタン固定は維持。魚スイッチのような「週末どこ行く？」型の行動メリット訴求と無料側 `hourly-wind` 導線の撮影反映が課題 |
| 2〜7日目の継続利用 | 6 | **7** | **+1** | `light-catch-entry.png` に `潮位 90cm 下げ` と `サイズ (cm・必須)` が反映。釣果サマリー（`4e662c3`）と毎朝の通知は撮影未反映 |
| ストア提出準備 | 7 | 7 | 0 | 画面の密度は上がったが、`仮のデータ` が3画面に残り、`fb1525d` の撮影CI失敗の復旧が必要 |
| アクセシビリティ | 7 | 7 | 0 | 明暗視認性は高いが、`light-hourly-wind.png` 左右端の風速切れと `light-map-plus-3h.png` 凡例下端切れが実画面で発生 |
| 合計 | 55/70 | **57/70（8.1/10）** | **+2** | 推移 41 → 44 → 47 → 50 → 55 → **57** |

## 5. 新たに見つかった直せる改善点（6件・お金を払う人への効き目順）

| 順位 | 画面 | ファイルと変更内容 | 確かめ方 |
| --- | --- | --- | --- |
| 1 | `hourly-free` 撮影・ホーム・毎時・マップ（`仮のデータ` 解消＋CI復旧） | `Tests/TideCurrentScreenshots/ScreenshotTests.swift` L125-130 の `hourly-wind-pro-offer` 探索前に `DisclosureGroup` 展開後のスクロール量を増やすか無料撮影時に初期展開する。あわせて `Sources/TideCurrent/ScreenshotDemo.swift` L7-39 に東京湾・若洲海浜公園のMSIL推算・JMA/WeatherKit実測/予報スナップショットを使い `isSample == false` にする | `ci-shots` が緑になり、全画面から「仮のデータ」「風：仮のデータ」が消える |
| 2 | 1時間ごとの風・潮流（`light-hourly-wind.png`） | `Sources/TideCurrent/TideCurrentApp.swift` L840 の `slotWidth` を `48` から `54` へ広げ、L979 の風速表示と L990 の枠に `.padding(.horizontal, 2)` を入れて `06時`（`3.1m/s` 左切れ）と `12時`（`5.3m/s` 右切れ）を防ぐ | `light-hourly-wind.png` の左右端スロットでも風速数字と単位が欠けずに読める |
| 3 | 潮流マップ（`light-map-plus-3h.png`） | `Sources/TideCurrent/CurrentMapScreen.swift` L263-275・L350-363 の `speedLegend` が縦2段で下端の `1-2未満`・`2以上` が切れているため、`LazyVGrid` を4列1行（`0.5未満` / `0.5-1` / `1-2` / `2+`）のコンパクト横並びに圧縮する | `light-map-plus-3h.png` の凡例が欠けずに収まり、地図の視認領域が広がる |
| 4 | 有料プラン（`light-paywall.png`） | `Sources/TideCurrent/Subscriptions.swift` L158 の見出しと L190-195 の特典文から開発者用語「潮流の表示例」を「今日の潮流（1時間ごと）」に改め、魚スイッチ型の釣行メリット（「風と潮が合う釣れる時間帯を1画面で確認」「30日先の週末釣行を先読み」）を先頭に置く | 無料ユーザーが「なぜ年額 ¥3,500 を払うか」を3秒で理解できる |
| 5 | ホームの天気カード（`light-home.png`） | `Sources/TideCurrent/TideCurrentApp.swift` L1085-1090・L1126-1128 で、`isPro` 時しか出ない現在時刻の風速（`m/s`）を無料ホームの天気カードにも1点表示し、「1時間ごとの風予報はPro」と対比させる | 競合2社（BI・魚スイッチ）と同じく最初の画面で風速 `m/s` が読める |
| 6 | 潮流詳細・釣果入力（`light-current-detail.png` / `light-catch-entry.png`） | `Sources/TideCurrent/TideCurrentApp.swift` L1340-1342 の下端時刻（見出しと日付が重複）を `09:00 時点` に短縮（実データ時は非表示）し、`Sources/TideCurrent/CatchEntryView.swift` L90-104 で3連続している「（任意）」を見出しのみに整理する | 潮流詳細の冗長な日付と釣果入力の重複ラベルが消える |

## 6. 6.9インチ App Store スクリーンショット計画

### 採用できる画面・順番・キャプション案

上記改善 1〜3（実データ化＋クリップ修正＋`fb1525d`・`4e662c3` 反映）を撮影に通せば、以下の5枚でストア提出用スクリーンショットを構成できる。

| 順番 | 使う画面 | キャプション（大見出し） | サブコピー |
| ---: | --- | --- | --- |
| 1 | `light-home.png`（ホーム） | **次の満干潮と波を、開いて1秒で確認** | 今の潮位と上げ下げ、波・風・天気を1画面に集約 |
| 2 | `light-hourly-wind.png`（1時間ごとの風・潮流・潮位） | **潮・流れ・風を、1時間ごとの同じ帯で** | 時合と風速を並べて、安全に釣れる時間帯がすぐ分かる |
| 3 | `light-map-plus-3h.png`（潮流マップ） | **東京湾の潮流を、時間スライダーで先読み** | 転流・潮止まりの時刻と流れの向きをマップで可視化 |
| 4 | `light-catch-entry.png`（＋釣果サマリー） | **釣れた時刻の潮位・潮流を自動で記録** | よく釣れる潮回りと時間帯が、自分の記録から見えてくる |
| 5 | `light-current-detail.png`（潮流詳細） | **次の潮止まり・転流までをカウントダウン** | 海上保安庁の推算データで、毎時の流れを正確に把握 |

### ストア画像完成までにまだ足りないもの

1. **実データでの再撮影**：3画面に残る `仮のデータ` / `風：仮のデータ` を消すこと（審査・信頼の必須条件）。
2. **`fb1525d`（CI復旧）と `4e662c3`（釣果サマリー）の撮影反映**：特にホーム天気要約・地図風表示・釣果サマリーはストア訴求力が高い。
3. **文字切れ2箇所の修正**：`light-hourly-wind.png` 左右端の風速切れと、`light-map-plus-3h.png` 下端の凡例切れ。
4. **6.9インチ（1320×2868 / 1290×2796）枠と上部キャプションの合成**：タイドグラフBI・魚スイッチと同様に、上部キャッチコピー＋端末枠に流し込んだストア用画像を生成すること。
