# 第6回 独立批評（Round 6）

**総合評価: 5.9 / 10（合計 41 / 70、暫定 59 / 100）** — Round 5 総合 `5.3 / 10`（`37 / 70`）から `+0.6` 改善。

- **検証対象ベース**: `land/main` `c3096c1`（ツリー `526ae638616ad905f285fabc5398e9a201d06b3b` は Round 5 修正コミット `db90bbca` と完全一致・差分なし、`git diff db90bbca HEAD` 空）。
- **評価前提**: 本人による GitHub Actions 承認待ちのため CI 実機／シミュレータ画像は未取得。すべての判定は SwiftUI・WidgetKit・ドメインコード・デモデータ・StoreKit・App Store 提出資料・リレー実装の精査に基づき、見た目・余白・文字サイズ・コントラスト・操作感の判断にはすべて **推測** と明記する。参照先の国内最上位（評価 4.6・レビュー 55,591 件・月額 ¥350）の釣り向け潮見表アプリについては、アプリ名・画像を一切載せず設計パターンのみで比較する。

Round 5 修正（`c3096c1`）により、①地点画面の潮名（大潮等）・日の出／日の入・日付選択、②潮流マップの現在時刻起動・釣り場ピン・`referenceMinute` バグ解消、③潮位曲線と毎時ストリップの VoiceOver 読み上げ復旧が入り、単体の使い勝手と地図の破綻は大きく改善した。しかし依然として**「今すぐ使いたい・課金したい・ストアに出せる」水準には届いていない**。最大の敗因は、①未確定価格（¥350／¥4,000）から「仮」表記を外してしまいストア提出画像に未承認価格が出る状態（`Subscriptions.swift:35`・`TideCurrent.storekit:26,53`）と `README.md:46` の価格不一致、②ホーム画面が6セクション重複＋1152pt横スクロールで「最上部の一言の答え＋次の満干潮までの残り時間＋1画面完結」の参照パターンに負けている点、③Round 5 で先送りされた無料版の習慣化導線（お気に入り・ウィジェット・釣果の地点名・検索）と初回起動時の約51〜53回リレー連打問題が手付かずで残っている点にある。

---

## 7軸評価（r5 → r6 比較）

| # | 評価軸 | r5 点数 | r6 点数 | 増減 | r6 評価根拠（`file:line`・事実ベース） |
| --- | --- | ---: | ---: | ---: | --- |
| 1 | **初めの1分**（導入〜有用な答えまでのタップ数） | 6 / 10 | **6 / 10** | ±0 | 初回ピッカー直行（`TideCurrentApp.swift:299-313`）は維持されたが、検索欄・現在地最寄り提案がなく（`419-424,970-986`）、無料は東京湾20地点のみ。さらに初回選択時にリレーへ最大52〜53回連続送信（`577-595`・`MSILCurrentClient.swift:50-82`）し、毎分60回上限（`relay/worker.mjs:12,130`）に迫るうえ429時に最大60秒待機（`MSILCurrentClient.swift:304-307`）が発生する恐れがある。 |
| 2 | **地点画面**（1画面で1日の釣行を判断できるか） | 5 / 10 | **6 / 10** | +1 | `DaylightTide`（`DaylightTide.swift:4-63`）で潮名・日の出日の入、有料向け30日日付ピッカー（`TideCurrentApp.swift:85,244-257,443-458`）、翌日転流フォールバック（`199-201`）が追加された。一方、最上部に「次の満潮／干潮まで ○時間○分」がなく東京湾外40地点では対象外文言が最上段を占領（`472-473`）、ホームが6セクション重複（`213-299`）＋1152pt横スクロール（`638,664`）で1画面に収まらない（**推測**）。 |
| 3 | **メイン画面：潮流マップと毎時ストリップ** | 6 / 10 | **7 / 10** | +1 | `CurrentMapScreen.swift` の `00:00` 固定（`16,152`）、`referenceMinute: -1`（`202-203`）、釣り場・基準点ピン欠落（`257-266`・`DemoBayMap.swift:49-54`）が修正された。ただしマップの `DatePicker` に有効範囲制限がなく31日超・過去選択で `TIME_OUT_OF_RANGE` エラーになる（`CurrentMapScreen.swift:55`・`relay/worker.mjs:53-55`）、`tidePanel` が `followingDay: nil`（`204`）、表示範囲が東京湾全域固定で選択釣り場に寄らない（`39-42,249`）（**推測**）。 |
| 4 | **課金導線・ペイウォール**（価格・体験・一言価値） | 5 / 10 | **5 / 10** | ±0 | 一言価値見出し（`Subscriptions.swift:142`）と東京湾20／追加40地点の棲み分け（`149-150`）、年額の月換算表示（`211-222`）は改善。しかし**未確定の価格 ¥350／¥4,000 から `仮の値` 表示を削除した**（`35,158,166-170,203-205`・`TideCurrent.storekit:26,45,53,67`）うえ `README.md:46` は `月額500円（仮の値）` のまま矛盾。さらに ¥350/月帯で4,000地点・気象付きの参照パターンに比べ価値見出し以外の差が弱い。 |
| 5 | **2〜7日目の継続利用**（ウィジェット・保存・通知） | 5 / 10 | **5 / 10** | ±0 | Round 5 で対応見送り（`docs/critic-r5.md:98`）。無料版のお気に入り保存封鎖（`TideCurrentApp.swift:218,230,310`）、無料ウィジェットの `nil` 書出しによる「アプリを開いてウィジェットを設定」誤表示（`PaidUpdates.swift:171-177`・`TideWidget.swift:70-73`）、`CatchEntryView` の釣り場名非表示（`CatchEntryView.swift:52-54,120,204`）、Medium専用ウィジェット（`TideWidget.swift:142`）がすべて残存。 |
| 6 | **ストア提出準備**（掲載文・スクショ・アイコン・法務） | 5 / 10 | **5 / 10** | ±0 | `metadata.ja.json:5` の範囲説明は改善したが、`AppIcon` が空（`project.yml:86`）、`docs/app-store/screenshots.ja.md` と実績数値訴求が未作成、`ScreenshotTests.swift` のデモ撮影に未確定価格の確定風表示・`仮のデータ`・`略図`（`DemoBayMap.swift:44`）が残る。`docs/relay.md:3,29` の許諾確認と `MSIL_RELAY_BASE_URL` 設定（`project.yml:87`）も未完了。 |
| 7 | **アクセシビリティ**（Dynamic Type・VoiceOver・配色） | 5 / 10 | **7 / 10** | +2 | `tideCurve` の `.accessibilityValue`（`TideCurrentApp.swift:760-762`）、`hourlyStrip` の16方位日本語読み上げ（`813`）、`@ScaledMetric` 列幅・`.minimumScaleFactor(0.7)`（`636,807`）が復旧・実装された。残課題は AX サイズ時に曲線上の満干潮ラベルが丸ごと消える点（`738`）（**推測**）、小文字の色ラベル視認性（**推測**）、シミュレータ／実機での VoiceOver 操作順未検証。 |
| **合計** | **7軸合計（平均）** | **37 / 70（5.3 / 10）** | **41 / 70（5.9 / 10）** | **+4（+0.6）** | 致命的バグ3件とアクセシビリティは改善したが、未確定価格の表記ルール違反・ホーム1画面完結の敗北・無料継続フック欠如・ストア提出ブロッカーにより商用合格ライン（7.5+）未達。 |

