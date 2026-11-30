# クイズ解説ページ Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** クイズ1問ごとに「問題・選択肢・正解・解説」をログインなし・回答なしで読める解説ページ（`/explanations`、`/explanations/:id`）を作り、フッターとサイトマップから Google にたどれるようにする。

**Architecture:** 一問一答（`SharedQuizzesController`）とは別に `QuizExplanationsController`（index / show、ログイン不要）を新しく作る。「解説があるクイズ」は `Quiz.with_explanation` スコープ1か所で定義し、一覧・解説ページ・サイトマップで使い回す。見た目は `quizzes.css` の既存クラスを使い、足りない分だけ `explanations.css` に書く。

**Tech Stack:** Rails 7.2 / ERB / Tailwind v4 + 自作CSS / RSpec（request spec）/ sitemap_generator / meta-tags

**Spec:** `docs/superpowers/specs/2026-11-28-quiz-explanations-design.md`

## Global Constraints

- `bundle` / `rails` 系コマンドはすべて `docker compose exec web ...` 経由で実行する
- Git 操作（add / commit / branch / push / restore など）は一切しない。区切りごとにユーザーへ変更点を報告し、コミットはユーザーが行う
- rubocop-rails-omakase に従う（配列リテラルは `[ :a, :b ]` のように内側にスペース）
- コメントは周りのコードに合わせて日本語で、`##### 見出し #####` スタイル
- 正解と解説は最初から表示する（`<details>` で閉じない）
- フッターの並びは [クイズ][解説][家族ルーム][成績一覧][ランキング]。トップページ（`root_path`）にはナビを出さない既存の条件をそのまま使う
- ページタイトルは `【解説】#{quiz.name}`、description は解説の先頭120文字
- 解説が空のクイズは、一覧・解説ページ・サイトマップのどこにも出さない（解説ページは 404）
- 解説の表示は `auto_link(..., html: { target: "_blank", rel: "noopener noreferrer nofollow" })`（`shared_quizzes/_result.html.erb` と同じ）

## Review Focus

1. **カテゴリに入っていないクイズ**：解説ページは落ちずに表示され、「同じカテゴリの他のクイズ」欄は出ない → Task 2 にテスト
2. **解説が空のクイズに URL で直接アクセス**：404 になる（薄いページを作らない）。一問一答の回答後にも解説ページへのリンクを出さない → Task 2・Task 4 にテスト
3. **正解が複数あるクイズ**：正解の選択肢すべてに「正解」の印が付く → Task 2 にテスト
4. **解説に HTML タグが入っている**：`<script>` などはエスケープされて表示される（`auto_link` はサニタイズする）→ Task 2 にテスト
5. **関連クイズの数と中身**：自分自身は含めず、解説があるものだけ、最大5件 → Task 2 にテスト

---

### Task 1: 「解説があるクイズ」のスコープ

**Files:**
- Modify: `app/models/quiz.rb`
- Test: `spec/models/quiz_spec.rb`

**Interfaces:**
- Produces: `Quiz.with_explanation`（`explanation` が nil でも空文字でもないクイズを返す ActiveRecord スコープ）

- [ ] **Step 1: 失敗するテストを書く**（`spec/models/quiz_spec.rb` に describe を追加）

```ruby
describe ".with_explanation" do
  it "解説があるクイズだけを返す" do
    with = Quiz.create!(name: "あり", sentence: "問題", explanation: "解説")
    nil_quiz = Quiz.create!(name: "nil", sentence: "問題", explanation: nil)
    blank_quiz = Quiz.create!(name: "空", sentence: "問題", explanation: "")

    expect(Quiz.with_explanation).to include(with)
    expect(Quiz.with_explanation).not_to include(nil_quiz, blank_quiz)
  end
end
```

- [ ] **Step 2: 失敗を確認**
Run: `docker compose exec web bundle exec rspec spec/models/quiz_spec.rb`
Expected: FAIL（`undefined method 'with_explanation'`）

- [ ] **Step 3: `scope :with_explanation` を `app/models/quiz.rb` に追加**（`##### スコープ #####` 見出しをアソシエーションの後に作る。`where.not(explanation: [ nil, "" ])`）

- [ ] **Step 4: 通ることを確認**
Run: `docker compose exec web bundle exec rspec spec/models/quiz_spec.rb`
Expected: PASS

- [ ] **Step 5: ユーザーに報告**（コミットはユーザー）

---

### Task 2: 解説ページ（show）

