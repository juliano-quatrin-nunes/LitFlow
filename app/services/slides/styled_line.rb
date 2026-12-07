module Slides
  class StyledLine
    # Count each character at its run's point size. Collect styled fragments
    # into whole words before wrapping so formatting never breaks a word.
    def self.wrap(runs, capacity:)
      rows = [ [] ]
      used = 0

      words(runs).each do |space, word|
        width = word.sum { |fragment| advance(fragment) }
        if rows.last.present? && used + advance(space) + width >= capacity
          rows << []
          used = 0
        elsif rows.last.present?
          append(rows.last, space)
          used += advance(space)
        end

        word.each { |fragment| append(rows.last, fragment) }
        used += width
      end
      rows
    end

    def self.words(runs)
      words = []
      word = []
      space = nil
      runs.each do |run|
        run.fetch("text").scan(/\p{Space}+|[^\p{Space}]+/).each do |text|
          if text.match?(/\A\p{Space}/)
            next if word.empty?

            words << [ space, word ]
            space = run.merge("text" => " ")
            word = []
          else
            append(word, run.merge("text" => text))
          end
        end
      end
      words << [ space, word ] unless word.empty?
      words
    end

    def self.advance(run)
      run.fetch("text").size * run.fetch("size")
    end

    def self.append(runs, fragment)
      if runs.last && runs.last.except("text") == fragment.except("text")
        runs.last["text"] += fragment.fetch("text")
      else
        runs << fragment.dup
      end
    end

    private_class_method :words, :advance, :append
  end
end