---

## 販売インパクト順トップ3の敗因ランキング

| 順位 | 敗因（シーン） | 売上に直結する理由 | 主な該当箇所 |
| ---: | --- | --- | --- |
| **1位** | **最上部の「次の満潮／干潮までの残り時間」欠如と6セクション重複による1画面一覧性の敗北**（Scene 2: 地点画面） | 参照パターンは「開いて0秒で最上部に1つの答え＋次の潮変わりまでの残り時間＋1日丸ごとの判断」を提示する。本アプリは東京湾外40地点の最上部が「対象外」通知になり、東京湾でも満干潮の残り時間がなく、同内容のセクションと出典が6段・1152pt横スクロールに分散して一目で釣行判断できない（**推測**）。 | `TideCurrentApp.swift:209-299,471-499,636-699,827-906,1001-1079` |
| **2位** | **未確定価格（¥350／¥4,000）の「仮」表記欠落・ドキュメント矛盾とストア提出ブロッカー群**（Scene 4 & 6: ペイウォール／ストア準備） | 批評役が仮置きした未承認価格を「仮」表示なしでデモ画面と StoreKit に埋め込んでおり、そのまま撮影・提出すると本人規則違反かつ誤案内になる。さらに `README.md:46` の ¥500 表記と食い違い、アプリアイコン未組込・ストア用スクショ原稿欠落・実績数値ゼロでは DL 率も審査通過も成立しない。 | `Subscriptions.swift:35,158,166-170,203-205,212-216`・`TideCurrent.storekit:26,45,53,67`・`README.md:46`・`project.yml:86`・`ScreenshotTests.swift:19-62` |
| **3位** | **無料版のリテンション導線封鎖（保存・ウィジェット・釣果地点名・検索）と初回51〜53回リレー連打**（Scene 1 & 5: 初めの1分／2〜7日目） | 無料体験のうちに「自分の釣り場を保存してウィジェットで毎日見返す・釣果を場所名付きで残す」習慣を作れないため、2〜7日目に離脱して課金対象に育たない。また初回起動時の51〜53回リクエスト連打は1分60回制限に当たり、最大60秒無反応の待ちを発生させ初日離脱を招く。 | `TideCurrentApp.swift:218,230,310,577-595,970-986`・`PaidUpdates.swift:171-177`・`TideWidget.swift:70-73`・`CatchEntryView.swift:52-54,120,204`・`MSILCurrentClient.swift:50-82,304-307` |

---

## シーン別 参照パターン比較と全ギャップ一覧

### Scene 1: 初めの1分（導入〜最初の有用な答え）

