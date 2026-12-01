# 実画面とタイドグラフBI・魚スイッチの比較 第4回

**結論：ストア準備に入ってよい（YES）。55/70（第3回 50 から +5）。**
有料プランの枠割れと風の訴求が直り、ホームの天気カードに波の高さが大きく出た。第3回の必須4件と撮影成功・55点以上の条件をすべて満たした。ただし本物のストア用スクリーンショットを撮る前に、地図拡大などの最新修正（`b16d0cb`）を撮影へ反映し、「仮のデータ」を実データへ差し替える必要がある。

**撮影**：成功（天気・Pro毎時風の版 `6f830d7`、[実行記録](https://github.com/YutoNishimura-v2/tide-current/actions/runs/46731514189)）。`52f4082`（有料プラン）と `6f830d7`（天気カード・Pro毎時風）は撮影済み。作業側の `b16d0cb`（地図拡大・潮流行の日付整理・釣果潮位）はこの撮影に未収録。

## 直す順（ストア提出までに効く上位3件）

1. **毎時の潮位・潮流**：無料ユーザーにも「風：Proで1時間ごとに表示」を見せ、課金理由を現場で伝える
2. **ホームの天気**：気象庁の波・風に加えて天気・降水確率（Proは現在時刻の風速 m/s）を最初の画面に出す
3. **ストア用実データ**：`b16d0cb` を撮影に反映し、実測・実推算データで「仮のデータ」表示のない本番画像を撮る

| 本アプリ（`6f830d7`） | タイドグラフBI | 魚スイッチ |
| --- | --- | --- |
| ![ホーム](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/8636dabe41ba04cb772d7f52b870fba24eee2b5e/light-home.png) | [グラフと天気の表](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/e5/0c/50/e50c50ff-eb8d-409e-cfc4-e9da145480d0/_U30b0_U30e9_U30d52.png/750x1334bb.jpg) | [Today](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/26/68/f4/2668f4e1-307b-3db3-5b5a-ecfd02da7844/01-today.png/1290x2796bb.jpg) |
| ![1時間ごとの風・潮流（Pro）](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/8636dabe41ba04cb772d7f52b870fba24eee2b5e/light-hourly-wind.png) | [風レーダー](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/91/47/8c/91478c3c-025b-aa78-cb2d-3e3d1d7a8f59/_U98a8_U30ec_U30fc_U30c0_U30fc.png/750x1334bb.jpg) | [釣れやすさグラフ](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/f3/a6/9f/f3a69fe6-9cc3-0121-1b4b-cb78c056e7a0/03-graph.png/1290x2796bb.jpg) |
| ![有料プラン](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/8636dabe41ba04cb772d7f52b870fba24eee2b5e/light-paywall.png) | 掲載画像に購入画面なし | [週末ベストプラン（有料）](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/e0/7c/4a/e07c4a25-e148-4723-6162-fea018d7b04f/05-weekend.png/1290x2796bb.jpg) |

他社の画像は公開リポジトリに入れず、App Store の元画像へのリンクにしている。左右に並べた比較画像はローカルの `C:\ws\app-dev\review\tide-current\real-r4.md` にある。本アプリの画像は `6f830d7` の撮影（`ci-shots` の `8636dab`）に固定している。

[採点・第3回7件の再確認・新規改善5件の詳細](real-r4-detail.md)
