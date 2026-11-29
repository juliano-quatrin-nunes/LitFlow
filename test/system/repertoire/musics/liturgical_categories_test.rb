require "application_system_test_case"

class Repertoire::LiturgicalCategoriesTest < ApplicationSystemTestCase
  setup do
    @music = repertoire_musics(:one)
    @season = repertoire_liturgical_seasons(:one)
    @part = repertoire_mass_parts(:one)
  end

  test "assigning liturgical categories to a music" do
    visit new_session_path
    fill_in "email_address", with: "user@example.com"
    fill_in "password", with: "password"
    click_button "Entrar"
    assert_current_path root_path
    visit repertoire_music_by_author_show_path(@music.author, @music)

    assert_no_text @season.name
    assert_no_text @part.name

    click_on "Ações"
    click_on "Editar Categorias"

    assert_text "Editar Categorias"

    within "dialog" do
      check @season.name
      check @part.name
      click_button "Salvar"
    end

    assert_no_selector "dialog", text: "Editar Categorias"

    assert_text @season.name
    assert_text @part.name
  end

  test "filtering music on the index page" do
    music = repertoire_musics(:one)
    season = repertoire_liturgical_seasons(:one)
    part = repertoire_mass_parts(:one)

    music.liturgical_seasons << season
    music.mass_parts << part

    other_music = repertoire_musics(:two)

    visit repertoire_musics_path

    assert_text music.title
    assert_text other_music.title

    # Filter by season
    within "[data-search-target=filters]" do
      click_on "Tempo: Todos"
      click_on season.name
    end

    assert_text music.title
    assert_no_text other_music.title

    # Filter by part (combine)
    within "[data-search-target=filters]" do
      click_on "Parte: Todas"
      click_on part.name
    end

    assert_text music.title
    assert_no_text other_music.title

    # Clear filters
    within "[data-search-target=filters]" do
      click_on "Limpar"
    end

    assert_text music.title
    assert_text other_music.title
  end

  test "searching by author or lyric and clearing the query" do
    visit repertoire_musics_path
    input = find("input[name=q]")
    input.set("Espírito").send_keys(:enter)
    assert_text @music.title
    assert_no_text repertoire_musics(:two).title

    input.set("Desconhecido").send_keys(:enter)
    assert_text repertoire_musics(:two).title
    assert_no_text @music.title

    click_on "Limpar", exact: true
    assert_text @music.title
    assert_text repertoire_musics(:two).title
  end
end
