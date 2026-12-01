# The editor saved text alignment as inline styles (PR #356); it now uses Bootstrap's text-* classes (issue #365).
class ConvertEditorAlignStylesToClasses < ActiveRecord::Migration[8.1]
  COLUMNS = { articles: :text, news: :summary, clubs: :notes, events: :note }.freeze

  def up
    COLUMNS.each do |table, column|
      select_rows("SELECT id, #{column} FROM #{table} WHERE markdown = 0 AND #{column} LIKE '%style=%'").each do |id, html|
        converted = html.gsub(/ style="([^"]*)"/) do
          align = $1[/text-align:\s*(right|center|justify)/, 1]
          align ? %( class="text-#{align}") : ""
        end
        update("UPDATE #{table} SET #{column} = #{quote(converted)} WHERE id = #{id.to_i}") unless converted == html
      end
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
