require "rails_helper"
require Rails.root.join("db/migrate/20261130120000_convert_editor_align_styles_to_classes")

describe ConvertEditorAlignStylesToClasses do
  describe ".align_styles_to_classes" do
    def convert(html)
      described_class.align_styles_to_classes(html)
    end

    it "turns centre, right and justify alignment into Bootstrap classes" do
      expect(convert(%q{<p style="text-align:center;">A</p>})).to eq %q{<p class="text-center">A</p>}
      expect(convert(%q{<h2 style="text-align:right;">B</h2>})).to eq %q{<h2 class="text-right">B</h2>}
      expect(convert(%q{<p style="text-align:justify;">C</p>})).to eq %q{<p class="text-justify">C</p>}
    end

    it "accepts the spacing and case of styles not tidied by the sanitizer" do
      expect(convert(%q{<p style="TEXT-ALIGN: Center">A</p>})).to eq %q{<p class="text-center">A</p>}
    end

    it "keeps the alignment but drops any other CSS" do
      expect(convert(%q{<p style="color:red;text-align:right;font-size:2em;">A</p>})).to eq %q{<p class="text-right">A</p>}
    end

    it "drops left alignment, the default, and styles with no alignment" do
      expect(convert(%q{<p style="text-align:left;">A</p><p style="color:red;">B</p>})).to eq "<p>A</p><p>B</p>"
    end

    it "keeps a table cell's other attributes" do
      html = %q{<table><tbody><tr><td data-row="row-1" style="text-align:right;">A</td></tr></tbody></table>}
      expect(convert(html)).to eq %q{<table><tbody><tr><td data-row="row-1" class="text-right">A</td></tr></tbody></table>}
    end

    it "converts each element, including nested ones, on its own" do
      html = %q{<p style="text-align:center;">A <strong>bold</strong></p><ol><li style="text-align:right;">B</li><li>C</li></ol>}
      expect(convert(html)).to eq %q{<p class="text-center">A <strong>bold</strong></p><ol><li class="text-right">B</li><li>C</li></ol>}
    end

    it "leaves text that only looks like a style alone" do
      html = %q{<p>Write style="text-align:center;" in the HTML</p>}
      expect(convert(html)).to eq html
    end

    it "leaves editor HTML without styles exactly as it was, so those rows aren't rewritten" do
      html = %q{<p>Fish &amp; chips&nbsp;<a href="/news/1?a=1&amp;b=2">here</a><br></p><p><br></p><blockquote>Q</blockquote>}
      expect(convert(html)).to eq html
    end
  end

  describe "#up" do
    it "converts editor HTML in each column, but leaves Markdown alone" do
      styled = %q{<p style="text-align:center;">A</p>}
      records = [create(:article), create(:news), create(:club), create(:event)]
      records.zip(%i[text summary notes note]).each do |record, column|
        record.update_columns(markdown: false, column => styled)
      end
      markdown = create(:article, markdown: true, text: styled)

      ActiveRecord::Migration.suppress_messages { described_class.new.up }

      expect(records.map(&:reload).zip(%i[text summary notes note]).map { |record, column| record.public_send(column) }).
        to all(eq %q{<p class="text-center">A</p>})
      expect(markdown.reload.text).to eq styled
    end
  end
end
