# 潮見表の公開チェックリスト

提出前です。課金テスト可能なビルドで App Store 審査へ出すまでの残項目と予定日（2026-12-01時点）をまとめました。

- [ ] **【本人のみ】Apple Developer 登録・契約**：本人の Apple Account でログインし、年間登録料の支払い、有料アプリ契約・税務・振込先を完了する（予定：**2026-12-02**／本人による登録・決済が前提、通常1営業日で有効化）。[登録](https://developer.apple.com/programs/enroll/) · [契約・税務・口座](https://appstoreconnect.apple.com/agreements/)
- [ ] **【本人のみ】海しる個別キー申請**：本人名義で申請し、広告なし・一部有料アプリでの潮位・潮流配信とキー管理を確認する（予定：**2026-12-04**／窓口の審査回答待ち2〜3営業日を見込む）。[申請方法](https://portal.msil.go.jp/howtouse) · [利用規約](https://portal.msil.go.jp/agreement)
- [ ] **【本人のみ】App Store Connect・課金商品登録**：ログインしアプリ作成後、自動更新サブスクリプション（月額¥350・年額¥3,500、年額は14日間無料体験）と審査用画像を登録する（予定：**2026-12-03**／Developer契約完了の翌日に設定可能）。[App Store Connect](https://appstoreconnect.apple.com/apps) · [サブスク設定](https://developer.apple.com/help/app-store-connect/manage-subscriptions/offer-auto-renewable-subscriptions)
- [ ] **【本人のみ】WeatherKit 有効化**：Apple Developer の Identifiers で `io.github.yutonishimura-v2.tidecurrent` に WeatherKit の Capability と App Service を有効化する（予定：**2026-12-03**／Developer契約完了後に設定可能）。[App Services](https://developer.apple.com/help/account/reference/app-services/)
- [ ] **【本人のみ】アイコン選択・法務窓口確定**：`docs/icon/candidates/` の3案から1つを選び、問い合わせ先メール・法務URL（GitHub Pages `/docs`）とプライバシー回答を確定する（予定：**2026-12-02**／本人の選択・確定のみで即日反映可）。[アイコン案](icon/candidates.md) · [プライバシー回答案](app-store/app-privacy.ja.md)
- [ ] **【開発側】アイコン組込・StoreKit/署名ビルド**：選択済み1024×1024 PNGの組込、`PrivacyInfo.xcprivacy` 確認、Xcode署名ビルドと本番用ストアスクリーンショットの確定（予定：**2026-12-05**／アイコン確定と海しるキー受領の翌日にビルド完了）。[掲載原稿](app-store/metadata.ja.json)
- [ ] **【本人のみ】TestFlight 購入確認・審査提出**：実機 TestFlight で月額¥350・年額¥3,500のサンドボックス購入・復元を確認し、審査メモ（`docs/app-store/review-notes.ja.md`）を添えて審査提出する（予定：**2026-12-06**／署名ビルド完了の当日〜翌日に実施、Apple審査は通常24〜48時間）。[審査メモ](app-store/review-notes.ja.md) · [TestFlight](https://developer.apple.com/testflight/)

[ビルド・公開設定の詳細](release-checklist-detail.md)
