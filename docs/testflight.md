# TestFlight 内部配布の手順（Mac なし）

社内承認が下りるまでは非公開前提です。この手順では **TestFlight の内部テスター（Internal Testing）のみ** にビルドをアップロードし、外部テスターへの配布や App Store への審査提出は行いません。

## 本人が行う 3 ステップ

### 1. Apple Developer Program に登録する
- 登録ページ: https://developer.apple.com/jp/programs/enroll/
- 登録が完了したら、Apple Developer の Identifiers（ https://developer.apple.com/account/resources/identifiers/list ）で App ID `io.github.yutonishimura-v2.tidecurrent` を登録・確認し、**WeatherKit** の Capability と App Service を有効にしてください（App Group `group.io.github.yutonishimura-v2.tidecurrent` とウィジェット用 App ID `io.github.yutonishimura-v2.tidecurrent.widget` も使用します）。

### 2. App Store Connect で API キーを作成する
- 場所: **App Store Connect > Users and Access > Integrations**（日本語UI: ユーザーとアクセス > 統合）
- URL: https://appstoreconnect.apple.com/access/integrations/api
- ロール（アクセス権）: **App Manager** を選択してキーを生成します。
- `.p8` ファイルをダウンロードし（ダウンロードは 1 回限り）、画面に表示される **Key ID** と **Issuer ID** を控えます。
- `.p8` ファイルの内容を Base64 文字列に変換します（例: Windows PowerShell なら `[Convert]::ToBase64String([IO.File]::ReadAllBytes("AuthKey_XXXXXX.p8"))`、macOS なら `base64 -i AuthKey_XXXXXX.p8 | tr -d '\n'`）。

### 3. GitHub リポジトリに 3 つの Secrets を登録する
- 登録ページ: https://github.com/YutoNishimura-v2/tide-current/settings/secrets/actions
- **New repository secret** から次の 3 つをそのままの名前で登録します。
  - `ASC_KEY_ID` : ステップ 2 で控えた Key ID
  - `ASC_ISSUER_ID` : ステップ 2 で控えた Issuer ID
  - `ASC_KEY_P8_BASE64` : ステップ 2 で Base64 変換した `.p8` の文字列

## App Store Connect で最初に 1 回だけ入力するアプリ情報

初回アップロード前に、App Store Connect のマイアプリ（ https://appstoreconnect.apple.com/apps ）で「新規 App」を作成し、以下を入力してください。

| 項目 | 入力内容 |
|---|---|
| 名前（Name） | `潮見表・釣り場の潮汐と潮流` |
| バンドル ID（Bundle ID） | `io.github.yutonishimura-v2.tidecurrent` |
| SKU | 例: `tidecurrent-ios`（アカウント内で一意の識別子） |
| プライマリ言語（Primary Language） | `日本語` |

## ワークフローの起動方法

1. GitHub Actions のワークフローページを開きます: https://github.com/YutoNishimura-v2/tide-current/actions/workflows/testflight.yml
2. 右上の **Run workflow** をクリックし、ブランチ（通常は `main`）を選んで実行します。
   - このワークフローは `workflow_dispatch` 専用であり、`push` では自動実行されません。
   - `ASC_KEY_ID`、`ASC_ISSUER_ID`、`ASC_KEY_P8_BASE64` のいずれかが未設定の場合、最初のステップで不足しているシークレット名を表示して即停止します。
