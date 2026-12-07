module Slides
  module Theme
    VERSION = "v1.4"

    module V1
      ASPECT = [ 10.0, 7.5 ].freeze
      BG_COLOR = "#000000"
      TEXT_COLOR = "#FFFFFF"
      GOLD_COLOR = "#F3B94C"
      FONT_FAMILY = "Calibri"
      FONT_SIZE = 42
      FONT_SIZES = (24..60).step(2).to_a.freeze
      LINE_HEIGHT = 1.1
      H_ALIGN = :center
      V_ALIGN = :middle
      MARGINS = 0.05
      MAX_CHARS_PER_LINE = 28
      MAX_VISUAL_LINES = 10
      BOLD_SECTION_TYPES = [ "chorus" ].freeze
      CASE = "upper_case" # "normal" | "upper_case" | "lower_case"

      def self.to_h
        {
          "aspect" => ASPECT,
          "bg" => BG_COLOR,
          "text" => TEXT_COLOR,
          "palette" => { "Branco" => TEXT_COLOR, "Dourado" => GOLD_COLOR },
          "font" => FONT_FAMILY,
          "size" => FONT_SIZE,
          "max_chars" => MAX_CHARS_PER_LINE,
          "max_visual_lines" => MAX_VISUAL_LINES,
          "line_height" => LINE_HEIGHT,
          "h_align" => H_ALIGN.to_s,
          "v_align" => V_ALIGN.to_s,
          "margins" => MARGINS,
          "bold_section_types" => BOLD_SECTION_TYPES,
          "case" => CASE
        }
      end
    end
  end
end
