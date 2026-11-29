# == Schema Information
#
# Table name: repertoire_musics
# Database name: primary
#
#  id                :bigint           not null, primary key
#  cifra_fingerprint :string
#  content_json      :jsonb
#  content_raw       :text
#  original_key      :string
#  slug              :string
#  title             :string
#  youtube_url       :string
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  author_id         :bigint           not null
#
# Indexes
#
#  index_repertoire_musics_on_author_id          (author_id)
#  index_repertoire_musics_on_cifra_fingerprint  (cifra_fingerprint)
#  index_repertoire_musics_on_author_id_and_slug  (author_id,slug) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (author_id => repertoire_authors.id)
#
require "test_helper"

class Repertoire::MusicTest < ActiveSupport::TestCase
  test "older songs show their stored paste or reconstruct a traditional chart from reviewed chords" do
    music = repertoire_musics(:one)
    music.update_columns(content_raw: "E   A\nUma voz", content_json: nil)
    assert_equal "E   A\nUma voz", music.reload.chart_for_paste_field

    music.update!(content_raw: "[E]Uma [A]voz")
    assert_equal "E   A\nUma voz", music.reload.chart_for_paste_field
  end

  test "saving reviewed ChordPro keeps the exact editable source and chord positions" do
    music = Repertoire::Music.create!(title: "Reviewed song", original_key: "E", author: repertoire_authors(:padre_jonas), content_raw: "[E]Um d[Cº]ia")

    assert_equal "[E]Um d[Cº]ia", music.reload.content_raw
    assert_equal [ "E", "Cº" ], music.content_json.first["lines"].first["parts"].filter_map { |part| part["chord"] }
  end

  test "reviewed chords feed transposition, exports, and generated slides" do
    music = Repertoire::Music.create!(title: "Output song", author: repertoire_authors(:padre_jonas), original_key: "C", content_raw: "[Cº]Um dia [G/B]eu saí")

    transposed = Repertoire::TranspositionService.call(music.content_json, "C", "D")
    formatted = Repertoire::CifraFormatterService.call(transposed).dig(:sections, 0, :lines, 0)

    assert_includes formatted[:chord_line], "Dº"
    assert_includes formatted[:chord_line], "A/C#"
    assert_equal "Um dia eu saí", formatted[:lyric_line]
    assert_equal [ "Um dia eu saí" ], music.slide_deck.slides_json.first["lines"]
  end

  test "existing chart with a section label opens as editable ChordPro without moving its chords" do
    music = repertoire_musics(:one)
    legacy_json = Repertoire::ChordproReader.call("[Coro]\n\n[C]Um [G/B]dia")
    music.update_columns(content_raw: "[Coro]\nC    G/B\nUm dia", content_json: legacy_json)

    assert_equal "[Coro]\n\n[C]Um [G/B]dia", music.reload.content_raw
    assert_equal legacy_json.map(&:with_indifferent_access), music.content_json
  end

  test "a legacy chart with only raw text opens with its existing chord positions" do
    music = repertoire_musics(:one)
    music.update_columns(content_raw: "C   G\nUma voz", content_json: nil)
    assert_equal "[C]Uma [G]voz", music.reload.content_raw
    music.update!(title: "Outro título")
    assert_equal "C   G\nUma voz", music.reload[:content_raw]
  end

  test "an unfamiliar reviewed ChordPro marker remains editable exactly as saved" do
    music = Repertoire::Music.create!(title: "Unfamiliar marker", original_key: "C", author: repertoire_authors(:padre_jonas), content_raw: "[Cx]Um dia\n[G]eu saí")

    assert_equal "[Cx]Um dia\n[G]eu saí", music.reload.content_raw
  end
  test "should not save music without title" do
    music = Repertoire::Music.new(author: repertoire_authors(:padre_jonas), original_key: "E")
    assert_not music.save, "Saved the music without a title"
  end

  test "should save music with valid attributes" do
    music = Repertoire::Music.new(title: "Test Song", author: repertoire_authors(:padre_jonas), original_key: "E")
    assert music.save
  end

  test "can associate with liturgical seasons and mass parts" do
    music = repertoire_musics(:one)
    season = repertoire_liturgical_seasons(:one)
    part = repertoire_mass_parts(:one)

    music.liturgical_seasons << season
    music.mass_parts << part

    assert_includes music.liturgical_seasons, season
    assert_includes music.mass_parts, part
  end
end
