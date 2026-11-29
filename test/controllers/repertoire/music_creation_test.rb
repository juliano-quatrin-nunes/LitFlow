require "test_helper"

class Repertoire::MusicCreationTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as users(:user)
    @existing = repertoire_musics(:one)
    @existing.update!(slug: @existing.title.parameterize)
  end

  test "the same title has independent addresses for different authors" do
    author = Repertoire::Author.create!(name: "Outro compositor")
    assert_difference("Repertoire::Music.count") do
      post repertoire_musics_path, params: { repertoire_music: attributes_for(author) }
    end

    music = author.musics.find_by!(slug: @existing.slug)
    assert_redirected_to repertoire_music_by_author_edit_path(author, music, step: 3)
    get repertoire_music_by_author_show_path(author, music)
    assert_response :success
    assert_match "Rascunho", response.body
    assert_equal @existing, @existing.author.musics.find_by!(slug: music.slug)
  end

  test "a duplicate for the same author keeps the submitted chart in the form" do
    assert_no_difference("Repertoire::Music.count") do
      post repertoire_musics_path, params: { repertoire_music: attributes_for(@existing.author) }
    end
    assert_response :unprocessable_entity
    assert_select "#error_explanation"
    assert_select "textarea[name='repertoire_music[content_raw]']", text: "[D]Rascunho"
  end

  # Separate connections must see committed rows for this test to exercise PostgreSQL's index.
  uses_transaction :test_two_overlapping_submissions_keep_the_losing_draft
  test "two overlapping submissions keep the losing draft" do
    author = @existing.author
    attributes = attributes_for(author).merge(title: "Hino concorrente")
    other = open_session
    other.cookies["session_id"] = cookies["session_id"]
    requester = Thread.current

    # Let a second POST commit after the first POST has checked uniqueness but before its INSERT.
    submit_other = lambda do |event|
      next unless Thread.current == requester && event.payload[:name] == "Repertoire::Music Exists?"

      Thread.new do
        other.post repertoire_musics_path, params: { repertoire_music: attributes.merge(content_raw: "[G]Outra versão") }
      end.value
    end

    ActiveSupport::Notifications.subscribed(submit_other, "sql.active_record") do
      post repertoire_musics_path, params: { repertoire_music: attributes }
    end

    assert_equal 302, other.response.status
    assert_response :unprocessable_entity
    assert_select "#error_explanation li", text: "Já existe uma música com este título para este autor."
    assert_select "textarea[name='repertoire_music[content_raw]']", text: "[D]Rascunho"
    assert_equal 1, author.musics.where(slug: "hino-concorrente").count
    assert_includes author.musics.find_by!(slug: "hino-concorrente").content_raw, "Outra versão"
  end

  private

  def attributes_for(author)
    {
      title: @existing.title, author_id: author.id, original_key: "D", content_raw: "[D]Rascunho",
      mass_part_ids: [ repertoire_mass_parts(:one).id ], liturgical_season_ids: [ repertoire_liturgical_seasons(:one).id ]
    }
  end
end
