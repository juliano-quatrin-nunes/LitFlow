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
      base = style_for(block, theme)
      styles = Array(block["styled_lines"]).index_by { |entry| entry["line"].to_i }
      Array(block["lines"]).each_with_index.flat_map do |line, line_index|
        location = { "block" => block_index, "source_line" => line_index }
        runs = Array(styles.dig(line_index, "runs"))
        rows = if runs.present? && runs.pluck("text").join == line
          capacity = theme.fetch("max_chars") * theme.fetch("size")
          styled_rows(runs, base, capacity, theme.fetch("case"))
        else
          max_chars = theme.fetch("max_chars") * theme.fetch("size") / base.fetch("size")
          Paginator.wrap(apply_case(line, theme.fetch("case")), max_chars: max_chars).map do |text|
            base.merge("text" => text)
          end
        end
        paginate_rows(rows.map { |row| row.merge(location) }, limit)
      end
    end

    def self.styled_rows(runs, base, capacity, letter_case)
      runs = runs.map { |run| normalize_style(run, base).merge("text" => apply_case(run.fetch("text", ""), letter_case)) }
      StyledLine.wrap(runs, capacity: capacity).map do |row|
        base.merge("text" => row.pluck("text").join, "size" => row.pluck("size").max || base.fetch("size"), "runs" => row)
      end
    end

    def self.paginate_rows(rows, limit)
      groups = [ [] ]
      used = 0
      rows.each do |row|
        size = row.fetch("size")
        if used + size > limit
          groups << []
          used = 0
        end
        groups.last << row
        used += size
      end
      groups
    end

    def self.apply_case(line, letter_case)
      case letter_case
      when "upper_case" then line.to_s.upcase
      when "lower_case" then line.to_s.downcase
      else line.to_s
      end
    end

    def self.style_for(block, theme)
      defaults = {
        "bold" => theme.fetch("bold_section_types").include?(block["type"]),
        "italic" => false,
        "color" => theme.fetch("text"),
        "size" => theme.fetch("size")
      }
      normalize_style(block["style"] || {}, defaults)
    end

    def self.normalize_style(style, defaults)
      color = style["color"].to_s
      size = style["size"].to_i
      defaults.merge(
        style.slice("bold", "italic").select { |_, value| value == true || value == false },
        color.match?(/\A#[0-9a-f]{6}\z/i) ? { "color" => color } : {},
        Theme::V1::FONT_SIZES.include?(size) ? { "size" => size } : {}
      )
    end

    def self.blocks_for(section)
      section["blocks"].presence || [ section.slice("type", "lines", "style", "styled_lines") ]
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
