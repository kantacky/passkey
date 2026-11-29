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

作成済み（2026-11-29、APAC）。名前は `passkey`、ID は `ce6f5ad5-3e9a-421b-82a3-58b2f4843b00` で、`cloudflare.config.ts` の `bindings.d1` に設定してある。

作り直す場合は `bunx cf d1 create passkey` を実行し、出力された ID で `bindings.d1` の `id` を更新する。

### 2.2 Email Service の送信ドメイン

1. ダッシュボードの Email Service で `mail.passkey.kantacky.com` を送信ドメインとしてオンボーディングする。
2. 案内どおり SPF / DKIM / DMARC（`p=none` で開始）の DNS レコードを追加し、検証完了を待つ。
3. 送信元は `no-reply@mail.passkey.kantacky.com`（`MAIL_FROM` と `allowedSenderAddresses`）。

## 3. デプロイ

```sh
cd web
bunx cf d1 migrations apply ce6f5ad5-3e9a-421b-82a3-58b2f4843b00 --dir ../server/migrations   # スキーマ変更があるとき先に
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

## 6. 旧 GCP 環境

2026-11-29 に `terraform destroy` で撤去し、`infra/` を削除した。PostgreSQL のデータは移行していない。
