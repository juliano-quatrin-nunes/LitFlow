require "application_system_test_case"

class Repertoire::SongWorkspaceFlowTest < ApplicationSystemTestCase
  setup do
    visit new_session_path
    fill_in "email_address", with: "user@example.com"
    fill_in "password", with: "password"
    click_button "Entrar"
    assert_current_path root_path
  end

  test "categories, reviewed chords and repeated slide edits survive the workspace" do
    Repertoire::LiturgicalSeason.create!(name: "Geral", slug: "geral")
    visit new_repertoire_music_path
    fill_in "Título", with: "Canto do coral"
    fill_in "Tom original", with: "D"
    fill_in "Cifra e letra", with: "[D]Primeira linha\n\n[G]Última linha"
    click_button "Revisar cifra"
    assert_text "Escolha ao menos um momento da missa."
    assert_text "Escolha ao menos um tempo litúrgico."
    check "Entrada"
    check "Geral"
    check "Quaresma"
    assert_unchecked_field "Geral"
    check "Geral"
    assert_unchecked_field "Quaresma"
    click_button "Revisar cifra"
    assert_selector "section[aria-label='Revisar cifra']:focus"
    fill_in "ChordPro — fonte editável", with: "[D]Cifra revisada\n\n[G]Última linha"
    click_button "Voltar aos dados"
    assert_checked_field "Entrada"
    click_button "Revisar cifra"
    assert_field "ChordPro — fonte editável", with: "[D]Cifra revisada\n\n[G]Última linha"
    page.execute_script(<<~JS)
      const originalFetch = window.fetch
      window.fetch = function(...args) {
        if (String(args[0]).endsWith("/repertoire/musics")) {
          window.fetch = originalFetch
          return Promise.resolve(new Response("Indisponível", {status: 503, headers: {"Content-Type": "text/html"}}))
        }
        return originalFetch.apply(this, args)
      }
    JS
    click_button "Salvar e revisar slides"
    assert_text "O envio falhou. Seu rascunho continua aqui"
    assert_field "ChordPro — fonte editável", with: "[D]Cifra revisada\n\n[G]Última linha"
    click_button "Salvar e revisar slides"

    assert_selector "section[aria-label='Revisar slides']:focus"
    assert_selector "[aria-label='Ordem de apresentação'] button[aria-pressed]", count: 2
    find("button[aria-label='Duplicar Estrofe 1']").click
    assert_selector "button[aria-label='Remover repetição de Estrofe 1']", count: 1
    find("div[data-index='1'] button[aria-label='Mover Estrofe 1 para a direita']").send_keys(:enter)
    fill_in "Rótulo", with: "Refrão final"
    select "Refrão", from: "Tipo"
    fill_in "Linhas", with: "Texto manual"
    assert_selector "[aria-label='Prévia do slide']", text: "Texto manual"
    assert_selector "button[aria-pressed]", text: "Refrão final", count: 2
    click_button "Voltar à cifra"
    click_button "Voltar aos dados"
    fill_in "Título", with: "Canto revisado"
    click_button "Revisar cifra"
    click_button "Salvar e revisar slides"

    dismiss_confirm { click_button "Regenerar slides" }
    assert_field "Linhas", with: "Texto manual"
    page.current_window.resize_to(390, 844)
    assert_selector "[aria-label='Prévia do slide']", text: "Texto manual"
    assert page.evaluate_script(<<~JS)
      (() => {
        const preview = document.querySelector('[aria-label="Prévia do slide"]').getBoundingClientRect()
        const editor = document.querySelector('[data-slide-workspace-target="lines"]').getBoundingClientRect()
        return preview.top >= editor.bottom && Math.abs(preview.width / preview.height - 4 / 3) < 0.04
      })()
    JS
    click_button "Concluir e ver música"

    music = Repertoire::Music.find_by!(title: "Canto revisado")
    assert_current_path repertoire_music_by_author_show_path(music.author, music)
    assert_equal %w[verse_1 verse_2 verse_1], music.slide_deck.slide_sequence
    assert_equal "chorus", music.slide_deck.slides_json.first.fetch("type")
    assert_equal ["Texto manual"], music.slide_deck.slides_json.first.fetch("lines")
    assert_equal ["Geral"], music.liturgical_seasons.pluck(:name)
    assert_equal ["Entrada"], music.mass_parts.pluck(:name)
  end
end
