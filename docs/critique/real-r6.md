# 実画面とタイドグラフBI・魚スイッチの比較 第6回

**結論：57/70（第5回 57 から ±0）。クリップ修正・Pro案内・無料風速のコード修正（`2b7d2a6`・`ff4944b`）は `main` に入ったが、`iOS screenshots` が #26〜#31 まで6連続で赤のため最新緑画像は `37a209ad` のままで、撮影上は変化なし。**

**撮影**：
- **最新の成功実行（画像元）**：**`bfaf7f1` の `iOS screenshots #25`**（[実行 46741493961](https://github.com/YutoNishimura-v2/tide-current/actions/runs/46741493961)、画像コミット `37a209ad2d2531100f1384d36d22382058eccc03`）。
- **最新の失敗実行（赤）**：
  - `2b7d2a6`（`fix(tide): get ci-shots green for the free Pro wind offer and stop clipping`）の `iOS screenshots #30`（[実行 46772593083](https://github.com/YutoNishimura-v2/tide-current/actions/runs/46772593083)）：`Status: Failure`、`Build and capture screens` が `Process completed with exit code 1.`。
  - `ff4944b`（`feat(tide): sharper paywall benefits, free current wind on home, trim...`）の `iOS screenshots #31`（[実行 46774941851](https://github.com/YutoNishimura-v2/tide-current/actions/runs/46774941851)）：`Status: Failure`、`Build and capture screens` が `Process completed with exit code 1.`。`ci-shots` ブランチ先端 `index.md` は `失敗 ff4944b193565778db3d8f7c72609dafefd347ff` / `- 実行URL: https://github.com/YutoNishimura-v2/tide-current/actions/runs/46774941851` / `- 失敗ステップ: Build and capture screens` / `## エラー行 (該当行なし)`。

## 直す順（お金を払う人への効き目上位3件）

1. **撮影CI復旧＋`風：仮のデータ` 解消**：#26〜#31 連続失敗の `Build and capture screens` を緑化し、`WeatherKitWindClient.swift` L28-30 が `ScreenshotDemo.enabled` 時に `isSample: true` を返す問題を直して `風：仮のデータ` を消す
2. **ホーム最上段に「今日の時合（狙い目時間帯）」を追加**：魚スイッチの「今日のおすすめ時間帯」に対抗し、潮位＋潮流＋風から「いつ行けば釣れるか」を1行ハイライトする
3. **潮汐グラフへの風・転流アイコン統合**：タイドグラフBI・魚スイッチと同様に、1日の潮汐曲線上で転流・風速の変化を一目で追えるようにする

| 本アプリ（`37a209ad`） | タイドグラフBI | 魚スイッチ |
| --- | --- | --- |
| ![ホーム](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/37a209ad2d2531100f1384d36d22382058eccc03/light-home.png) | [グラフと天気の表](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/e5/0c/50/e50c50ff-eb8d-409e-cfc4-e9da145480d0/_U30b0_U30e9_U30d52.png/750x1334bb.jpg) | [Today](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/26/68/f4/2668f4e1-307b-3db3-5b5a-ecfd02da7844/01-today.png/1290x2796bb.jpg) |
| ![1時間ごとの風・潮流（Pro）](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/37a209ad2d2531100f1384d36d22382058eccc03/light-hourly-wind.png) | [風レーダー](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/91/47/8c/91478c3c-025b-aa78-cb2d-3e3d1d7a8f59/_U98a8_U30ec_U30fc_U30c0_U30fc.png/750x1334bb.jpg) | [釣れやすさグラフ](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/f3/a6/9f/f3a69fe6-9cc3-0121-1b4b-cb78c056e7a0/03-graph.png/1290x2796bb.jpg) |
| ![潮流マップ](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/37a209ad2d2531100f1384d36d22382058eccc03/light-map-plus-3h.png) | 掲載画像に購入画面なし | [週末ベストプラン（有料）](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/e0/7c/4a/e07c4a25-e148-4723-6162-fea018d7b04f/05-weekend.png/1290x2796bb.jpg) |

他社の画像は公開リポジトリに入れず、App Store の元画像へのリンクにしている。左右に並べた比較画像はローカルの `C:\ws\app-dev\review\tide-current\real-r6.md` にある。

[採点・第5回6件の再確認・新規改善6件・ストア画像計画の詳細](real-r6-detail.md)