**Files:**
- Modify: `config/routes.rb`（一問一答のルーティングの下に `##### クイズの解説ページ #####` として追加）
- Create: `app/controllers/quiz_explanations_controller.rb`
- Create: `app/views/quiz_explanations/show.html.erb`
- Create: `app/assets/stylesheets/explanations.css`
- Modify: `app/assets/stylesheets/application.tailwind.css`（`@import "./explanations.css";` を末尾の import 群に追加）
- Test: `spec/requests/quiz_explanations_spec.rb`

**Interfaces:**
- Consumes: `Quiz.with_explanation`（Task 1）
- Produces: ルート `resources :explanations, only: %i[index show], controller: "quiz_explanations"` → ヘルパー `explanations_path` / `explanation_path(quiz)`。`QuizExplanationsController`（`skip_before_action :authenticate_user!`）

- [ ] **Step 1: 失敗するテストを書く**（`spec/requests/quiz_explanations_spec.rb`、`type: :request`、ログインしない）

共通データ：`Category.create!(name: "不審電話")`、解説ありのクイズ `quiz`（name: "還付金の電話", sentence: "市役所から還付金の電話がきた", explanation: "還付金をATMで返すことはありません"）に `QuizCategory` で紐付け、`Choice` 正解1つ（"電話を切る"）・不正解1つ（"ATMへ行く"）。

`describe "GET /explanations/:id"` に以下の it：
- `"未ログインで200が返り、問題文・選択肢・正解・解説が表示される"`：`get explanation_path(quiz)` → `have_http_status(:ok)`、body に sentence / "電話を切る" / "ATMへ行く" / explanation / カテゴリ名 "不審電話" が含まれる。正解の印は `Nokogiri::HTML(response.body).css(".explanation-choice--correct").map(&:text).join` に "電話を切る" を含み "ATMへ行く" を含まない
- `"タイトルが【解説】クイズ名になる"`：`response.body` に `<title>【解説】還付金の電話` を含む（meta-tags の区切りでサイト名が後ろに付いてよい）
- `"このクイズに挑戦するリンクがある"`：`href="#{share_quiz_path(quiz)}"` を含む
- `"正解が複数あると、すべてに正解の印が付く"`：正解の Choice をもう1つ足し、`.explanation-choice--correct` が2件
- `"解説内のHTMLはエスケープされる"`：explanation を `"<script>alert(1)</script>注意"` に更新し、body に `<script>alert(1)</script>` を含まない
- `"同じカテゴリの解説ありクイズを最大5件、自分以外で表示する"`：同じカテゴリに解説ありクイズ6件（"関連1"〜"関連6"）と解説なしクイズ1件（"解説なし"）を作る。`.explanation-related a` の件数が5、テキストに "還付金の電話" と "解説なし" を含まない
- `"カテゴリがないクイズでも表示でき、関連クイズ欄は出ない"`：カテゴリなしのクイズで200、`.explanation-related` が0件
- `"解説が空のクイズは404"`：explanation "" のクイズで `have_http_status(:not_found)`
- `"存在しないIDは404"`：`get explanation_path(0)` → `:not_found`

※ `config/environments/test.rb` は `show_exceptions = :rescuable` なので、`RecordNotFound` は request spec で 404 として返る。

- [ ] **Step 2: 失敗を確認**
Run: `docker compose exec web bundle exec rspec spec/requests/quiz_explanations_spec.rb`
Expected: FAIL（`undefined method 'explanation_path'`）

- [ ] **Step 3: ルートとコントローラーの `show` を実装**
  - `@quiz = Quiz.with_explanation.includes(:choices, :categories).find(params[:id])`（解説が空なら RecordNotFound → 404）
  - `@related_quizzes`：`@quiz.categories.first` のクイズから `with_explanation`、自分以外、`order(:id)`、`limit(5)`。カテゴリがなければ空配列
  - `helpers.assign_meta_tags(title: "【解説】#{@quiz.name}", description: @quiz.explanation.truncate(120))`（`app/helpers/application_helper.rb:70`、`ShareResultsController` と同じ呼び方）

