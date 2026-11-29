class ScopeMusicSlugToAuthor < ActiveRecord::Migration[8.1]
  def change
    add_index :repertoire_musics, [ :author_id, :slug ], unique: true
    remove_index :repertoire_musics, :slug, unique: true
  end
end
