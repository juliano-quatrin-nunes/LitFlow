class AddPastedChartToRepertoireMusics < ActiveRecord::Migration[8.1]
  def change
    add_column :repertoire_musics, :pasted_chart, :text
  end
end
