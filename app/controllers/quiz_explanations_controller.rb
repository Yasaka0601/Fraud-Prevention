class QuizExplanationsController < ApplicationController
  # 解説ページは検索エンジンにも読ませるので未ログインでも見られるようにする
  skip_before_action :authenticate_user!

  def index
    # プルダウンに出すのは、解説ありのクイズを持つカテゴリだけ
    @categories = Category.joins(:quizzes).merge(Quiz.with_explanation).distinct.order(:id)

    # category_id が空なら「全問」。存在しないカテゴリは find で 404 になる
    # to_s：配列（?category_id[]=1）で送られても find が配列を返さず、404 になるようにする
    @category = Category.find(params[:category_id].to_s) if params[:category_id].present?
    quizzes = @category ? @category.quizzes.with_explanation : Quiz.with_explanation
    @quizzes = quizzes.order(:id).page(params[:page]).per(20)

    # クイズが1問もないページ番号（?page=99 など）は、中身のないページを作らないよう 404 にする
    raise ActiveRecord::RecordNotFound if @quizzes.current_page > 1 && @quizzes.out_of_range?
  end

  def show
    # 解説が空のクイズは find で RecordNotFound になり 404 を返す
    @quiz = Quiz.with_explanation.includes(:choices, :categories).find(params[:id])
  end
end
