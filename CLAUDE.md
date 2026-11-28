# 詐欺対策道場

家族で詐欺クイズに挑戦し、防犯知識を学べるRailsアプリ。
クイズ機能と、家族ルームで成績を共有する機能が中心。

## 技術スタック

- Ruby 3.3.6 / Rails 7.2.3.2 / Bundler 2.7.2
- DB: PostgreSQL 17（本番はNeon、デプロイ先はRender）
- 認証: Devise + devise-i18n、OmniAuth（LINE, Google OAuth2）
- 認可: CanCanCan / 管理画面: RailsAdmin
- フロント: Hotwire（Turbo + Stimulus）+ Tailwind CSS v4 + daisyUI（esbuild + cssbundling-rails）。React/Vue等は無し
- 画像: Cloudinary + ActiveStorage
- テスト: RSpec + FactoryBot + Capybara/Selenium（system spec）
- Lint/セキュリティ: rubocop-rails-omakase（カスタム設定なし）、Brakeman
- ローカル環境: `compose.yml`によるDocker構成

## よく使うコマンド

ローカルにRuby実行環境が入っていないため、`bundle`/`rails`系コマンドは`docker compose exec web`経由で実行する（CIはGitHub Actions上でRubyをセットアップして直接実行）。

```
docker compose up                                # ローカル開発環境起動
docker compose exec web bundle exec rspec              # 全テスト実行
docker compose exec web bundle exec rspec spec/models  # 特定ディレクトリ/ファイルのみ
docker compose exec web bundle exec rubocop             # Lintチェック
docker compose exec web bundle exec rubocop -a          # 自動修正（安全なもののみ）
docker compose exec web bin/rails db:prepare            # DBセットアップ
```

## ディレクトリ構成の要点

- `app/services/` — カスタムサービスオブジェクト
- `app/javascript/controllers/` — Stimulusコントローラー
- `spec/` — テスト本体（RSpec）。`test/`ディレクトリは未使用の残骸なので触らなくてよい

## クイズ作成フロー

クイズは Claude が案を作り、ユーザーが本番（RailsAdmin）に登録する。Notion「詐欺対策道場 クイズDB」のステータス（下書き → 採用 → 登録済み）で進み具合を管理する。

| # | 誰が | やること | 使うもの |
|---|---|---|---|
| ① | Claude | Webで調べてクイズ案を作り、チャットに表示 | `/quiz-draft` |
| ② | ユーザー | 案を確認し、書き出してよいか返事する | チャット |
| ③ | Claude | 許可された案を `tmp/quiz_drafts/` と Notion（下書き）に書き出す | `/quiz-draft` |
| ④ | ユーザー | Notionで本番に出すものを「採用」にする | Notion |
| ⑤ | ユーザー | 本番の RailsAdmin で採用したクイズを登録（画像があれば添付）し、Notionに元IDを入れて「登録済み」にする | RailsAdmin / Notion |

**必要に応じて（毎回ではない）**：本番と Notion のズレを直したいときに行う。

| # | 誰が | やること | 使うもの |
|---|---|---|---|
| ⑥ | ユーザー | 自分のターミナルで本番から書き出す | `/quiz-export` |
| ⑦ | Claude | 書き出し結果を確認し、Notion と `tmp/quiz_drafts/` を本番の内容に合わせる（ユーザーの許可を得てから） | `/quiz-export` |

- 本番が正。RailsAdmin 登録時に改行・ポイントなどを手で直すため、本番と Notion には必ずズレが出る。ズレは本番に合わせる
- クイズ作成（`/quiz-draft`）の重複チェックは Notion を使うので、作成の前に書き出す必要はない
- 本番DB（Neon）への接続文字列は秘密情報。Claude は受け取らず、⑥ のコマンドも実行しない
- Git操作（ブランチ・コミット・push・PR）はユーザーが行う

## 開発の進め方

- Superpowers の流れで進める：brainstorm（要件）→ write-plan（計画）→ TDD で実装 → レビュー → 検証
- rspec・rubocop・brakeman が通るまで完了としない
- Git操作（ブランチ・コミット・push・PR・マージ）はユーザーが行う。Superpowers の worktree 作成・コミット・ブランチの仕上げは使わず、ユーザーが作ったブランチの上で作業する

## CI（`.github/workflows/ci.yml`）

- `rubocop`ジョブ
- `rspec`ジョブ（Postgres 17を起動し `bin/rails db:prepare && bundle exec rspec`）

## 機密情報（絶対に読み書き・出力しない）

- `.env`（`MAILER_SENDER`, `MAILER_PASSWORD`, `LINE_KEY`, `LINE_SECRET`, `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET`）
- `config/master.key`
- `config/credentials.yml.enc`（編集・上書き禁止。暗号化済みなのでコミット自体は正常）

これらは`.claude/settings.json`でツールアクセスを制限済み。値を推測したり、内容を出力したりしない。
