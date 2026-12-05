require "open3"
require "timeout"

module Slides
  class PptxRenderer
    DEFAULT_TIMEOUT_SECONDS = 30

    def self.call(slide_deck, timeout: DEFAULT_TIMEOUT_SECONDS)
      render_slides(Projection.pages(slide_deck.slides_json, slide_deck.slide_sequence), timeout: timeout)
    end

    def self.render_slides(slides, timeout: DEFAULT_TIMEOUT_SECONDS)
      payload = { "theme" => Theme::V1.to_h, "slides" => slides }
      stdout, stderr, status = Timeout.timeout(timeout) do
        Open3.capture3(
          "python3",
          Rails.root.join("bin/render_pptx.py").to_s,
          stdin_data: payload.to_json,
          binmode: true
        )
      end

      unless status.success?
        raise RenderError, "render_pptx.py failed (exit #{status.exitstatus}): #{stderr.to_s.strip}"
      end

      stdout
    end
  end
end
