require "test_helper"

class Repertoire::MusicsControllerTest < ActionDispatch::IntegrationTest
  test "a chord inside a word does not create a wrap point on the musician view" do
    music = repertoire_musics(:one)
    music.update!(content_raw: "[E]Um d[C]ia eu saí")

    get repertoire_music_by_author_show_url(music.author, music)

    assert_response :success
    assert_select "[data-role=lyric-word][data-lyric=dia].whitespace-nowrap"
    assert_select "[data-role=lyric-word][data-lyric=Um].whitespace-nowrap"
  end

  test "a chord placed on whitespace remains visible on the musician view" do
    music = repertoire_musics(:one)
    music.update!(content_raw: "[E]Um [C] dia")

    get repertoire_music_by_author_show_url(music.author, music)

    assert_select "[data-music-view-mode-target=musician] [data-role=space-chord]", text: "C"
  end

  test "copied chart uses reviewed content with whole lyric words" do
    sign_in_as users(:user)
    music = repertoire_musics(:one)
    music.update!(content_raw: "[Cº]Um d[G/B]ia")

    get repertoire_music_by_author_show_url(music.author, music)

    assert_select "#music-raw-content", text: /Cº.*G\/B.*Um dia/m
  end

  test "copied chart keeps chord formatting and renders brackets in lyrics as text" do
    sign_in_as users(:user)
    music = repertoire_musics(:one)
    music.update!(content_raw: "[D]A <em>palavra</em>")

    get repertoire_music_by_author_show_url(music.author, music)

    assert_select "#music-html-content pre b", text: "D"
    assert_select "#music-html-content pre", text: /A <em>palavra<\/em>/
    assert_select "#music-html-content em", count: 0
  end
  test "convert and review shows an editable ChordPro draft and preview before saving" do
    sign_in_as users(:user)
    post preview_repertoire_musics_url, params: {
      pasted_chart: "Cº     G/B\nUm dia eu saí",
      repertoire_music: { title: "Draft", author_id: repertoire_authors(:padre_jonas).id }
    }

    assert_response :success
    assert_select "textarea[name='repertoire_music[content_raw]']", text: /\[Cº\]Um dia \[G\/B\]eu saí/
    assert_select "[data-role=chordpro-preview] [data-lyric='Um'] button", text: "Cº"
    assert_select "[data-role=chordpro-preview] [data-lyric='eu'] button", text: "G/B"
    assert_equal 0, Repertoire::Music.where(title: "Draft").count
  end

  test "review keeps a terminal chord above the end of its lyric" do
    sign_in_as users(:user)
    post preview_repertoire_musics_url, params: {
      pasted_chart: "[A]Christe eleison[G]",
      repertoire_music: { title: "Kyrie", original_key: "D" }
    }

    assert_response :success
    assert_select "[data-role=chordpro-preview] [data-lyric='Christe'] .text-accent-foreground", text: "A"
    assert_select "[data-role=chordpro-preview] [data-lyric='eleison'] .text-accent-foreground", text: "G"
  end

  test "review exposes a treat-as-lyrics action and saving preserves the correction" do
    sign_in_as users(:user)
    author = repertoire_authors(:padre_jonas)
    post preview_repertoire_musics_url, params: {
      pasted_chart: "Am\nUm dia",
      repertoire_music: { title: "Ambiguous review", original_key: "D", author_id: author.id }
    }

    assert_response :success
    assert_select "[data-chart-line='0'] [data-role=import-warning] button[data-chart-treat-as-lyrics]", text: "Tratar como letra"

    post repertoire_musics_url, params: {
      repertoire_music: { title: "Ambiguous review", original_key: "D", author_id: author.id, mass_part_ids: [ repertoire_mass_parts(:one).id ], liturgical_season_ids: [ repertoire_liturgical_seasons(:one).id ], content_raw: "Am\nUm dia" }
    }
    music = Repertoire::Music.find_by!(title: "Ambiguous review")
    get repertoire_music_by_author_edit_url(author, music)

    assert_select "textarea[name='repertoire_music[content_raw]']", text: /Am\nUm dia/
    assert_equal "Am\nUm dia", music.reload.content_raw
  end

  test "a validation error keeps reviewed lyrics available to correct and resubmit" do
    sign_in_as users(:user)
    post repertoire_musics_path, params: { repertoire_music: { title: "", original_key: "D", content_raw: "[D]Revisada" } }

    assert_response :unprocessable_entity
    assert_select "textarea[name='repertoire_music[content_raw]']", text: /Revisada/
    assert_select "[data-role=chordpro-preview]", text: /Revisada/
  end

  test "refreshing an existing draft previews the edit under the original address" do
    sign_in_as users(:user)
    music = repertoire_musics(:one)
    patch repertoire_music_by_author_preview_path(music.author, music), params: {
      review_action: "refresh", pasted_chart: "Original",
      repertoire_music: { content_raw: "[D]Revisada", author_id: repertoire_authors(:unknown_author).id }
    }

    assert_response :success
    assert_select "form[action=?]", repertoire_music_by_author_update_path(music.author, music)
    assert_select "[data-role=chordpro-preview]", text: /Revisada/
  end

  test "editing an existing song opens its chord positions as ChordPro without changing slides" do
    sign_in_as users(:user)
    music = repertoire_musics(:one)
    original_slides = music.slide_deck.slides_json.deep_dup

    get repertoire_music_by_author_edit_url(music.author, music)

    assert_response :success
    assert_select "textarea[name='repertoire_music[content_raw]']", text: /\[E\]/
    assert_equal original_slides, music.slide_deck.reload.slides_json
  end
  test "should get index" do
    get repertoire_musics_url
    assert_response :success
  end

  test "should show music" do
    music = repertoire_musics(:one)
    get repertoire_music_by_author_show_url(music.author, music)
    assert_response :success
    assert_select ".text-accent-foreground", text: "E"
  end

  test "should show transposed music" do
    music = repertoire_musics(:one)
    get repertoire_music_by_author_show_url(music.author, music, key: "G")
    assert_response :success
    assert_select ".text-accent-foreground", text: "G"
    assert_select "span", text: "G" # The current key in KeyMutator
  end

  test "invalid original keys keep the submitted song in the form" do
    sign_in_as users(:user)
    get new_repertoire_music_url
    assert_select "input[name='repertoire_music[original_key]'][required]"

    [ nil, "", "   ", "Z" ].each do |key|
      assert_no_difference "Repertoire::Music.count" do
        post repertoire_musics_url, params: {
          repertoire_music: { title: "Canto novo", mass_part_ids: [ repertoire_mass_parts(:one).id ], liturgical_season_ids: [ repertoire_liturgical_seasons(:one).id ], content_raw: "[D]Aleluia", original_key: key }
        }
      end
      assert_response :unprocessable_entity
      assert_select "#error_explanation li", text: /Tom original/
      assert_select "input[name='repertoire_music[title]'][value='Canto novo']"
      assert_select "textarea[name='repertoire_music[content_raw]']", text: /\[D\]Aleluia/
    end
  end

  test "a legacy song without a key shows its original chords until corrected" do
    music = repertoire_musics(:one)
    music.update_column(:original_key, nil)

    get repertoire_music_by_author_url(music.author, music, key: "G")
    assert_response :success
    assert_select ".text-accent-foreground", text: "E"
    assert_select "[data-controller=key-mutator]", count: 0

    sign_in_as users(:user)
    get repertoire_music_by_author_url(music.author, music)
    assert_select "a[href=?]", repertoire_music_by_author_edit_path(music.author, music), text: "Informar tom"

    patch repertoire_music_by_author_update_url(music.author, music), params: { repertoire_music: { original_key: "E" } }
    follow_redirect!
    assert_select "[data-controller=key-mutator]"
  end

  test "an unsupported requested key falls back to the original music" do
    music = repertoire_musics(:one)
    get repertoire_music_by_author_url(music.author, music, key: "H")
    assert_response :success
    assert_select "[data-controller=key-mutator] span", text: "E"
  end

  test "should filter music by season" do
    music = repertoire_musics(:one)
    season = repertoire_liturgical_seasons(:one)
    music.liturgical_seasons << season

    get repertoire_musics_url(season: season.slug)
    assert_response :success
    assert_select "h2", text: music.title

    other_music = repertoire_musics(:two)
    assert_select "h2", { text: other_music.title, count: 0 }
  end

  test "should include general (geral) season music when filtering by specific season" do
    music = repertoire_musics(:one)
    season = repertoire_liturgical_seasons(:one)
    music.liturgical_seasons << season

    general_music = repertoire_musics(:two)
    general_season = Repertoire::LiturgicalSeason.find_or_create_by!(name: "Geral", slug: "geral")
    general_music.liturgical_seasons << general_season

    get repertoire_musics_url(season: season.slug)
    assert_response :success
    assert_select "h2", text: music.title
    assert_select "h2", text: general_music.title
  end

  test "should filter music by mass part" do
    music = repertoire_musics(:one)
    part = repertoire_mass_parts(:one)
    music.mass_parts << part

    get repertoire_musics_url(part: part.slug)
    assert_response :success
    assert_select "h2", text: music.title

    other_music = repertoire_musics(:two)
    assert_select "h2", { text: other_music.title, count: 0 }
  end

  test "should combine filters" do
    music = repertoire_musics(:one)
    season = repertoire_liturgical_seasons(:one)
    part = repertoire_mass_parts(:one)
    music.liturgical_seasons << season
    music.mass_parts << part

    other_music = repertoire_musics(:two)
    other_music.liturgical_seasons << season

    get repertoire_musics_url(season: season.slug, part: part.slug)
    assert_response :success
    assert_select "h2", text: music.title
    assert_select "h2", { text: other_music.title, count: 0 }
  end

  test "should search music by title" do
    music = repertoire_musics(:one)
    get repertoire_musics_url(q: music.title)
    assert_response :success
    assert_select "h2", text: music.title

    other_music = repertoire_musics(:two)
    assert_select "h2", { text: other_music.title, count: 0 }
  end

  test "should search music by author name" do
    music = repertoire_musics(:one)
    get repertoire_musics_url(q: music.author.name)
    assert_response :success
    assert_select "h2", text: music.title
  end

  test "should search music by lyrics" do
    music = repertoire_musics(:one) # Content: [E]Vem [A]Espírito
    get repertoire_musics_url(q: "Espírito")
    assert_response :success
    assert_select "h2", text: music.title
  end

  test "library scope mine returns only musics saved by the current user" do
    user = users(:user)
    sign_in_as user
    mine = repertoire_musics(:one)
    other = repertoire_musics(:two)
    SavedMusic.create!(user: user, music: mine)

    get repertoire_musics_url(library: "mine")

    assert_response :success
    assert_select "h2", text: mine.title
    assert_select "h2", { text: other.title, count: 0 }
  end

  test "library scope all returns every music (default behavior)" do
    user = users(:user)
    sign_in_as user
    mine = repertoire_musics(:one)
    other = repertoire_musics(:two)
    SavedMusic.create!(user: user, music: mine)

    get repertoire_musics_url(library: "all")

    assert_response :success
    assert_select "h2", text: mine.title
    assert_select "h2", text: other.title
  end

  test "new page has a single visual chart and makes ChordPro available through its menu" do
    sign_in_as users(:user)

    get new_repertoire_music_url

    assert_response :success
    assert_select "section[aria-label='Dados e cifra'] [data-role=chordpro-preview]", count: 1
    assert_select "details button", text: "Editar em ChordPro"
    assert_select "[data-chart-editor-target='sourcePanel'][hidden]"
    assert_select "#song-panel-3", count: 0
  end

  test "create opens the saved musician view and offers slide editing" do
    sign_in_as users(:user)
    author = repertoire_authors(:padre_jonas)

    post repertoire_musics_url, params: {
      repertoire_music: {
        title: "Música Nova com Slides",
        mass_part_ids: [ repertoire_mass_parts(:one).id ], liturgical_season_ids: [ repertoire_liturgical_seasons(:one).id ],
        author_id: author.id,
        original_key: "E",
        content_raw: "[E]linha"
      }
    }

    music = Repertoire::Music.find_by!(title: "Música Nova com Slides")
    assert_redirected_to repertoire_music_by_author_show_path(music.author, music)

    get repertoire_music_by_author_url(music.author, music)
    assert_response :success
    assert_select "[data-controller=key-mutator] span", text: "E"
    assert_select "a[href=?]", repertoire_music_by_author_edit_path(music.author, music, step: 3), text: "Revisar slides"
  end

  test "edit page renders the slide editor inline when slide_deck has slides" do
    sign_in_as users(:user)
    music = repertoire_musics(:one)

    get repertoire_music_by_author_edit_url(music.author, music)

    assert_response :success
    assert_select "turbo-frame[id=slide_deck_editor]" do
      assert_select "[data-controller~=slide-workspace]"
    end
  end

  test "edit page shows generate button when slide_deck has no slides yet" do
    sign_in_as users(:user)
    music = repertoire_musics(:one)
    music.slide_deck.update!(slides_json: [], slide_sequence: [])

    get repertoire_music_by_author_edit_url(music.author, music)

    assert_response :success
    assert_match repertoire_music_regenerate_slide_deck_path(music.author, music), response.body
    assert_select "turbo-frame[id=slide_deck_editor] [data-controller~=slide-workspace]", false
  end

  test "edit page shows cifra-changed hint when content_raw hash differs from slides_generated_from" do
    sign_in_as users(:user)
    music = repertoire_musics(:one)
    music.slide_deck.update!(slides_generated_from: "some-old-hash-that-does-not-match")

    get repertoire_music_by_author_edit_url(music.author, music)

    assert_response :success
    assert_select "[data-role=cifra-changed-banner]"
  end

  test "edit page hides cifra-changed hint when hashes match" do
    sign_in_as users(:user)
    music = repertoire_musics(:one)
    music.slide_deck.update!(slides_generated_from: Digest::SHA1.hexdigest(music.content_raw))

    get repertoire_music_by_author_edit_url(music.author, music)

    assert_response :success
    assert_select "[data-role=cifra-changed-banner][hidden]"
  end

  test "Music update with changed content_raw does not overwrite slides_json or slide_sequence" do
    user = users(:user)
    sign_in_as user
    music = repertoire_musics(:one)
    deck = music.slide_deck
    original_slides_json = deck.slides_json.deep_dup
    original_sequence = deck.slide_sequence.deep_dup
    original_generated_from = deck.slides_generated_from

    patch repertoire_music_by_author_update_url(music.author, music),
          params: { repertoire_music: { content_raw: "G\nUma cifra totalmente diferente" } }

    deck.reload
    assert_equal original_slides_json, deck.slides_json
    assert_equal original_sequence, deck.slide_sequence
    assert_equal original_generated_from, deck.slides_generated_from
  end

  test "Music update persists slide edits alongside content_raw atomically" do
    user = users(:user)
    sign_in_as user
    music = repertoire_musics(:one)
    edited_sections = [
      { "id" => "verse_1", "type" => "verse", "label" => "Estrofe 1", "lines" => [ "Letra editada na mesma submissão" ] }
    ]

    patch repertoire_music_by_author_update_url(music.author, music),
          params: {
            repertoire_music: {
              content_raw: "[E]Letra atualizada",
              slide_deck_attributes: {
                id: music.slide_deck.id,
                slides_json: edited_sections.to_json,
                slide_sequence: [ "verse_1" ].to_json
              }
            }
          }

    music.reload
    assert_includes music.content_raw, "Letra atualizada"
    assert_equal edited_sections, music.slide_deck.slides_json
    assert_equal [ "verse_1" ], music.slide_deck.slide_sequence
  end

  test "should show liturgical context on music page" do
    music = repertoire_musics(:one)
    season = repertoire_liturgical_seasons(:one)
    part = repertoire_mass_parts(:one)

    music.liturgical_seasons << season
    music.mass_parts << part

    get repertoire_music_by_author_show_url(music.author, music)
    assert_response :success

    assert_select "a[href=?]", repertoire_musics_path(season: season.slug), text: /#{season.name}/
    assert_select "a[href=?]", repertoire_musics_path(part: part.slug), text: /#{part.name}/
  end
end
