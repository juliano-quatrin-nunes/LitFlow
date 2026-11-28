require "test_helper"

class Repertoire::MusicIntegrationTest < ActiveSupport::TestCase
  test "saves converted ChordPro as the editable source and structured content" do
    author = repertoire_authors(:padre_jonas)
    draft = Repertoire::SongImportConverter.call("E                  C#m\nVem e eu mostrarei que o meu caminho")
    music = Repertoire::Music.new(
      title: "Vem e eu mostrarei",
      original_key: "E",
      author: author,
      original_key: "E",
      content_raw: draft[:chordpro]
    )

    music.save!

    assert_equal draft[:chordpro], music.reload.content_raw
    assert_not_nil music.content_json
    assert_equal "E", music.content_json.first["lines"].first["parts"].first["chord"]
  end
end