- **参照パターン**: 起動後すぐ最寄りまたは検索した釣り場（全国約4,000地点規模）を選び、1画面目にすぐ主役の潮汐・残り時間を出す。
- **現状（`file:line`）**: `TideCurrentApp.swift:299-313` で初回はピッカー直行・1タップ選択できるが、無料対象は東京湾20地点のみ（`98-100`）。また選択直後に裏側で多数のリレー通信が走る。
- **ギャップ**:
  - **Gap 1A（検索・最寄り提案・全国無料枠の欠如）**: `FishingSpotPicker`（`TideCurrentApp.swift:970-986`）と `FishingSpotSections`（`936-968`）に `.searchable` がなく、`CLLocationManager`（`419-424`）は拒否メッセージを出すだけで最寄り釣り場の提案をしない。さらに `availableGroups`（`98-100`）が `.free` 時に `proSpotGroups`（伊勢湾・瀬戸内海・九州・沖縄の40地点）を完全除外するため、東京湾外のユーザーは初回から無料で1地点も試せない。
    - **合格条件（機械検証）**: Node のソース検査で、`FishingSpotPicker` が `.searchable(` を持ち、無料公開スポットまたは検索結果の「東京湾（潮流対応）」バッジ表示が確認できること。また最寄り地点ソート用の純粋関数テスト（座標入力→距離順上位返却）が通過すること。
  - **Gap 1B（初回起動・地点選択時の約51〜53回リレー連打と60秒スリープ危険・既知問題 #4）**: 地点選択後の初回アクティブ時、`loadCurrent`（`TideCurrentApp.swift:558-599`）が `client.current`（3リクエスト：`MSILCurrentClient.swift:50-57`）＋ `client.hourly(day)`（24リクエスト：`74-82,229-249`）＋ 夕方以降は `client.hourly(tomorrow)`（24リクエスト：`590-594`）を発行し、並行して `loadTides`（`TideCurrentApp.swift:508-521`）が `/tide`（1〜2リクエスト）、Pro 時は `paidUpdates.refresh`（`PaidUpdates.swift:87-111`）も走る。合計で**最大52〜53リクエスト/分**に達し、`relay/worker.mjs:12,130` の `CLIENT_RATE_LIMIT = 60` 毎分上限の直下にある。さらにユーザーが同分内に潮流マップを開いたり再試行すると429となり、`MSILTransport.responseData`（`MSILCurrentClient.swift:304-307`）が `Retry-After`（最大60秒）の `Task.sleep` を行うため初回表示やマップ操作が固まる（`current()` で取得済み3枠を `hourly()` が再利用せず再取得している点も無駄）。
    - **合格条件（機械検証）**: Node のリレー＆クライアント検査（`checks/relay.test.mjs` 拡張およびソース検査）で、①`relay/worker.mjs` が `/current-day`（1日24枠まとめ取得）または `MSILCurrentClient.swift` の `hourly` が直近取得済みの3枠をキャッシュ再利用すること、②`loadCurrent` が翌日の転流探索のために24枠全取得ではなく必要時刻窓またはバッチ取得を使い、初回起動1回の `/current`＋`/tide` リレー呼出数を**30回未満（バッチ化なら5回以内）**に抑えること。

### Scene 2: 地点画面（1画面でいつ行くか判断できるか）

- **参照パターン**: 画面最上部に「1つの答え」と「次の潮変わり（満潮／干潮）までの残り時間」を出し、1日全体（潮名・日の出日の入・潮位曲線・時間別情報）を1画面で判断できる。
- **現状（`file:line`）**: `DaylightTide`（`DaylightTide.swift:4-63`）と `forecastDayPicker`（`TideCurrentApp.swift:443-458`）を追加。
- **ギャップ**:
  - **Gap 2A（最上部の「次の満潮／干潮まで ○時間○分」欠如と対象外表示先行）**: `countdownCard`（`TideCurrentApp.swift:471-499`）は東京湾20地点の潮流イベント（`PaidPredictions.nextCurrentCountdown`）しか出さず、東京湾外40地点では画面最上部に `UnsupportedCurrentNotice`（「この釣り場は潮流の対象外です（東京湾のみ）。」`1185-1192`）が大きく出る。肝心の「次の満潮／干潮までの残り時間」を算出する関数自体がなく、`tideSections?.summary`（`290,1001-1030`）は290行目以降に押し下げられた上で時刻（`11:39`）しか出さない。
    - **合格条件（機械検証）**: Node の純粋関数テスト（`checks/tide-table.test.mjs` 拡張）で、`nextTideCountdown(table, followingDay, nowMinute)` が「次の満潮まで ○時間○分」「次の干潮まで ○分」を返し日跨ぎにも対応すること。および SwiftUI ソース検査で、`countdownCard` が東京湾外でも `UnsupportedCurrentNotice` 単体ではなく潮汐カウントダウンを主役表示すること。
  - **Gap 2B（ホーム6セクション重複・出典4箇所超・1152pt横スクロールによる一覧性不足）**: ホーム画面（`TideCurrentApp.swift:209-299`）に ①`countdownCard`＋ピッカー、②日付＋潮名＋日の出日の入、③`UnifiedTideCurrentSection`（曲線＋24hストリップ＋出典2種）、④`CurrentSection`（重複する潮流見出し＋24h展開＋出典）、⑤`tideSections?.summary`（重複する次の満干潮＋出典）、⑥`tideSections?.details`（2つの `DisclosureGroup`＋各出典）が縦に並ぶ。さらに `UnifiedTideCurrentSection`（`636-664`）は `totalWidth = 48 * 24 = 1152pt` の横スクロール前提で、1日の全体像（山と谷＋流速帯）をスクロールなしで1画面把握できない（**推測**）。
    - **合格条件（機械検証）**: Node のソース検査で、`TideCurrentApp.swift` のホーム本体から重複する `tideSections?.summary` 呼び出し（または `CurrentSection` との重複見出し・重複 `MSILPredictionCredit()`／`tideAttribution(` 呼び出し）を統合し、出典フッターをホーム下部の1セクションに集約し、`UnifiedTideCurrentSection` が1画面幅で全体概観できる縮小曲線モードまたは要約ヘッダを備えること。
  - **Gap 2C（無料ユーザーの翌日・週末の日付確認不可）**: `forecastDate`（`TideCurrentApp.swift:86-89`）と `forecastDayPicker`（`443-458`）が `.pro` 専用のため、無料ユーザーは「明日や今週末に行けるか」すら確認できない。参照パターンでは直近数日〜今月は無料で確認でき、翌月以降・長期予測を有料にしている。
    - **合格条件（機械検証）**: Node のソース検査で、`forecastRange` が無料プランにも当日〜7日先（または直近週末）を許可し、8日先〜30日先（または翌月以降）のみ `.pro` ゲート＋ペイウォール導線にしていること。

