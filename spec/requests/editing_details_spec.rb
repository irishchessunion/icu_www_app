require "rails_helper"

describe "Editing details" do
  it "shows images, articles and news whose editor has been deleted" do
    image, article, news = create(:image), create(:article), create(:news)
    [image, article, news].each { |record| record.user.delete }

    [image_path(image), article_path(article), news_path(news)].each do |path|
      get path
      expect(response).to have_http_status(:ok), path
      expect(response.body).to_not include(I18n.t("user.role.editor"))
    end
  end

  it "shows the editor's initials" do
    article = create(:article)

    get article_path(article)
    expect(response.body).to include(article.user.player.initials)
  end
end
