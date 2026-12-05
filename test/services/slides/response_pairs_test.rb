require "test_helper"

class Slides::ResponsePairsTest < ActiveSupport::TestCase
  def suggestions(first, second)
    sections = [
      { "id" => "verse", "type" => "verse", "lines" => first, "style" => { "color" => "#FDE6AB", "size" => 44 } },
      { "id" => "response", "type" => "chorus", "lines" => second }
    ]
    Slides::ResponsePairs.call(sections, %w[verse response])
  end

  test "uses the same wrapping and preserves the source styles and gap in a pair" do
    verse = [ "Senhor que viestes salvar os corações arrependidos" ]
    response = [ "Kyrie, Kyrie eleison!" ]
    pair = suggestions(verse, response).fetch(0)
    rows = pair[:pages].sole.fetch("lines")

    assert_equal [ verse, response ], pair[:section].fetch("blocks").pluck("lines")
    assert_equal [ "SENHOR QUE VIESTES SALVAR", "OS CORAÇÕES ARREPENDIDOS", "", "KYRIE, KYRIE ELEISON!" ], rows.pluck("text")
    assert_equal [ false, false, false, true ], rows.pluck("bold")
    assert_equal [ 44, 44, 42, 42 ], rows.pluck("size")
    assert_equal [ "#FDE6AB", "#FDE6AB", "#FFFFFF", "#FFFFFF" ], rows.pluck("color")
  end

  test "omits unrelated pairs and accounts for the gap when checking space" do
    assert_empty suggestions([ "Outra estrofe" ], [ "Kyrie eleison" ])
    assert_empty suggestions([ "Senhor que viestes salvar" ], [ "Outra resposta" ])

    invocation = { "id" => "verse", "type" => "verse", "lines" => Array.new(9, "Senhor") }
    response = { "id" => "response", "type" => "chorus", "lines" => [ "Kyrie eleison" ] }
    sections = [ invocation, response ]
    assert_empty Slides::ResponsePairs.call(sections, %w[verse response])
    invocation["lines"].pop
    assert_equal 1, Slides::ResponsePairs.call(sections, %w[verse response]).size
  end
end
