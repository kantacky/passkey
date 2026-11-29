# デプロイ手順

CI/CD は使わず、ローカルの Cloudflare `cf` CLI から本番へ手動デプロイする。構成は `docs/design.md` の §1、§9、§10 に従う。

- Worker・コンテナ・D1・Email の定義: `web/cloudflare.config.ts`
- D1 マイグレーション: `server/migrations/*.sql`
- コンテナイメージ: `server/Containerfile`

## 1. 前提

- `mise install`、`cd web && bun install`。`cf` は `bunx cf` で使う（Node 22.23 以降が必要）。
- Docker（`cf deploy` がコンテナイメージをローカルでビルドする。linux/amd64）。
- Cloudflare アカウントで `kantacky.com` ゾーンが有効、Workers Paid プラン（Containers に必要）。
- `bunx cf login`

## 2. 初回セットアップ

### 2.1 D1 データベース

```sh
cd web
bunx cf d1 create passkey
```

出力された database ID を `cloudflare.config.ts` の `bindings.d1({ name: "passkey" })` に合わせる（名前で解決できない場合は `id` を指定する）。

### 2.2 Email Service の送信ドメイン

1. ダッシュボードの Email Service で `mail.passkey.kantacky.com` を送信ドメインとしてオンボーディングする。
2. 案内どおり SPF / DKIM / DMARC（`p=none` で開始）の DNS レコードを追加し、検証完了を待つ。
3. 送信元は `no-reply@mail.passkey.kantacky.com`（`MAIL_FROM` と `allowedSenderAddresses`）。

## 3. デプロイ

```sh
cd web
bunx cf d1 migrations apply <database-id> --dir ../server/migrations   # スキーマ変更があるとき先に
bun run deploy
```

- マイグレーションは後方互換（expand → contract）に限る。旧コンテナが新スキーマで動く前提で、必ずデプロイより先に適用する。
- 初回起動はコンテナのコールドスタートで数秒かかる。

## 4. 確認

```sh
curl -i https://passkey.kantacky.com/api/v1/me                         # 401
curl -s https://passkey.kantacky.com/.well-known/apple-app-site-association
```

- サインアップでメールが届くこと（Email Service のログでも確認できる）。
- 1 時間以内に Cron（`17 * * * *`）が成功していること（Workers のログ）。

## 5. ロールバック

- Worker とコンテナ: ダッシュボードの Deployments から前のバージョンへ戻す（`bunx cf` のロールバックでも可）。
- D1: Time Travel で任意時点に復元できる（`cf d1 time-travel restore`）。スキーマは後方互換なので、通常はアプリだけ戻せばよい。

## 6. 旧 GCP 環境の撤去

データは移行しない（PostgreSQL の既存ユーザーは再登録になる）。Cloudflare 側の動作確認後に撤去する。

```sh
cd infra
terraform destroy
```

- 共有 Cloud SQL インスタンス `kantacky-psql` 自体は Terraform 管理外なので残る。`passkey` データベースだけが削除される。
- `passkey-web-proxy` のサービスアカウント鍵（gcloud で作成したもの）と Mailgun のドメイン・API キーは手動で削除する。
- 撤去後は `infra/` と `mise.toml` の `terraform` を削除してよい。