- [ ] **Step 4: `show.html.erb` を書く**（設計書「解説ページの構成」1〜8の順）
  - 全体は `quiz-container` / `quiz-card`、問題文 `quiz-sentence`、画像は `quiz-image-container` / `quiz-image`（`shared_quizzes/show.html.erb` と同じ）
  - h1 に `@quiz.name`、カテゴリ名を並べる
  - 選択肢は `<ul>` で並べ、各 `<li class="explanation-choice">`、正解には `explanation-choice--correct` クラスと「正解」バッジ
  - 解説は `explanation-box` / `explanation-title` / `quiz-explanation`、続けて `render "quizzes/affiliate", quiz: @quiz`
  - 「このクイズに挑戦する」ボタン（`share_quiz_path(@quiz)`）
  - 関連クイズは `@related_quizzes.any?` のときだけ `<section class="explanation-related">` に `link_to quiz.name, explanation_path(quiz)`
  - 「解説一覧へ戻る」（`explanations_path`）。index は Task 3 で作るが、ルートは Step 3 で生えている
  - `explanations.css` には `explanation-` で始まるクラスだけ書く（h1、カテゴリ、選択肢リスト、正解バッジ、関連リンク）。スマホ幅375pxで横にはみ出さないこと

- [ ] **Step 5: 通ることを確認**
Run: `docker compose exec web bundle exec rspec spec/requests/quiz_explanations_spec.rb`
Expected: PASS

- [ ] **Step 6: ユーザーに報告**（コミットはユーザー）

---

### Task 3: 解説一覧（index）

**Files:**
- Modify: `app/controllers/quiz_explanations_controller.rb`
- Create: `app/views/quiz_explanations/index.html.erb`
- Modify: `app/assets/stylesheets/explanations.css`
- Test: `spec/requests/quiz_explanations_spec.rb`

**Interfaces:**
- Consumes: `Quiz.with_explanation`（Task 1）、`explanation_path`（Task 2）

- [ ] **Step 1: 失敗するテストを書く**（`describe "GET /explanations"`）
- `"未ログインで200が返り、カテゴリごとに解説ありのクイズが並ぶ"`：カテゴリ "不審電話" と "SNS" に1問ずつ解説ありクイズ。200、両カテゴリ名と両クイズ名、`href="#{explanation_path(quiz)}"` を含む
- `"解説が空のクイズは出ない"`：解説 "" のクイズ "解説なしクイズ" を同じカテゴリに入れ、body に含まれない
- `"解説ありのクイズがないカテゴリは出ない"`：解説なしクイズだけのカテゴリ "空カテゴリ" が body に含まれない
- `"複数カテゴリのクイズはそれぞれのカテゴリに出る"`：1問を2カテゴリに紐付け、`explanation_path(quiz)` のリンクが2つ

- [ ] **Step 2: 失敗を確認**
Run: `docker compose exec web bundle exec rspec spec/requests/quiz_explanations_spec.rb`
Expected: FAIL（`index` アクションなし）

- [ ] **Step 3: `index` を実装**
  - `@categories`：解説ありのクイズを持つカテゴリだけ、`order(:id)`。各カテゴリの `quizzes` も解説ありだけに絞って一度に読み込む（N+1 にしない。例：`Category.eager_load(:quizzes).merge(Quiz.with_explanation).order(:id, "quizzes.id")`）
  - `helpers.assign_meta_tags(title: "詐欺クイズの解説一覧", description: "特殊詐欺・ネット詐欺のクイズの答えと解説をカテゴリ別にまとめています。")`

- [ ] **Step 4: `index.html.erb` を書く**：h1「詐欺クイズの解説一覧」、カテゴリごとに h2 とクイズ名のリンク一覧。CSS は `explanations.css` に追記

- [ ] **Step 5: 通ることを確認**
Run: `docker compose exec web bundle exec rspec spec/requests/quiz_explanations_spec.rb`
Expected: PASS

- [ ] **Step 6: ユーザーに報告**（コミットはユーザー）

---

### Task 4: フッターの「解説」と、一問一答からのリンク

**Files:**
- Modify: `app/views/shared/_footer.html.erb`（「クイズ」の `link_to` の直後に「解説」を追加）
- Modify: `app/helpers/application_helper.rb`（`FOOTER_ACTIVE_PREFIXES` の `quiz:` の次に `explanations: [ "/explanations" ]`）
- Modify: `app/views/shared_quizzes/_result.html.erb`（「他のクイズに挑戦」の上か下に「この問題の解説ページ」）
- Test: `spec/requests/quiz_explanations_spec.rb`、`spec/system/shared_quizzes_spec.rb`

**Interfaces:**
- Consumes: `explanations_path` / `explanation_path`（Task 2）

