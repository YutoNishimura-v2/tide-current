# 潮流アプリ 第2回レビュー（上位の釣り・潮見表アプリとの比較）

圏外でも東京湾の潮流図を開けるようにし、購入前に同梱データの見本を出した。東京湾の登録釣り場20地点で、潮流の表示・地図・通知・ウィジェットの対象をそろえた。比較は2026年11月26日の国内 App Store 掲載情報と SwiftUI ソースによる。成約・継続利用への影響は推測。

## 比べたアプリ（文章での比較のみ）

- **タイドグラフBI**（天気8位、評価4.6・約5.6万件）。釣り場4,000地点の潮見表や風・波をまとめて確認できる。月350円で翌月以降の潮見表などを使える。地点と日時で購入後の使い道が具体的に分かる。<https://apps.apple.com/jp/app/id1431593126?platform=iphone>
- **アングラーズ**（スポーツ50位、評価4.4・7,305件、アプリ内購入あり）。釣果の写真と地点・天気・潮見表を結び、地図で釣果の分布を確認できる。圏外での釣果保存も掲載している。<https://apps.apple.com/jp/app/id581133214?platform=iphone>

順位は掲載ページのカテゴリ順位。売上順位と競合の実機画面は未確認。

## 差と直し方

「前」は作業開始時（c326460）の行、「後」は今回の行。パスは `Sources/TideCurrent/` からの相対。

| # | 差（前） | なぜ損か | 直したこと（後） |
| --- | --- | --- | --- |
| 1 | 圏外になると潮流マップの地図が消える。`CurrentMapScreen.swift:148-150`。アングラーズは圏外での釣果保存を明示している。 | 釣り場で有料マップを開く理由が失われ、解約につながる。 | 日別キャッシュまたはホームで取得した同日の矢印を端末内の略図に表示する。保存がなければ表示例を出す。`CurrentMapScreen.swift:83-93`、`Sources/TideDomain/MSILCurrentClient.swift:91` |
| 2 | 中継と提供元の障害が同じ文で表示される。`TideCurrentApp.swift:628-630`。 | 何が起きたか分からず、別アプリに移られる。 | 圏外・中継・提供元をそれぞれ1文で伝え、保存からの経過時間と再試行を添える。`TideCurrentApp.swift:600-650` |
| 3 | ホームの潮流が取得失敗で消える。`TideCurrentApp.swift:328-336`。 | 釣り場で開き直すたびに通信を待たされると、日常利用が減る。 | 取得した3時間分を保存し、障害時に復元する。保存に失敗した取得値も表示し、保存時刻は書き込み成功時だけ記録する。`Sources/TideDomain/MSILCurrentClient.swift:59-71`、`TideCurrentApp.swift:308-319` |
| 4 | 対象外の釣り場で矢印が空になり、暫定のグリッド境界は新木場や磯子も除外していた。`CurrentMapScreen.swift:30,93`、修正前の `Sources/TideDomain/MSILCurrentArea.swift:8-14`。タイドグラフBIは地点単位で提供範囲を示している。 | 利用者が購入前に自分の釣り場で使えるか判断できず、既存利用者は通知を止められない。 | 同梱の東京湾20地点を対象にし、ホーム・地図・通知・ウィジェットで共有する。対象外では潮流の対象範囲を表示し、潮汐を表示できるようにする。`PaidUpdates.swift:14-20,138-175`、`CurrentMapScreen.swift:55-68` |
| 5 | 購入前に地図の見本が見えない。`CurrentMapScreen.swift:104-105`、`Subscriptions.swift:142-148`。タイドグラフBIは購入で使える予測期間を具体的に示している。 | 有料の潮流マップで何を確認できるか想像しにくく、購入をためらう。 | 無料画面の「有料プランで見る」と購入画面の料金より前に、同梱データを使った東京湾の潮流図を置く。`CurrentMapScreen.swift:67-75,405-421`、`Subscriptions.swift:140-151` |
| 6 | 地図の矢印を1本ずつ読める読み上げラベルがなく、流速0にも方角が付く。`CurrentMapScreen.swift:290-298`。 | VoiceOver利用者が流れの向きや有無を判断できず、地図を購入する価値が下がる。 | 通常地図と略図の両方で矢印ごとに日本語の方角と流速を読み上げる。流速0は「流れなし、0 ノット」と読む。`CurrentMapScreen.swift:242-248,426-445`、`TideCurrentApp.swift:691-698` |
| 7 | 潮流に海しるの非保証文がなく、潮汐の出典は詳細を開く必要がある。`CurrentMapScreen.swift:156`、`TideCurrentApp.swift:416,563`。タイドグラフBIは掲載ページで航海利用の制限を明示している。 | 予測の出どころと利用上の限界が伝わらず、信頼を落とす。 | ホームと地図の潮流に海しる、潮汐に気象庁の出典と非保証・航海不可を添える。`TideCurrentApp.swift:402,508,547-557,673-684`、`CurrentMapScreen.swift:230-232` |
| 8 | ホームで別の予測地点を選んでも、地図の見出しと転流の目印は釣り場に最も近い地点を使う。修正前の `CurrentMapScreen.swift:170,216`。アングラーズは地点にひも付く情報を判断材料として提示している。 | 選んだ地点と地図の値が食い違うと、釣行計画に使えず購入後の信頼を失う。 | 見出しと目印に選択した予測地点を共用する。`TideCurrentApp.swift:362,392`、`CurrentMapScreen.swift:28,212-240` |
| 9 | 満干潮・毎時潮位の両方が空でも、地図では取得成功として表示する。修正前の `CurrentMapScreen.swift:123`。 | 予測を確認できず、どの操作で復帰するかも分からないため、日付指定の有料機能から離脱する。 | ホームと地図で同じ空判定を使い、空なら再試行を表示する。`Sources/TideDomain/TideTable.swift:29`、`TideCurrentApp.swift:274-278`、`CurrentMapScreen.swift:121-123,203-204` |

