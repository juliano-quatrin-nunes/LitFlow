require "application_system_test_case"
require "zip"

class Repertoire::SongWorkspaceFlowTest < ApplicationSystemTestCase
  KYRIE = "[D]Senhor que viestes salvar\n\n[A]Kyrie eleison\n\n[G]Cristo que viestes chamar\n\n[A]Christe eleison"
  STRIP = ".slide-thumb-select"
  SCREEN = ".slide-canvas"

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
    open_chordpro
    fill_in "ChordPro", with: "[D]Kyrie\n[A]Eleison"
    click_button "Salvar música"
    assert_current_path repertoire_music_by_author_show_path(music.author, music)
    visit repertoire_music_by_author_edit_path(music.author, music, step: 3)
    assert_text "A cifra mudou desde a última geração dos slides."
    accept_confirm { click_button "Regenerar slides" }
    assert_selector "#{SCREEN} .projection-row", text: "KYRIE"
    assert_selector "#{SCREEN} .projection-row", text: "ELEISON"
    assert_no_text "A cifra mudou desde a última geração dos slides."
    visit repertoire_music_by_author_edit_path(music.author, music, step: 3)
    assert_selector "#{SCREEN} .projection-row", text: "KYRIE"
    assert_no_text "A cifra mudou desde a última geração dos slides."
  end

  test "compares a Kyrie pair in the editing surface and exports only the confirmed occurrence" do
    music = Repertoire::Music.create!(title: "Tende piedade de nós (Kyrie)", original_key: "D", content_raw: KYRIE)
    visit repertoire_music_by_author_edit_path(music.author, music, step: 3)
    assert_selector STRIP, count: 4
    assert_no_selector "#{SCREEN} .projection-row", text: "KYRIE ELEISON"
    find_button("Usar um slide").hover
    assert_equal [ "SENHOR QUE VIESTES SALVAR", "", "KYRIE ELEISON" ], all("#{SCREEN} .projection-row").map(&:text)
    find("nav[aria-label='Editar música']").hover
    assert_no_selector "#{SCREEN} .projection-row", text: "KYRIE ELEISON"
    assert_selector STRIP, count: 4

    click_button "Usar um slide"
    assert_selector "#{SCREEN} [contenteditable]", count: 2
    assert_selector STRIP, count: 3
    click_button "Desfazer"
    assert_selector STRIP, count: 4
    find("#{STRIP}[aria-label='Slide 3: CRISTO QUE VIESTES CHAMAR']").click
    click_button "Manter separados"
    assert_no_button "Manter separados"
    find("#{STRIP}[aria-label='Slide 1: SENHOR QUE VIESTES SALVAR']").click
    click_button "Usar um slide"
    click_button "Concluir e ver música"
    assert_current_path repertoire_music_by_author_show_path(music.author, music)

    binary = Slides::PptxRenderer.call(music.reload.slide_deck)
    pages = []
    Zip::File.open_buffer(StringIO.new(binary)) do |zip|
      zip.glob("ppt/slides/slide*.xml").sort_by(&:name).each do |entry|
        xml = Nokogiri::XML(entry.get_input_stream.read)
        pages << xml.xpath("//*[local-name()='p'][*[local-name()='r']]").map do |paragraph|
          [ paragraph.at_xpath(".//*[local-name()='t']").text, paragraph.at_xpath(".//*[local-name()='rPr']")["b"] ]
        end
      end
    end
    assert_equal [
      [ [ "SENHOR QUE VIESTES SALVAR", "0" ], [ "", "0" ], [ "KYRIE ELEISON", "1" ] ],
      [ [ "CRISTO QUE VIESTES CHAMAR", "0" ] ],
      [ [ "CHRISTE ELEISON", "1" ] ]
    ], pages
  end

  test "editing slides keeps the original paste and saved chart" do
    visit new_repertoire_music_path
    fill_in "Título", with: "Canto do coral"
    fill_in "Tom original", with: "D"
    paste = "D    A\nPrimeira linha\n\nG    D\nÚltima linha"
    click_button "Colar cifra"
    fill_in "Cole os acordes acima da letra", with: paste
    click_button "Inserir cifra"
    assert_selector "[data-lyric=Primeira]"
    click_button "Salvar música"
    assert_text "Escolha ao menos um momento da missa."
    assert_text "Escolha ao menos um tempo litúrgico."
    check "Entrada"
    check "Quaresma"
    open_chordpro
    fill_in "ChordPro", with: "[D7]Cifra revisada\n\n[G]Última linha"
    click_button "Voltar à cifra"
    assert_selector "[data-role='chordpro-preview'] [data-lyric='Cifra']", text: "D7"
    click_button "Salvar música"
    assert_selector "[data-music-view-mode-target=musician] [data-lyric=Cifra]"
    music = Repertoire::Music.find_by!(title: "Canto do coral")
    assert_current_path repertoire_music_by_author_show_path(music.author, music)
    visit repertoire_music_by_author_edit_path(music.author, music, step: 3)

    assert_selector STRIP, count: 2
    find("button[aria-label='Duplicar slide 1']").click
    assert_selector STRIP, count: 3
    find("#{STRIP}[aria-pressed='true']").send_keys([ :alt, :arrow_down ])
    assert_selector ".slide-thumb[data-index='2'] #{STRIP}[aria-pressed='true']"
    assert_selector "button[aria-label='Excluir cópia do slide 3']"
    assert_no_selector "button[aria-label='Excluir cópia do slide 1']"

    field = find("#{SCREEN} [contenteditable]")
    field.click
    page.execute_script("getSelection().selectAllChildren(arguments[0])", field)
    field.send_keys("Texto manual")
    assert_no_selector "[aria-label='Formatação da seleção']"
    page.execute_script(<<~JS, field)
      const range = new Range()
      range.setStart(arguments[0].firstChild, 0)
      range.setEnd(arguments[0].firstChild, 5)
      getSelection().removeAllRanges()
      getSelection().addRange(range)
    JS
    assert_selector "[aria-label='Formatação da seleção']"
    field.send_keys([ :control, "b" ], [ :control, "i" ])
    assert_selector "button[aria-label='Negrito'][aria-pressed='true']"
    assert_selector "button[aria-label='Itálico'][aria-pressed='true']"
    select "48 pt", from: "Tamanho da fonte"
    find("button[aria-label='Dourado']").click
    find("#{STRIP}[aria-pressed='true']").click
    assert_no_selector "[aria-label='Formatação da seleção']"
    assert_selector "#{SCREEN} .projection-row", text: "TEXTO MANUAL"
    assert_selector STRIP, text: "TEXTO MANUAL", count: 2
    go_to_step "Dados e cifra"
    assert_selector "[data-lyric=Cifra]"
    go_to_step "Slides"
    assert_selector "#{SCREEN} .projection-row", text: "TEXTO MANUAL"
    click_button "Concluir e ver música"

    music.reload
    assert_current_path repertoire_music_by_author_show_path(music.author, music)
    assert_equal paste, music.pasted_chart
    assert_equal %w[verse_1 verse_2 verse_1], music.slide_deck.slide_sequence
    assert_equal [ "TEXTO MANUAL" ], music.slide_deck.slides_json.first.fetch("lines")
    assert_equal [
      { "line" => 0, "runs" => [
        { "text" => "TEXTO", "bold" => true, "italic" => true, "size" => 48, "color" => "#F3B94C" },
        { "text" => " MANUAL" }
      ] }
    ], music.slide_deck.slides_json.first.fetch("styled_lines")
  end

  private

  def open_chordpro
    find("summary[aria-label='Opções da cifra']").click
    click_button "Editar em ChordPro"
  end

  def go_to_step(name)
    within "nav[aria-label='Editar música']" do
      click_button name
    end
  end
end
