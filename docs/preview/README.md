# 390px HTMLプレビュー（推測）

このディレクトリの画像は、Windows 環境で iOS 実機・シミュレータ（Xcode）を使わずに比較を行うための **HTML による近似レンダリング（推測）** です。実際の SwiftUI / iOS 描画とはフォント・余白・コントラスト・スクロール位置が異なります。

## 画像一覧

| 画面 | ファイル | 説明 |
| --- | --- | --- |
| ホーム（潮見表） | [home-390.png](home-390.png) | `ScreenshotDemo` 状態の `TideScreen`（390x844・ライト） |
| 有料プラン | [paywall-390.png](paywall-390.png) | `ScreenshotDemo` 状態の `Paywall`（390x844・ライト） |

## 再生成コマンド

ネットワークや追加インストールは不要です。端末に導入済みの Chrome / Edge（`--headless --disable-gpu`）を使用して再生成します。

```powershell
node tools/preview/render.mjs
```
