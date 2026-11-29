module Repertoire
  class TranspositionService
    CHROMATIC_SCALE_SHARPS = %w[C C# D D# E F F# G G# A A# B].freeze
    CHROMATIC_SCALE_FLATS  = %w[C Db D Eb E F Gb G Ab A Bb B].freeze

    SUPPORTED_KEYS = (CHROMATIC_SCALE_SHARPS | CHROMATIC_SCALE_FLATS).flat_map { |note| [ note, "#{note}m" ] }.freeze

    FLAT_KEYS = %w[F Bb Eb Ab Db Gb Dm Gm Cm Fm Bbm Ebm].freeze

    CHORD_PARSER_REGEX = /^([A-H][b#♭♯]?)(.*?)(?:\/([A-H][b#♭♯]?))?$/

    CHROMATIC_KEYS = %w[C Db D Eb E F F# G Ab A Bb B].freeze

    def self.transpose_key(key, offset)
      root = key.match(/^([A-H][b#]?)/)[1]
      suffix = key[root.length..]

      current_index = { "H" => 11, "Hb" => 10, "H#" => 0 }.fetch(root) { CHROMATIC_SCALE_SHARPS.index(root) || CHROMATIC_SCALE_FLATS.index(root) }
      target_index = (current_index + offset) % 12

      new_root = if FLAT_KEYS.include?(key)
                   CHROMATIC_SCALE_FLATS[target_index]
      else
                   CHROMATIC_SCALE_SHARPS[target_index]
      end

      "#{new_root}#{suffix}"
    end

    def self.call(content_json, from_key, to_key)
      new(content_json, from_key, to_key).call
    end

    def initialize(content_json, from_key, to_key)
      @content_json = content_json || []
      @from_key = from_key
      @to_key = to_key
      @offset = calculate_offset(from_key, to_key)
      @use_flats = prefer_flats?(to_key)
    end

    def call
      result = if @offset.zero?
        @content_json
      else
        @content_json.map do |section|
          transpose_section(section)
        end
      end

      result.map(&:with_indifferent_access)
    end

    private

    def transpose_section(section)
      section = section.deep_dup
      lines = section["lines"] || section[:lines]
      lines.each do |line|
        parts = line["parts"] || line[:parts]
        parts.each do |part|
          chord = part["chord"] || part[:chord]
          if chord.present?
            new_chord = transpose_chord(chord)
            if part.key?("chord")
              part["chord"] = new_chord
            else
              part[:chord] = new_chord
            end
          end
        end
      end
      section
    end

    def transpose_chord(chord_string)
      match = chord_string.match(CHORD_PARSER_REGEX)
      return chord_string unless match

      root = match[1]
      suffix = match[2]
      bass = match[3]

      transposed_root = transpose_note(root)
      transposed_bass = bass ? "/#{transpose_note(bass)}" : ""

      "#{transposed_root}#{suffix}#{transposed_bass}"
    end

    def transpose_note(note)
      current_semitone = note_to_semitone(note)
      target_semitone = (current_semitone + @offset) % 12
      semitone_to_note(target_semitone)
    end

    def calculate_offset(from, to)
      from_root = from.match(/^([A-H][b#]?)/)[1]
      to_root = to.match(/^([A-H][b#]?)/)[1]

      (note_to_semitone(to_root) - note_to_semitone(from_root)) % 12
    end

    def note_to_semitone(note)
      pitches = { "C" => 0, "D" => 2, "E" => 4, "F" => 5, "G" => 7, "A" => 9, "B" => 11, "H" => 11 }
      accidental = { "#" => 1, "♯" => 1, "b" => -1, "♭" => -1 }.fetch(note[1], 0)
      (pitches.fetch(note[0]) + accidental) % 12
    end

    def semitone_to_note(semitone)
      scale = @use_flats ? CHROMATIC_SCALE_FLATS : CHROMATIC_SCALE_SHARPS
      scale[semitone]
    end

    def prefer_flats?(key)
      FLAT_KEYS.include?(key)
    end
  end
end
