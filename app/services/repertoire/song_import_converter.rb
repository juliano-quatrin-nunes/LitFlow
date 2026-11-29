module Repertoire
  class SongImportConverter
    ROOT = /(?:[A-H](?:#|b|♯|♭)?|VII|VI|IV|III|II|V|I|[1-7])/
    CHORD = /\A#{ROOT}(?:maj|min|mi|m|dim|aug|sus|add|alt|h|no|M|Δ|ø|º|°|0|\+|-|\d|\(|\)|#|b|\^)*(?:\/#{ROOT})?\z/
    SEPARATOR = /\A[|:()]+\z/
    CHORDISH = /\A[A-H][A-Za-z0-9#b♯♭º°ø()+-]{0,15}\z/

    def self.call(text)
      new(text).call
    end

    def initialize(text)
      @lines = text.to_s.gsub("\r\n", "\n").gsub(/^[\u200B\uFEFF]+/, "").split("\n", -1)
    end

    def call
      warnings = []
      output = []
      index = 0
      while index < @lines.length
        line = @lines[index]
        next_line = @lines[index + 1]
        if chordpro?(line)
          output << line
        elsif chord_line?(line) && line.strip.split(/\s+/).length == 1
          warnings << { line: output.length + 1, text: line, message: "Esta linha pode ser uma cifra ou letra.", can_treat_as_lyrics: true }
          output << "[#{line.strip}]"
        elsif chord_line?(line) && lyric_partner?(next_line)
          output << interleave(line, next_line)
          index += 1
        elsif chord_line?(line)
          output << line.gsub(/\S+/) { |token| token.match?(CHORD) ? "[#{token}]" : token }
        else
          if suspicious_chord_line?(line, next_line)
            warnings << { line: output.length + 1, text: line, message: "Confira a notação desta linha.", can_treat_as_lyrics: false }
          end
          output << line
        end
        index += 1
      end
      { chordpro: output.join("\n"), warnings: warnings }
    end

    private

    def chordpro?(line)
      line.match?(/\[[A-G][^\]]*\]/)
    end

    def chord_line?(line)
      tokens = line.strip.split(/\s+/).reject { |token| token.match?(SEPARATOR) }
      tokens.any? && tokens.all? { |token| token.match?(CHORD) }
    end

    def lyric_partner?(line)
      line.present? && line.strip.present? && !chord_line?(line) && !chordpro?(line) && !line.strip.end_with?(":")
    end

    def suspicious_chord_line?(line, next_line)
      return false unless lyric_partner?(next_line)
      tokens = line.strip.split(/\s+/)
      tokens.any? { |token| token.match?(CHORDISH) } &&
        tokens.all? { |token| token.match?(CHORD) || token.match?(CHORDISH) || token.match?(SEPARATOR) } &&
        tokens.any? { |token| !token.match?(CHORD) && !token.match?(SEPARATOR) }
    end

    def interleave(chords, lyrics)
      positions = chords.to_enum(:scan, /\S+/).map { Regexp.last_match }.reject { |match| match[0].match?(SEPARATOR) }
      result = lyrics.dup
      positions.reverse_each do |match|
        result.insert([ match.begin(0), lyrics.length ].min, "[#{match[0]}]")
      end
      result
    end
  end
end
