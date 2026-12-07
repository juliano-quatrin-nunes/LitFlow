module Repertoire
  class WordSafeLine
    def self.call(parts)
      lyrics = +""
      chords = Hash.new { |hash, position| hash[position] = [] }
      Array(parts).each do |part|
        part = part.with_indifferent_access
        chords[lyrics.length] << part[:chord] if part[:chord].present?
        lyrics << part[:lyric].to_s
      end

      return [ { text: "", segments: [ { lyric: "", chord: chords[0].join(" ") } ] } ] if lyrics.empty? && chords.any?

      tokens = lyrics.to_enum(:scan, /\S+|\s+/).map do
        match = Regexp.last_match
        text = match[0]
        start_at = match.begin(0)
        if text.match?(/\A\s+\z/)
          whitespace_chords = chords.keys.select { |position| position >= start_at && position < match.end(0) }
          { space: text, chord: whitespace_chords.flat_map { |position| chords[position] }.join(" ") }
        else
          stops = ([ start_at ] + chords.keys.select { |position| position > start_at && position < match.end(0) } + [ match.end(0) ]).uniq.sort
          segments = stops.each_cons(2).map do |left, right|
            { lyric: lyrics[left...right], chord: chords[left].join(" ") }
          end
          { text: text, segments: segments }
        end
      end
      if chords[lyrics.length].any?
        terminal = { lyric: "", chord: chords[lyrics.length].join(" ") }
        if tokens.last[:segments]
          tokens.last[:segments] << terminal
        else
          tokens << { text: "", segments: [ terminal ] }
        end
      end
      tokens
    end
  end
end
