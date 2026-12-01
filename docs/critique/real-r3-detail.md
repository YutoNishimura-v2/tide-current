# 潮見表アプリ 第3回の批評（詳細）

2026年12月2日。前回は [第2回の詳細](real-r2-detail.md)（47/70）。左右に並べた比較画像（他社の画像を含む）は公開リポジトリに入れず、ローカルの `C:\ws\app-dev\review\tide-current\` に置いた（`r3-home-sw.png` など5枚。作り方は `scripts/compare-side-by-side.ps1`）。

## 1. 撮影の結果

- 依頼の f833c17（天気）・0ed1700（地図）は作業側の番号で、GitHub に問い合わせると「該当なし」。GitHub 上で同じ件名のコミットは 2e013ce（天気・風・波）と d32dc27（地図）。対応は件名の一致から判断した（中身の一致は未確認）。
- 撮影（iOS screenshots）：**成功**。2e013ce の実行 <https://github.com/YutoNishimura-v2/tide-current/actions/runs/46656635555>（12/01 13:28 UTC）。同じ版の組み立て（iOS simulator build）も成功：<https://github.com/YutoNishimura-v2/tide-current/actions/runs/46656635549>。
- 撮影の一覧の1行目：`成功 2e013ce9d621d7eeb53b8f60b648a7f29db239c9`（<https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/ci-shots/index.md>）。
- 地図の版 d32dc27 の撮影も成功（<https://github.com/YutoNishimura-v2/tide-current/actions/runs/46640732562>）。

## 2. 開いた画像

本アプリ：ライト・ダーク各5枚、計10枚をすべて開いた（1206×2622）。<https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/3c6a7e9ab8dfc0924df25eb7041eb36b04ef6fd0/light-home.png> など。

競合（日本の App Store、iTunes Lookup の `screenshotUrls`。取得 12/02）：

| アプリ | 評価 | 開いた画像 |
| --- | --- | --- |
| タイドグラフBI（id1431593126） | 4.65（55,590件）、版 2.1.19 | 3枚目 グラフと天気の表、7枚目 風レーダー（他に1・4・5・6枚目を取得） |
| 魚スイッチ（id6776638654） | 4.40（642件）、版 1.7.9 | 1枚目 Today、3枚目 釣れやすさグラフ、5枚目 週末ベストプラン（2・4枚目も取得） |

元の画像：
- BI 3枚目 <https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/e5/0c/50/e50c50ff-eb8d-409e-cfc4-e9da145480d0/_U30b0_U30e9_U30d52.png/750x1334bb.jpg>
- BI 7枚目 <https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/91/47/8c/91478c3c-025b-aa78-cb2d-3e3d1d7a8f59/_U98a8_U30ec_U30fc_U30c0_U30fc.png/750x1334bb.jpg>
- 魚スイッチ 1枚目 <https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/26/68/f4/2668f4e1-307b-3db3-5b5a-ecfd02da7844/01-today.png/1290x2796bb.jpg>
- 魚スイッチ 3枚目 <https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/f3/a6/9f/f3a69fe6-9cc3-0121-1b4b-cb78c056e7a0/03-graph.png/1290x2796bb.jpg>
- 魚スイッチ 5枚目 <https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/e0/7c/4a/e07c4a25-e148-4723-6162-fea018d7b04f/05-weekend.png/1290x2796bb.jpg>

## 3. 画面ごとの所見（左：本アプリ、右：競合）

### ホーム

![本アプリ ホーム](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/3c6a7e9ab8dfc0924df25eb7041eb36b04ef6fd0/light-home.png)

比較画像：ローカルの `r3-home-sw.png`（魚スイッチ 1枚目）、`r3-home-bi.png`（BI 3枚目）。

- 良くなった：「現在 90cm ↓下げ」が曲線の左上に読める字で出た（第2回の2位を解消）。日付の左右に前日・翌日の矢印が付いた（第2回の6位を解消）。ダークでも読める。
- 負け：魚スイッチは最初の画面で「潮・風 4.7m/s・沖の波 0.8m・雨雲」を同じ大きさのタイルで並べる。BIは曲線の下に3時間ごとの天気・気温・風向・風速・波高の表。本アプリの天気カードは「南の風 後 北の風」の文だけで、数字がない。波と天気はタップしないと見えない。
- 「仮のデータ」の表示が残る（ホーム・地図）。

### 天気と潮流の詳細

![本アプリ 天気と潮流の詳細](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/3c6a7e9ab8dfc0924df25eb7041eb36b04ef6fd0/light-current-detail.png)

比較画像：ローカルの `r3-detail-sw.png`（魚スイッチ 3枚目）。

- 天気カードは開いても「天気・風・波・降水確率」の文が縦に並ぶだけ（コード上。開いた状態は撮影にない）。
- 潮流の各行が「2026/11/26 09:00（日本時間）」を毎回くり返す。0.00ノットの行にも矢印が出る（第2回の8位のまま）。

### 潮流マップ

![本アプリ 潮流マップ](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/3c6a7e9ab8dfc0924df25eb7041eb36b04ef6fd0/light-map-plus-3h.png)

比較画像：ローカルの `r3-map-bi.png`（BI 7枚目 風レーダー）。

- 良くなった：実地図になり、東京・川崎・横浜・千葉・木更津などの地名が読める。第2回の3位（地名）を解消。ダークでも矢印が読める。
- 負け：地図の上端が画面の57%の高さから始まる。上に「予測日」「若洲海浜公園の潮汐」「仮のデータ」「日時」「操作」「凡例」「基準点」「釣り場」が8段積まれる。BIの風レーダーは地図が画面の主役。
- 釣り場のピンと基準点の照準が、湾奥の矢印を隠したまま。「潮止まり 転流」が操作の行と凡例の2か所に出る。流速の凡例は画面の下端。

### 有料プラン

![本アプリ 有料プラン](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/3c6a7e9ab8dfc0924df25eb7041eb36b04ef6fd0/light-paywall.png)

比較画像：ローカルの `r3-paywall-sw.png`（魚スイッチ 5枚目 週末ベストプラン）。

- 良くなった：年額 ¥3,500・月額 ¥350・「14日間無料で試す」・自動更新の条件が最初の画面に入った（第2回の1位を解消）。
- **崩れ**：購入ボタンが料金の白い枠の中の1行として置かれ、背景が透明なため、枠が「月額 ¥350」の下で切れ、ボタンの下に区切り線の切れ端が出る。
- 「契約期間」の見出しの行が、すぐ上の「契約期間と料金」と重複する。
- **有料の新機能「釣り場ごとの1時間ごとの風」が、見出しにも一覧にもない。** 魚スイッチは有料の機能を「週末どこ行く？がすぐ決まる」と使う場面で言い切る。

### 釣果の入力

- ライト・ダークとも第2回から変化なし。下半分が空白。選んだ時刻の潮位が出ない。サイズ欄が必須か分からない。

## 4. 7軸の採点（10点満点）

| 軸 | 第2回 | 今回 | 根拠 |
| --- | ---: | ---: | --- |
| 初めの1分 | 7 | 8 | 「現在 90cm 下げ」が読める。答え・地点・曲線・天気の入口が最初の画面に入る |
| 地点画面 | 8 | 8 | 天気が入ったが、数字がなく文1行。BI・魚スイッチの風速・波高の数字に負ける |
| メイン画面：潮流マップと毎時ストリップ | 8 | 8 | 実地図と地名は良い。地図が画面の下半分しかなく、ピンが矢印を隠し、語が2か所に出る |
| 課金導線・ペイウォール | 5 | 7 | 料金・周期・無料期間・ボタンが最初の画面。枠の崩れと、有料の風が書かれていない分を引く |
| 2〜7日目の継続利用 | 6 | 6 | 天気で毎日開く理由は増えた。釣果入力は変化なし。魚スイッチの週末ランキング・毎朝の通知のような仕組みはない |
| ストア提出準備 | 6 | 6 | 明暗10枚の撮影は成功。「仮のデータ」が残る。有料の風と天気の詳細を写した画面がない |
| アクセシビリティ | 7 | 7 | 明暗で読める。文字拡大・VoiceOver は未計測 |
| 合計 | 47/70 | **50/70（7.1/10）** | 推移 41 → 44 → 47 → 50 |

## 5. 直す7件（お金を払う人への効き目の順）

行番号は作業ベース 602e47d のもの（GitHub の 2e013ce と件名が同じ）。

| 順位 | 画面 | 場所と変更 | 確かめ方 |
| --- | --- | --- | --- |
| 1 | 有料プラン（課金） | `Subscriptions.swift:158` の見出しを「釣り場の風と潮流を、1時間ごとに同じ帯で」に変え、`:215-219` の一覧の2行目に「釣り場ごとの1時間ごとの風（Apple Weather）」を足す | `light-paywall.png` の最初の画面に「風」の語が写る。無料の説明（気象庁の地域予報）と食い違わない |
| 2 | 有料プラン（見た目） | `Subscriptions.swift:171-196` の購入ボタンを `Form` の外へ出し、`.safeAreaInset(edge: .bottom)` で下端に固定する。`:163` の Picker に `.labelsHidden()` を付け「契約期間」の行を消す | 明暗の `paywall` で料金の枠が1枚につながり、ボタンが下端に固定。撮影試験の `purchase-plan` の確認が通る |
| 3 | ホームの天気（初めの1分） | `TideCurrentApp.swift:1021-1037` のカードの表に、今日の天気と波を気象庁の文のまま出す（例「波 ０．５メートル」を大きく、風は下の小さな行）。波がない地域は天気を大きく出す | `light-home.png` の天気カードに波または天気の数字が写る。気象庁の文を書き換えていないことを `checks/weather-forecast.test.mjs` で確かめる |
| 4 | 毎時の潮位・潮流（有料の風） | `TideCurrentApp.swift:855` の `DisclosureGroup` は撮影で閉じたまま。撮影用の見本（`ScreenshotDemo.swift`）には有料の状態がないので、起動引数 `-screenshot-pro` を足して有料・見本の風で表示し、`Tests/TideCurrentScreenshots/ScreenshotTests.swift` に開いた状態の撮影 `hourly-wind`（明暗）を足し、`ci-shots` の一覧に行を足す | `ci-shots` に `light-hourly-wind.png`・`dark-hourly-wind.png` が出て、1時間ごとの風（m/s と向き）と「Apple Weather」の表示が写る |
| 5 | 潮流マップ（主画面の速さ） | `CurrentMapScreen.swift:271-272` の「潮止まり」「転流」を時刻の行へ統合し、`:305-306` の凡例と `:309` の流速の凡例を地図の左下に重ねる。地図の上の段を4段以下にし、地図を画面の高さの60%以上にする。ピン（`:481`・`:488`）を矢印の後ろでなく横にずらす | `light-map-plus-3h.png` で地図の上端が画面の45%より上。同じ語が2か所に出ない。ピンの周り28pt以内の矢印が全体まで見える |
| 6 | 潮流の詳細（読みやすさ） | `TideCurrentApp.swift:1241-1246`（`displayTime(row.time)` の行）から日付と「日本時間」を外し、見出しに1回だけ出す。0.00ノットは矢印を出さず「潮止まり」だけにする | `light-current-detail.png` で日付のくり返しがなく、11:00 の行に矢印がない |
| 7 | 釣果の入力（2日目以降） | `CatchEntryView.swift` の「釣った日時」の下に、その時刻の潮位と上げ下げを1行出す。サイズ欄に「必須」 | `light-catch-entry.png` に「潮位 ○○cm 上げ」と必須の表示が写る |

## 6. ストア準備に入るか：NO

- 理由1：有料の目玉（風）がお金を払う画面にも撮影にもない。ストアの画像を作る材料がまだない。
- 理由2：有料プランに見た目の崩れがある。審査や購入の直前で信用を落とす。
- 理由3：「仮のデータ」が残り、本物のデータで撮った画面がない。
- 入る条件：上の1〜4位を直し、撮影が成功し、55/70 以上。目安はあと1回の改善と批評。

## 7. 未確認

- 天気カードを開いた状態、有料の風の帯、警報が出ているときの表示（撮影にない）。
- 魚スイッチの有料の値段（ストア説明に記載なし）。BI の購入画面（掲載画像にない）。
- 購入・復元、地図の操作、文字の最大拡大、VoiceOver は実機の操作が必要。
