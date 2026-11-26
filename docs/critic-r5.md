# 第5回 独立批評（Round 5）

**総合評価: 5.3 / 10（暫定 53 / 100）** — Round 4（`docs/benchmark.md`）で「次の転流・潮止まりカウントダウン」「同一時間軸の潮位曲線＋毎時ストリップ」「初回ピッカー」「ウィジェットのカウントダウン同期」が実装され、東京湾の潮汐・潮流ビューアとしての芯はできた。しかし、評価 4.6・55,591 件・4,000 地点・月額 350 円の **reference app**（および評価 4.6・30,619 件の無料 **reference app**）と比べた場合、現時点のままでは釣り人が対価を払う水準に達していない。最大の理由は、①ホーム画面に日付切替・潮名（大潮等）・日の出日の入がなく「週末に行くか」を判断できない、②有料の潮流マップ画面に実利用上の不具合（開始時刻 `00:00` 固定、釣り場ピン未表示、`referenceMinute: -1` による潮汐誤表示）がある、③有料プランの一言価値訴求と価格競争力（仮値 500 円/月 vs reference app 350 円/月）が弱く、無料版の継続フック（お気に入り・ウィジェット・釣果入力の地点名）まで塞いでいる点にある。

> 本批評は SwiftUI・Widget・ドメイン・StoreKit・App Store 提出資料のソースコード精査に基づく（実機・シミュレータのレンダリング画像は未取得のため、見た目・重なり・コントラスト・最大文字サイズの挙動に関する判断はすべて **推測** と明記する）。アプリ独自の天気・風・波・水温予報の実装はスコープ外として採点対象から除外した。

## 7軸評価（各1〜10点）

| # | 評価軸 | 点数 | 1行理由（事実・根拠） |
| --- | --- | ---: | --- |
| 1 | **初めの1分**（導入〜選択地点の次の転流表示・タップ数） | **6 / 10** | `TideCurrentApp.swift:98-104,257-271` により初回起動は空きチャートを出さずピッカー直行で**1タップ**で地点選択できるが、無料対象が東京湾20地点（`tokyo-bay-fishing-spots.json`）に限られ、検索・現在地からの最寄り提案（`376-381` は拒否判定のみ）がなく、読込完了までは1スロットの仮データ（`140,418`）でスピナー表示になる。 |
| 2 | **地点画面**（1画面でいつ行くか判断できるか） | **5 / 10** | 今日の潮位曲線・毎時流速・次の転流カウントダウンは1画面（`TideCurrentApp.swift:196-256`）に統合されたが、`day` が当日固定（`79`）で明日・週末の日付タブがなく、潮名（大潮等）や日の出・日の入（マズメ）も欠落し、さらに同内容の潮汐・潮流・出典が5セクションに重複して縦に長い。 |
| 3 | **潮流マップと毎時ストリップの判読性** | **6 / 10** | 同一時間軸（`-0.5...23.5`・`slotWidth: 48`）とスライダー上の転流/潮止まり目印（`CurrentMapScreen.swift:368-377`）は明快だが、マップ上に選択中の釣り場ピンがなく（`242-253`）、開始時刻が `00:00` 固定（`16,158`）、さらに有料マップ内の潮汐パネルが `referenceMinute: -1`（`197`）のため `nextTurn` が常に `nil`（`TideTable.swift:90`）になり「次の満潮・干潮がありません」と誤表示される。ストリップの `48pt` 固定幅と `fixedSize()` ラベルの密集は折り返し・重なりのおそれがある（**推測**）。 |
| 4 | **課金導線・ペイウォール**（対象・価格・体験・復元・一言価値） | **5 / 10** | 年額14日無料体験の適格性判定・自動更新明記・購入復元・法務リンク（`Subscriptions.swift:158-186`）は揃うが、なぜ買うべきかの**一言価値見出し**がなく、有料限定40地点（`TideCurrentApp.swift:87`）が特典一覧（`Subscriptions.swift:145-147`）から漏れており（しかも東京湾外は潮流・通知非対応）、価格も仮値 ¥500/月・¥4,000/年（`TideCurrent.storekit:26,53`）で reference app（¥350/月）に対し割高。 |
| 5 | **2〜7日目の継続利用**（ウィジェット・保存地点・事前通知） | **5 / 10** | 転流30分前通知（`PaidPredictions.swift:73`）・複数地点保存・毎分更新ウィジェットは揃うが、無料版ではウィジェットに `nil` が書かれて「アプリを開いてウィジェットを設定」と誤認を招く表示（`PaidUpdates.swift:171`・`TideWidget.swift:70-73`）になり、お気に入り保存（`TideCurrentApp.swift:213`）や釣果入力での選択中釣り場名（`CatchEntryView.swift:52`）まで有料限定のため無料ユーザーの習慣化が起きない。ウィジェットは Medium のみでロック画面非対応（`TideWidget.swift:142`）、通知も30分前固定で満干潮通知がない。 |
| 6 | **ストア提出準備**（掲載文・スクショ文言・審査メモ・海しる出典） | **5 / 10** | 海しる・気象庁の出典と非保証・航海不可（`TideCurrentApp.swift:1068-1078` 等）、審査メモ（`docs/app-store/review-notes.ja.md`）、プライバシー回答案（`app-privacy.ja.md`）は十分だが、`AppIcon` が未設定（`project.yml:86` が空文字）、App Store 用スクリーンショットのキャプション原稿が未作成、現行デモ撮影（`ScreenshotTests.swift`）に「仮のデータ」「仮の値」「略図」が残り、掲載文（`metadata.ja.json:5`）も伊勢湾等の潮流対応と誤読されうる。 |
| 7 | **アクセシビリティ**（Dynamic Type・グラフの VoiceOver・コントラスト） | **5 / 10** | 矢印の16方位日本語読み上げ（`TideCurrentApp.swift:1086-1093`）、スライダーの `accessibilityAdjustableAction`（`CurrentMapScreen.swift:393-400`）、`44pt` タップ領域確保は良い。一方、Round 4 で新設した `tideCurve`（`TideCurrentApp.swift:646-647`）から満干潮要約の `.accessibilityValue` が欠落（旧 `tideGraph` `959-972` からの後退）し、毎時ストリップは流向を隠し `"1.4kt"` 読み（`662-665`）になる。固定幅 `48pt` の文字拡大崩れ（**推測**）や `Color.orange`/`teal`/`red` 小サイズ要素の明暗コントラスト（**推測**）にも懸念がある。 |

