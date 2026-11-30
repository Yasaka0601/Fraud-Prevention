# クイズ解説ページ 設計（Issue #516 AdSense 再審査の準備）

## Context（なぜ作るか）
AdSense が「有用性の低いコンテンツ」で不承認になった（2026-11-28）。Google が読めるページが少なく、どれも文章が薄い。
- 出題はセッションでランダムに決まるので、URL とクイズが結びついていない
- 解説は回答したあと（POST）にしか出ないので、Google は133問の解説を一度も読めていない
- サイトマップにはトップ1件しか載っていない

ゴール：クイズ1問ごとに「問題・選択肢・正解・解説」を、ログインなし・回答なしで読める**解説ページ**を作る。一覧・フッター・サイトマップから Google にたどってもらう。

## 決まったこと（ユーザー）
- 作り方：一問一答とは別の、専用のページを新しく作る（`QuizExplanationsController`）
- 正解と解説は**最初から表示する**（`<details>` で閉じない）
- 入口は home のカテゴリー一覧に置く「解説」カード（2026-11-30 変更：当初はフッターに置いたが、5個は多いので4個に戻した）。解説ページではフッターの「クイズ」を選択中にする
- トップページには置かない（トップ →「登録せずに利用」/home →「解説」カードの順にたどれる。サイトマップにも載せる）
- 一覧は20問ずつページ分けし、プルダウン（「全問」＋カテゴリ）で絞り込む（2026-11-30 変更：本番は136問あり、カテゴリごとに全部並べると長すぎる。カテゴリごとのカードにすると home と同じ見た目になり混乱するため）
- 「詐欺対策道場・極」カテゴリは本番の RailsAdmin でユーザーが削除する（コース・成績・回答履歴も消えることは了承済み）。コードの「極」用のアイコン・説明文の分岐も消す

## 目標 / 目標にしないこと
- 目標：133問すべての解説ページが Google に見つかり、読める状態にする
- 目標にしないこと：カテゴリ別の手口まとめ、運営者情報ページ（別 Issue）。一問一答の動きは変えない
- 失敗とみなすこと：中身の薄いページが増えること、ログインしないと読めないこと、一問一答で解く前に答えが見えること

## 検討した作り方
1. **専用ページ（採用）**：読むページ（解説）と解くページ（一問一答）の役割を分けられる。ファイルは増える
2. 一問一答に解説を出す：シェアされた問題で、解く前に答えが見えてしまう → 不採用
3. 静的 HTML に書き出す：RailsAdmin で直しても自動で反映されない → 不採用

## URL とページ
| URL | 中身 |
|---|---|
| `/explanations` | 解説一覧。20問ずつ、プルダウンでカテゴリを絞り込む（`?category_id=` が空なら全問、存在しないカテゴリは404） |
| `/explanations/:id` | 解説ページ |

解説ページの構成（上から）
1. h1：`quiz.name`
2. カテゴリ名（複数あれば全部）
3. 問題文 `quiz.sentence`、画像があれば画像（`shared_quizzes/show.html.erb` と同じ `quiz-card` / `quiz-image` を使う）
4. 選択肢の一覧（正解に「正解」の印。入力欄は置かない）
5. 【解説】`quiz.explanation`（`shared_quizzes/_result.html.erb` と同じ `auto_link` の書き方と `explanation-box` / `quiz-explanation` クラス）
6. PR欄：`render "quizzes/affiliate", quiz: @quiz`
7. 「このクイズに挑戦する」→ `share_quiz_path(@quiz)`
8. 「解説一覧へ戻る」（同じカテゴリの他のクイズは出さない。2026-11-28 ユーザー確認後に削除）

## Claude が決めたこと（違えば指摘してください）
- **ページのタイトル**：`【解説】#{quiz.name}`。description は解説の先頭120文字。`assign_meta_tags`（`app/helpers/application_helper.rb:70`）を使う。理由：「どこの銀行？」のような短い名前でも、検索結果で解説ページだとわかるようにする
- **複数カテゴリに入っているクイズ**：どのカテゴリを選んでも出る
- **プルダウンの選択肢**：解説ありのクイズを持つカテゴリだけ。選んだらすぐ切り替わる（Stimulus `auto-submit`）
- **解説が空のクイズ**：一覧とサイトマップに出さない。URL で直接開いても 404 にし、一問一答の回答後にも解説ページへのリンクを出さない。今は0件だが、これから空のクイズが増えても薄いページが載らないようにする
- **同じ名前のクイズ（「フィッシング詐欺とは？」が2問）**：コードでは対応しない。気になるなら RailsAdmin で名前を変える
- **一問一答の回答後**：「この問題の解説ページ」へのリンクを足す（`shared_quizzes/_result.html.erb`）
- **ログインなしで見られる**：`skip_before_action :authenticate_user!`（`SharedQuizzesController` と同じ）

## 変更するファイル
1. `config/routes.rb`：`resources :explanations, only: %i[index show], controller: "quiz_explanations"`
2. 新規 `app/controllers/quiz_explanations_controller.rb`
   - index：解説があるクイズを id 順に20問ずつ（kaminari）。`category_id` があればそのカテゴリだけ
   - show：`Quiz.with_explanation.includes(:choices, :categories).find(params[:id])`。メタタグはビューで `assign_meta_tags(...)`（コントローラーの `helpers` 経由だとレイアウトに届かないため）
3. 新規 `app/views/quiz_explanations/index.html.erb` / `show.html.erb`
4. 新規 `app/assets/stylesheets/explanations.css` ＋ `application.tailwind.css` に `@import`。既存の `quizzes.css` のクラスは使い回す
5. `app/views/homes/home.html.erb`：カテゴリーのカードの後ろに「解説」カード（本のアイコンは `homes_helper.rb` の `explanation_icon_svg`）
   - `application_helper.rb` の `FOOTER_ACTIVE_PREFIXES` の `quiz:` に `"/explanations"`
6. `app/views/shared_quizzes/_result.html.erb`：解説ページへのリンク
7. `config/sitemap.rb`：`/explanations`、解説がある全クイズの `explanation_path(quiz)`（`lastmod: quiz.updated_at`）、`/terms`、`/privacy`
8. `bin/render-build.sh`：`db:migrate` の後に `bundle exec rails sitemap:refresh:no_ping`
9. 新規 `spec/requests/quiz_explanations_spec.rb`（テストを先に書く。`Quiz.create!` の書き方は `spec/system/quizzes_spec.rb` に合わせる）
   - 未ログインで一覧・解説ページが200
   - 解説ページに問題文・正解・解説が出る
   - 解説が空のクイズは一覧に出ない
   - 一覧の20問ずつのページ分け・カテゴリの絞り込み
   - フッターは4個で、解説ページでは「クイズ」が選択中
   - home に「解説」カードがある（`spec/requests/homes_spec.rb`）

## 確認
- `docker compose exec web bundle exec rspec` / `rubocop` / `brakeman` が通る
- ログアウトしたまま `/explanations` と `/explanations/:id` を見られる。幅375pxで横にはみ出さない
- `docker compose exec web bin/rails sitemap:refresh:no_ping` で解説ページの URL が入る（`public/sitemap.xml.gz` の git 差分に注意）
- 本番デプロイ後（ユーザー）：`https://sagi-taisaku.com/sitemap.xml.gz` を確認 → Search Console でサイトマップ送信 → 数週間後に AdSense 再審査

