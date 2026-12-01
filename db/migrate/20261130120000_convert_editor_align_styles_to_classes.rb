# The editor saved text alignment as inline styles (PR #356); it now uses Bootstrap's text-* classes (issue #365).
class ConvertEditorAlignStylesToClasses < ActiveRecord::Migration[8.1]
  COLUMNS = { articles: :text, news: :summary, clubs: :notes, events: :note }.freeze

  # Replaces each element's inline style with the matching Bootstrap alignment class, dropping the rest of the style.
  # The HTML is parsed rather than matched with a regex so that text like style="..." in a paragraph is left alone.
  def self.align_styles_to_classes(html)
    fragment = Loofah.html5_fragment(html)
    fragment.css("[style]").each do |node|
      align = node["style"][/text-align:\s*(right|center|justify)\b/i, 1]
      node.remove_attribute("style")
      node["class"] = "text-#{align.downcase}" if align
    end
    fragment.to_s
  end

  def up
    COLUMNS.each do |table, column|
      select_rows("SELECT id, #{column} FROM #{table} WHERE markdown = 0 AND #{column} LIKE '%style=%'").each do |id, html|
        converted = self.class.align_styles_to_classes(html)
        update("UPDATE #{table} SET #{column} = #{quote(converted)} WHERE id = #{id.to_i}") unless converted == html
      end
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
