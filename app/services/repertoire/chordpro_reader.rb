module Repertoire
  class ChordproReader
    def self.call(text, source_lines: false)
      MusicParserService.new(text).read_chordpro(source_lines: source_lines)
    end

    def self.from_legacy_json(sections)
      Array(sections).map do |section|
        section = section.with_indifferent_access
        if section[:type] == "label"
          "[#{section.dig(:lines, 0, :parts, 0, :lyric)}]"
        else
          Array(section[:lines]).map do |line|
            Array(line[:parts] || line["parts"]).map do |part|
              part = part.with_indifferent_access
              "#{part[:chord].present? ? "[#{part[:chord]}]" : ""}#{part[:lyric]}"
            end.join
          end.join("\n")
        end
      end.join("\n\n")
    end
  end
end
