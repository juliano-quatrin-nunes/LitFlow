module Repertoire
  class CifraFormatterService
    def self.call(content_json)
      new(content_json).call
    end

    def self.as_html(content_json)
      new(content_json).as_html
    end

    def self.as_text(content_json)
      new(content_json).as_text
    end

    def initialize(content_json)
      @content_json = Array(content_json).map(&:with_indifferent_access)
    end

    def call
      sections = @content_json.map do |section|
        if section["type"] == "label"
          label_text = section.dig("lines", 0, "parts", 0, "lyric") || ""
          {
            type: "label",
            label: "[#{label_text}]"
          }
        else
          {
            type: section["type"],
            lines: format_lines(section["lines"] || [])
          }
        end
      end

      { sections: sections }
    end

    def as_html
      html_sections = @content_json.map do |section|
        if section["type"] == "label"
          label_text = section.dig("lines", 0, "parts", 0, "lyric") || ""
          ERB::Util.html_escape("[#{label_text}]")
        else
          format_html_lines(section["lines"] || []).join("\n")
        end
      end

      "<pre style=\"font-family: 'Roboto Mono', monospace;\">#{html_sections.join("\n\n")}</pre>"
    end

    def as_text
      call[:sections].map do |section|
        if section[:type] == "label"
          section[:label]
        else
          section[:lines].map { |line| [ line[:chord_line].presence, line[:lyric_line].presence ].compact.join("\n") }.join("\n")
        end
      end.join("\n\n")
    end

    private

    def format_html_lines(lines)
      format_lines(lines).map do |line|
        result = []
        result << line[:chord_line].gsub(/\S+/) { |chord| "<b>#{ERB::Util.html_escape(chord)}</b>" } if line[:chord_line].present?
        result << ERB::Util.html_escape(line[:lyric_line]) if line[:lyric_line].present?
        result.join("\n")
      end.reject(&:blank?)
    end

    def format_lines(lines)
      lines.map do |line|
        chord_line = ""
        lyric_line = ""

        (line["parts"] || []).each do |part|
          chord = part["chord"] || ""
          lyric = part["lyric"] || ""
          if chord.present?
            position = [ lyric_line.length, chord_line.rstrip.length + (chord_line.strip.present? ? 1 : 0) ].max
            chord_line = chord_line.ljust(position, " ") + chord
          end
          lyric_line += lyric
        end

        {
          chord_line: chord_line.rstrip,
          lyric_line: lyric_line.rstrip
        }
      end
    end
  end
end
