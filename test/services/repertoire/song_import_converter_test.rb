require "test_helper"

class Repertoire::SongImportConverterTest < ActiveSupport::TestCase
  test "converts a traditional chart to editable ChordPro without losing chord spelling" do
    draft = Repertoire::SongImportConverter.call("Cº     G/B\nUm dia eu saí")

    assert_equal "[Cº]Um dia [G/B]eu saí", draft[:chordpro]
    assert_empty draft[:warnings]
  end

  test "invisible paste prefixes do not hide chord rows or shift chord positions" do
    chart = "\uFEFF[Primeira Parte]\r\n\u200B\r\n\u200B  Em/D  A7/C#\r\n\u200BUma voz aqui"
    draft = Repertoire::SongImportConverter.call(chart)

    assert_equal "[Primeira Parte]\n\nUm[Em/D]a voz [A7/C#]aqui", draft[:chordpro]
    assert_empty draft[:warnings]
  end

  test "converts every verse line when only the first chord row has a clean prefix" do
    chart = "D   A7\n\u200BUma voz\n\u200BEm  A7/C#\n\u200BUma luz\n\u200B[Refrão]\n\u200BG   Gm\n\u200BUma paz"

    assert_equal "[D]Uma [A7]voz\n[Em]Uma [A7/C#]luz\n[Refrão]\n[G]Uma [Gm]paz",
      Repertoire::SongImportConverter.call(chart)[:chordpro]
  end

  test "flags a lone chord-shaped line for review and lets it remain lyrics" do
    draft = Repertoire::SongImportConverter.call("Am\nUm dia")

    assert_equal "[Am]\nUm dia", draft[:chordpro]
    assert_equal 1, draft[:warnings].first[:line]
    assert draft[:warnings].first[:can_treat_as_lyrics]
  end

  test "recognizes documented forms and preserves common diminished symbols" do
    draft = Repertoire::SongImportConverter.call("Cº C° Bø F#m7b5 G7alt Dsus4 A/C#\nUm dia eu saí de casa")

    assert_equal %w[Cº C° Bø F#m7b5 G7alt Dsus4 A/C#], Repertoire::ChordproReader.call(draft[:chordpro]).first[:lines].first[:parts].filter_map { |part| part[:chord] }
    assert_empty draft[:warnings]
  end

  test "a lyric phrase with chord-shaped words is not classified as a chord line" do
    draft = Repertoire::SongImportConverter.call("Am tempo de amar\nUm dia eu saí")

    assert_equal "Am tempo de amar\nUm dia eu saí", draft[:chordpro]
  end

  test "unknown notation remains visible and is flagged for review" do
    draft = Repertoire::SongImportConverter.call("Cº Hmystery G\nUm dia")

    assert_includes draft[:chordpro], "Hmystery"
    assert_equal 1, draft[:warnings].size
  end

  test "incomplete brackets remain editable as lyrics" do
    parts = Repertoire::ChordproReader.call("Meu [rascunho").first[:lines].first[:parts]
    assert_equal "Meu [rascunho", parts.pluck(:lyric).join
  end

  test "pasted ChordPro keeps its exact markers and line breaks" do
    source = "[Verse]\n[E]Um d[Cº]ia\n[A/C#]eu saí"

    assert_equal source, Repertoire::SongImportConverter.call(source)[:chordpro]
  end

  test "warning identifies the editable draft line after earlier lines are merged" do
    draft = Repertoire::SongImportConverter.call("C G\nUm dia\nAm\nOutro dia")

    assert_equal 2, draft[:warnings].first[:line]
    assert_equal "[Am]", draft[:chordpro].lines[1].strip
  end

  test "a chord-like unknown token remains in the draft with a review warning" do
    draft = Repertoire::SongImportConverter.call("Cxyz\nUm dia")

    assert_equal "Cxyz\nUm dia", draft[:chordpro]
    assert_equal 1, draft[:warnings].size
  end

  test "documented H, roman numeral, and Nashville roots are accepted" do
    draft = Repertoire::SongImportConverter.call("Hmaj7 IVm7 5sus4\nUm dia eu saí")

    assert_equal %w[Hmaj7 IVm7 5sus4], Repertoire::ChordproReader.call(draft[:chordpro]).first[:lines].first[:parts].filter_map { |part| part[:chord] }
    assert_empty draft[:warnings]
  end
end
