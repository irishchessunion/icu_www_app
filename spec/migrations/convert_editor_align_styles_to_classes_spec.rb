require "rails_helper"
require Rails.root.join("db/migrate/20261130120000_convert_editor_align_styles_to_classes")

describe ConvertEditorAlignStylesToClasses do
  it "turns the editor's inline text-align styles into Bootstrap classes" do
    styled = %q{<p style="text-align:center;">A</p><td data-row="r" style="text-align:right;">B</td><p style="text-align:left;color:red;">C</p>}
    article = create(:article)
    article.update_columns(markdown: false, text: styled)
    markdown = create(:article, markdown: true, text: %q{<p style="text-align:center;">Raw HTML in Markdown</p>})

    ActiveRecord::Migration.suppress_messages { described_class.new.up }

    expect(article.reload.text).to eq(%q{<p class="text-center">A</p><td data-row="r" class="text-right">B</td><p>C</p>})
    expect(markdown.reload.text).to include("style=")
  end
end