## reference app に負けている改善項目（販売インパクト順）

### 1. 地点画面に「日付タブ」「潮名（大潮等）」「日の出・日の入（マズメ）」を追加する
- **対象**: `Sources/TideCurrent/TideCurrentApp.swift:79,106-129,227-236,390-392`、`Sources/TideDomain/TideTable.swift:3-30`
- **現状の敗因**: `day` が当日（`PaidPredictions.day(now)`）に固定されており、釣り人が「明日・今週末に行くか」を1画面で判断できない。reference app の主画面にある日付タブ・`大潮` 表示・日の出日の入時刻がない（潮名と日の出日の入は日付と緯度経度からの天体計算で算出でき、アプリ独自の天気予報は不要）。
- **変更内容**:
  1. `Sources/TideDomain` に、日付と緯度経度から潮名（大潮・中潮・小潮・長潮・若潮）と日の出・日の入時刻（日本時間）を返す純粋関数を追加する（外部天気API不使用）。
  2. `TideScreen`（`TideCurrentApp.swift:79`）に当日＋先の日付を選べる日付セレクタを追加し、`loadTides`（`390-392`）と `UnifiedTideCurrentSection`（`227-236`）に選択日を連動させ、潮名バッジと日の出・日の入を表示する（`countdownCard` は現在時刻 `now` 基準のまま維持）。
- **合格条件（機械検証）**:
  - Node の純粋関数テストで、新月・満月付近の日付が `大潮`、上弦・下弦付近が `小潮` を返し、東京湾座標（`35.6169, 139.8364`）の日の出・日の入が日本時間の妥当な範囲（`04:00〜07:30` / `16:00〜19:30`）で算出されること。
  - Node のソース検査で、`TideCurrentApp.swift` が `PaidPredictions.day(now)` 固定ではなく選択日状態を `loadTides` と `UnifiedTideCurrentSection` へ渡し、潮名・日の出・日の入ラベルを描画していること。

