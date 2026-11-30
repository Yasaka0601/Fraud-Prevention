require "rails_helper"

RSpec.describe "Quizzes", type: :request do
  let!(:category) { Category.create!(name: "不審電話") }
  let!(:course) { Course.create!(category: category, name: "初級編", max_questions: 5) }
  let!(:quiz) { Quiz.create!(name: "還付金の電話", sentence: "市役所から電話がきた", explanation: "解説") }
  let!(:course_quiz) { CourseQuiz.create!(course: course, quiz: quiz) }
  let!(:choice) { Choice.create!(quiz: quiz, text: "電話を切る", is_correct: true) }

  describe "GET /courses/:course_id/quiz/:id" do
    context "本番環境のとき" do
      before do
        # 広告は本番だけで出すので、本番として動かす（本番は独自ドメイン以外をリダイレクトするのでホストも合わせる）
        allow(Rails.env).to receive(:production?).and_return(true)
        host! "sagi-taisaku.com"
      end

      it "クイズカードの下（ページのいちばん下）に広告枠がある" do
        post start_course_quiz_index_path(course)
        follow_redirect!

        doc = Nokogiri::HTML(response.body)
        ads = doc.css(".quiz-container .ad-unit ins.adsbygoogle")
        expect(ads.size).to eq 1
        # AdSense の広告ユニット「クイズ画面下」
        expect(ads.first["data-ad-slot"]).to eq "7688924224"
        # 回答ボタンのあるクイズカードより後ろにある
        expect(doc.css(".quiz-card ~ .ad-unit").size).to eq 1
      end
    end
  end
end
