# 潮流・潮位リレー

**要確認**　個別キーで取得した潮流データをサーバーに1時間キャッシュし、一部有料のiOSアプリ利用者に中継してよいか、海しる窓口に確認してください。公開は回答を得てから進めます。契約上のリクエスト上限と集計期間も確認してください。出典と「サービスの内容は、海上保安庁が保証したものではありません」をレスポンスに付け、アプリの設定画面にも表示します。[利用規約](https://portal.msil.go.jp/agreement) · [申請・問い合わせ](https://portal.msil.go.jp/howtouse)

## デプロイ

1. CloudflareアカウントでWorkers Freeと `workers.dev` のサブドメインを設定し、Wranglerでログインします。以下のコマンドはリポジトリのルートで実行します。[Cloudflareダッシュボード](https://dash.cloudflare.com/) · [Wranglerの設定](https://developers.cloudflare.com/workers/wrangler/install-and-update/)

   ```sh
   wrangler login
   ```

2. 確認した海しるの上限から、同じキーの他用途分と余裕を差し引いて日次上限を決めます。リレーは日本時間の午前0時にリセットするため、海しる側の24時間区間が異なる場合は2日分のリレー上限が収まる値にします。短時間の制限も窓口に確認します。`<確認済みの上限>` を正の整数に置き換え、デプロイごとに指定します。未設定では取得を停止します。[Wrangler deploy](https://developers.cloudflare.com/workers/wrangler/commands/workers/#deploy)

   ```sh
   wrangler deploy --config relay/wrangler.toml --var "MSIL_DAILY_CAP:<確認済みの上限>"
   ```

3. 次のコマンドの入力プロンプトで個別キーを登録します。キーをコマンド引数、ファイル、アプリ設定、コミットに書かないでください。キー登録までは `/current` が503を返します。`/tide` の取得には日次上限の設定が必要です。[Workersのシークレット](https://developers.cloudflare.com/workers/configuration/secrets/)

   ```sh
   wrangler secret put MSIL_SUBSCRIPTION_KEY --config relay/wrangler.toml
   ```

4. 発行されたHTTPSのオリジンをアプリターゲットの `MSIL_RELAY_BASE_URL` に設定します。署名済みビルドで東京湾の潮流、選んだ釣り場の潮見表、取得失敗時の表示、アーカイブの `MSILRelayBaseURL` を確認します。サンプルは開発用のシミュレータデモで表示します。潮流は東京湾（海域 `01`）に対応します。

## 気象庁の潮位表

**要確認**　気象庁の潮位表をキャッシュし、出典と加工の明記を添えて有料アプリで再利用できるか確認してください。[気象庁ホームページの利用規約](https://www.jma.go.jp/jma/kishou/info/coment.html)

- `GET /tide?port=TK&year=2027` は許可地点と、日本時間の前年・当年・翌年を受け付けます。公開済みの年版を `https://www.data.jma.go.jp/kaiyou/data/db/tide/suisan/txt/{year}/{port}.txt` から取得します。[テキスト形式仕様](https://www.data.jma.go.jp/kaiyou/db/tide/suisan/readme.html) · [東京・2027年のテキスト](https://www.data.jma.go.jp/kaiyou/data/db/tide/suisan/txt/2027/TK.txt)
- 応答の `days` に、日付、地点名、毎時潮位 `hourly` と満潮・干潮 `events` が入ります。時刻は日本時間の0時からの分、潮位は潮位表基準面からのcmです。値がない欄は省きます。`source` に気象庁の配布URL、`attribution` に出典と加工を示す文が入ります。アプリは潮位を表示する欄に、配布元へのリンク付きで出典を表示します。予測値は天文潮位です。[潮位表](https://www.data.jma.go.jp/kaiyou/db/tide/suisan/index.php)
- 成功した年表は地点・年ごとに、その年が受付範囲を外れる日本時間の元日まで共有キャッシュします。端末は取得できないときに保存済みの潮位表を使い、保存分がなければ取得できない旨を表示します。
- 釣り場ごとに最も近い地点と直線距離（km）をアプリに同梱します。距離は掲載地点の座標を用いた概算です。[釣り場と地点の対応表](../Resources/jma-tide-stations.json) · [気象庁の地点一覧](https://www.data.jma.go.jp/kaiyou/db/tide/suisan/station2027.php)

| 地点記号 | 気象庁の掲載地点 |
| --- | --- |
| `AK` | 明石 |
| `CB` | 千葉港 |
| `G3` | 四日市港 |
| `HM` | 本牧 |
| `HR` | 南風泊 |
| `KW` | 川崎 |
| `KZ` | 木更津 |
| `MO` | 門司 |
| `N1` | 日明 |
| `NH` | 那覇 |
| `NK` | 中城湾港 |
| `QD` | 佐世保 |
| `QL` | 千葉 |
| `QN` | 横須賀 |
| `TA` | 高松 |
| `TB` | 鳥羽 |
| `TI` | 田ノ首 |
| `TK` | 東京 |

## 上限と通信量

- `GET /current?areaCode=01&time=YYYYMMDDhhmm` は日本時間で過去24時間から31日先までを受け付け、指定時刻の毎時0分の値を返します。全利用者の同じ海域・時刻枠の応答を1時間共有します。
- 潮位と潮流の合計で、送信元IPごとに毎分60回までです。日次上限 `MSIL_DAILY_CAP` は気象庁と海しるへの取得試行の合計に適用し、失敗も数えます。日次上限に達してもリレーのキャッシュは利用でき、新たな取得が必要な場合は `429 DAILY_CAP` と `Retry-After` を返します。送信元IPはレート制限に使用し、前の分の記録は次の分のアクセス時に削除します。海しるのキーは潮流の取得に必要です。
- 1,000人が各1日1回ホームを開き、各3枠を取得する想定では、リレーに約3,000件/日です。同日24枠のマップも全員が1回開く想定では、端末のキャッシュを除く最大約27,000件/日です。ホームのみで利用者が毎時に分散するモデルでは、正常応答が有効期間内に共有されると海しるは概算で最大72件/日（24時間 × 各3枠 × 1海域）です。別の日付の閲覧、キャッシュの期限切れ、再取得が増えると件数が増え、最終的には設定した日次上限で止まります。
- Workers Freeはアカウントあたり100,000リクエスト/日、CPU時間10 ms/リクエストです。Durable Objects Freeは100,000リクエスト/日、13,000 GB秒/日、SQLiteは500万行読み取り/日、10万行書き込み/日、ストレージ合計5 GBです。リレーは有効なリクエストごとにDurable Objectを呼び、レート制限のカウンターを更新します。他のWorkerとの合計をダッシュボードで確認してください。[Workers上限](https://developers.cloudflare.com/workers/platform/limits/) · [Durable Objects料金と無料枠](https://developers.cloudflare.com/durable-objects/platform/pricing/)