### Scene 3: メイン画面（潮流マップと毎時ストリップの判読性）

- **参照パターン**: 選んだ地点周辺にフォーカスした見やすい海況表示と、日付・時刻を変えても破綻しない連続予測。
- **現状（`file:line`）**: Round 5 で `00:00` 固定・`referenceMinute: -1`・ピン欠落は解消済み。
- **ギャップ**:
  - **Gap 3A（`CurrentMapScreen` の `DatePicker` 無制限範囲と `followingDay: nil`）**: `CurrentMapScreen.swift:55` の `DatePicker("予測日（日本時間）", selection: $date, displayedComponents: .date)` に `in:` 範囲がないため、Pro ユーザーが31日先を超えた日や2日前を選ぶと `relay/worker.mjs:53-55` が `400 TIME_OUT_OF_RANGE` を返す。また `tidePanel`（`CurrentMapScreen.swift:203-204`）が `followingDay: nil` のため、当日の最終満干潮を過ぎた時刻では「次の満潮・干潮がありません」と表示される。
    - **合格条件（機械検証）**: Node のソース検査で、`CurrentMapScreen.swift` の `DatePicker` が `today...today.addingTimeInterval(30 * 86_400)` 相当の `in:` 範囲を持ち、`tidePanel` の `MSILTideClient().forecast` が `includeFollowingDay: true` で翌日テーブルも `TideSections(followingDay:)` に渡していること。
  - **Gap 3B（マップ初期表示域の東京湾全体固定と選択釣り場周辺への自動フォーカス欠如）**: `CurrentMapScreen.swift:39-42,249` は常に湾全体の固定 `MKCoordinateRegion(center: (35.425, 139.85), span: (0.58, 0.54))` で開き、釣り場（例：若洲海浜公園 `35.6169, 139.8364` や観音崎 `35.2589, 139.7448`）周辺に初期ズームしない（**推測**: 41本の矢印が広く散らばり、自分の釣り場の矢印とピンの位置関係が瞬時に読み取りにくい）。
    - **合格条件（機械検証）**: Node のソース検査および純粋関数テストで、`fishingSpot` 座標を受け取って適切な初期 `MKCoordinateRegion`（例：`span` 約 `0.15°`〜`0.25°`）を返す純粋関数が存在し、`liveMap` と `DemoBayMap` の双方がそれを使用していること。

### Scene 4: 課金導線・ペイウォール（対象・価格・体験・復元・一言価値）

