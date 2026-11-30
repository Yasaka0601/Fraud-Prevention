require "rails_helper"

RSpec.describe "Homes", type: :request do
  describe "GET /home" do
    it "カテゴリー一覧に解説一覧へのカードがある" do
      get home_path

      card = Nokogiri::HTML(response.body).css(".category-grid a.category-card[href='#{explanations_path}']")
      expect(card.size).to eq 1
      expect(card.text).to include("解説")
    end
  end
end
