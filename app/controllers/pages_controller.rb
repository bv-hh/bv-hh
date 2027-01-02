# frozen_string_literal: true

class PagesController < ApplicationController
  # Topics shown as bars on the home page; the rest follow as plain links.
  TOP_TOPICS = 8

  # Pages that also exist within a Bezirk, where they show what applies there.
  DISTRICT_PAGES = %i[district_politics participation].freeze

  # Public meetings listed on the participation page of a Bezirk.
  NEXT_MEETINGS = 6

  before_action :without_district, except: DISTRICT_PAGES
  before_action :known_district, only: DISTRICT_PAGES

  def home
    @hero_search = true
    @districts = District.by_order.to_a
    @document_counts = Document.complete.group(:district_id).count
    @meeting_count = Meeting.complete.count
    @quarter_names = Quarter.by_name.pluck(:district_number, :name)
                            .group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
    @next_assemblies = next_assemblies
    @topic_counts = cached_topic_counts(:district, nil) { Document.complete }
  end

  def imprint; end

  def privacy; end

  def about; end

  def transparency; end

  def mcp; end

  def district_politics
    @title = "Bezirkspolitik erklärt: So arbeiten #{@district ? "Bezirksversammlung und Ausschüsse in #{@district.name}" : 'Hamburgs Bezirke'}"
    @committees = @district.committees.meeting_publicly.where.not(id: Committee.assembly).by_order.order(:name) if @district
  end

  def participation
    @title = "Mitmachen: Bezirkspolitik in #{@district&.name || 'Hamburg'} mitgestalten"
    return if @district.nil?

    @contacts = ParticipationContacts.for(@district)
    @next_meetings = @district.meetings.complete.open_to_public.in_future.includes(:committee, :agenda_items)
                              .order(:date, :start_time).limit(NEXT_MEETINGS)
  end

  private

  def known_district
    require_district if params[:district].present?
  end

  # The next plenary session of each district, soonest first.
  def next_assemblies
    Meeting.complete.of_assembly.in_future.includes(:district)
           .select('DISTINCT ON (meetings.district_id) meetings.*')
           .order('meetings.district_id, meetings.date, meetings.start_time')
           .sort_by { |meeting| [meeting.date, meeting.district.order] }
  end
end
