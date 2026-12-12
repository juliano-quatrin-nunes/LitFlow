require "test_helper"

class Slides::ResponsePairsTest < ActiveSupport::TestCase
  def suggestions(first, second)
    sections = [ { "id" => "verse", "lines" => first }, { "id" => "response", "lines" => second } ]
    Slides::ResponsePairs.call(sections, %w[verse response])
  end

  test "retains both lyrics and wraps the preview like the projector" do
    verse = [ "Senhor que viestes salvar os corações arrependidos" ]
    response = [ "Kyrie, Kyrie eleison!" ]
    pair = suggestions(verse, response).fetch(0)
    assert_equal [ verse, response ], pair[:lines]
    assert_equal [ "SENHOR QUE VIESTES SALVAR", "OS CORAÇÕES ARREPENDIDOS", "KYRIE, KYRIE ELEISON!" ], pair[:preview]
  end

  test "omits unrelated and multi-page pairs" do
    assert_empty suggestions([ "Outra estrofe" ], [ "Kyrie eleison" ])
    assert_empty suggestions([ "Senhor que viestes salvar" ], [ "Outra resposta" ])
    assert_empty suggestions(Array.new(10, "Senhor que viestes salvar"), [ "Kyrie eleison" ])
  end
end
