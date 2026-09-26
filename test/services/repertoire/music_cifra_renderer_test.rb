require "test_helper"

class Repertoire::MusicCifraRendererTest < ActiveSupport::TestCase
  test "DOCX keeps an overlong lyric word whole and scales it to the page" do
    word = "palavra" * 30
    binary = Repertoire::MusicCifraRenderer.render_docx(title: "Long word", sections: [
      { type: "verse", lines: [ { chord_line: "Cº", lyric_line: word } ] }
    ])

    require "zip"
    xml = Zip::InputStream.open(StringIO.new(binary)) do |io|
      found = nil
      while (entry = io.get_next_entry)
        found = io.read.force_encoding("UTF-8") if entry.name == "word/document.xml"
      end
      found
    end
    assert_includes xml, word
    assert_match(/<w:sz w:val="(?:[1-9]|1\d)"\/>/, xml)
  end
  test "renders a PDF from a payload" do
    payload = {
      title: "Test Music",
      author: "Test Author",
      sections: [
        {
          type: "verse",
          lines: [
            { chords: "G  C", lyrics: "Hello world" }
          ]
        }
      ]
    }

    pdf_binary = Repertoire::MusicCifraRenderer.render_pdf(payload)

    assert_not_nil pdf_binary
    assert pdf_binary.start_with?("%PDF")
  end

  test "renders a DOCX from a payload" do
    payload = {
      title: "Test Music",
      author: "Test Author",
      sections: [
        {
          type: "verse",
          lines: [
            { chords: "G  C", lyrics: "Hello world" }
          ]
        }
      ]
    }

    docx_binary = Repertoire::MusicCifraRenderer.render_docx(payload)

    assert_not_nil docx_binary
    # ZIP signature for docx
    assert docx_binary.start_with?("PK\x03\x04")
  end
end
