module Slides
  class Paginator
    def self.call(lines, max_visual: Theme::V1::MAX_VISUAL_LINES, max_chars: Theme::V1::MAX_CHARS_PER_LINE)
      balance(Array(lines), max_visual: max_visual) { |line| wrap(line, max_chars: max_chars).size }
    end

    def self.wrap(line, max_chars: Theme::V1::MAX_CHARS_PER_LINE)
      line.to_s.scan(/[^\p{Space}]+/).each_with_object([ +"" ]) do |word, rows|
        row = rows.last
        if row.present? && row.size + 1 + word.size >= max_chars
          rows << +word
        else
          row << " " unless row.empty?
          row << word
        end
      end
    end

    # Keep source lines together wherever they fit and balance the resulting pages.
    def self.balance(groups, max_visual:, unit: 1)
      costs = groups.map { |group| yield group }
      total = costs.sum
      return [ groups.dup ] if total <= max_visual

      pages_count = total.fdiv(max_visual).ceil
      target = total.fdiv(pages_count * unit).ceil * unit
      pages = []
      current = []
      used = 0

      groups.zip(costs).each do |group, cost|
        if current.any? && (used + cost > max_visual || (used + cost > target && pages.size + 1 < pages_count))
          pages << current
          current = []
          used = 0
        end
        current << group
        used += cost
      end
      pages << current
    end
  end
end