位置情報を拒否しても「釣り場を選ぶ」から一覧を開ける。`TideCurrentApp.swift:119-135,245-250`

## 確かめたこと・残り

- 個別のソース検査14件が成功。`checks/polish-r2.test.mjs` を `checks/tide-table.test.mjs` から読み込む。全体の検査はランナーで実施する。
- ウィジェットは表示中の予測の出典を表示する。旧版で保存した潮汐は出典の記録がないため、アプリ内の表示へ案内する。`Sources/TideWidget/TideWidget.swift:39-80`
- iOSでのビルド、表示、地図タイル、最大文字サイズ、VoiceOverの読み上げ順は未確認。

## round 3 — 2〜7日目に開く理由

釣行前は通知で動く時刻を知り、出発前はウィジェットで確認する。次の釣行では保存した釣り場へ戻り、帰宅後は前回の釣果と照らし合わせる。以下は掲載情報とソースに基づく判断で、継続率への効果は未計測。

| 所見（修正前の行） | 修正と検査 |
| --- | --- |
| **釣行前**。通知が転流・潮止まりの予測時刻に届くため、移動や仕掛けの準備に使いにくい。タイドグラフBIは当日から先の予測を公開し、釣行前に判断する材料を出している。 `Sources/TideCurrent/PaidUpdates.swift:212,220–225` | 30分前に予約し、釣り場と日本時間の予測時刻を通知する。同じ識別子の旧予約も時刻を比較して更新する。 `Sources/TideDomain/PaidPredictions.swift:24,68`、`Sources/TideCurrent/PaidUpdates.swift:209–234` |
| **ウィジェットの契約期限**。次の転流が契約期限以降でも予測時刻を見せていた。タイドグラフBIは掲載情報で見られる期間を示している。 `Sources/TideDomain/PaidPredictions.swift:120` | 契約期間内の次の転流だけを選ぶ。期限と同時刻、その後、すでに過ぎた転流を検査する。 `Sources/TideDomain/PaidPredictions.swift:124` |
| **ウィジェットの対象範囲**。東京湾外の釣り場を選んだ時も「予測なし」となり、対象外か取得待ちか分からない。タイドグラフBIは釣り場ごとにデータを提示している。 `Sources/TideWidget/TideWidget.swift:84–95` | 転流の対象範囲を「東京湾の釣り場のみ」と表示する。既存の保存データも読み込める。 `Sources/TideCurrent/PaidUpdates.swift:170–175`、`Sources/TideWidget/TideWidget.swift:84–95` |
| **いつもの釣り場**。エリア一覧では選択中の印しかなく、保存済みか名前を照合する必要があった。タイドグラフBIは「マイポイント」で繰り返し見る地点を登録できる。 `Sources/TideCurrent/TideCurrentApp.swift:454–466` | エリア一覧にも保存済みの星を出し、読み上げでは「保存済み」と伝える。選択中はチェックで示す。 `Sources/TideCurrent/TideCurrentApp.swift:460–469` |
| **前回の釣果**。同じ魚種とサイズの記録は一覧から見分けにくい。アングラーズは釣り場と日時を手がかりに過去の釣行を振り返れる。 `Sources/TideCurrent/CatchLogView.swift:78–88` | 魚種とサイズに、日本時間の釣行日と釣り場を添える。 `Sources/TideCurrent/CatchLogView.swift:78–99` |

参照した国内 App Store 掲載情報。[タイドグラフBI](https://apps.apple.com/jp/app/id1431593126?platform=iphone)・[アングラーズ](https://apps.apple.com/jp/app/id581133214?platform=iphone)

東京湾以外の潮流を期待する旧テストを東京湾20地点の確認に変更し、READMEも対象範囲に合わせた。毎時予測を追加取得する場合は、ファイルの古い更新時刻を引き継がず、保存の結果で時刻を決める。 `checks/personal-features.test.mjs:103`、`README.md:37`、`Sources/TideDomain/MSILCurrentClient.swift:224–249`

対象チェックは28件成功。通知の配信・ウィジェット・一覧の実機表示は未確認。 `checks/personal-features.test.mjs:113–151`
