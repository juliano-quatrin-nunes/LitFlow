require "application_system_test_case"

class Repertoire::ChordproReviewTest < ApplicationSystemTestCase
  test "musician converts, corrects an ambiguous line, and reopens the reviewed source" do
    visit new_session_path
    fill_in "email_address", with: "user@example.com"
    fill_in "password", with: "password"
    click_button "Entrar"
    assert_current_path root_path

    visit new_repertoire_music_path
    fill_in "Título", with: "Revisão de Am"
    fill_in "Tom original", with: "D"
    check "Comunhão"
    check "Quaresma"
    click_button "Colar cifra"
    fill_in "Cole os acordes acima da letra", with: "Am\nUm dia"
    click_button "Inserir cifra"

    assert_selector "[data-role=chordpro-preview]"
    click_button "Tratar como letra"
    assert_selector "[data-role=chordpro-preview] [data-lyric=Am]"
    assert_no_selector "[data-role=import-warning]"
    click_button "Salvar música"
    assert_selector "[data-music-view-mode-target=musician] [data-lyric=Am]"
    music = Repertoire::Music.find_by!(title: "Revisão de Am")
    assert_current_path repertoire_music_by_author_show_path(music.author, music)

    visit repertoire_music_by_author_edit_path(music.author, music)
    find("summary[aria-label='Opções da cifra']").click
    click_button "Editar em ChordPro"
    assert_field "ChordPro", with: "Am\nUm dia"
  end

  test "moving a chord with the keyboard saves its position inside a word on another line" do
    visit new_session_path
    fill_in "email_address", with: "user@example.com"
    fill_in "password", with: "password"
    click_button "Entrar"
    assert_current_path root_path

    music = Repertoire::Music.create!(title: "Uma cifra para mover", original_key: "D", content_raw: "[D]Senhor\nCantemos")
    visit repertoire_music_by_author_edit_path(music.author, music)
    find("button[data-chart-chord][aria-label='Editar acorde D']").click
    click_button "Mover", exact: true
    find("[data-chart-line='0'] [data-chart-edit]:focus").send_keys(:tab)
    find("[data-chart-line='1'] [data-chart-edit]:focus").send_keys(:enter)
    find_field("Letra").send_keys(:home, :right)
    click_button "Mover para o cursor"
    assert_selector "[data-chart-line='1'] [data-lyric=Cantemos] button", text: "D"
    click_button "Salvar música"
    assert_current_path repertoire_music_by_author_show_path(music.author, music)
    assert_equal "Senhor\nC[D]antemos", music.reload.content_raw
    assert_selector "[data-role=lyric-word][data-lyric=Cantemos]", text: /C\s*D\s*antemos/
  end
end
