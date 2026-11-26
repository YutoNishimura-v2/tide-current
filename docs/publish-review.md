# 公開前の認証情報監査

`git ls-files` に載る追跡ファイル70件中70件を確認しました。認証情報そのものに該当する候補は0件です。海しるの購読キーはリレーの環境設定から読み込みます。

作業ツリーを大文字・小文字を区別せず検索し、token、key、secret、password、auth、credential、apiKey、subscriptionKey を含む代入先と、名前付き引数やテストの引用を確認しました。表では6文字を超える値を先頭4文字までに短縮し、変数参照は由来が分かる形で残しています。

| ファイルと行 | 引用（マスク済み） | 判定 |
| --- | --- | --- |
| `.github/workflows/screenshots.yml:26` | `persist-credentials: false` | GitHub Actionsの設定値 |
| `.github/workflows/screenshots.yml:48` | `key: brew…-${{ runner.os }}-…` | CIキャッシュの識別子 |
| `.github/workflows/screenshots.yml:80` | `GH_TOKEN: ${{ github.token }}` | GitHub Actionsが実行時に渡すトークンへの参照 |
| `.github/workflows/screenshots.yml:87` | `encodedBasic="$(printf 'x-ac…:%s' "$GH_TOKEN" \| base64 \| tr -d '\n')"` | 実行時のトークンから値を組み立てるシェル変数 |
| `.github/workflows/screenshots.yml:89` | `http.$GITHUB_SERVER_URL/.extraheader=AUTHORIZATION: basic $encodedBasic` | 認証ヘッダーを設定するシェル変数への参照 |
| `checks/polish-r2.test.mjs:60` | `assert.match(client, /func cachedMap[\s\S]+?if let daily = await Self\.hourlyCache\.snapshot\(key: key\) \{ return daily \}[\s\S]+?snapshot\(key: "rece…"\)[\s\S]+?let prefix = day\.replacingOccurrences\(of: "-", with: ""\)\s+let predictions = recent\.predictions\.filter \{ \$0\.time\.hasPrefix\(prefix\) \}\s*return predictions\.isEmpty \? nil : \(predictions, recent\.savedAt\)/);` | identifier or header name |
| `checks/polish-r2.test.mjs:108` | `assert.match(updates, /stringArray\(forKey: "curr…"\)/);` | identifier or header name |
| `checks/relay.test.mjs:9` | `const key = 'mock…';` | placeholder |
| `checks/relay.test.mjs:31` | `const env = { MSIL_DAILY_CAP: String(cap), MSIL_SUBSCRIPTION_KEY: key };` | placeholder |
| `checks/relay.test.mjs:204` | `assert.deepEqual(requests[0].init.headers, { 'Ocp-Apim-Subscription-Key': key });` | identifier or header name |
| `checks/relay.test.mjs:213` | ``const headers = { 'X-Upstream-Secret': key, Location: `http…` };`` | placeholder |
| `checks/relay.test.mjs:292` | `/object\(forInfoDictionaryKey: "MSIL…"\)/);` | identifier or header name |
| `checks/relay.test.mjs:294` | `assert.match(tideClient, /object\(forInfoDictionaryKey: "MSIL…"\)/);` | identifier or header name |
| `relay/worker.mjs:137` | `const key = this.env.MSIL_SUBSCRIPTION_KEY;` | shell/CI variable |
| `relay/worker.mjs:178` | `...(port ? {} : { headers: { 'Ocp-Apim-Subscription-Key': key } }),` | identifier or header name |
| `Sources/TideCurrent/Assets.xcassets/Contents.json:2` | `"info": { "author": "xcode", "version": 1 }` | identifier or header name |
| `Sources/TideCurrent/Assets.xcassets/LaunchBackground.colorset/Contents.json:19` | `"info": { "author": "xcode", "version": 1 }` | identifier or header name |
| `Sources/TideCurrent/CatchRecord.swift:55` | `let identifier = Bundle.main.object(forInfoDictionaryKey: "Catc…") as? String` | identifier or header name |
| `Sources/TideCurrent/PaidUpdates.swift:12` | `static let selectedSpotKey = "tide…"` | identifier or header name |
| `Sources/TideCurrent/PaidUpdates.swift:29` | `@Published private(set) var savedIDs = Set(UserDefaults.standard.stringArray(forKey: "curr…") ?? [])` | identifier or header name |
| `Sources/TideCurrent/PaidUpdates.swift:81` | `UserDefaults.standard.set(savedIDs.sorted(), forKey: "curr…")` | identifier or header name |
| `Sources/TideDomain/MSILCurrentClient.swift:24` | `private var relayBaseURL: String { bundle.object(forInfoDictionaryKey: "MSIL…") as? String ?? "" }` | identifier or header name |
| `Sources/TideDomain/MSILCurrentClient.swift:70` | `guard let cached = await Self.hourlyCache.snapshot(key: "rece…") else { return nil }` | identifier or header name（予測キャッシュのファイル名） |
| `Sources/TideDomain/MSILCurrentClient.swift:94` | `guard let recent = await Self.hourlyCache.snapshot(key: "rece…") else { return nil }` | identifier or header name（予測キャッシュのファイル名） |
| `Sources/TideDomain/MSILTideClient.swift:73` | `let base = bundle.object(forInfoDictionaryKey: "MSIL…") as? String ?? ""` | identifier or header name |

