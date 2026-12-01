# 潮見表の提出前確認

## 海しるの接続

海しるにキャッシュと中継の可否を確認し、東京湾の潮流リレーに個別キーを登録します。アプリのInfo.plistにはリレーのURLを入れます。潮位と他海域の取得範囲、プライバシー回答と方針は本番の提供内容に合わせます。提出前に署名済みのビルドで、予測、通知、取得失敗時の表示を確認します。[潮流リレーのデプロイ手順](relay.md) · [海しるAPI利用規約](https://portal.msil.go.jp/agreement)

## 法務公開と掲載原稿

- 公開リポジトリの **Settings → Pages** で、本番ブランチと `/docs` を公開元に設定します。現行のリンクは `yutonishimura-v2/tide-current` に公開する場合の予定値です。公開先が異なる場合はアプリと原稿のURLを差し替えます。プライバシーポリシー、利用規約、サポート窓口がログインせずに開くことを確認し、プライバシーの問い合わせを非公開で受け付けられる連絡先を方針に掲載します。[GitHub Pagesの公開元設定](https://docs.github.com/ja/pages/getting-started-with-github-pages/configuring-a-publishing-source-for-your-github-pages-site)
- App Store Connectの「プライバシーポリシーURL」には公開したポリシーを、「サポートURL」には確認済みの窓口を入力します。標準使用許諾契約を使用します。[公開予定のプライバシーポリシー](https://yutonishimura-v2.github.io/tide-current/legal/privacy.html) · [Apple標準使用許諾契約](https://www.apple.com/legal/internet-services/itunes/dev/stdeula/)
- [日本語の掲載原稿](app-store/metadata.ja.json) を使用します。「新機能」は初回の入力欄に表示される場合のみ使用します。写真・スクリーンショットは現行ビルドから取得し、確定価格（月額¥350・年額¥3,500）が表示され、開発用表示が入っていないことを確認します。[審査メモ](app-store/review-notes.ja.md) · [プライバシー回答案](app-store/app-privacy.ja.md) · [アイコン制作指示](app-store/icon-brief.ja.md)
- 原稿更新時に `node checks/app-store-metadata.mjs` を実行します。副題は30字以内、キーワードは100字以内かつUTF-8で100バイト以内を検査します。この検査はランナーの既存テストにも含まれます。

## App Store Connectと署名

- バンドルIDはアプリが `io.github.yutonishimura-v2.tidecurrent`、ウィジェットが `io.github.yutonishimura-v2.tidecurrent.widget`。両方に `group.io.github.yutonishimura-v2.tidecurrent` を付け、同じチームで署名します。初回提出では `CATCH_CLOUDKIT_CONTAINER` を空のままにします。[App Groupsの登録](https://developer.apple.com/help/account/identifiers/register-an-app-group/)
- アプリのバンドルID `io.github.yutonishimura-v2.tidecurrent` に対し、Apple Developer Portal の Identifiers で **WeatherKit** の Capability と App Service を有効化します（Xcode プロジェクト生成時は `project.yml` の `com.apple.developer.weatherkit` で付与されます）。[App Services](https://developer.apple.com/help/account/reference/app-services/)
- 同じサブスクリプショングループに `io.github.yutonishimura-v2.tidecurrent.pro.monthly` と `io.github.yutonishimura-v2.tidecurrent.pro.yearly` を作ります。日本語の表示名・説明、確定価格（月額¥350・年額¥3,500、自動更新サブスクリプションのみ）、審査用画像、年額の14日間の無料体験を設定し、初回バージョンに両方を添付します。[最初のアプリ内課金の提出](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-an-in-app-purchase/)
- [ ] 選ばれた1024 × 1024 pxのPNGを `Sources/TideCurrent/Assets.xcassets/AppIcon.appiconset` のiOS共通画像として登録し、`project.yml` のアプリターゲットの `ASSETCATALOG_COMPILER_APPICON_NAME` を `AppIcon` に戻します。現在はアイコンを選ぶまで空欄にしています。[アイコン制作指示](app-store/icon-brief.ja.md)
- Appleの提出要件を満たすXcodeで `xcodegen generate` を実行し、アプリとウィジェットを署名します。版は `1.0.0`、ビルドは `1` です。再アップロード時は `project.yml` の `CURRENT_PROJECT_VERSION` を増やします。Releaseでアーカイブを作成し、アプリアイコンを確認します。[提出要件](https://developer.apple.com/news/upcoming-requirements/)
- アーカイブでアプリ本体とTideDomainフレームワーク内の `PrivacyInfo.xcprivacy`、アプリとウィジェットの版・ビルド番号、個別キーが含まれていないことを確かめます。XcodeのOrganizerでプライバシーレポートとアップロード検証を確認します。[プライバシーレポート](https://developer.apple.com/documentation/bundleresources/describing-data-use-in-privacy-manifests)
- TestFlightでライト・ダークの起動画面、二つのサンドボックス商品の価格と購入、復元、ウィジェット、実データを使った通知、設定と購入画面の法務リンクを確認してから提出します。[TestFlight](https://developer.apple.com/testflight/) · [サンドボックステスト](https://developer.apple.com/documentation/storekit/testing-in-app-purchases-with-sandbox)
