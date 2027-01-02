# frozen_string_literal: true

# == Schema Information
#
# Table name: districts
#
#  id                         :bigint           not null, primary key
#  allris_base_url            :string
#  first_legislation_number   :string
#  name                       :string
#  ne_lat                     :float
#  ne_lng                     :float
#  oldest_allris_meeting_date :date
#  order                      :integer          default(0)
#  sw_lat                     :float
#  sw_lng                     :float
#  created_at                 :datetime         not null
#  updated_at                 :datetime         not null
#  oldest_allris_document_id  :integer
#
require 'net/http'

class District < ApplicationRecord
  include PolygonShape

  ORDER = %w[Hamburg-Mitte Altona Eimsbüttel Hamburg-Nord Wandsbek Bergedorf Harburg]

  # Official Hamburg district numbers, as encoded in the street register's
  # strassenschluessel, whose fields the register names Land;Bezirk;Ortsteil.
  # Used to match gazetteer streets to their district authoritatively instead of
  # by bounding box.
  NUMBERS = {
    'Hamburg-Mitte' => 1,
    'Altona' => 2,
    'Eimsbüttel' => 3,
    'Hamburg-Nord' => 4,
    'Wandsbek' => 5,
    'Bergedorf' => 6,
    'Harburg' => 7,
  }.freeze

  ALLRIS_DOCUMENT_UPDATES_URL = '/bi/vo040.asp'
  ALLRIS_MEETING_UPDATES_URL = '/bi/si010_e.asp' # ?MM=12&YY=2020
  ALLRIS_PARTY_UPDATES_URL = '/bi/fr010.asp'

  # OLDEST_ALLRIS_ID = 1007791 # 1.1.2019 HH-Nord

  has_many :documents, dependent: :destroy
  has_many :meetings, dependent: :destroy
  has_many :agenda_items, through: :meetings
  has_many :committees, dependent: :destroy
  has_many :parties, dependent: :destroy
  has_many :members, dependent: :destroy
  has_many :locations, dependent: :destroy

  validates :name, presence: true
  validates :allris_base_url, presence: true

  scope :by_name, -> { order(:name) }
  scope :by_order, -> { order(:order) }

  def to_param
    name.parameterize
  end

  def self.lookup(path)
    @districts ||= District.all.index_by { |d| d.name.parameterize }

    @districts[path.parameterize]
  end

  # The district for an official Hamburg district number, memoized like .lookup.
  # Quarters carry that number rather than a district_id, because the district
  # boundaries come from the geo register and not from Allris. The instances
  # keep their simplified outline and label point (PolygonShape).
  def self.by_number(number)
    @by_number ||= District.all.index_by(&:number)

    @by_number[number]
  end

  # Drops the instances by_number keeps, with their shapes; Quarter.reset!
  # calls it after an import.
  def self.reset_shapes!
    @by_number = nil
  end

  # A rectangle around the district. Kept only as the fallback for
  # Location.outside_district? while the quarters table is empty, so a fresh
  # install without an import does not reject everything. It cannot answer "is
  # this point in the district" — neighbouring towns poke into it. Use contains?.
  def bounds
    [[ne_lat, ne_lng], [sw_lat, sw_lng]]
  end

  # The district's real outline, as the union of its Stadtteile. A point on a
  # shared boundary belongs to both Stadtteile, and so to both their districts.
  def contains?(latitude, longitude)
    Quarter.covering_quarters(latitude, longitude).any? { |quarter| quarter.district_number == number }
  end

  # The public start page of the district's ALLRIS.
  def allris_start_url
    "#{allris_base_url}/bi/allris.net.asp"
  end

  # This district's official Hamburg number, 1-7.
  def number
    NUMBERS[name]
  end

  # The district's outline as GeoJSON MultiPolygon coordinates, for drawing it
  # on a map. Empty until the Stadtteile have been imported.
  def outline
    DistrictOutline.for(number)
  end

  # The box around every district's own box: Hamburg without Neuwerk, which
  # sits 100 km out in the North Sea and would shrink a map of the city to a
  # speck.
  # Empty while no district has a box.
  def self.city_bounds
    boxes = all.map(&:bounds).reject { |box| box.flatten.any?(&:nil?) }
    return [] if boxes.empty?

    [[boxes.map { |box| box[0][0] }.max, boxes.map { |box| box[0][1] }.max],
     [boxes.map { |box| box[1][0] }.min, boxes.map { |box| box[1][1] }.min]]
  end

  def check_for_document_updates(source = Net::HTTP.get(URI(allris_base_url + ALLRIS_DOCUMENT_UPDATES_URL)))
    html = Parsing.parse(source)

    latest_link = html.css('tr.zl12 a').first['href']
    current_allris_id = latest_link[/VOLFDNR=(\d+)/, 1].to_i

    latest_allris_id = [oldest_allris_document_id, documents.maximum(:allris_id) || 0].max

    while current_allris_id > latest_allris_id
      document = documents.find_or_create_by!(allris_id: current_allris_id)
      UpdateDocumentJob.perform_later(document)

      current_allris_id -= 1
    end
  end

  def check_for_meeting_updates
    oldest_meeting_date = meetings.complete.latest_first.first&.date
    oldest_meeting_date ||= oldest_allris_meeting_date
    oldest_meeting_date = (oldest_meeting_date - 2.months).beginning_of_month

    current_date = 9.months.from_now.beginning_of_month

    while current_date >= oldest_meeting_date
      check_for_meetings_in_month(current_date)

      current_date -= 1.month
    end
  end

  def check_for_meetings_in_month(month, source = Net::HTTP.get(URI(allris_base_url + ALLRIS_MEETING_UPDATES_URL + "?MM=#{month.month}&YY=#{month.year}")))
    html = Parsing.parse(source)

    day = nil

    html.css('table.tl1 tr').each do |row|
      next_day = row.css('td').try(:[], 1)
      next if next_day.nil?

      next_day = next_day.text&.squish.presence
      day = next_day.to_i if next_day.present?
      date = Date.new(month.year, month.month, day)

      extract_meeting_from_row(date, row)
    end
  end

  def extract_meeting_from_row(date, row)
    link = row.css('a').first
    if link.present?
      update_meeting_with_agenda(link)
    else
      update_meeting_without_agenda(date, row)
    end
  end

  def update_meeting_with_agenda(link)
    allris_id = link['href'][/SILFDNR=(\d+)/, 1].to_i
    meeting = meetings.find_or_create_by!(allris_id:)

    UpdateMeetingJob.perform_later(meeting)
  end

  def update_meeting_without_agenda(date, row)
    input = row.css('input[name=SILFDNR]').first

    if input.present?
      allris_id = input&.[](:value)
      return if allris_id.blank?

      update_meeting_from_row(allris_id, date, row)
    end
  end

  def update_meeting_from_row(allris_id, date, row)
    meeting = meetings.find_or_initialize_by(allris_id:)

    meeting.date = date
    time = row.css('td')[2].text
    meeting.start_time = time.split('-').first&.squish
    meeting.title = row.css('td')[5].text&.squish
    meeting.room = row.css('td.text4').first&.text
    if (committee = meetings.find_by(title: meeting.title)&.committee)
      meeting.committee = committee
    end
    meeting.save!
  end

  def check_for_party_updates(source = Net::HTTP.get(URI(allris_base_url + ALLRIS_PARTY_UPDATES_URL)))
    html = Parsing.parse(source)

    html.css('table.tl1 a[href*="fr020"]').each do |link|
      allris_id = link['href'][/FRLFDNR=(\d+)/, 1]
      next if allris_id.blank?

      party = parties.find_or_create_by!(allris_id:)
      party.update!(name: link.text.squish)
      UpdatePartyJob.perform_later(party)
    end
  end

  def center
    { lat: sw_lat + ((ne_lat - sw_lat) / 2.0), lng: sw_lng + ((ne_lng - sw_lng) / 2.0) }
  end

  private

  # For PolygonShape: the outline without its holes. Where the Stadtteile of a
  # district do not quite meet, the outline keeps dozens of holes, the largest
  # a few hectares; drawn, they speckle the map. No Bezirk has an enclave.
  def polygons
    outline.map { |rings| rings.first(1) }
  end
end
