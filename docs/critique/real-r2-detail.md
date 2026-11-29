# 実画面とタイドグラフBIの比較 第2回（詳細・暫定）

2026年11月29日。第1回は [critic-ci-shots-detail.md](../critic-ci-shots-detail.md)（44/70）。

## 1. 撮影の実行結果（先端）

| 項目 | 内容 |
| --- | --- |
| 実行 | [iOS screenshots #14](https://github.com/YutoNishimura-v2/tide-current/actions/runs/46228585315) |
| コミット | 公開側 `ebd03e7b2701d06e7f55e7aa7068865abe3a7b69`（作業側 `51d2a643db203cb0c89d061f4d879dd4f3879e29`、ホーム直し） |
| 結果 | **失敗**（3分54秒）。失敗ステップは Generate Xcode project |
| 最初のエラー | `::error::Homebrew's files could not be checked inside the macOS sandbox.` `Check Homebrew's sandbox setup and temporary directory permissions, then rerun brew doctor.`（`brew install xcodegen` が失敗。Swiftのビルドまで進んでいない） |
| 直前の成功 | #13 `394c4c625f6c4cd1c1ea8231912f5406128c5ecc`（作業側 `a8cc391`、地図の直し）。同じ手順で成功。同じ `ebd03e7` の「iOS simulator build」#14（macos-15、同じ `brew install xcodegen`）は成功しており、失敗は撮影側の macos-latest 上のHomebrewに限る。原因がイメージの更新かどうかは**推測**（ログにこれ以上の情報がない） |
| 新版のPNG | **なし**。ci-shots は失敗ログに置き換わり、#13のPNGは消えた。#13のうち手元に残ったのは light-home.png と light-map-plus-3h.png の2枚（`tmp/downloads/` のローカル保存） |

**根本原因への直し**（この作業に含めた）：撮影手順がHomebrewに依存していた。XcodeGen 2.49.0 の公式配布物（arm64・x86_64の両対応）をSHA-256で固定して導入し、Homebrewを使わない。

- 新規 `.github/scripts/install-xcodegen.sh`：取得、SHA-256照合（`ae5598b3…5e53`）、展開、PATH追加
- `.github/workflows/screenshots.yml`：Homebrewのキャッシュ手順を「Install XcodeGen」に置換。ログ番号を振り直し
- `.github/workflows/ios.yml`：変更なし（macos-15で成功しているため）
- `.github/scripts/build-ci-failure-index.py`、`checks/ci-screenshots.test.mjs`、`docs/publish-review.md`：消えた手順への参照を削除

`checks/ci-screenshots.test.mjs` と `checks/publication-allowlist.test.mjs` は5件成功（ログ `tmp/ci-tests.log`）。**新しい手順がGitHub上で通るかは未確認**。本作業の取り込みで走る次の撮影で確かめる。

## 2. 実際に開いたストア画像（タイドグラフBI、日本App Store）

現行の掲載8枚（iTunes Lookup `screenshotUrls`）のうち、掲載一覧と一致する次の3枚をダウンロードして開いた。購入画面は掲載8枚にない（先頭画像・Watch・地点・地図・雨雲・警報・風・Watch説明）。

| 画像 | 元URL | 保存先（ローカル） |
| --- | --- | --- |
| 先頭（4,000ヶ所の訴求） | <https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/d2/83/ee/d283ee4e-eb58-0b2c-fde6-665685517d32/_U6700_U521d2.png/750x1334bb.jpg> | `tmp/downloads/0001795929541246-0006-bi-first.jpg` |
| 地点（タイドグラフ） | <https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/e5/0c/50/e50c50ff-eb8d-409e-cfc4-e9da145480d0/_U30b0_U30e9_U30d52.png/750x1334bb.jpg> | `tmp/downloads/0001795929540189-0004-bi-point.jpg` |
| 地図 | <https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/67/bb/aa/67bbaa63-f225-5465-e569-53357c224584/_U30de_U30c3_U30d7.png/750x1334bb.jpg> | `tmp/downloads/0001795929540816-0005-bi-map.jpg` |

## 3. 並べた画像（左：本アプリ、右：BI。同じ高さ、ラベルあり）

比較画像は他社画像を含むため `.gitignore` の `/docs/critique/compare/` に入れ、ローカルだけに置く。

| 画像 | 左の出どころ | 注意 |
| --- | --- | --- |
| `compare/home.png` | シミュレータ撮影 `light-home.png`（#13、`394c4c6`） | ホームの直し（#14）より前の画面 |
| `compare/map.png` | シミュレータ撮影 `light-map-plus-3h.png`（#13、`394c4c6`） | 地図の直しを含む |
| `compare/paywall.png` | `docs/preview/paywall-390.png`（HTML見本） | シミュレータ描画ではない。有料プランのシミュレータ画像は消えて入手不可 |

3枚とも開いて、ラベル（アプリ名・出どころ・BIのURL）と同じ高さを確認した。再作成は `scripts/compare-side-by-side.ps1`（日本語の文言は引数で渡す）と上の元URLで行える。画像はローカル専用のため、取り込み後の `real-r2.md` では画像が表示されない。必要なら作業フォルダの `docs/critique/compare/` をコピーするか、再作成する。

ダーク5枚と、ライトの潮流カード詳細・釣果入力・有料プランのシミュレータPNGは、ci-shots が失敗ログに置き換わり取得できず、**開いていない**。そのため下の採点は、開いた2枚と見本1枚に見えるものだけで動かし、他の軸は第1回の点を据え置く。

## 4. 7軸の採点（10点満点、暫定）

| 軸 | 第1回前 | 第1回 | 今回 | 根拠（開いた画像） |
| --- | ---: | ---: | ---: | --- |
| 初めの1分 | 6 | 6 | 6 | ホームは「次の干潮まで」が最上段。開いたホームのシミュレータ画像は直し前で、直しは未確認 |
| 地点画面 | 6 | 7 | 7 | ホーム（シミュレータ、直し前）では釣り場・予測日・潮名の3枚の後に曲線が来て、曲線の下半分が画面から切れる。BIは軸・満干潮・現在潮位が一画面 |
| メイン画面：潮流マップと毎時ストリップ | 7 | 7 | 8 | 日付と「12:00 日本時間」、「基準点 南南西へ 0.06 ノット」、6・12・18時の目盛りが地図の上に並ぶ。ピンと基準点の重なりが残る |
| 課金導線・ペイウォール | 5 | 5 | 5 | 見本では長い見出しと地図の後に料金。BIは先頭で提供範囲を言い切る。シミュレータ画像は未確認 |
| 2〜7日目の継続利用 | 5 | 6 | 6 | 新しい証拠なし |
| ストア提出準備 | 5 | 6 | 6 | 先端の撮影が失敗中。ただし直しを入れたので据え置き（未確認） |
| アクセシビリティ | 7 | 7 | 7 | 地図の読み上げ追加はソース上のみ。実測なし |
| 合計 | 41/70 | 44/70 | **45/70（6.4/10）** | 最も弱い画面は有料プランの5/10 |

推移は 41 → 44 → 45。地図の直しだけが画像で確認できた。

## 5. 直せるSwift項目（優先順）

| 順位 | 場所と変更 | 受け入れ条件 |
| --- | --- | --- |
| 1 | `Sources/TideCurrent/Subscriptions.swift:141-175` の `Paywall`。「契約期間と料金」と購入ボタンを先頭に近づけ、地図見本は後ろへ。見出しを1行に縮める | 明暗の初期画面（幅390pt）で価格、請求周期、購入ボタンがスクロールなしで見える。年額の体験あり・なし、月額、料金取得失敗、復元をStoreKitテストで確認する |
| 2 | `Sources/TideCurrent/DemoBayMap.swift:95-109` の `CurrentMapPin` と `CurrentMapScreen.swift:219-253`。釣り場ピンと基準点の下に隠れる矢印を避ける（位置をずらす、白縁を付ける） | `map-plus-3h` の明暗で、矢印がピンや照準に隠れない。ピンと照準が重なる地点でも両方の全体が見える |
| 3 | `CurrentMapScreen.swift:280-340` の `hourControls`/`markLegend` と略図の高さ。流速凡例を地図の隅へ入れ、略図下の空白を詰める。略図に地名を3〜5個（若洲、羽田沖、富津など）入れる | 地図・時刻操作・流速凡例が390×844で一画面に収まる（凡例が画面端で切れない）。地名が矢印と重ならない |
| 4 | `Sources/TideCurrent/TideCurrentApp.swift:441-455`（`forecastDayPicker`）と `:789`（`TideDayChart`）。曲線の左上に「現在 ○○cm 上げ／下げ」を出し、日付に前日・翌日ボタンを付ける | ホームの初期画面に、現在潮位、上げ下げ、日付送りが見える。日付送りは1タップで前後の日へ移る。24時間軸の目盛りが重ならない |
| 5 | `CurrentMapScreen.swift:290-295` と `:325-328`。選択時刻の「潮止まり」「転流」が下の凡例と同じ語で並び、どちらが何を指すか分からない。時刻行へ「12:00 潮止まり・転流」と統合し、凡例と区別する | 同じ画面に同じ語が2か所出ない。VoiceOverで選択時刻の状態を1回だけ読み上げる |
| 6 | `Subscriptions.swift:142`。見出しが折り返して「かむ」だけの行ができる。短い1文にする | 幅390ptの明暗・最大文字サイズで、見出しが1〜2行で孤立した行がない |

これとは別に、ホームの直し（`51d2a64`）はシミュレータ画像で未確認。CI復旧後の撮影で、カウントダウン直下に曲線の全体と24時間軸が入るかを開いて確かめる。

## 6. 未確認

- ダーク5枚、ライトの潮流カード詳細・釣果入力・有料プランのシミュレータPNG、先端（`ebd03e7`）のホーム
- BIの実際の購入画面、無料体験条件、復元ボタン（掲載8枚にない）
- 新しいXcodeGen導入手順のGitHub上での成功