### 2. ペイウォールに一言価値訴求・40地点と東京湾限定範囲の明記・競争力ある価格設定を入れる
- **対象**: `Sources/TideCurrent/Subscriptions.swift:35,141-164`、`Resources/TideCurrent.storekit:26,38-45,53,60-67`、`docs/app-store/metadata.ja.json:5`
- **現状の敗因**: ペイウォール（`Subscriptions.swift:141-150`）に「なぜ課金するか」の一言見出しがなく、有料限定40地点（伊勢湾等）が特典欄に記載されていない。逆に掲載文（`metadata.ja.json:5`）は全海域で潮流・通知が使えるように読めるため期待ギャップを生む。さらに仮価格 ¥500/月・¥4,000/年は reference app（¥350/月・4,000地点・気象付き）に対して割高。
- **変更内容**:
  1. `Paywall`（`Subscriptions.swift:141`）の見本マップより上に、価値を1行で伝える見出し（例：「東京湾の転流・潮止まりを逃さない。日付別マップ＆30分前通知」）を追加する。
  2. `Paywall` 特典一覧と `metadata.ja.json:5` の双方で、「全国の追加釣り場（伊勢湾・瀬戸内海・九州・沖縄）の潮汐」と「東京湾20地点の潮流マップ・転流通知」の対象範囲を正確に揃えて明記する。
  3. `TideCurrent.storekit` と `Subscriptions.swift:35` の価格を reference app 以下の水準（例：月額 ¥300〜¥350・年額の月換算割引表記）で確定し、「（仮の値）」文言をリリース前に除去する。
- **合格条件（機械検証）**:
  - Node のソース／JSON検査で、`Resources/TideCurrent.storekit` の `P1M` `displayPrice` が数値換算 `<= 350` であり、`Subscriptions.swift` および `TideCurrent.storekit` に `仮の値` が含まれないこと。
  - `Subscriptions.swift` の `Paywall` が `CurrentMapPreview()` より前に価値訴求見出しを持ち、追加海域の潮汐と東京湾限定潮流の両方を明記し、`metadata.ja.json` の説明文と矛盾しないこと。

### 3. `CurrentMapScreen` の実利用バグ3件（潮汐 `referenceMinute: -1`・初期時刻 `00:00` 固定・釣り場ピン欠落）を直す
- **対象**: `Sources/TideCurrent/CurrentMapScreen.swift:16,158,197,242-253`、`Sources/TideCurrent/DemoBayMap.swift:27-40`、`Sources/TideDomain/TideTable.swift:89-92`
- **現状の敗因**: 有料プラン最大の目玉である潮流マップ画面で、①Pro が開いたときの時刻が現在時刻ではなく `00:00` 固定（`CurrentMapScreen.swift:16,158`）、②地図上に選択中の釣り場（`fishingSpot`）と基準予測点（`currentReference`）のピンがなくどの矢印を見ればよいか分からない（`242-253`）、③マップ内 `tidePanel` が `TideSections` に `referenceMinute: -1`（`197`）を渡すため `nextTurn(on:after:)`（`TideTable.swift:90`）が常に `nil` となり、満潮・干潮がある日でも「次の満潮・干潮がありません」と誤表示される。
- **変更内容**:
  1. `CurrentMapScreen` の初期 `hour`（および当日選択時）を現在時刻の日本時間（`PaidPredictions.calendar.component(.hour, from: now)`）にする。
  2. `tidePanel`（`CurrentMapScreen.swift:197`）で `-1` を渡さず、当日の場合は現在の日本時間分（`hour * 60 + minute`）、別日の場合は `0` を渡す。
  3. `liveMap`（`CurrentMapScreen.swift:243-250`）と `DemoBayMap`（`DemoBayMap.swift:34-39`）に `fishingSpot`（および異なる場合は `currentReference`）のマーカーを追加し、選択釣り場が地図上でひと目で分かるようにする。
- **合格条件（機械検証）**:
  - Node のソース検査で、`CurrentMapScreen.swift` に `referenceMinute: -1` が存在しないこと、`hour` の初期値がリテラル `0` ではなく `PaidPredictions.calendar` 由来であること、`liveMap` と `DemoBayMap` が `fishingSpot` 用のマーカーを描画していること。
  - `checks/tide-table.test.mjs` の純粋関数テストとして `nextTurn(table, day, 0)` が当日最初の満干潮を返し `-1` では `nil` になる仕様を回帰固定すること。

### 4. 無料版の2〜7日目リテンション導線（お気に入り保存・釣果の釣り場名・無料ウィジェット表示）を開放・整理する
- **対象**: `Sources/TideCurrent/TideCurrentApp.swift:201,213,268`、`Sources/TideCurrent/CatchEntryView.swift:52,120,204`、`Sources/TideCurrent/PaidUpdates.swift:171-178`、`Sources/TideWidget/TideWidget.swift:45-73`
- **現状の敗因**: 無料ユーザーは「釣り場を保存」（`TideCurrentApp.swift:213`）も使えず、釣果入力（`CatchEntryView.swift:52`）でも選択中の釣り場名（例：若洲海浜公園）を候補に出せず緯度経度（`35.6169°, 139.8364°`）しか選べない。さらにウィジェットは無料時に `PaidUpdates.swift:171` が `nil` を書くため `TideWidget.swift:71-72` が「アプリを開いてウィジェットを設定」と出し、設定済みユーザーに不具合と誤認される。
- **変更内容**:
  1. お気に入り保存（例：無料は2件まで、または無制限）と `CatchEntryView` の `preferredSpot` 名前選択を無料プランでも使えるようにする。
  2. `PaidUpdates.publishWidget` で無料プランでも選択中釣り場の「今日の満潮・干潮」データを書き出し、ウィジェット側では「今日の潮汐」を表示しつつ、有料限定項目（次の転流カウントダウンやロック画面ウィジェット等）は「設定未完了」ではなく有料プラン案内として明示する。
