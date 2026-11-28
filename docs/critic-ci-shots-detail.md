# 潮見表の実画面比較

2026年11月28日。撮影元は iOS スクリーンショットの成功コミット `c901e2ac98093b5c4da72d58f33fdf7bc6d420ee`。公開されたライト5枚・ダーク5枚をすべて開いた。画像のアプリ画面はシミュレータで描画されたもので、2026年11月26日の潮位・潮流は撮影用のデモ。Swiftの修正箇所は作業ベース `67e98d0` で確認した。 [撮影一覧](https://github.com/YutoNishimura-v2/tide-current/blob/ci-shots/index.md) · [撮影手順](https://github.com/YutoNishimura-v2/tide-current/blob/c901e2ac98093b5c4da72d58f33fdf7bc6d420ee/Tests/TideCurrentScreenshots/ScreenshotTests.swift)

主比較は国内の「タイドグラフBI」。4,000地点の訴求、地点画面、釣り場地図の掲載画像を開いた。潮流の時刻操作は日本ストア掲載のPredictCurrent、釣果を振り返る画面はアングラーズで補った。価格の比較はタイドグラフBIの日本ストア説明文を根拠とする。 [タイドグラフBIの掲載ページ](https://apps.apple.com/jp/app/id1431593126) · [4,000地点の掲載画像](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/d2/83/ee/d283ee4e-eb58-0b2c-fde6-665685517d32/_U6700_U521d2.png/750x1334bb.jpg) · [PredictCurrentの掲載ページ](https://apps.apple.com/jp/app/id6468610449) · [アングラーズの掲載ページ](https://apps.apple.com/jp/app/id581133214)

## 画面ごとの比較

| 画面 | 明暗で確認したこと | 参考画像・掲載情報との比較 |
| --- | --- | --- |
| ホーム | 両方で若洲海浜公園の「次の干潮まで 2時間39分」が最初に読める。釣り場選択・保存、予測日、大潮、日の出・日の入がその下に続き、曲線は画面下端まで来る。赤い「現在」と山谷は識別できるが、図に時刻の目盛りがなく、山谷以外の時刻を見積もりづらい。 [light-home.png](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/ci-shots/light-home.png) ／ [dark-home.png](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/ci-shots/dark-home.png) | BIの三崎漁港は、0〜24時の軸と満干潮の時刻・潮位、日付送り、次の満潮までの残りを一画面に収める。情報密度はBIが高く、本アプリは答えが上にある点で速い。移したいのは軸と短い日付操作。 [BIの地点画面](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/e5/0c/50/e50c50ff-eb8d-409e-cfc4-e9da145480d0/_U30b0_U30e9_U30d52.png/750x1334bb.jpg) |
| 潮流カード詳細 | 両方で潮位の谷は11:39・53 cm、潮流は09:00に0.11ノット、10:00に0.07、11:00に0.00で「潮止まり」。干潮と潮止まりの違いを読み取れる材料はあるが、別々のブロックを視線で照合する必要がある。11:00の0.00にも矢印が残り、各行で日付・日本時間を繰り返す。 [light-current-detail.png](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/ci-shots/light-current-detail.png) ／ [dark-current-detail.png](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/ci-shots/dark-current-detail.png) | BIのグラフと下の時間別情報は横位置で時刻を照合できる。参考画像の風向の矢印は風の情報。本アプリの潮流と比較するのは時刻の配置。 [BIの地点画面](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/e5/0c/50/e50c50ff-eb8d-409e-cfc4-e9da145480d0/_U30b0_U30e9_U30d52.png/750x1334bb.jpg) |
| 潮流マップ | 両方で11月26日12:00、潮止まり・転流、南南西へ0.06ノットが見える。0〜23時のレールは中間目盛りがなく、早送りと再生はアイコンのみ。湾の略図に釣り場ピンと照準が近接し、表示された南南西がどちらの地点を指すかを地図上の文字で確かめにくい。ダークの黒い矢印台座は陸の黒に溶けやすい。 [light-map-plus-3h.png](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/ci-shots/light-map-plus-3h.png) ／ [dark-map-plus-3h.png](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/ci-shots/dark-map-plus-3h.png) | BIの地図は地名とピンを位置合わせできる釣り場選択の見本。PredictCurrentは日付・時刻・タイムゾーン表示と再生・時刻操作を地図下端に寄せ、流れを見る面積を確保する。本アプリは方角を日本語で直接読め、流速を矢印の太さ・大きさでも表す。 [BIの釣り場地図](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/67/bb/aa/67bbaa63-f225-5465-e569-53357c224584/_U30de_U30c3_U30d7.png/750x1334bb.jpg) · [PredictCurrentの潮流地図](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource211/v4/11/01/51/110151da-7dd5-a742-d3ea-cfa1253a3937/08b1d865-4282-48e2-b483-11da185f37f0_Frame_2487.jpg/392x696bb.jpg) |
| 釣果の入力 | 両方で11月26日9:00、若洲海浜公園、アジ、1匹と保存ボタンが初期表示に収まる。写真・メモには任意表示があり、サイズ欄には薄い「cm」だけがあり、必須項目だと分かりづらい。現行の保存処理ではサイズが必要。選んだ日時・地点と一緒に何の潮の情報が残るかも画面からは読めない。見本は有料状態。 [light-catch-entry.png](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/ci-shots/light-catch-entry.png) ／ [dark-catch-entry.png](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/ci-shots/dark-catch-entry.png) | アングラーズは記録後の画面で潮位・潮名と、潮位曲線上の釣果時刻を同時に見せる。掲載画像で比較できるのは保存結果の伝え方。入力の手数や必須項目の直接比較は未確認。 [アングラーズの釣果詳細](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/74/17/82/741782c8-8fc3-197c-91f7-408f336fc9ad/app_store_5.5inch-5.png/392x696bb.png) |
| 有料プラン | 両方で「東京湾の転流を、潮流マップと30分前通知でつかむ」、09時の略図、出典・注意書き、無料20地点・7日先と有料30日先の違いが読める。初期表示内に料金・更新周期・購入操作が入らず、追加地域の説明も下端で続く。有料30日先の潮汐と東京湾限定の潮流の区別は、項目を読み進めて分かる。 [light-paywall.png](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/ci-shots/light-paywall.png) ／ [dark-paywall.png](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/ci-shots/dark-paywall.png) | BIの先頭画像は提供範囲を「4,000ヶ所」で即座に伝える。掲載文では「1ヶ月350円」と、過去・翌月以降の閲覧、広告非表示を続けて提示する。BIの実際の購入画面、無料体験条件や復元ボタンの配置は未確認。 [BIの先頭画像](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/d2/83/ee/d283ee4e-eb58-0b2c-fde6-665685517d32/_U6700_U521d2.png/750x1334bb.jpg) · [日本ストアのサポーター説明](https://apps.apple.com/jp/app/id1431593126) |

## 優先順のSwift修正

| 順位 | 修正箇所と変更 | 確認条件 |
| --- | --- | --- |
| 1 | `CurrentMapScreen.swift` の `hourControls` と `mapReading` を地図に接した一つの操作領域にする。選択日・時刻・日本時間、基準点の方角と流速を並べ、6時・12時・18時の目盛りと「＋1時間」を出す。 `DemoBayMap.swift` とライブ地図で、釣り場ピンと基準点の形を地図横のラベルと対応させる。 | 09:00から3回進めたとき、12:00・基準点・南南西0.06ノットが地図と同時に明暗で読める。複数の地点でピンが接近しても凡例で区別でき、拡大文字とVoiceOverでも時刻を動かせる。 |
| 2 | `TideCurrentApp.swift` のホームと `UnifiedTideCurrentSection` で、カウントダウンの直下に釣り場・予測日・潮名の短い行と24時間の曲線を置く。軸に節目の時刻を入れ、日の出・日の入と毎時表は開ける詳細へ。 | 明暗の初期表示で現在位置、次の干潮、夕方の満潮を一緒に読める。狭い画面と拡大文字で目盛り・満干潮ラベルが重ならず、予測日・地点を切り替えられる。 |
| 3 | `Subscriptions.swift` の `Paywall` で東京湾の価値訴求に続けて、選択プランのStoreKit料金・請求周期・条件付き体験・購入操作を置く。略図と機能内訳は下へ。無料範囲、東京湾限定の潮流、追加地域の潮汐を短い行で区別する。 | 明暗の初期画面で価格、周期、主な対象範囲を確認できる。年額の体験対象・対象外、月額、料金取得失敗、復元をStoreKitテストで確認する。承認済みの国内価格は月350円・年3,500円。 |
| 4 | `CatchEntryView.swift` の地点ピッカーでホームの釣り場名を無料でも候補・初期値にする。必須のサイズに入力例と必須表示を加え、保存後は `CatchLogView.swift` で日時・地点とひも付いた潮位を先に見せる。潮位なしでの保存結果と理由も伝える。 | 無料・有料で若洲を選び直さずに、必須項目を入力して保存し、場所名を見返せる。日時変更時に古い潮位を付けず、潮位取得に失敗しても釣果と入力が失われない。 |
| 5 | `TideCurrentApp.swift` の `CurrentSection` を「時刻／向き／ノット」の行へ圧縮し、日付・日本時間は一覧の見出しで一度だけ示す。潮位と潮流のラベルを明記し、0.00で潮止まりの行は矢印を止まりの記号に変える。 | 09:00・10:00・11:00の違いと11:39の干潮を読み違えず、開いた明暗の詳細で方向と単位をVoiceOverでも確認できる。 |

## UI-RULES監査

| 規則 | 判定と証拠 |
| --- | --- |
| C1・C2 | 一部不適合。ホーム先頭の残り時間は主役が明確。予測日のカードには日付・潮名・日の出入が並ぶ。有料の無料説明（空白を除き32字）と直後の有料説明が同じカードに並ぶ時点で合計40字を超え、詳細が初期表示を占める。地図のイベント凡例は記号と名前、速度凡例は矢印の大きさと数値範囲で読める。40字は画像上の文字を確認した判定で、秘書のWeb用検査をSwiftUIに適用した結果ではない。 |
| V1・V2・V3 | V1は確認範囲で適合。ネイティブの明暗配色、実線・破線と文字で意味を示す。V2は撮影サイズで主要ラベルに意図しない文字重なりを確認できない。ホームのグラフ下端と有料の次の行はスクロール範囲。ピンと基準点の近接は判読上の課題。V3のWeb用トークン検査は対象外。SwiftUIの余白統一や狭幅・拡大文字は未検証。 |
| G4・G5 | G4は一部不適合。地図の前に日付・潮汐・操作の縦領域があり、略図が画面下半分に寄る。G5は一部適合。潮止まりと転流は線とひし形、速度は色と大きさ。釣り場ピンと照準は形が違うが、近接すると意味を見分けにくい。 |
| I1〜I3・P1〜P2 | 釣果の保存ボタンは明暗で見える。入力保持、保存失敗の通知、読み込み・オフライン、キーボード表示時のタップ範囲と購入・破棄時の確認は未判定。地図の再生と＋1時間はソース上44pt以上。ほかの操作の実タップ領域は未計測。 |
| W1 | 明暗10枚と販売中アプリの掲載画像を目視比較。最も弱い初期画面は有料プランの5/10。価格と請求周期が初期表示に入らないため。動画や実機を要する項目は未判定。 |

## 既存7軸での採点

10点満点。既存の軸と単純平均を引き継いだ。操作未確認の軸は暫定。 [前回の評価](critic-r6.md)

| 軸 | 前回 | 今回 | 根拠 |
| --- | ---: | ---: | --- |
| 初めの1分 | 6 | 6 | ホームで選択地点と答えを発見しやすい。未設定から地点選択までの手数・待ち時間は未測定。 |
| 地点画面 | 6 | 7 | 干潮までの残りと潮名が見える。24時間の読解には曲線の位置と目盛りが課題。 |
| メイン画面：潮流マップと毎時ストリップ | 7 | 7 | 時刻・方角・流速とイベントの印がある。基準点の識別と中間時刻を探す手間が残る。 |
| 課金導線・ペイウォール | 5 | 5 | 無料・有料の価値は明記。初期表示では料金・周期が見えない。 |
| 2〜7日目の継続利用 | 5 | 6 | 地点保存と名前付き釣果入力を確認。再訪、無料での地点選択、ウィジェット・通知の動作は未確認。 |
| ストア提出準備 | 5 | 6 | 明暗10枚の撮影に成功。デモ表示と、初期画面で料金が見えない点が掲載画像の制約。提出・審査は未判定。 |
| アクセシビリティ | 7 | 7 | 明暗で主要文字を読め、図に記号と文字もある。文字拡大、VoiceOver、コントラスト比は未計測。 |
| 合計 | 41/70 | **44/70（6.3/10）** | 最も弱い画面は5/10。 |

撮影時の試験は、潮流カード展開、地図で09:00から1時間送り3回で12:00、釣果入力の保存ボタン表示、無料地図から有料プラン表示、スクロール後の購入ボタンの存在とデモでの無効化を確認する。今回の目視で確認した範囲は、その撮影のPNGとストア掲載画像。地図のドラッグ・再生・日跨ぎ・ライブ地図、釣果の保存と再表示、購入と復元・本番価格取得、通知、実機の屋外視認性、参考アプリの操作は未確認。