- **参照パターン**: 月額 ¥350・4,000地点規模＋気象情報＋長期予測を、迷わない1画面で納得価格として提示。
- **現状（`file:line`）**: 一言価値見出し・40地点の範囲明記・月換算割引・14日無料体験判定・復元・法務リンクあり。
- **ギャップ**:
  - **Gap 4A（既知問題 #1・#2：未確定価格 ¥350／¥4,000 の「仮」表記欠落と `README.md:46` 不整合）**:
    - 既知問題 #1: `Resources/TideCurrent.storekit:26,45,53,67` と `Sources/TideCurrent/Subscriptions.swift:35,158,166-170,203-205,212-216` において、批評役が提案した**本人未承認の価格 `¥350`／`¥4,000` から「仮の値」ラベルが削除された**。しかも `checks/polish-r2.test.mjs:307,323` が `assert.doesNotMatch(paywall, /仮の値/)` と `assert.doesNotMatch(configuration, /仮の値/)` を強制しているため、そのままストア用スクリーンショット（`ScreenshotTests.swift:54-61`）を撮ると未承認価格が正式価格として表示される。`docs/release-checklist.md:7` でも「価格は未確定」のままである。
    - 既知問題 #2: `README.md:46` には依然として `月額500円・年額4,000円（いずれも仮の値）` と書かれており、StoreKit／SwiftUI（350円）と矛盾している。
    - **合格条件（機械検証）**: 本人が価格を正式承認するまでは、Node 検査で `Subscriptions.swift` の `ScreenshotDemo.enabled` 表示および `TideCurrent.storekit` の `referenceName`／`README.md:46` すべてに同一の仮価格と「（仮の値）」が含まれる（または本人承認記録ファイル追加後に一括解除する）こと、かつ `README.md:46` と `TideCurrent.storekit` の月額・年額数値が完全一致すること。
  - **Gap 4B（固定時刻06時サンプル見本と、同価格帯 ¥350/月での魅力不足）**: `Paywall`（`Subscriptions.swift:145`）の `CurrentMapPreview`（`CurrentMapScreen.swift:422-431`）は常に `"表示例・東京湾 06時の潮流"`（`MSILCurrentClient.swift:36`）の静止画的プレビューを出すだけで、ユーザーが選んだ釣り場や「来月の週末」が今すぐ見られる具体体験に繋がっていない。また同価格帯の参照パターン（全国4,000地点＋天気・風・波）に比べ、全国40地点・潮流20地点は明確に情報量で見劣りする。
    - **合格条件（機械検証）**: Node のソース検査で、`Paywall` が選択中の釣り場名（`spot?.name`）または「現在時刻・選択日の予測がアンロックされる」具体的メリット表示を受け取れる構造を持ち、特典見出しに無料版との比較表（無料 vs 有料）があること。

### Scene 5: 2〜7日目の継続利用（ウィジェット・保存地点・事前通知）

- **参照パターン**: 無料で1〜2地点のお気に入り保存・ウィジェット・釣果への地点名記録が使え、毎日の確認習慣ができてから長期予測・多数地点・通知で課金する。
- **現状（`file:line`）**: Round 5 で未対応（`docs/critic-r5.md:98`）。
- **ギャップ**:
  - **Gap 5A（無料版のお気に入り・ウィジェット・釣果地点名の全面封鎖）**:
    1. お気に入り保存（`TideCurrentApp.swift:218,230-241,310`）が `.pro` 限定で、無料ユーザーはよく行く釣り場を1件もピン留めできない。
    2. `PaidUpdates.swift:171-177` が `subscriptions.validUntil.flatMap` で `WidgetData` を包むため、無料ユーザーは常に `nil` が書き込まれ、`TideWidget.swift:70-73` が「アプリを開いてウィジェットを設定」と誤認を招く表示になる。
    3. `CatchEntryView.swift:52-54,120,204` が `preferredSpot` を `.pro` 限定にしており、無料ユーザーは「若洲海浜公園」ではなく緯度経度（`35.6169°, 139.8364°`）から選ばされる。
    - **合格条件（機械検証）**: Node のソース検査で、①`TideCurrentApp.swift` のお気に入り保存（無料は上限1〜2件または無制限）および `CatchEntryView.swift` の `preferredSpot` 選択から `.pro` 制限が外れていること、②`PaidUpdates.swift` が `validUntil == nil` の場合も選択中釣り場の当日潮汐を含む `WidgetData` を生成し、`TideWidget.swift` が選択済み無料ユーザーに「アプリを開いてウィジェットを設定」を出さないこと（純粋関数 `widgetTimeline` テストでも無料 `expires` 扱いを検証）。
  - **Gap 5B（ウィジェットサイズ限定と通知条件の硬直性）**: `TideWidget.swift:142` は `.supportedFamilies([.systemMedium])` のみでロック画面（`.accessoryRectangular`）や Small に非対応。通知（`PaidPredictions.swift:73`・`PaidUpdates.swift:64-67`）も「東京湾20地点の転流・潮止まり30分前」固定で、40地点の満潮・干潮通知や通知タイミング変更（例：60分前・15分前）ができない。
    - **合格条件（機械検証）**: Node のソース検査で、`TideWidget.swift` の `supportedFamilies` に `.systemSmall` または `.accessoryRectangular` が含まれ、`PaidPredictions.swift` の通知生成が満潮・干潮イベントおよび可変リードタイム（`leadMinutes`）を扱う純粋関数テストを通ること。

### Scene 6: ストア提出準備（掲載文・スクショ文言・審査メモ・アイコン・法務）

