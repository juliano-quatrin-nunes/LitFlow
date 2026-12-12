require "test_helper"

class Repertoire::TranspositionServiceTest < ActiveSupport::TestCase
  test "enharmonic roots and unicode slash bass transpose as notes" do
    content = Repertoire::ChordproReader.call("[B#ø/E♭]Um [F♯°]dia")
    parts = Repertoire::TranspositionService.call(content, "C", "D").first[:lines].first[:parts]
    assert_equal [ "Dø/F", "G#°" ], parts.pluck(:chord)
  end

  test "transposes a documented H chord while preserving its qualifier" do
    content = Repertoire::ChordproReader.call("[Hmaj7]Um dia")

    result = Repertoire::TranspositionService.call(content, "C", "D")

    assert_equal "C#maj7", result.first["lines"].first["parts"].first["chord"]
  end
  setup do
    @sample_json = [
      {
        "type" => "verse",
        "lines" => [
          {
            "parts" => [
              { "chord" => "C", "lyric" => "Vem e eu " },
              { "chord" => "G/B", "lyric" => "mostrarei" }
            ]
          },
          {
            "parts" => [
              { "chord" => "Am7", "lyric" => "que o meu " },
              { "chord" => "F", "lyric" => "caminho" }
            ]
          }
        ]
      }
    ].map(&:with_indifferent_access)
  end

  test "should transpose up by two semitones (C to D)" do
    result = Repertoire::TranspositionService.call(@sample_json, "C", "D")

    # C -> D
    # G/B -> A/C#
    # Am7 -> Bm7
    # F -> G
    expected_chords = [ "D", "A/C#", "Bm7", "G" ]
    actual_chords = result[0]["lines"].flat_map { |l| l["parts"].map { |p| p["chord"] } }

    assert_equal expected_chords, actual_chords
  end

  test "should transpose down by one semitone (C to B)" do
    result = Repertoire::TranspositionService.call(@sample_json, "C", "B")

    # C -> B
    # G/B -> F#/A#
    # Am7 -> G#m7
    # F -> E
    expected_chords = [ "B", "F#/A#", "G#m7", "E" ]
    actual_chords = result[0]["lines"].flat_map { |l| l["parts"].map { |p| p["chord"] } }

    assert_equal expected_chords, actual_chords
  end

  test "should handle enharmonics correctly when transposing to a flat key (C to F)" do
    # In F major, we prefer Bb over A#
    input = [
      {
        "lines" => [
          { "parts" => [ { "chord" => "E", "lyric" => "test" } ] }
        ]
      }
    ].map(&:with_indifferent_access)
    # E + 5 semitones (C to F) = A.
    result = Repertoire::TranspositionService.call(input, "C", "F")
    assert_equal "A", result[0]["lines"][0]["parts"][0]["chord"]

    # Let's try G to F (-2 semitones)
    # G -> F
    # B -> A (Wait, B-2 = A)
    # C -> Bb
    input = [ { "lines" => [ { "parts" => [ { "chord" => "C", "lyric" => "test" } ] } ] } ].map(&:with_indifferent_access)
    result = Repertoire::TranspositionService.call(input, "G", "F")
    assert_equal "Bb", result[0]["lines"][0]["parts"][0]["chord"]
  end

  test "should handle complex suffixes" do
    input = [ { "lines" => [ { "parts" => [ { "chord" => "F#m7(b5)", "lyric" => "test" } ] } ] } ].map(&:with_indifferent_access)
    # F#m7(b5) + 1 semitone = Gm7(b5)
    result = Repertoire::TranspositionService.call(input, "C", "C#")
    assert_equal "Gm7(b5)", result[0]["lines"][0]["parts"][0]["chord"]
  end

  test "should return original json if keys are the same" do
    result = Repertoire::TranspositionService.call(@sample_json, "C", "C")
    assert_equal @sample_json.as_json, result.as_json
  end

  test "should handle minor keys in from/to parameters" do
    # Am to Bm is +2 semitones
    input = [ { "lines" => [ { "parts" => [ { "chord" => "Am", "lyric" => "test" } ] } ] } ].map(&:with_indifferent_access)
    result = Repertoire::TranspositionService.call(input, "Am", "Bm")
    assert_equal "Bm", result[0]["lines"][0]["parts"][0]["chord"]
  end

  test "should transpose bass notes correctly" do
    input = [ { "lines" => [ { "parts" => [ { "chord" => "D/F#", "lyric" => "test" } ] } ] } ].map(&:with_indifferent_access)
    # D/F# + 2 semitones = E/G#
    result = Repertoire::TranspositionService.call(input, "C", "D")
    assert_equal "E/G#", result[0]["lines"][0]["parts"][0]["chord"]
  end
end