`.github/workflows/ios.yml` と `.gitignore` は該当行0件でした。`.github/` の追跡対象はこの2本のワークフローです。追跡ファイル70件は監査文書を追加する前の `git ls-files` の件数です。

## Publication allowlist

監査時点の HEAD からたどれる18コミットについて、対象5ファイルの39種類の内容を確認しました。一致した値は、引用符の内側をエスケープ展開せず UTF-8 のまま SHA-256 で照合しています。各行のコミットは参照箇所と同じ順です。同じコミットの参照箇所はまとめています。

| SHA-256 | ファイルと行 | コミット | 値（先頭4文字） | 判定 |
| --- | --- | --- | --- | --- |
| `9726c4ccdf9740e3fa0ea87958e1b301674739e0d5c9a175595020134ae84231` | `Sources/TideDomain/MSILCurrentClient.swift:70`<br>`Sources/TideDomain/MSILCurrentClient.swift:94` | `d8ea14f8d50f0113680201d1f677c2e92065e086` | `rece…` | 許可。海域ごとの予測キャッシュのファイル名。 |
| `ae03a1692899986f89eeec60585272e8c1dc54abc06e92fa7ca2c7de27e1658a` | `checks/polish-r2.test.mjs:60` | `9996d9bb453dd8bc80a60439c325a0decb92f103` | `rece…` | 許可。予測キャッシュのファイル名を照合するテストの正規表現。 |
| `f930ca9f42beb4372540a3a3a2b7998a5481cee1fd589aa36f3f5d8198d02575` | `.github/workflows/screenshots.yml:87` | `d0702235be9e3d97fd3469d67387d3eb3a00a687` | `$(pr…` | 許可。GitHub Actions が実行時に渡すトークンを使うシェルのコマンド置換。照合値は内側の二重引用符の直前まで。 |
| `7af801a34c905aeac57f1fdf2028437891e760e0f707cc6c8cde74b76725eb20` | `Sources/TideCurrent/TideCurrentApp.swift:265`<br>`Sources/TideCurrent/TideCurrentApp.swift:271` | `41cecc2638e2248702ca5ea0776e6027eb7ee803`<br>`c326460e217292ab67d1110d96a92da1d17a85be` | `\(sp…` | 許可。釣り場と日付から組み立てる潮汐予測の識別子。 |
| `e8e8df5f35fb2ac5fbc7781be3a564347346c1e52bd024a07e1d2d5120c8aada` | `project.yml:36`<br>`project.yml:38`<br>`project.yml:40`<br>`project.yml:52`<br>`project.yml:62`<br>`project.yml:72` | `c91f2c2a29f3c35aca06d0e464c1e7ccfc685481`<br>`c75513a2b5a887ee53e9e180293086038be88d04`<br>`c06e84155139fc829c9f47f3414b2c4574a3cd7a`<br>`e80305602fbd6a31685189a54d4397b5626b1ef0`<br>`f71e966b4f5600b4606a174ae09ddf424d870080`<br>`fbf9d8f7d933b841b48b1fca81a85491054cc713` | `$(MS…` | 許可。Info.plist に渡す Xcode ビルド設定の変数参照。 |
