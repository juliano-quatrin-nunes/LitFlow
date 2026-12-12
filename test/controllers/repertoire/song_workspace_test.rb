require "test_helper"

class Repertoire::SongWorkspaceTest < ActionDispatch::IntegrationTest
  setup { sign_in_as users(:user) }

  test "invalid categories redisplay the reviewed source and original paste without creating a song" do
    assert_no_difference("Repertoire::Music.count") do
      post repertoire_musics_path, params: {
        pasted_chart: "D\nCifra inicial",
        repertoire_music: { title: "Rascunho", original_key: "D", content_raw: "[D]Cifra revisada" }
      }
    end
    assert_response :unprocessable_entity
    assert_select "#song-panel-1:not([hidden]) [data-role=chordpro-preview]", text: /revisada/
    assert_select "#mass_part_ids_error:not([hidden])", text: /Escolha ao menos um momento/
    assert_select "#liturgical_season_ids_error:not([hidden])", text: /Escolha ao menos um tempo/
    assert_select("#pasted_chart") { |fields| assert_equal "D\nCifra inicial", fields.first["value"] }
    assert_select "#repertoire_music_content_raw", text: "[D]Cifra revisada"
  end

  test "Geral and specific seasons cannot be submitted together" do
    geral = Repertoire::LiturgicalSeason.create!(name: "Geral", slug: "geral")
    music = repertoire_musics(:one)
    assert_no_changes -> { music.reload.liturgical_season_ids } do
      patch repertoire_music_by_author_update_path(music.author, music), params: {
        next_step: "slides", repertoire_music: { liturgical_season_ids: [ geral.id, repertoire_liturgical_seasons(:one).id ] }
      }
    end
    assert_response :unprocessable_entity
    assert_select "#liturgical_season_ids_error", text: /Escolha Geral ou tempos específicos/
  end
end
