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
    find("#pasted_chart").set("Am\nUm dia")
    click_button "Revisar cifra"

    assert_selector "[data-role=chordpro-preview]"
    assert_field "repertoire_music_content_raw", with: "[Am]\nUm dia"
    click_button "Tratar como letra"
    assert_field "repertoire_music_content_raw", with: "Am\nUm dia"

    click_button "Atualizar prévia"
    assert_selector "[data-role=chordpro-preview] pre", text: "Am"
    assert_field "repertoire_music_content_raw", with: "Am\nUm dia"

    click_button "Salvar e revisar slides"
    click_button "Voltar à cifra"
    assert_field "repertoire_music_content_raw", with: "Am\nUm dia"
  end
end
