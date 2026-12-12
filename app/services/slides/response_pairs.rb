module Slides
  class ResponsePairs
    INVOCATION = /\A(?:senhor|cristo|ó cristo|ó senhor|jesus)\b/i
    RESPONSE = /\A(?:(?:k[yýíi]ri[eêé]|ch?riste)[[:space:][:punct:]]+)+el[eé][ií]son\b/i

    def self.call(sections, sequence)
      by_id = sections.index_by { |section| section.fetch("id") }
      sequence.each_cons(2).uniq.filter_map do |left, right|
        first = by_id.dig(left, "lines")
        second = by_id.dig(right, "lines")
        next unless Array(first).first.to_s.match?(INVOCATION)
        next unless Array(second).join(" ").match?(RESPONSE)

        lines = first + second
        next unless Paginator.call(lines).one?

        { ids: [ left, right ], lines: [ first, second ], preview: projection_lines(lines) }
      end
    end

    # Match the strict word boundary and uppercase theme used by render_pptx.py.
    def self.projection_lines(lines)
      lines.flat_map do |line|
        line.upcase.split.each_with_object([ +"" ]) do |word, rows|
          if rows.last.present? && rows.last.size + 1 + word.size >= Theme::V1::MAX_CHARS_PER_LINE
            rows << word
          else
            rows.last << " " unless rows.last.empty?
            rows.last << word
          end
        end
      end
    end
  end
end
