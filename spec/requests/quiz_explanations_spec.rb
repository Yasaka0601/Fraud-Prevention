require "rails_helper"

RSpec.describe "QuizExplanations", type: :request do
  let!(:category) { Category.create!(name: "不審電話") }
  let!(:quiz) do
    Quiz.create!(name: "還付金の電話", sentence: "市役所から還付金の電話がきた",
                 explanation: "還付金をATMで返すことはありません")
  end
  let!(:quiz_category) { QuizCategory.create!(quiz: quiz, category: category) }
  let!(:correct_choice) { Choice.create!(quiz: quiz, text: "電話を切る", is_correct: true) }
  let!(:wrong_choice)   { Choice.create!(quiz: quiz, text: "ATMへ行く", is_correct: false) }

  describe "GET /explanations/:id" do
    it "未ログインで200が返り、問題文・選択肢・正解・解説が表示される" do
      get explanation_path(quiz)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(quiz.sentence, "電話を切る", "ATMへ行く", quiz.explanation, "不審電話")
      correct_text = Nokogiri::HTML(response.body).css(".explanation-choice--correct").map(&:text).join
      expect(correct_text).to include("電話を切る")
      expect(correct_text).not_to include("ATMへ行く")
    end

    it "タイトルが【解説】クイズ名になる" do
      get explanation_path(quiz)

      expect(response.body).to include("<title>【解説】還付金の電話")
    end

    it "このクイズに挑戦するリンクがある" do
      get explanation_path(quiz)

      expect(response.body).to include(%(href="#{share_quiz_path(quiz)}"))
    end

    it "正解が複数あると、すべてに正解の印が付く" do
      Choice.create!(quiz: quiz, text: "家族に相談する", is_correct: true)

      get explanation_path(quiz)

      expect(Nokogiri::HTML(response.body).css(".explanation-choice--correct").size).to eq 2
    end

    it "解説内のscriptタグは除去され、本文は表示される" do
      quiz.update!(explanation: "<script>alert(1)</script>注意")

      get explanation_path(quiz)

      expect(response.body).not_to include("<script>alert(1)</script>")
      expect(response.body).to include("注意")
    end

    it "同じカテゴリの他のクイズ欄は出ない" do
      other = Quiz.create!(name: "同じカテゴリの別問題", sentence: "問題", explanation: "解説")
      QuizCategory.create!(quiz: other, category: category)

      get explanation_path(quiz)

      expect(response.body).not_to include("同じカテゴリの他のクイズ")
      expect(response.body).not_to include("同じカテゴリの別問題")
    end

    it "カテゴリがないクイズでも表示できる" do
      lone = Quiz.create!(name: "単独", sentence: "問題", explanation: "解説")

      get explanation_path(lone)

      expect(response).to have_http_status(:ok)
    end

    context "本番環境のとき" do
      before do
        # 広告は本番だけで出すので、本番として動かす（本番は独自ドメイン以外をリダイレクトするのでホストも合わせる）
        allow(Rails.env).to receive(:production?).and_return(true)
        host! "sagi-taisaku.com"
      end

      it "ページのいちばん下（解説一覧へ戻るの後）に広告枠がある" do
        get explanation_path(quiz)

        doc = Nokogiri::HTML(response.body)
        ads = doc.css(".quiz-container .ad-unit ins.adsbygoogle")
        expect(ads.size).to eq 1
        # AdSense の広告ユニット「解説ページ下」
        expect(ads.first["data-ad-slot"]).to eq "5257047050"
        # 「解説一覧へ戻る」より後ろにある
        expect(doc.css(".courses-footer ~ .ad-unit").size).to eq 1
      end

      it "解説一覧には広告枠を置かない" do
        get explanations_path

        expect(Nokogiri::HTML(response.body).css(".ad-unit").size).to eq 0
      end
    end

    it "解説が空のクイズは404" do
      empty = Quiz.create!(name: "空", sentence: "問題", explanation: "")

      get explanation_path(empty)

      expect(response).to have_http_status(:not_found)
    end

    it "存在しないIDは404" do
      get explanation_path(0)

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "GET /explanations" do
    # 一覧に出ているクイズのリンク
    def listed_links
      Nokogiri::HTML(response.body).css(".explanation-index-link")
    end

    # カテゴリの切り替えボタン
    def filter_buttons
      Nokogiri::HTML(response.body).css(".explanation-filter a")
    end

    # 選択中のボタン
    def current_button
      Nokogiri::HTML(response.body).css(".explanation-filter a[aria-current='page']")
    end

    it "未ログインで200が返り、タイトルが解説一覧になる" do
      get explanations_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("<title>詐欺クイズの解説一覧")
    end

    it "切り替えボタンは「全問」と、解説ありのクイズを持つカテゴリだけ" do
      sns = Category.create!(name: "SNS")
      sns_quiz = Quiz.create!(name: "SNS投資の勧誘", sentence: "問題", explanation: "解説")
      QuizCategory.create!(quiz: sns_quiz, category: sns)
      empty_category = Category.create!(name: "空カテゴリ")
      empty = Quiz.create!(name: "解説なしクイズ", sentence: "問題", explanation: "")
      QuizCategory.create!(quiz: empty, category: empty_category)

      get explanations_path

      expect(filter_buttons.map { |a| a.text.strip }).to eq(%w[全問 不審電話 SNS])
      expect(filter_buttons.first["href"]).to eq explanations_path
      expect(filter_buttons.last["href"]).to eq explanations_path(category_id: sns.id)
      expect(current_button.text.strip).to eq "全問"
    end

    it "全問を20問ずつ表示し、2ページ目に残りが出る" do
      20.times { |i| Quiz.create!(name: "追加#{i + 1}", sentence: "問題", explanation: "解説") }

      get explanations_path
      expect(listed_links.size).to eq 20
      expect(listed_links.first["href"]).to eq explanation_path(quiz)

      get explanations_path(page: 2)
      expect(listed_links.size).to eq 1
      expect(listed_links.first.text).to include("追加20")
    end

    it "カテゴリを選ぶと、そのカテゴリのクイズだけが出て選択中になる" do
      sns = Category.create!(name: "SNS")
      sns_quiz = Quiz.create!(name: "SNS投資の勧誘", sentence: "問題", explanation: "解説")
      QuizCategory.create!(quiz: sns_quiz, category: sns)

      get explanations_path(category_id: sns.id)

      expect(listed_links.map(&:text).join).to include("SNS投資の勧誘")
      expect(listed_links.map(&:text).join).not_to include("還付金の電話")
      expect(current_button.text.strip).to eq "SNS"
    end

    it "カテゴリを選んだままページ送りできる" do
      21.times { |i| QuizCategory.create!(quiz: Quiz.create!(name: "電話#{i + 1}", sentence: "問題", explanation: "解説"), category: category) }

      get explanations_path(category_id: category.id)

      hrefs = Nokogiri::HTML(response.body).css(".app-pagination a").map { |a| a["href"] }
      expect(hrefs).to include(explanations_path(category_id: category.id, page: 2))
    end

    it "解説が空のクイズは出ない" do
      empty = Quiz.create!(name: "解説なしクイズ", sentence: "問題", explanation: "")
      QuizCategory.create!(quiz: empty, category: category)

      get explanations_path

      expect(response.body).not_to include("解説なしクイズ")
    end

    it "存在しないカテゴリは404" do
      get explanations_path(category_id: 0)

      expect(response).to have_http_status(:not_found)
    end

    it "category_id が配列で送られても500にならず404になる" do
      get explanations_path, params: { category_id: [ category.id ] }

      expect(response).to have_http_status(:not_found)
    end

    it "category_id が空なら全問を表示する" do
      get explanations_path(category_id: "")

      expect(response).to have_http_status(:ok)
      expect(current_button.text.strip).to eq "全問"
      expect(listed_links.map(&:text).join).to include("還付金の電話")
    end

    it "ページの下に home へ戻るボタンがある" do
      get explanations_path

      back = Nokogiri::HTML(response.body).css(".courses-footer a.back-link")
      expect(back.map { |a| a["href"] }).to eq [ home_path ]
      expect(back.text).to include("戻る")
    end

    it "クイズがないページ番号は404" do
      get explanations_path(page: 99)

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "フッター" do
    it "フッターは [クイズ][家族ルーム][成績一覧][ランキング] の4つで、解説ページではクイズが選択中になる" do
      get explanation_path(quiz)

      doc = Nokogiri::HTML(response.body)
      expect(doc.css(".footer-nav__text").map(&:text)).to eq(%w[クイズ 家族ルーム 成績一覧 ランキング])
      expect(doc.css(".footer-nav__link.is-active").text).to include("クイズ")
    end
  end
end
