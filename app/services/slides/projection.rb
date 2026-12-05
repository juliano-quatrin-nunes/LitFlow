module Slides
  class Projection
    def self.pages(sections, sequence)
      by_id = sections.index_by { |section| section.fetch("id").to_s }
      sequence.filter_map { |id| by_id[id.to_s] }.flat_map { |section| pages_for(section) }
    end

    def self.pages_for(section, theme: Theme::V1.to_h)
      limit = theme.fetch("max_visual_lines") * theme.fetch("size")
      gap = [ style_for({}, theme).merge("text" => "") ]
      groups = blocks_for(section).each_with_index.filter_map do |block, index|
        next if Array(block["lines"]).empty?

        groups_for(block, index, theme, limit)
      end
      rows = groups.each_with_index.flat_map { |group, index| index.zero? ? group : [ gap ] + group }

      Paginator.balance(rows, max_visual: limit, unit: theme.fetch("size")) { |group| group.sum { |row| row.fetch("size") } }.map do |page|
        { "type" => section["type"].to_s, "lines" => page.flatten(1) }
      end
    end

    def self.groups_for(block, block_index, theme, limit)
      style = style_for(block, theme)
      size = style.fetch("size")
      max_chars = theme.fetch("max_chars") * theme.fetch("size") / size
      Array(block["lines"]).each_with_index.flat_map do |line, line_index|
        text = case theme.fetch("case")
        when "upper_case" then line.to_s.upcase
        when "lower_case" then line.to_s.downcase
        else line.to_s
        end
        rows = Paginator.wrap(text, max_chars: max_chars).map do |row|
          style.merge("text" => row, "block" => block_index, "source_line" => line_index)
        end
        rows.each_slice(limit / size).to_a
      end
    end

    def self.style_for(block, theme)
      style = block["style"] || {}
      bold = style["bold"]
      bold = theme.fetch("bold_section_types").include?(block["type"]) unless bold == true || bold == false
      color = style["color"].to_s
      color = theme.fetch("text") unless color.match?(/\A#[0-9a-f]{6}\z/i)
      size = style["size"].to_i
      size = theme.fetch("size") unless Theme::V1::FONT_SIZES.include?(size)

      { "bold" => bold, "color" => color, "size" => size }
    end

    def self.blocks_for(section)
      section["blocks"].presence || [ section.slice("type", "lines", "style") ]
    end

    def self.merge(first, second)
      { "id" => first.fetch("id"), "label" => first["label"], "type" => first["type"],
        "blocks" => blocks_for(first) + blocks_for(second) }
    end

    def self.workspace(sections, sequence)
      {
        pages: sections.to_h { |section| [ section.fetch("id"), pages_for(section) ] },
        pairs: ResponsePairs.call(sections, sequence)
      }
    end
  end
end
