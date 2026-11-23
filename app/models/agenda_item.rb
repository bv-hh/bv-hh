# frozen_string_literal: true

# == Schema Information
#
# Table name: agenda_items
#
#  id          :bigint           not null, primary key
#  decision    :string
#  minutes     :text
#  minutes_decision :string
#  number      :string
#  referenced_numbers :string     default([]), not null, is an Array
#  result      :text
#  title       :string
#  word_count  :integer          default(0), not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#  allris_id   :integer
#  document_id :bigint
#  meeting_id  :bigint
#
# Indexes
#
#  agenda_items_expr_idx               (((setweight(to_tsvector('german'::regconfig, (title)::text), 'A'::"char") || setweight(to_tsvector('german'::regconfig, minutes), 'B'::"char")))) USING gin
#  agenda_items_minutes_gin_trgm_idx   (minutes) USING gin
#  agenda_items_minutes_gist_trgm_idx  (minutes) USING gist
#  agenda_items_title_gin_trgm_idx     (title) USING gin
#  agenda_items_title_gist_trgm_idx    (title) USING gist
#  index_agenda_items_on_document_id   (document_id)
#  index_agenda_items_on_meeting_id    (meeting_id)
#  index_agenda_items_on_referenced_numbers  (referenced_numbers) USING gin
#
class AgendaItem < ApplicationRecord
  include Parsing
  include WithAttachments
  include WithAllrisPage

  # The public question time, where anyone can ask the committee a question:
  # "Öffentliche Fragestunde", "Aktuelle Bürgerfragestunde", "Anliegen der
  # Bürgerinnen und Bürger und Öffentliche Fragestunde 1. Teil", ... On about
  # four in five agendas; most specialist committees in Harburg and Bergedorf
  # have none.
  QUESTION_TIME = /fragestunde|anliegen der bürger/i

  # A decision as ALLRIS words it => what it means. Each Bezirk uses its own
  # handful of these and nothing else, so an unknown wording means no
  # decision rather than a guess. Harburg's "beschlossen / überwiesen" is a
  # decision with a copy sent elsewhere. Where ALLRIS shows "(offen)", the
  # text often states the decision all the same (minutes_decision).
  OUTCOMES = {
    'zur Kenntnis genommen' => :noted,
    'ungeändert beschlossen' => :adopted,
    'beschlossen' => :adopted,
    'ungeändert beschlossen / überwiesen' => :adopted,
    'geändert beschlossen' => :amended,
    'geändert beschlossen / überwiesen' => :amended,
    'überwiesen' => :referred,
    'an Ausschuss überwiesen' => :referred,
    'an Fachausschuss verwiesen' => :referred,
    'vertagt' => :postponed,
    'vertagt / verbleibt' => :postponed,
    'zurückgestellt' => :deferred,
    'abgelehnt' => :rejected,
    'zurückgezogen' => :withdrawn,
    'zurückgezogen / erledigt' => :withdrawn,
  }.freeze
  # Outcomes that close the matter for the committee; the others pass it on
  # or put it off.
  SETTLING = %i[noted adopted amended rejected withdrawn].freeze

  belongs_to :meeting
  belongs_to :document, optional: true
  has_one :district, through: :meeting

  scope :by_number, -> { order(number: :asc) }
  scope :by_meeting, -> { joins(:meeting).includes(:meeting).merge(Meeting.latest_first) }
  scope :logged, -> { where.not(allris_id: nil) }
  scope :with_minutes, -> { where.not(minutes: nil) }

  validates :minutes_decision, inclusion: { in: OUTCOMES.values.uniq.map(&:to_s) }, allow_nil: true

  before_save :cache_word_count
  before_save :extract_references, if: -> { will_save_change_to_title? || will_save_change_to_minutes? || will_save_change_to_result? }
  before_save :read_minutes_decision, if: lambda {
    will_save_change_to_decision? || will_save_change_to_minutes? || will_save_change_to_result? || will_save_change_to_document_id?
  }
  after_save_commit :assign_document_topics, if: :saved_change_to_document_id?
  scope :incomplete, lambda {
    joins(:meeting).where.not(allris_id: nil)
                   .where('meetings.date <= ? AND meetings.date >= ?', 30.days.ago, 270.days.ago)
                   .where(minutes: nil, result: nil)
  }

  require 'open-uri'

  def retrieve_source
    return if allris_id.blank?

    uri = URI(allris_url)
    Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https') { |http| source_from(http, uri.request_uri) }
  end

  # Wandsbek's ALLRIS at times sends an agenda item page to noauth.asp, from
  # any client, unless the session has opened the item's meeting first. A
  # plain fetch then left the item without minutes and decision for good,
  # once its meeting fell out of the retry window. So on that redirect: open
  # the meeting for a session cookie and ask once more with it.
  def source_from(http, path)
    source = http.get(path).body
    return source unless source.to_s.include?(Meeting::AUTH_REDIRECT) && meeting&.allris_id

    cookie = http.get("/bi/to010.asp?SILFDNR=#{meeting.allris_id}")['set-cookie']&.split(';')&.first
    return source if cookie.blank?

    http.get(path, 'Cookie' => cookie).body
  end

  def retrieve_from_allris!(source = nil)
    return if allris_id.blank?

    source ||= retrieve_source

    html = Parsing.parse(source)
    return if html.blank?

    html = html.css('table.risdeco').first
    return if html.blank?

    decision_text = html.css('td.text3')&.first&.text&.squish
    self.decision = decision_text unless decision_text == '(offen)'

    self.minutes = clean_text(html.xpath("//div[preceding-sibling::a[@name='allrisWP'] and following-sibling::a[@name='allrisBS']]"))
    self.result = extract_result(html)

    retrieve_attachments(html)
    save!
    store_logged_page(source)
  end

  # Only once there is something to parse again. Until then this is a future
  # item, and Meeting#retrieve_agenda_items replaces those with delete_all,
  # which would leave their pages behind.
  def store_logged_page(source)
    store_page(source) if minutes || result
  end

  def extract_attachment_table(html)
    html.xpath("//table[preceding-sibling::a[@name='allrisBS'] and following-sibling::a[@name='allrisAE']]")
  end

  def allris_url
    return nil if allris_id.blank?

    "#{meeting.district.allris_base_url}/bi/to020.asp?TOLFDNR=#{allris_id}"
  end

  def update_later!
    UpdateAgendaItemJob.perform_later(self)
  end

  def question_time?
    title.to_s.match?(QUESTION_TIME)
  end

  def logged?
    Nokogiri::HTML.parse(minutes).text.present? || Nokogiri::HTML.parse(result).text.present?
  end

  def extract_result(html)
    clean_text(html.xpath("//div[preceding-sibling::a[@name='allrisAE']]")) ||
      clean_text(html.xpath("//div[preceding-sibling::a[@name='allrisBS']]"))
  end

  # One of OUTCOMES' values: the decision ALLRIS records, or else the one the
  # text states (minutes_decision), or nil.
  def outcome
    OUTCOMES[decision] || minutes_decision&.to_sym
  end

  # The outcome comes from the text, not from ALLRIS: lists say so.
  def outcome_from_minutes?
    OUTCOMES[decision].nil? && minutes_decision.present?
  end

  # Only for a Drucksache, the only items whose decision counts anywhere, and
  # only while ALLRIS leaves the decision open (MinutesDecision).
  def read_minutes_decision
    self.minutes_decision = (MinutesDecision.outcome(self)&.to_s if document_id && OUTCOMES[decision].nil?)
  end

  def settling?
    SETTLING.include?(outcome)
  end

  # On the agenda of a meeting still to come, so no decision yet.
  def coming?
    decision.blank? && meeting&.date&.future?
  end

  # The Drucksache numbers its title, minutes and result name, by the rule of
  # Document.references_in, read as numbers of its Bezirk
  # (Document#mentioning_agenda_items). Its own Drucksache's family stays in:
  # an item is often saved while that Drucksache is a stub without a number,
  # so mentioning_agenda_items leaves the family out when asked instead.
  def extract_references
    self.referenced_numbers = Document.references_in(reference_text, nil)
  end

  # As text, so a number written with an entity ("22&ndash;0963") is found
  # too. Titles carry markup as well.
  def reference_text
    [title, minutes, result].filter_map { |html| Parsing.text(html) }.join("\n")
  end

  def as_json
    slice(:id, :meeting_id, :document_id, :title, :number, :decision).merge(minutes: strip_tags(minutes))
  end

  def self.minutes_prefix_search(term, root = nil)
    term = '' if term.nil?

    query = (root || AgendaItem.all).with_minutes.joins(:meeting)
    query = query.where('agenda_items.minutes ILIKE :term', term: "%#{term.downcase}%")

    query.order('meetings.date DESC')
  end

  private

  # The committee a document is on the agenda of is one of the signals for its
  # topics, and a document usually reaches a committee long after it was
  # fetched. A document still to be fetched gets its topics after that.
  def assign_document_topics
    document.assign_topics_later! if document&.complete?
  end

  def cache_word_count
    self.word_count = computed_word_count
  end

  # Number of words recorded for this agenda item (discussion + outcome), with
  # HTML markup stripped. Cached into the word_count column on save so the
  # per-meeting "how much was discussed" metric can be aggregated in SQL.
  def computed_word_count
    [minutes, result].sum { |text| strip_tags(text.to_s).split.size }
  end
end
