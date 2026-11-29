require "application_system_test_case"

class Repertoire::MusicSearchTest < ApplicationSystemTestCase
  setup do
    @song = repertoire_musics(:one)
    @song.update!(title: "Um dia eu saí")
    @other = repertoire_musics(:two)
    @other.update!(title: "Um destino")
  end

  test "a delayed partial query preserves the draft, focus and caret until debounce submits" do
    visit repertoire_musics_path
    hold_partial_response
    input.set("um d").send_keys(:enter)
    assert_selector "html[data-held]"

    input.send_keys("ia eu", :left)
    assert_text "Busca pendente"
    page.execute_script("window.releasePartial()")
    assert_selector "[data-search-target=filters][data-query='um d']"
    assert_field "q", with: "um dia eu"
    assert_equal [ true, 8 ], page.evaluate_script("[document.activeElement === document.querySelector('input[name=q]'), document.activeElement.selectionStart]")

    assert_no_text @other.title, wait: 5
    assert_text @song.title
    assert_no_text "Busca pendente"
    assert_equal "um dia eu", query_in_url
  end

  test "an older response arriving after Enter cannot replace results or history" do
    visit repertoire_musics_path
    hold_partial_response
    input.set("um d").send_keys(:enter)
    assert_selector "html[data-held]"
    input.send_keys("ia eu", :enter)
    assert_no_text @other.title
    assert_text @song.title
    page.execute_script("window.releasePartial()")
    assert_selector "html[data-delivered]"
    assert_equal [ "um d", "um dia eu" ], page.evaluate_script("window.searchQueries")
    assert_equal "um dia eu", query_in_url
    assert_field "q", with: "um dia eu"
    assert_no_text @other.title
  end

  test "composition waits for completion, blur submits and history restores the field" do
    visit repertoire_musics_path(q: "um d")
    assert_field "q", with: "um d"
    page.current_window.resize_to(390, 800)
    page.execute_script(<<~JS)
      const field = document.querySelector("input[name=q]")
      field.focus()
      field.dispatchEvent(new CompositionEvent("compositionstart", { bubbles: true }))
      field.value = "um dia eu"
      field.dispatchEvent(new InputEvent("input", { bubbles: true, isComposing: true }))
      field.dispatchEvent(new KeyboardEvent("keydown", { bubbles: true, key: "Enter", isComposing: true }))
    JS
    assert_no_text "Busca pendente"
    assert_equal "um d", query_in_url
    page.execute_script('document.activeElement.dispatchEvent(new CompositionEvent("compositionend", { bubbles: true }))')
    assert_text "Busca pendente"
    input.send_keys(:tab)
    assert_no_text @other.title
    assert_equal "um dia eu", query_in_url
    click_link "Limpar", exact: true
    assert_field "q", with: ""
    assert_text @other.title
    input.set("pendente")
    page.go_back
    assert_field "q", with: "um dia eu"
    assert_no_text @other.title
    page.go_forward
    assert_field "q", with: ""
    assert_text @other.title
  end

  test "selecting a song retains the setlist and mass part without adding history" do
    part = repertoire_mass_parts(:one)
    setlist = setlists(:one)
    @song.mass_parts << part
    @other.mass_parts << part
    visit setlist_path(setlist)
    fill_in "email_address", with: users(:user).email_address
    fill_in "password", with: "password"
    click_button "Entrar"
    assert_text setlist.name
    initial_url = page.current_url
    find("a[href*='mass_part_id=#{part.id}']").click
    assert_selector "dialog input[name=q]"
    input.set("um dia eu").send_keys(:enter)
    within "dialog" do
      assert_no_text @other.title
      assert_text @song.title
    end
    assert_equal initial_url, page.current_url
    assert_selector "dialog[open]"
    assert_selector "input[name=part][value='#{part.slug}']", visible: :all
    within "#musics_list" do
      assert_selector "input[name='setlist_item[setlist_id]'][value='#{setlist.id}']", visible: :all
      assert_selector "input[name='setlist_item[mass_part_id]'][value='#{part.id}']", visible: :all
    end
  end

  test "scope changes apply the current draft and combine with the season and mass part" do
    user = users(:user)
    part = repertoire_mass_parts(:one)
    season = repertoire_liturgical_seasons(:one)
    @song.mass_parts << part
    @song.liturgical_seasons << season
    user.saved_musics.create!(music: @song)

    visit setlist_path(setlists(:one))
    fill_in "email_address", with: user.email_address
    fill_in "password", with: "password"
    click_button "Entrar"
    assert_text setlists(:one).name
    visit repertoire_musics_path(season: season.slug, part: part.slug)
    input.set("um dia eu")
    click_link "Minha Biblioteca"
    assert_selector "[data-search-target=filters][data-query='um dia eu']"
    assert_selector "input[name=library][value=mine]", visible: :all
    assert_equal({ "season" => season.slug, "part" => part.slug, "library" => "mine", "q" => "um dia eu" },
                 Rack::Utils.parse_query(URI(page.current_url).query))
    assert_text @song.title
    assert_no_text @other.title
    input.set("").send_keys(:enter)
    assert_selector "[data-search-target=filters][data-query='']"
    assert_text @song.title
    click_link "Limpar", exact: true
    assert_text @other.title
  end

  private

  def input
    find("input[name=q]")
  end

  def query_in_url
    Rack::Utils.parse_query(URI(page.current_url).query)["q"]
  end

  # Hold the actual Rails response. Removing its abort signal simulates a stale
  # response that has already completed on the network when a newer search wins.
  def hold_partial_response
    page.execute_script(<<~JS)
      window.searchQueries = []
      const fetch = window.fetch.bind(window)
      window.fetch = async (url, options) => {
        const query = new URL(url, location.href).searchParams.get("q")
        if (query) window.searchQueries.push(query)
        if (query !== "um d") return fetch(url, options)
        const response = await fetch(url, { ...options, signal: undefined })
        document.documentElement.dataset.held = ""
        await new Promise(resolve => { window.releasePartial = resolve })
        setTimeout(() => document.documentElement.dataset.delivered = "", 0)
        return response
      }
    JS
  end
end