- **参照パターン**: 訴求キャプション付きストアスクリーンショット（評価・件数・対応地点数等の実績数字を明記）＋視認性の高いアプリアイコン＋整合した価格・法務リンク。
- **現状（`file:line`）**: `metadata.ja.json:5`・`review-notes.ja.md`・`app-privacy.ja.md`・3案の SVG アイコン候補（`docs/icon/candidates/`）は存在。
- **ギャップ**:
  - **Gap 6A（`AppIcon` 未設定・審査提出不能ブロッカー）**: `project.yml:85-86` が `ASSETCATALOG_COMPILER_APPICON_NAME: ""` のまま `Sources/TideCurrent/Assets.xcassets/AppIcon.appiconset/Contents.json` が存在しない（`checks/app-store-metadata.test.mjs:23-33` も未設定を許容する仮ルールになっている）。
    - **合格条件（機械検証）**: `checks/app-store-metadata.test.mjs` で `Sources/TideCurrent/Assets.xcassets/AppIcon.appiconset/Contents.json` と 1024×1024 PNG の存在、および `project.yml` の `ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon` を必須化し通過すること。
  - **Gap 6B（ストア用スクショ原稿欠如とデモ撮影の仮表示・開発用引数残存）**: `docs/app-store/screenshots.ja.md` が存在せず、参照パターンのような具体的な訴求数値（対応地点数「全国60地点・東京湾20地点の潮流」・更新間隔等）とキャプション原稿が未定義。さらに `Tests/TideCurrentScreenshots/ScreenshotTests.swift:19-62` は `-screenshot-demo` で「仮のデータ」「略図」（`DemoBayMap.swift:44`）・未確定価格（`Subscriptions.swift:35`）を撮影する構成のまま、22行目に `-tideSpotID ise-1`（`ScreenshotDemo` 時は `proSpotGroups` が除外されるため無視され `wakasu` にフォールバックする紛らわしい引数）が残る。また `docs/relay.md:3,29` の海しる・気象庁許諾確認および `project.yml:87` の `MSIL_RELAY_BASE_URL` も未設定。
    - **合格条件（機械検証）**: Node 検査で、`docs/app-store/screenshots.ja.md` が存在し5枚以上の画面見出し・数値入りキャプション（競合名禁止）を持つこと、およびストア提出用撮影モードで「仮のデータ」「略図」「仮の値」が残らないガードが検証されること。

### Scene 7: アクセシビリティ（Dynamic Type・グラフの VoiceOver・コントラスト）

- **参照パターン**: 大文字サイズ・VoiceOver でも満干潮時刻・流向流速・グラフ要約が欠落せず読める。
- **現状（`file:line`）**: Round 5 で `tideCurve` の `.accessibilityValue`（`TideCurrentApp.swift:760-762`）、`hourlyStrip` の16方位＋ノット＋潮位読み上げ（`813`）、`@ScaledMetric slotWidth`＋`.minimumScaleFactor(0.7)`（`636,807`）を実装。
- **ギャップ**:
  - **Gap 7A（AX サイズ時の満干潮ラベル非表示と `hourlyStrip` 横膨張）**: `TideCurrentApp.swift:738` が `if !dynamicTypeSize.isAccessibilitySize` で満潮・干潮の時刻／潮位注釈を完全に隠すため、大きい文字サイズ設定の利用者はチャート上でピークの時刻・潮位を視覚的に読めない（**推測**）。また `hourlyStrip`（`765-816`）は各列に `.lineLimit(1)` と `.minimumScaleFactor(0.7)` を掛けているため、AX4〜AX5 では `slotWidth` が `@ScaledMetric(relativeTo: .caption2)` で広がる一方、時刻・アイコン・流速・状態・潮位が縦5段になり幅不足で縮小・省略（`...`）が起きるおそれがある（**推測**）。
    - **合格条件（機械検証）**: Node のソース検査で、`tideCurve` の満干潮注釈が `dynamicTypeSize.isAccessibilitySize` 時に非表示ではなく簡易表示または直下のサマリ行で視覚表示されること、`hourlyStrip` が `dynamicTypeSize.isAccessibilitySize` 時に縦並びリストまたは2行拡張レイアウトへ切り替わること。
  - **Gap 7B（小文字カラーラベルのコントラスト懸念と実機 VoiceOver 順未確認）**: `TideCurrentApp.swift:787,789`（`.caption2` の `Color.orange`「転流」・`Color.blue`「潮止」）や `CurrentMapScreen.swift:319-320,350-357,387-391` の標準システム色（`Color.orange`・`Color.teal`）は、ライトモードの白地や `.background` 上で WCAG 4.5:1 を満たさない可能性がある（**推測**）。さらに 6セクション構造の VoiceOver フォーカス順も実機未確認。
    - **合格条件（機械検証）**: Node のソース検査で、状態テキスト（「転流」「潮止」）に小サイズ標準 `.orange`/`.teal` の直指定ではなくセマンティック色（`.primary` 背景バッジ等）を使うこと、および `docs/qa-states.md` の実機 VoiceOver 項目がチェックリスト連携されていること。

---

## 既知問題（Round 5 着地レビュー指摘）の判定

