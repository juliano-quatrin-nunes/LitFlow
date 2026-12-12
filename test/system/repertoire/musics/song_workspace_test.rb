require "application_system_test_case"

class Repertoire::SongWorkspaceFlowTest < ApplicationSystemTestCase
  setup do
    visit new_session_path
    fill_in "email_address", with: "user@example.com"
    fill_in "password", with: "password"
    click_button "Entrar"
    assert_current_path root_path
  end

  test "regenerating a multiline chart clears its warning after reopening" do
    music = repertoire_musics(:one)
    visit repertoire_music_by_author_edit_path(music.author, music)
    click_button "Revisar cifra"
    fill_in "ChordPro — fonte editável", with: "[D]Kyrie\n[A]Eleison"
    click_button "Salvar e revisar slides"
    assert_text "A cifra mudou desde a última geração dos slides."
    accept_confirm { click_button "Regenerar slides" }
    assert_field "Linhas", with: "Kyrie\nEleison"
    assert_no_text "A cifra mudou desde a última geração dos slides."
    visit repertoire_music_by_author_edit_path(music.author, music, step: 3)
    assert_field "Linhas", with: "Kyrie\nEleison"
    assert_no_text "A cifra mudou desde a última geração dos slides."
  end

  test "reviews a Kyrie pair in the strip and exports only the confirmed occurrence together" do
    music = repertoire_musics(:one)
    visit repertoire_music_by_author_edit_path(music.author, music)
    click_button "Revisar cifra"
    fill_in "ChordPro — fonte editável", with: "[D]Senhor que viestes salvar\n\n[A]Kyrie eleison\n\n[G]Cristo que viestes chamar\n\n[A]Christe eleison"
    click_button "Salvar e revisar slides"
    accept_confirm { click_button "Regenerar slides" } if page.has_text?("A cifra mudou", wait: 1)
    assert_selector "#response-pair-review", text: "SENHOR QUE VIESTES SALVAR"
    assert_selector "#response-pair-review", text: "KYRIE ELEISON"
    page.current_window.resize_to(390, 844)
    click_button "Usar um slide"
    assert_field "Linhas", with: "Senhor que viestes salvar\nKyrie eleison"
    click_button "Desfazer"
    assert_selector "[aria-label='Ordem de apresentação'] button[aria-pressed]", count: 4
    find("button[aria-label='Ver slides 3 e 4 juntos']").click
    click_button "Manter separados"
    assert_no_selector "button[aria-label='Ver slides 3 e 4 juntos']"
    find("button[aria-label='Ver slides 1 e 2 juntos']").click
    click_button "Usar um slide"
    click_button "Concluir e ver música"
    assert_current_path repertoire_music_by_author_show_path(music.author, music)
    require "zip"
    binary = Slides::PptxRenderer.call(music.reload.slide_deck)
    pages = []
    Zip::File.open_buffer(StringIO.new(binary)) do |zip|
      zip.glob("ppt/slides/slide*.xml").each do |entry|
        pages << Nokogiri::XML(entry.get_input_stream.read).xpath("//*[local-name()='t']").map(&:text)
      end
    end
    assert_equal [ [ "SENHOR QUE VIESTES SALVAR", "KYRIE ELEISON" ], [ "CRISTO QUE VIESTES CHAMAR" ], [ "CHRISTE ELEISON" ] ], pages
  end

  test "categories, reviewed chords and repeated slide edits survive the workspace" do
    Repertoire::LiturgicalSeason.create!(name: "Geral", slug: "geral")
    visit new_repertoire_music_path
    fill_in "Título", with: "Canto do coral"
    fill_in "Tom original", with: "D"
    fill_in "Cifra e letra", with: "D    A\nPrimeira linha\n\nG    D\nÚltima linha"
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
    assert_selector "button[aria-label='Duplicar Estrofe 1'] svg rect"
    find("button[aria-label='Duplicar Estrofe 1']").click
    assert_selector "button[aria-label='Remover repetição de Estrofe 1']", count: 1
    find("div[data-index='1'] button[aria-pressed]").send_keys([ :alt, :arrow_right ])
    fill_in "Rótulo", with: "Refrão final"
    select "Refrão", from: "Tipo"
    fill_in "Linhas", with: "Texto manual"
    assert_selector "[aria-label='Prévia do slide']", text: "Texto manual"
    assert_selector "button[aria-pressed]", text: "Refrão final", count: 2
    click_button "Voltar à cifra"
    click_button "Voltar aos dados"
    assert_field "Cifra e letra", with: "D    A\nPrimeira linha\n\nG    D\nÚltima linha"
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
    assert_equal [ "Texto manual" ], music.slide_deck.slides_json.first.fetch("lines")
    assert_equal [ "Geral" ], music.liturgical_seasons.pluck(:name)
    assert_equal [ "Entrada" ], music.mass_parts.pluck(:name)

    visit repertoire_music_by_author_edit_path(music.author, music, step: 3)
    click_button "Unir ao próximo slide"
    assert_field "Linhas", with: "Texto manual\nÚltima linha"
    click_button "Concluir e ver música"
    assert_current_path repertoire_music_by_author_show_path(music.author, music)
    deck = music.slide_deck.reload
    assert_equal 2, deck.slide_sequence.size
    assert_equal [ [ "Texto manual", "Última linha" ], [ "Texto manual" ] ], deck.slide_sequence.map { |id| deck.slides_json.find { |slide| slide["id"] == id }["lines"] }
  end
end