- **合格条件（機械検証）**:
  - Node のソース検査で、`TideCurrentApp.swift` の「釣り場を保存」ボタンおよび `CatchEntryView.swift` の `preferredSpot` 選択肢から `subscriptions.plan == .pro` 制限が外れていること。
  - `PaidUpdates.swift` が `validUntil == nil` のときも `selectedSpot` と `cachedPredictions` から無料向けウィジェットデータを生成でき、`TideWidget.swift` が選択済み無料ユーザーに「アプリを開いてウィジェットを設定」を出さないこと。

### 5. `UnifiedTideCurrentSection` の VoiceOver 要約・流向読み上げと Dynamic Type 対応を復旧・強化する
- **対象**: `Sources/TideCurrent/TideCurrentApp.swift:538,646-647,650-694,956-972`
- **現状の敗因**: Round 4 で導入した `tideCurve`（`TideCurrentApp.swift:646-647`）には `.accessibilityValue` がなく、旧 `tideGraph`（`959-972`）にあった最高・最低潮位と時刻の読み上げが失われている。また `hourlyStrip`（`661-686`）では矢印アイコンが `.accessibilityHidden(true)` で、`1.4kt` のみ表示するため、VoiceOver では流向が読まれず `"kt"` がそのまま読まれる。さらに `slotWidth: 48` 固定（`538`）とピーク注釈 `.fixedSize()`（`629`）は AX1〜AX5 拡大時に折り返し・重なりを起こすおそれがある（**推測**）。
- **変更内容**:
  1. `tideCurve`（`647`）に、当日の最高・最低および満干潮の時刻・潮位を日本語でまとめた `.accessibilityValue(...)` を付与する。
  2. `hourlyStrip` の各時間列（`691`）に `.accessibilityLabel(...)` を設定し、`currentArrowLabel(row.point)`（16方位＋「ノット」）と時刻・潮位（センチ）・転流/潮止まりを統合して読み上げる。
  3. `slotWidth` を `@ScaledMetric` にし、各列テキストに `.lineLimit(1)` / `.minimumScaleFactor(0.7)` を付けて大文字サイズでも列が崩れないようにする。
- **合格条件（機械検証）**:
  - Node のソース検査で、`UnifiedTideCurrentSection` 内の `tideCurve` に `.accessibilityValue(` があり、`hourlyStrip` が `currentArrowLabel(` を用いた `.accessibilityLabel(` と `@ScaledMetric`（または `.minimumScaleFactor(`）を持つこと。
  - `checks/swiftui-view-builders.test.mjs` が引き続き通過すること。

### 6. App Store 提出ブロッカー（AppIcon 組み込み・ストア用スクショ原稿・仮表示なし画像）を解消する
- **対象**: `project.yml:85-86`、`Sources/TideCurrent/Assets.xcassets/`、`docs/icon/candidates.md`、`Tests/TideCurrentScreenshots/ScreenshotTests.swift:19-62`、`docs/app-store/`
- **現状の敗因**: `project.yml:86` が `ASSETCATALOG_COMPILER_APPICON_NAME: ""` のまま `AppIcon.appiconset` が存在せず、審査提出できない。また `docs/app-store/` にスクリーンショットのキャッチコピー定義がなく、CI 撮影（`ScreenshotTests.swift`）は「仮のデータ」「略図」「仮の値」を含むためそのままストアに掲載できない。
- **変更内容**:
  1. `docs/icon/candidates.md` から決定した1案を 1024×1024 PNG として `Sources/TideCurrent/Assets.xcassets/AppIcon.appiconset/` に登録し、`project.yml:86` を `AppIcon` に戻す。
  2. `docs/app-store/screenshots.ja.md` を追加して5枚以上の画面タイトル・訴求キャプションを確定し、ストア提出用撮影では実データ・実MapKit・確定価格を使う手順を `ScreenshotTests.swift` / `docs/release-checklist-detail.md` に整備する。