| # | 既知問題の内容 | Round 6 判定 | 根拠（`file:line`）と理由 |
| --- | --- | --- | --- |
| (1) | `¥350`/`¥4,000` は批評役が選んだ未承認価格だが、StoreKit とデモ表示（`Subscriptions.swift:35`）から `仮の値` 表記が外され、ストアスクショに確定価格のように出てしまう | **ギャップとして計上（Gap 4A・トップ2位内包）** | `Subscriptions.swift:35,158,166-170,203-205,212-216`・`Resources/TideCurrent.storekit:26,45,53,67` に `仮の値` が一切なく、`checks/polish-r2.test.mjs:307,323` が逆に `仮の値` 禁止を強制している。`docs/release-checklist.md:7` でも「価格は未確定」であり、本人規則（「未確定の値はすべて仮と明記」）に明確違反。 |
| (2) | `README.md:46` が依然として `月額500円（仮の値）` のまま | **ギャップとして計上（Gap 4A 内包）** | `README.md:46` に `ローカル StoreKit の月額500円・年額4,000円（いずれも仮の値）` と残存しており、`TideCurrent.storekit:53`（`350`）および `Subscriptions.swift:35`（`350`）と矛盾している。 |
| (3) | `tide-table.test.mjs` に `nextTurn` の `referenceMinute` `0` 対 `-1` の純粋関数回帰テストがなくソース検査のみ | **ギャップではない（解消済み）** | 確認の結果、`c3096c1`（`db90bbca` 相当）にて `checks/tide-table.test.mjs:160-166`（`'the next tide after midnight is the first event, while an invalid negative minute returns no event'`）が既に追加されており、`nextTurn(table, day, 0)` と `nextTurn(table, day, -1)` の純粋関数テストが存在するため未解消ギャップには含めない。 |
| (4) | 初回起動で約51回のリレー呼び出しが発生し、IP 毎分60回制限に非常に近い | **ギャップとして計上（Gap 1B・トップ3位内包）** | `TideCurrentApp.swift:577-595`・`MSILCurrentClient.swift:50-82`・`PaidUpdates.swift:87-111` を追跡すると、初回起動〜夕方以降の1オープンで最大 **52〜53回**（`current` 3＋`hourly` 24＋翌日 `hourly` 24＋`tide` 1〜2）の呼び出しが発生し、`relay/worker.mjs:12,130` の `CLIENT_RATE_LIMIT = 60` にほぼ張り付く。さらに `MSILCurrentClient.swift:304-307` の429再試行は最大60秒スリープするためUX悪化のリスクが高い。 |

---

## UI-RULES（`UI-RULES.md`）準拠監査

`C:\Users\yuton\workspace\ai-secretary\docs\UI-RULES.md` に照らし、ホームカード構成・禁止表現（紺グラデーション・光る線・色点凡例・絵文字多用）を確認した。

### 違反・不適合箇所（`file:line`）

1. **C1違反（1枚のカード＝見出し＋いちばん大事な数字1つ／40字以内・説明は開く中へ）**:
   - `Sources/TideCurrent/TideCurrentApp.swift:244-257`: 1つのカード（`Section`）内に「予測日ピッカー」「潮名バッジ」「日の出」「日の入」の4要素を同時表示し、主数字1つに絞られていない。
   - `Sources/TideCurrent/TideCurrentApp.swift:677,689-699`: `UnifiedTideCurrentSection` のカード内に `↗ 上げ潮　↘ 下げ潮` の説明文と、フッターに長文の気象庁リンク＋`MSILPredictionCredit()`（3行）を常時表示（たたんでいない）。
   - `Sources/TideCurrent/TideCurrentApp.swift:871-905`: `CurrentSection` にも見出し・主数字に加えて `displayTime` 補助文・`潮流マップ` ボタン・`MSILPredictionCredit()` 3行を同居させている。
   - `Sources/TideCurrent/TideCurrentApp.swift:1005-1029`: `tideSections?.summary` が次の満干潮カードの下に毎回 `tideAttribution`（リンク＋免責2行＝約50字超）を常時展開している。
   - `Sources/TideWidget/TideWidget.swift:44-69,80-94`: ウィジェット1枚に地点名・カウントダウン・満潮／干潮一覧・出典免責文を詰め込み、情報密度が高い（**推測**）。
   - `Sources/TideCurrent/Subscriptions.swift:141-154`: 先頭セクションが見出し＋`CurrentMapPreview`（見出し＋図＋出典3行）を内包し、続くセクションも特典4行が常時展開。
2. **C2違反（今使わない重複・不要表示）**:
   - `Sources/TideCurrent/TideCurrentApp.swift:259-298`: 同じ釣り場・同じ日の潮汐と潮流について、`UnifiedTideCurrentSection`（`259-269`）・`CurrentSection`（`280-289`）・`tideSections?.summary`（`290`）・`tideSections?.details`（`298`）が重複し、出典ブロックも1画面に最大4〜5回出現する。
3. **C1 凡例ルール（色だけで意味を読ませない）／色点の凡例**:
   - `Sources/TideCurrent/TideCurrentApp.swift:733-742`: `PointMark` が満潮を `Color.blue`、干潮を `Color.teal` の色点のみで描き分けている。通常文字サイズでは上下注釈の時刻とcmで判別できるが、**`dynamicTypeSize.isAccessibilitySize` 時（`738`）は注釈が非表示になるため、青とティールの色点だけで満干潮を見分ける状態になる**（`UI-RULES.md` C1 凡例違反）。
   - `Sources/TideCurrent/CurrentMapScreen.swift:317-321,350-357`: `markLegend` に色付き記号の凡例（`Color.blue` の `minus` と `Color.orange` の `diamond.fill`）、`speedLegend` に4色（`.blue`/`.teal`/`.purple`/`.red`）矢印の凡例がある。テキストと矢印サイズを併用しているため色単独ではないが、ホーム／マップ上の凡例ブロックとして画面面積を消費している。
