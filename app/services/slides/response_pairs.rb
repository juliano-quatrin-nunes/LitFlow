module Slides
  class ResponsePairs
    INVOCATION = /\A(?:senhor|cristo|ó cristo|ó senhor|jesus)\b/i
    RESPONSE = /\A(?:(?:k[yýíi]ri[eêé]|ch?riste)[[:space:][:punct:]]+)+el[eé][ií]son\b/i

    def self.call(sections, sequence)
      by_id = sections.index_by { |section| section.fetch("id") }
      sequence.each_cons(2).uniq.filter_map do |left, right|
        first, second = by_id.values_at(left, right)
        next unless first && second && !first.key?("blocks") && !second.key?("blocks")
        next unless Array(first["lines"]).first.to_s.match?(INVOCATION)
        next unless response?(Array(second["lines"]).join(" "))

        section = Projection.merge(first, second)
        pages = Projection.pages_for(section)
        next unless pages.one?

        { ids: [ left, right ], pages: pages, section: section }
      end
    end

    def self.response?(line)
      line.match?(RESPONSE)
    end
  end
end
