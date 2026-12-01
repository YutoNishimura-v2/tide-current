# 実画面とタイドグラフBI・魚スイッチの比較 第3回

**結論：まだストア準備に入らない（NO）。50/70（第2回 47 から +3）。**
有料プランの料金とボタンは最初の画面に入った。ただ、新しく足した有料の「釣り場ごとの1時間ごとの風」が、有料プランの画面にも撮影にも出てこない。

**撮影**：成功（天気を入れた版 2e013ce、[実行記録](https://github.com/YutoNishimura-v2/tide-current/actions/runs/46656635555)）。

## 直す順（上の3つで 55/70 を狙う）

1. **有料プラン**：見出しと一覧に「釣り場ごとの1時間ごとの風」を足す
2. **有料プラン**：購入ボタンが料金の枠を割っている。ボタンを下端に固定する
3. **ホームの天気**：「南の風 後 北の風」だけ。波の高さを気象庁の文のまま大きく出す

| 本アプリ（2e013ce） | タイドグラフBI | 魚スイッチ |
| --- | --- | --- |
| ![ホーム](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/3c6a7e9ab8dfc0924df25eb7041eb36b04ef6fd0/light-home.png) | [グラフと天気の表](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/e5/0c/50/e50c50ff-eb8d-409e-cfc4-e9da145480d0/_U30b0_U30e9_U30d52.png/750x1334bb.jpg) | [Today](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/26/68/f4/2668f4e1-307b-3db3-5b5a-ecfd02da7844/01-today.png/1290x2796bb.jpg) |
| ![潮流マップ](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/3c6a7e9ab8dfc0924df25eb7041eb36b04ef6fd0/light-map-plus-3h.png) | [風レーダー](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/91/47/8c/91478c3c-025b-aa78-cb2d-3e3d1d7a8f59/_U98a8_U30ec_U30fc_U30c0_U30fc.png/750x1334bb.jpg) | [釣れやすさグラフ](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/f3/a6/9f/f3a69fe6-9cc3-0121-1b4b-cb78c056e7a0/03-graph.png/1290x2796bb.jpg) |
| ![有料プラン](https://raw.githubusercontent.com/YutoNishimura-v2/tide-current/3c6a7e9ab8dfc0924df25eb7041eb36b04ef6fd0/light-paywall.png) | 掲載画像に購入画面なし | [週末ベストプラン（有料）](https://is1-ssl.mzstatic.com/image/thumb/PurpleSource221/v4/e0/7c/4a/e07c4a25-e148-4723-6162-fea018d7b04f/05-weekend.png/1290x2796bb.jpg) |

他社の画像は公開リポジトリに入れず、App Store の元画像へのリンクにしている。左右に並べた比較画像はローカルの `C:\ws\app-dev\review\tide-current\real-r3.md` にある。本アプリの画像は 2e013ce の撮影（ci-shots の 3c6a7e9）に固定している。

[採点・直す7件・開いた画像の一覧](real-r3-detail.md)
