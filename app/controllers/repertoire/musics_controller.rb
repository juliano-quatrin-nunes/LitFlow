module Repertoire
  class MusicsController < ApplicationController
    allow_unauthenticated_access only: %i[ index show ]
    before_action :set_music, only: %i[show edit update destroy]

    def index
      filter = Repertoire::MusicFilter.new(params, user: Current.user)
      @musics = filter.call
      @seasons = LiturgicalSeason.order(:name)
      @parts = MassPart.order(:position)
      @library_scope = filter.library_scope
      @user_saved_musics = authenticated? ? Current.user.saved_musics.index_by(&:music_id) : {}
    end

    def show
      @saved_music = Current.user&.saved_musics&.find_by(music: @music)

      if params[:setlist_id].present? && authenticated?
        @context_setlist = Current.user.setlists.find_by(id: params[:setlist_id])
        @context_setlist_item = @context_setlist&.items&.find_by(item: @music)
      end

      if TranspositionService::SUPPORTED_KEYS.include?(@music.original_key)
        @current_key = [ params[:key], @context_setlist_item&.key, @saved_music&.preferred_key, @music.original_key ]
          .find { |key| TranspositionService::SUPPORTED_KEYS.include?(key) }
      end
      @content_json = if @current_key && @current_key != @music.original_key
        Repertoire::TranspositionService.call(@music.content_json, @music.original_key, @current_key)
      else
        @music.content_json
      end
    end

    def new
      @music = Music.new
    end

    def edit
      @step = params[:step] == "3" ? 3 : 1
    end

    def preview
      if params[:author_slug].present?
        set_music
      else
        @music = Music.new
      end
      @music.assign_attributes(music_params.slice(:title, :author_id, :original_key, :content_raw, :youtube_url))
      if params.key?(:pasted_chart) && params[:review_action] != "refresh"
        draft = Repertoire::SongImportConverter.call(params[:pasted_chart])
        @music.content_raw = draft[:chordpro]
        @warnings = draft[:warnings]
      end
      respond_to do |format|
        format.html { render(@music.persisted? ? :edit : :new) }
        format.json do
          render json: {
            source: @music.content_raw.to_s,
            preview: render_to_string(partial: "review_preview", formats: [ :html ])
          }
        end
      end
    end

    def create
      @music = Music.new(music_params)
      if save_new_music
        redirect_to repertoire_music_by_author_show_path(@music.author, @music), notice: "Música criada."
      else
        restore_import_warnings
        render :new, status: :unprocessable_entity
      end
    end

    def update
      if @music.update(music_params)
        if params[:next_step] == "slides"
          redirect_to repertoire_music_by_author_edit_path(@music.author, @music, step: 3)
        else
          redirect_to repertoire_music_by_author_show_path(@music.author, @music), notice: "Música atualizada com sucesso."
        end
      else
        @step = 3 if params[:next_step] == "finish"
        restore_import_warnings
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      @music.destroy
      redirect_to repertoire_musics_path, notice: "Música excluída com sucesso."
    end

    private

    def restore_import_warnings
      return if @music.pasted_chart.blank?

      draft = Repertoire::SongImportConverter.call(@music.pasted_chart)
      imported = draft[:chordpro].split("\n")
      current = @music.content_raw.to_s.split("\n")
      @warnings = draft[:warnings].select do |warning|
        index = warning[:line] - 1
        current[index] == imported[index]
      end
    end

    def save_new_music
      @music.save(context: :workspace_create)
    rescue ActiveRecord::RecordNotUnique => error
      cause = error.cause
      raise unless cause.is_a?(PG::UniqueViolation) &&
        cause.result.error_field(PG::Result::PG_DIAG_CONSTRAINT_NAME) == "index_repertoire_musics_on_author_id_and_slug"

      # before_save parses the chart. Rebuild from the submission to keep the exact draft.
      @music = Music.new(music_params)
      @music.errors.add(:base, "Já existe uma música com este título para este autor.")
      false
    end

    def set_music
      @route_author = Author.find_by!(slug: params[:author_slug])
      @music = @route_author.musics.find_by!(slug: params[:id])
    end

    def music_params
      attributes = params.require(:repertoire_music).permit(
        :title, :author_id, :original_key, :content_raw, :youtube_url,
        mass_part_ids: [], liturgical_season_ids: [],
        slide_deck_attributes: [ :id, :slides_json, :slide_sequence ]
      )
      attributes[:pasted_chart] = params[:pasted_chart] if params[:pasted_chart].is_a?(String)
      attributes
    end
  end
end
