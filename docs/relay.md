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

3. 次のコマンドの入力プロンプトで個別キーを登録します。キーをコマンド引数、ファイル、アプリ設定、コミットに書かないでください。キーと日次上限の登録までは `/current`・`/tide/station`・`/tide` が503を返します。[Workersのシークレット](https://developers.cloudflare.com/workers/configuration/secrets/)

   ```sh
   wrangler secret put MSIL_SUBSCRIPTION_KEY --config relay/wrangler.toml
   ```

4. 発行されたHTTPSのオリジンをアプリターゲットの `MSIL_RELAY_BASE_URL` に設定します。署名済みビルドで東京湾の潮流、選んだ釣り場の潮見表、取得失敗時の表示、アーカイブの `MSILRelayBaseURL` を確認します。サンプルは開発用のシミュレータデモで表示します。潮流は東京湾（海域 `01`）に対応します。

## 海しるの潮汐予測

- `GET /tide/station` はパラメーターを受け付けず、海しる v3 の観測地点一覧（`https://api.msil.go.jp/tide-prediction/v3/station`）を取得して `source` を付けて返します。成功した応答は24時間共有キャッシュします。
- `GET /tide?stationCode=XXXX&date=YYYYMMDD` は4桁の地点コードと、日本時間で前年の1月1日から31日先までの日付を受け付け、海しる v3 の潮汐予測（`https://api.msil.go.jp/tide-prediction/v3/data?stationCode={stationCode}&date={date}`）を取得して `source` を付けて返します。成功した応答は24時間共有キャッシュします。
- 端末は取得した観測地点一覧から最寄りの地点を選び、当日・翌日・過去の釣果日の潮位データを取得します。取得できないときは保存済みの潮位データを使い、保存分がなければ取得できない旨を表示します。

## 上限と通信量

- `GET /current?areaCode=01&time=YYYYMMDDhhmm` は日本時間で過去24時間から31日先までを受け付け、指定時刻の毎時0分の値を返します。全利用者の同じ海域・時刻枠の応答を1時間共有します。
- 潮位（`/tide/station`・`/tide`）と潮流（`/current`）の合計で、送信元IPごとに毎分60回までです。日次上限 `MSIL_DAILY_CAP` は海しるへの取得試行の合計に適用し、失敗も数えます。日次上限に達してもリレーのキャッシュは利用でき、新たな取得が必要な場合は `429 DAILY_CAP` と `Retry-After` を返します。送信元IPはレート制限に使用し、前の分の記録は次の分のアクセス時に削除します。海しるのキーは全経路の取得に必要です。
- 1,000人が各1日1回ホームを開き、各3枠を取得する想定では、リレーに約3,000件/日です。同日24枠のマップも全員が1回開く想定では、端末のキャッシュを除く最大約27,000件/日です。ホームのみで利用者が毎時に分散するモデルでは、正常応答が有効期間内に共有されると海しるは概算で最大72件/日（24時間 × 各3枠 × 1海域）です。別の日付の閲覧、キャッシュの期限切れ、再取得が増えると件数が増え、最終的には設定した日次上限で止まります。
- Workers Freeはアカウントあたり100,000リクエスト/日、CPU時間10 ms/リクエストです。Durable Objects Freeは100,000リクエスト/日、13,000 GB秒/日、SQLiteは500万行読み取り/日、10万行書き込み/日、ストレージ合計5 GBです。リレーは有効なリクエストごとにDurable Objectを呼び、レート制限のカウンターを更新します。他のWorkerとの合計をダッシュボードで確認してください。[Workers上限](https://developers.cloudflare.com/workers/platform/limits/) · [Durable Objects料金と無料枠](https://developers.cloudflare.com/durable-objects/platform/pricing/)
