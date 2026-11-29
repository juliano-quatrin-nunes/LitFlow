# == Schema Information
#
# Table name: repertoire_musics
# Database name: primary
#
#  id                :bigint           not null, primary key
#  cifra_fingerprint :string
#  content_json      :jsonb
#  content_raw       :text
#  original_key      :string
#  slug              :string
#  title             :string
#  youtube_url       :string
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  author_id         :bigint           not null
#
# Indexes
#
#  index_repertoire_musics_on_author_id          (author_id)
#  index_repertoire_musics_on_cifra_fingerprint  (cifra_fingerprint)
#  index_repertoire_musics_on_author_id_and_slug  (author_id,slug) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (author_id => repertoire_authors.id)
#
class Repertoire::Music < ApplicationRecord
  include Slideable

  DEFAULT_AUTHOR_NAME = "Sem autor"

  belongs_to :author, class_name: "Repertoire::Author"
  accepts_nested_attributes_for :slide_deck, update_only: true

  has_many :music_liturgical_seasons, class_name: "Repertoire::MusicLiturgicalSeason", dependent: :destroy
  has_many :liturgical_seasons, through: :music_liturgical_seasons

  has_many :music_mass_parts, class_name: "Repertoire::MusicMassPart", dependent: :destroy
  has_many :mass_parts, through: :music_mass_parts

  has_many :setlist_items, as: :item, dependent: :destroy

  has_one_attached :cifra_pdf
  has_one_attached :cifra_docx

  normalizes :original_key, with: ->(key) { key.strip }

  validates :title, presence: true
  validates :original_key, presence: true, inclusion: { in: Repertoire::TranspositionService::SUPPORTED_KEYS, allow_blank: true }
  validates :slug, presence: true, uniqueness: { scope: :author_id }

  validates :mass_parts, presence: { message: "Escolha ao menos um momento da missa." }, on: :workspace_create
  validates :liturgical_seasons, presence: { message: "Escolha ao menos um tempo litúrgico." }, on: :workspace_create
  validate :general_season_is_exclusive

  before_validation :generate_slug, if: -> { title.present? && slug.blank? }
  before_validation :ensure_author, if: -> { author.blank? }

  before_save :parse_content

  def content_raw
    raw = super
    return raw if raw.blank? || new_record? || will_save_change_to_content_raw?

    sections = self[:content_json].presence || Repertoire::MusicParserService.call(raw)[:json]
    return raw if sections.empty? || sections.first.with_indifferent_access[:source_format] == "chordpro"

    Repertoire::ChordproReader.from_legacy_json(sections)
  end

  def chart_for_paste_field
    return pasted_chart unless pasted_chart.nil?
    raw = self[:content_raw]
    reviewed = self[:content_json]&.first&.fetch("source_format", nil) == "chordpro"
    inline_chords = raw.to_s.scan(/\[([^\]]+)\]/).flatten.any? { |marker| Repertoire::SongImportConverter::CHORD.match?(marker) }
    return raw unless reviewed || inline_chords

    Repertoire::CifraFormatterService.as_text(content_json)
  end

  def to_param
    slug
  end

  def author_name
    author&.name
  end

  def youtube_video_id
    return nil if youtube_url.blank?

    # Handle various YouTube URL formats:
    # - Standard: https://www.youtube.com/watch?v=VIDEO_ID
    # - Short: https://youtu.be/VIDEO_ID
    # - Embed: https://www.youtube.com/embed/VIDEO_ID
    # - With playlists/params: https://www.youtube.com/watch?v=VIDEO_ID&list=...
    if youtube_url =~ /(?:youtube\.com\/(?:[^\/]+\/.+\/|(?:v|e(?:mbed)?)\/|.*[?&]v=)|youtu\.be\/)([^"&?\/\s]{11})/
      $1
    end
  end

  def content_json
    data = super.present? ? super : nil

    if data.nil? && content_raw.present?
      data = content_raw.to_s.match?(/\[[A-G][^\]]*\]/) ? Repertoire::ChordproReader.call(content_raw) : Repertoire::MusicParserService.call(content_raw)[:json]
    end

    return [] if data.blank?

    # Deeply convert to indifferent access
    data.map { |section| section.with_indifferent_access }
  end

  private

  def general_season_is_exclusive
    seasons = liturgical_seasons.to_a
    if seasons.many? && seasons.any? { |season| season.slug == "geral" }
      errors.add(:liturgical_seasons, "Escolha Geral ou tempos específicos.")
    end
  end

  def generate_slug
    self.slug = title.parameterize
  end

  def ensure_author
    self.author = Repertoire::Author.find_or_create_by!(name: DEFAULT_AUTHOR_NAME)
  end

  def parse_content
    return unless will_save_change_to_content_raw?

    source = content_raw.to_s
    self[:content_raw] = source
    parsed = Repertoire::ChordproReader.call(source)
    parsed.first[:source_format] = "chordpro" if parsed.any?
    self.content_json = parsed
  end
end
