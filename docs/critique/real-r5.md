# 実画面とタイドグラフBI・魚スイッチの比較 第5回

**結論：57/70（第4回 55 から +2）。地図拡大と潮流・釣果入力の改善が撮影に反映された一方、Pro風案内・天気要約（`fb1525d`）が撮影CIで落ちて未収録、かつ「仮のデータ」が残っている。**

**撮影**：最新の成功実行は **`bfaf7f1` の `iOS screenshots`**（[実行 46741493961](https://github.com/YutoNishimura-v2/tide-current/actions/runs/46741493961)、画像コミット `37a209ad2d2531100f1384d36d22382058eccc03`）。第4回で未収録だった `9d1bf03`（地図拡大・潮流行整理・釣果潮位）は収録済み。続く `fb1525d`（無料Pro風案内・天気要約・地図風表示）は [実行 46750338334](https://github.com/YutoNishimura-v2/tide-current/actions/runs/46750338334) が `hourly-wind-pro-offer` 未検出で失敗し未収録、釣果まとめ（`4e662c3`）はローカル未反映、撮影デモは依然 `仮のデータ` のまま。

## 直す順（お金を払う人への効き目上位3件）

1. **撮影CI復旧＋`仮のデータ`解消**：`ScreenshotTests.swift` の `hourly-wind-pro-offer` 検出失敗を直し、`ScreenshotDemo.swift` に実データを入れて「仮のデータ」を消す
2. **毎時ストリップ左右端のクリップ修正**：`light-hourly-wind.png` の `06時`（`3.1m/s`）と `12時`（`5.3m/s`）の文字切れを `slotWidth` 拡大等で解消する
3. **潮流マップ凡例の下端クリップ修正**：`light-map-plus-3h.png` の `1-2未満`・`2以上` が画面下端で切れるため、凡例を1行横並びに圧縮する

| 本アプリ（`37a209ad`） | タイドグラフBI | 魚スイッチ |
| --- | --- | --- |
| ![ホーム](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/37a209ad2d2531100f1384d36d22382058eccc03/light-home.png) | [グラフと天気の表](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/e5/0c/50/e50c50ff-eb8d-409e-cfc4-e9da145480d0/_U30b0_U30e9_U30d52.png/750x1334bb.jpg) | [Today](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/26/68/f4/2668f4e1-307b-3db3-5b5a-ecfd02da7844/01-today.png/1290x2796bb.jpg) |
| ![1時間ごとの風・潮流（Pro）](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/37a209ad2d2531100f1384d36d22382058eccc03/light-hourly-wind.png) | [風レーダー](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/91/47/8c/91478c3c-025b-aa78-cb2d-3e3d1d7a8f59/_U98a8_U30ec_U30fc_U30c0_U30fc.png/750x1334bb.jpg) | [釣れやすさグラフ](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/f3/a6/9f/f3a69fe6-9cc3-0121-1b4b-cb78c056e7a0/03-graph.png/1290x2796bb.jpg) |
| ![潮流マップ](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/37a209ad2d2531100f1384d36d22382058eccc03/light-map-plus-3h.png) | 掲載画像に購入画面なし | [週末ベストプラン（有料）](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/e0/7c/4a/e07c4a25-e148-4723-6162-fea018d7b04f/05-weekend.png/1290x2796bb.jpg) |

他社の画像は公開リポジトリに入れず、App Store の元画像へのリンクにしている。左右に並べた比較画像はローカルの `C:\ws\app-dev\review\tide-current\real-r5.md` にある。

[採点・第4回5件の再確認・新規改善6件・ストア画像計画の詳細](real-r5-detail.md)