- [ ] **Step 1: 失敗するテストを書く**
  - request spec に `describe "フッター"`：`"解説ページでフッターが [クイズ][解説][家族ルーム][成績一覧][ランキング] の順に並び、解説が選択中になる"`
    ```ruby
    get explanations_path
    doc = Nokogiri::HTML(response.body)
    expect(doc.css(".footer-nav__text").map(&:text)).to eq(%w[クイズ 解説 家族ルーム 成績一覧 ランキング])
    expect(doc.css(".footer-nav__link.is-active").text).to include("解説")
    ```
  - `spec/system/shared_quizzes_spec.rb` の正解ケースに `expect(page).to have_link('この問題の解説ページ', href: explanation_path(quiz))` を追加
  - 同 system spec に `"解説が空のクイズでは解説ページへのリンクを出さない"`：explanation "" のクイズで回答し、`have_no_link('この問題の解説ページ')`

- [ ] **Step 2: 失敗を確認**
Run: `docker compose exec web bundle exec rspec spec/requests/quiz_explanations_spec.rb spec/system/shared_quizzes_spec.rb`
Expected: FAIL

- [ ] **Step 3: フッターに「解説」を追加**：`link_to explanations_path, class: "footer-nav__link #{footer_active_class(:explanations)}"`。中身は他と同じ `footer-nav__icon-wrapper` ＋ 16×16 の本アイコン SVG（Bootstrap Icons の `book`、`viewBox="0 0 16 16"`、`fill="currentColor"`、`aria-hidden="true"`）＋ `footer-nav__text`「解説」

- [ ] **Step 4: `FOOTER_ACTIVE_PREFIXES` に追加し、`_result.html.erb` に `@quiz.explanation.present?` のときだけリンクを出す**

- [ ] **Step 5: 通ることを確認**
Run: `docker compose exec web bundle exec rspec spec/requests/quiz_explanations_spec.rb spec/system/shared_quizzes_spec.rb`
Expected: PASS

- [ ] **Step 6: ユーザーに報告**（コミットはユーザー）

---

### Task 5: サイトマップとデプロイ時の再生成

**Files:**
- Modify: `config/sitemap.rb`
- Modify: `bin/render-build.sh`

**Interfaces:**
- Consumes: `Quiz.with_explanation`（Task 1）、`explanations_path` / `explanation_path`（Task 2）

- [ ] **Step 1: `config/sitemap.rb` の `create` ブロックを書き換える**（サンプルコメントは消す）
  - `add explanations_path, changefreq: "weekly"`
  - `Quiz.with_explanation.find_each { |quiz| add explanation_path(quiz), lastmod: quiz.updated_at }`
  - `add "/terms"` と `add "/privacy"`（`changefreq: "yearly"`）

- [ ] **Step 2: `bin/render-build.sh` の `db:migrate` の後に追加**
  ```sh
  # サイトマップを作り直す（解説ページのURLを Google に知らせるため）
  bundle exec rails sitemap:refresh:no_ping
  ```

- [ ] **Step 3: 生成結果を確認**（`public/sitemap.xml.gz` は git 管理なので上書きしない。tmp に出して確認後に消す）
  Run:
  ```
  docker compose exec web bin/rails runner 'SitemapGenerator::Sitemap.public_path = "tmp/sitemap_check/"; SitemapGenerator::Sitemap.compress = false; load Rails.root.join("config/sitemap.rb")'
  grep -c "/explanations/" tmp/sitemap_check/sitemap.xml
  ```
  Expected: 開発DBの解説ありクイズの件数と一致。`/explanations` `/terms` `/privacy` も含まれる
  終わったら `tmp/sitemap_check/` を削除し、`git status` で `public/sitemap.xml.gz` が変わっていないことを確認

- [ ] **Step 4: ユーザーに報告**（コミットはユーザー）

---

### Task 6: 全体の確認

- [ ] **Step 1:** `docker compose exec web bundle exec rspec` → 全件 PASS
- [ ] **Step 2:** `docker compose exec web bundle exec rubocop` → no offenses
- [ ] **Step 3:** `docker compose exec web bundle exec brakeman --no-pager` → 新しい警告なし
- [ ] **Step 4:** ブラウザでログアウトしたまま `/explanations` と `/explanations/:id` を開き、幅375pxでフッター5個が1行に収まり、ページが横にはみ出さないことをスクリーンショットで確認（確認後、スクリーンショットは削除）
- [ ] **Step 5:** ユーザーに最終報告：変更点と「なぜそう書いたか」、本番デプロイ後にユーザーがやること（sitemap.xml.gz の確認 → Search Console でサイトマップ送信 → 数週間後に AdSense 再審査）