4. **V1（絵文字・記号の扱い）／未確定値ルール**:
   - `Sources/TideCurrent/TideCurrentApp.swift:677,1099`・`Sources/TideCurrent/CatchLogView.swift:119`: `↗ 上げ潮　↘ 下げ潮` で矢印記号を使用。絵文字の乱用ではないが、C1の「説明は開く中へ」に照らすと `TideCurrentApp.swift:677` は常時露出の補助説明になっている。
   - `Sources/TideCurrent/Subscriptions.swift:35,158,166-170,203-205,212-216`・`Resources/TideCurrent.storekit:26,45,53,67`: 未確定価格から「仮」表示を外した点（既知問題 #1）。

### 問題が見当たらなかった項目（調査済み）

- **紺のグラデーション・光る線（V1）**: `Sources/` 全体に `Gradient`（`Linear`/`Radial`/`Angular`）・`shadow`・`blur`・`glow`・紺色グラデーション背景の記述は 0 件。
- **絵文字の多用（V1）**: `Sources/` 内に絵画的絵文字の使用は 0 件（SF Symbols と標準テキスト中心）。
- **押す所のサイズ・影の付け方（P1）**: 主要ボタン・行は `.frame(minHeight: 44)` を広く徹底しており、押せない札（`daylight.tideName` カプセル `TideCurrentApp.swift:247-251` 等）への不要な影付けも見当たらない。

## 対応

| 項目 | 対応 |
| --- | --- |
| 2A 満干潮までの残り時間 | 直した（`Sources/TideCurrent/TideCurrentApp.swift:216`、`Sources/TideDomain/TideTable.swift:94`）。潮流対象外の地点でも最上部に表示し、翌日の最初の満干潮まで数える。Node 検査は `checks/round4.test.mjs:75` と `checks/round4.test.mjs:115`。 |
| 2B ホームの重複と1日の概観 | 直した（`Sources/TideCurrent/TideCurrentApp.swift:300`、`Sources/TideCurrent/TideCurrentApp.swift:351`、`Sources/TideCurrent/TideCurrentApp.swift:765`）。全日の曲線を画面幅に収め、毎時表示と出典をそれぞれ開いて確認できる。Node 検査は `checks/round4.test.mjs:75`。 |
| 4A 料金表示・README | 配布版は App Store の価格と、その価格から計算した月換算額をそのまま表示する（`Sources/TideCurrent/Subscriptions.swift:209`、`Sources/TideCurrent/Subscriptions.swift:226`）。デモ表示、ローカル StoreKit の金額、README の料金案内は既存の設定を使う（`Resources/TideCurrent.storekit:39`、`README.md:46`、`tools/preview/paywall.html:268`）。Node 検査は `checks/polish-r2.test.mjs:364`。 |
| 6A 提出用アプリアイコン | 見送り（採用案の決定と、Xcode によるアセットのビルド確認が必要）。 |
| 6B 提出用スクリーンショットと原稿 | 見送り（提出用の実画像と撮影ガードの確認には Xcode が必要。デモは未確定価格とサンプルデータを明記する）。 |
| 1B 初回のリレー呼び出し | ホーム表示用は取得済みの枠を再利用し、翌日を追加で探すときは午前0〜2時に限る（`Sources/TideDomain/MSILCurrentClient.swift:87`、`Sources/TideDomain/MSILCurrentClient.swift:246`、`Sources/TideCurrent/TideCurrentApp.swift:602`）。有料プランで通知を保存している場合は、起動時にも対象海域の今日と翌日の全日予報を取得する（`Sources/TideCurrent/TideCurrentApp.swift:455`、`Sources/TideCurrent/PaidUpdates.swift:87`）。Node 検査は `checks/polish-r2.test.mjs:57` と `checks/polish-r2.test.mjs:63`。 |
| 1A 地点検索・最寄り提案・無料枠 | 次回 |
| 5A 無料のお気に入り・ウィジェット・釣果地点名 | 次回 |
| 2C 無料で翌日・週末の潮汐を確認 | 直した（`Sources/TideCurrent/TideCurrentApp.swift:84`、`Sources/TideCurrent/TideCurrentApp.swift:467`）。無料は7日先、有料は30日先まで選べる。Node 検査は `checks/polish-r2.test.mjs:28`。 |
| 3A マップの予測日範囲と翌日の満干潮 | 次回 |
| 3B 選択地点を中心にマップを開く | 次回 |
| 4B 購入後に見られる予測と無料・有料の比較 | 直した（`Sources/TideCurrent/Subscriptions.swift:147`）。選択日の東京湾の毎時潮流を有料で確認できることを無料・有料の比較欄に明記した。Node 検査は `checks/polish-r2.test.mjs:327`。 |
| 5B ウィジェットのサイズと通知条件 | 次回 |
| 7A 大きい文字サイズでの満干潮と毎時情報 | 次回 |
| 7B 状態ラベルの色と実機 VoiceOver | 次回 |

既知問題 (1)・(2) は 4A、(4) は 1B で対応。既知問題 (3) の午前0時の回帰テストは批評時点で対応済み。SwiftUI の実表示、StoreKit の購入画面、実際のリレー通信回数は Windows 上の Node 検査では未確認。
