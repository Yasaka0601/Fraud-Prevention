# frozen_string_literal: true

# サイトマップに載せるURLのホスト名を指定する
SitemapGenerator::Sitemap.default_host = "https://sagi-taisaku.com"

SitemapGenerator::Sitemap.create do
  ##### 解説一覧ページ #####
  add explanations_path, changefreq: "weekly"

  ##### 解説があるクイズの解説ページ（解説が空のクイズは含めない） #####
  Quiz.with_explanation.find_each do |quiz|
    add explanation_path(quiz), lastmod: quiz.updated_at
  end

  ##### 利用規約・プライバシーポリシー #####
  add "/terms", changefreq: "yearly"
  add "/privacy", changefreq: "yearly"
end