- **合格条件（機械検証）**:
  - `checks/app-store-metadata.test.mjs` を拡張し、`Sources/TideCurrent/Assets.xcassets/AppIcon.appiconset/Contents.json` の存在、`project.yml` の `ASSETCATALOG_COMPILER_APPICON_NAME` が `""` でないこと、`docs/app-store/screenshots.ja.md` が5画面以上の非空キャプションを持つことを検査して通過すること。

### 7. 地点画面の重複セクション整理と、釣り場検索・全国地点の拡充
- **対象**: `Sources/TideCurrent/TideCurrentApp.swift:195-256,587-596,777-779,844-860,862-953`、`Resources/tokyo-bay-fishing-spots.json`、`Resources/pro-fishing-spots.json`
- **現状の敗因**: 1画面に `UnifiedTideCurrentSection`、`CurrentSection`、`tideSections?.summary`、`tideSections?.details` が並び、同じ日の潮位・潮流と出典リンクが4箇所以上に重複表示されている（**推測**: スクロール量が増え一望性が落ちる）。また釣り場総数が60地点（無料20地点）で `FishingSpotPicker` に検索欄がなく、4,000地点を持つ reference app に大きく見劣りする。
- **変更内容**:
  1. `UnifiedTideCurrentSection` と `tideSections?.summary` の重複（次の満干潮と日内潮位表・出典）を整理し、主画面の出典フッターを1〜2箇所に集約する。
  2. `FishingSpotPicker`（`844-860`）に `.searchable` を追加し、気象庁推算地点に紐づく全国釣り場カタログ（無料含む）を段階拡充して「潮流対応（東京湾）」バッジで判別できるようにする。
- **合格条件（機械検証）**:
  - Node のソース検査で、`FishingSpotPicker` が `.searchable(` を備え、`TideCurrentApp.swift` 内の重複する `MSILPredictionCredit()` / `tideAttribution(` 呼び出しが整理されていること。
  - 釣り場 JSON 検査で全地点の `id` 一意性・座標妥当性・最寄り気象庁地点マッピングが全件通ること。

## 対応

1. **直した**（`Sources/TideCurrent/TideCurrentApp.swift:245`、`Sources/TideCurrent/TideCurrentApp.swift:443`、`Sources/TideDomain/DaylightTide.swift:9`）。今日の潮名と日の出・日の入を表示し、有料プランでは30日先まで選べる。潮流は東京湾20地点。転流・潮止まりカウントダウンは現在時刻に連動する。
2. **直した**（`Sources/TideCurrent/Subscriptions.swift:142`、`Resources/TideCurrent.storekit:53`、`docs/app-store/metadata.ja.json:5`）。東京湾20地点の潮流・通知と追加40地点の潮汐を明記した。ローカルの料金は月額350円・年額4,000円。本番料金は App Store Connect での設定確認が必要。
3. **直した**（`Sources/TideCurrent/CurrentMapScreen.swift:16`、`Sources/TideCurrent/CurrentMapScreen.swift:202`、`Sources/TideCurrent/CurrentMapScreen.swift:248`、`Sources/TideCurrent/DemoBayMap.swift:53`）。当日は日本時間の現在時刻で開き、選択釣り場と異なる基準点を両方の地図に表示する。別日の次の満干潮は0時を基準に探す（`checks/tide-table.test.mjs:160`）。
4. **次回**。無料のお気に入り・釣果入力と、無料・有料のウィジェットデータおよび契約終了時の切替を一緒に検証する。
5. **直した**（`Sources/TideCurrent/TideCurrentApp.swift:636`、`Sources/TideCurrent/TideCurrentApp.swift:762`）。潮位の最高・最低と満干潮、毎時の流向と流速を読み上げ、文字サイズに合わせて列幅を広げる。
6. **見送り**（アイコン候補の決定と、実データ・実 MapKit で撮影するための Xcode が必要）。
7. **次回**。検索・表示整理とともに、追加地点の座標と気象庁の推算地点との対応を検証する。

着地レビューで指摘されたサンプル潮見表の取得は、値がない場合も扱える形に修正した（`Sources/TideCurrent/TideCurrentApp.swift:122`）。毎時潮流を取得中にリレーの分間上限に達した場合は、指定の待ち時間の後に一度だけ再試行する（`Sources/TideDomain/MSILCurrentClient.swift:302`）。失敗時は取得済みの予測を使い、読み込めなかったことを表示する（`Sources/TideCurrent/TideCurrentApp.swift:600`）。

Windows では Node で計算とソースを検査した。iOS のビルド、ピン同士の重なり、最大文字サイズ、VoiceOver の確認は macOS の環境が必要。
