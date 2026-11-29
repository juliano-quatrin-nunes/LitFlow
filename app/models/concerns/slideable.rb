module Slideable
  extend ActiveSupport::Concern

  included do
    has_one :slide_deck, as: :slideable, dependent: :destroy

    after_create_commit :seed_slide_deck
  end

  def slide_source_digest(source)
    Digest::SHA1.hexdigest(source.to_s.gsub(/\r\n?/, "\n"))
  end

  def slides_stale_for?(source)
    digest = slide_deck&.slides_generated_from
    digest.present? && digest != slide_source_digest(source) && digest != Digest::SHA1.hexdigest(source.to_s)
  end

  def seed_slide_deck
    deck = build_slide_deck

    if content_raw.present?
      slides = Slides::Extractor.call(content_json)
      deck.slides_json = slides
      deck.slide_sequence = Slides::Extractor.default_sequence(slides)
      deck.slides_generated_from = slide_source_digest(content_raw)
    end

    deck.save!
  end
end
