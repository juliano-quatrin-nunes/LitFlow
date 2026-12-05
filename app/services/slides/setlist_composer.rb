module Slides
  class SetlistComposer
    BLANK_SLIDE = { "type" => "blank", "lines" => [] }.freeze

    def self.call(setlist)
      new(setlist).call
    end

    def initialize(setlist)
      @setlist = setlist
    end

    def call
      deck = [ blank_slide ]
      ordered_items.each do |item|
        deck.concat(physical_slides_for(item))
        deck << blank_slide
      end
      deck
    end

    private

    def ordered_items
      @setlist.items.includes(:item).order(:position)
    end

    def blank_slide
      BLANK_SLIDE.dup
    end

    def physical_slides_for(setlist_item)
      Projection.pages(setlist_item.effective_slides_json, setlist_item.effective_slide_sequence)
    end
  end
end
