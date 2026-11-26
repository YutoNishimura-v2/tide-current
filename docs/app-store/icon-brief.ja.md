# アプリアイコン制作指示

浅緑の地に濃い墨色で、満潮と干潮を示す山と谷を1本の太い曲線で描きます。曲線の振幅と余白で縮小時にも潮の上下が伝わるようにします。フラットな2色で文字、光沢、グラデーション、影を使いません。正方形いっぱいに背景を塗り、角丸はiOSに任せます。

| 用途 | 必要な確認サイズ |
| --- | --- |
| App Store・iOSの単一画像 | 1024 × 1024 px |
| ホーム | 120 × 120、180 × 180 px |
| Spotlight | 80 × 80、120 × 120 px |
| 設定 | 58 × 58、87 × 87 px |
| 通知 | 40 × 40、60 × 60 px |

納品は透明度を含まないsRGBの1024 px PNG。iOS 17以降の単一画像方式で、表の残りは自動生成と縮小時の視認性確認に使います。本人が実物の候補から選んだ後、Xcodeの `AppIcon` アセットに登録し、アーカイブで確認します。

[Appleのアプリアイコンガイド](https://developer.apple.com/design/human-interface-guidelines/app-icons) · [Xcodeのアプリアイコン設定](https://developer.apple.com/documentation/xcode/configuring-your-app-icon)
