require 'rails_helper'

describe WysiwygEditable do
  [
    [Article, :text],
    [News, :summary],
  ].each do |klass, field|
    context klass do
      it "provides editor_html and html" do
        expect(klass.column_names).to include("markdown")
        expect(klass.new).to respond_to(:editor_html)
        expect(klass.new).to respond_to(:html)
      end

      it "rejects an empty Quill editor's placeholder markup as blank #{field}" do
        record = klass.new(markdown: false, field => "<p><br></p>")
        record.valid?
        expect(record.errors[field]).to include("can't be blank")
      end

      it "rejects a blank #{field} on update too, not just create" do
        record = create(klass.name.underscore.to_sym)
        record.markdown = false
        record.public_send("#{field}=", "<p><br></p>")
        expect(record).to_not be_valid
        expect(record.errors[field]).to include("can't be blank")
      end
    end
  end

  describe "#html" do
    it "gives editor tables Bootstrap's styles and a wrapper that scrolls on phones, but leaves boards alone" do
      text = %q{<p>Results</p><table><tbody><tr><td data-row="r1">A</td></tr></tbody></table><p>[FEN:8/8/8/8/8/8/8/K6k w - - 0 1]</p>}
      html = create(:article, markdown: false, text: text).html

      expect(html).to include(%q{<div class="table-responsive"><table class="table table-bordered"><tbody><tr><td data-row="r1">A</td>})
      expect(html).to include(%q{<table class="board})
      expect(html.scan("table-responsive").size).to eq 1
    end

    it "leaves Markdown tables as they were" do
      html = create(:article, markdown: true, text: "| A |\n|---|\n| 1 |").html
      expect(html).to include("<table>")
      expect(html).to_not include("table-responsive")
    end
  end
end
