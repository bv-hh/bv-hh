# frozen_string_literal: true

require 'test_helper'

class QuartersControllerTest < ActionDispatch::IntegrationTest
  setup { Quarter.reset! }
  teardown { Quarter.reset! }

  test 'GET show renders the Quarter and its documents' do
    get quarter_path(district: districts(:hamburg_nord), quarter: 'barmbek-nord')

    assert_response :success
    assert_includes @response.body, 'Barmbek-Nord'
    assert_includes @response.body, documents(:document_7).number
  end

  test 'GET show lists the meetings of the next two weeks about the Quarter' do
    district = districts(:hamburg_nord)
    committee = district.committees.create!(name: 'Regionalausschuss Barmbek-Uhlenhorst-Hohenfelde-Dulsberg')
    meeting = district.meetings.create!(committee:, title: 'Sitzung', date: 3.days.from_now, start_time: '18:00', room: 'Saal 1',
                                        location: 'Robert-Koch-Straße 17')
    meeting.agenda_items.create!(number: 'Ö 2', title: 'Aktuelle Bürgerfragestunde')
    meeting.agenda_items.create!(number: 'Ö 3', title: 'Bänke', document: documents(:document_7))
    district.meetings.create!(committee:, title: 'Sitzung', date: 10.days.from_now)

    get quarter_path(district:, quarter: 'barmbek-nord')

    assert_response :success
    assert_select '.upcoming-meeting', 2
    assert_select '.upcoming-meeting', text: /Regionalausschuss Barmbek.*18:00 Uhr · Saal 1.*Robert-Koch-Straße 17/m
    assert_select '.upcoming-meeting li', text: /#{Regexp.escape(documents(:document_7).number)}/
    assert_select '.upcoming-meeting', text: /Öffentliche Fragestunde \(TOP Ö 2\)/
    assert_select '.upcoming-meeting', text: /Tagesordnung ist noch nicht veröffentlicht/
  end

  test 'GET show dates each Drucksache by its last meeting, not by when it was imported' do
    meeting = agenda_items(:agenda_item_26).meeting

    get quarter_path(district: districts(:hamburg_nord), quarter: 'barmbek-nord')

    assert_select ".list-group-item a[href='#{meeting_path(meeting, district: districts(:hamburg_nord))}']"
    assert_select '.list-group-item', text: /#{Regexp.escape(I18n.l(meeting.date))}/
    assert_select '.list-group-item', text: /#{Regexp.escape(I18n.l(documents(:document_7).created_at.to_date))}/, count: 0
  end

  test 'GET show names the topic filter in the title card and counts only its documents' do
    documents(:document_7).update_columns(topics: %w[strassenverkehr]) # rubocop:disable Rails/SkipsModelValidations
    documents(:document_227).update_columns(topics: %w[kultur]) # rubocop:disable Rails/SkipsModelValidations
    district = districts(:hamburg_nord)

    get quarter_path(district:, quarter: 'barmbek-nord', topic: 'kultur')

    assert_select '.quarter-hero-card .badge', text: /\AThema: Kultur & Erinnerung/
    assert_select ".quarter-hero-card .badge a[href='#{quarter_path(district:, quarter: 'barmbek-nord')}']",
                  text: /Thema: Kultur & Erinnerung aufheben/
    assert_select '.quarter-hero-card .btn-primary', text: /Kultur & Erinnerung in Barmbek-Nord abonnieren/
    assert_select '.quarter-hero-card .fs-4', text: '1', minimum: 1
  end

  test 'GET show leads the topic chips with a way back to all topics' do
    documents(:document_7).update_columns(topics: %w[strassenverkehr]) # rubocop:disable Rails/SkipsModelValidations

    get quarter_path(district: districts(:hamburg_nord), quarter: 'barmbek-nord', topic: 'strassenverkehr')

    assert_select "nav[aria-label='Themen'] a:first-child[href='#{quarter_path(district: districts(:hamburg_nord), quarter: 'barmbek-nord')}']",
                  text: 'Alle Themen'
  end

  test 'GET show tells that a meeting without a Fragestunde can still be attended' do
    district = districts(:hamburg_nord)
    committee = district.committees.create!(name: 'Haushaltsausschuss')
    meeting = district.meetings.create!(committee:, title: 'Sitzung', date: 3.days.from_now)
    meeting.agenda_items.create!(number: 'Ö 3', title: 'Sportfonds', document: documents(:document_7))

    get quarter_path(district:, quarter: 'barmbek-nord')

    assert_select '.upcoming-meeting', text: /Öffentliche Sitzung: Zuhören kann jede und jeder/
  end

  test 'GET show marks a cancelled meeting and shows the note of a meeting' do
    district = districts(:hamburg_nord)
    committee = district.committees.create!(name: 'Haushaltsausschuss')
    meeting = district.meetings.create!(committee:, title: 'Sitzung', date: 3.days.from_now)
    meeting.agenda_items.create!(number: 'Ö 3', title: 'Sportfonds', document: documents(:document_7))

    Meeting.where(date: Time.zone.today..).update_all(title: 'ENTFÄLLT! Sitzung', note: 'Der öffentliche Teil beginnt um 19 Uhr')

    get quarter_path(district:, quarter: 'barmbek-nord')

    assert_select '.upcoming-meeting .badge', text: 'Entfällt'
    assert_select '.upcoming-meeting', text: /Der öffentliche Teil beginnt um 19 Uhr/
    assert_select '.upcoming-meeting', text: /findet nicht statt/
    assert_select '.upcoming-meeting', text: /Zuhören kann|noch nicht veröffentlicht/, count: 0
  end

  test 'GET show names the Beirat of the Quarter' do
    get quarter_path(district: districts(:hamburg_nord), quarter: 'barmbek-nord')

    assert_select 'h2', text: 'Mitreden in Barmbek-Nord'
    assert_select 'section[aria-labelledby=councils-heading] strong', 1
    assert_select 'section[aria-labelledby=councils-heading] strong', text: 'Stadtteilrat Barmbek-Nord'

    get quarter_path(district: districts(:hamburg_nord), quarter: 'gross-borstel')

    assert_response :success
    assert_select '#councils-heading', count: 0
  end

  test 'GET show links the places each Drucksache mentions in the Quarter' do
    get quarter_path(district: districts(:hamburg_nord), quarter: 'gross-borstel')

    location = locations(:julius_vosseler)
    assert_select "a.btn[href='#{location_path(location, district: location.district)}']", text: location.name
  end

  test 'GET show links the neighbouring Quarters' do
    get quarter_path(district: districts(:hamburg_nord), quarter: 'barmbek-nord')

    assert_select '#neighbours-heading', count: 0
    Quarter.reset!
    Quarter.find_by(slug: 'gross-borstel').update!(geometry: [[[[9.96, 53.62], [10.00, 53.62], [10.00, 53.65], [9.96, 53.65], [9.96, 53.62]]]])
    Quarter.find_by(slug: 'barmbek-nord').update!(geometry: [[[[9.95, 53.55], [10.05, 53.55], [10.05, 53.62], [10.00, 53.62], [9.96, 53.62],
                                                               [9.95, 53.62], [9.95, 53.55]]]])
    Quarter.reset!

    get quarter_path(district: districts(:hamburg_nord), quarter: 'barmbek-nord')

    assert_select "a[href='#{quarter_path(district: districts(:hamburg_nord), quarter: 'gross-borstel')}']", text: 'Groß Borstel'
  end

  test 'GET show says when nothing is coming up' do
    get quarter_path(district: districts(:hamburg_nord), quarter: 'ohlsdorf')

    assert_response :success
    assert_select '.upcoming', text: /In den nächsten zwei Wochen steht zu Ohlsdorf nichts auf einer Tagesordnung/
  end

  # document_227 carries the lower number, so ordering by number would put it
  # last. Ordering by created_at has to put it first.
  test 'GET show orders the documents by created_at, latest first' do
    Document.where(id: documents(:document_7)).update_all(created_at: 3.days.ago)
    Document.where(id: documents(:document_227)).update_all(created_at: 1.hour.ago)

    get quarter_path(district: districts(:hamburg_nord), quarter: 'barmbek-nord')

    assert_response :success
    assert_operator @response.body.index(documents(:document_227).number), :<,
                    @response.body.index(documents(:document_7).number)
  end

  test 'GET show redirects a Quarter requested under the wrong district' do
    get '/altona/barmbek-nord'

    assert_redirected_to quarter_path(district: districts(:hamburg_nord), quarter: 'barmbek-nord')
    assert_equal 301, @response.status
  end

  test 'GET show redirects the bare slug to the canonical district-scoped path' do
    get '/barmbek-nord'

    assert_redirected_to quarter_path(district: districts(:hamburg_nord), quarter: 'barmbek-nord')
    assert_equal 301, @response.status
  end

  test 'GET show 404s for an unknown Quarter' do
    get "/#{districts(:hamburg_nord).to_param}/gibtsnicht"

    assert_response :not_found
  end

  # The catch-all route sits last inside scope '(:district)' precisely so that
  # it cannot swallow the resources declared above it.
  test 'the catch-all route does not shadow existing resources' do
    get documents_path(district: districts(:hamburg_nord))
    assert_response :success

    get meetings_path(district: districts(:hamburg_nord))
    assert_response :success

    get map_path(district: districts(:hamburg_nord))
    assert_response :success
  end

  test 'GET show links its RSS feed to the feeds controller rather than serving one' do
    get quarter_path(district: districts(:hamburg_nord), quarter: 'barmbek-nord')

    assert_includes @response.body, 'application/rss+xml'
    assert_includes @response.body, CGI.escapeHTML(feed_path(format: :rss, district: nil, quarters: ['Barmbek-Nord']))
  end

  # The page shows documents from a neighbouring Bezirk when a street crosses
  # the boundary, so its feed must not be scoped to the district being browsed.
  test 'GET show does not scope its feed link to the district' do
    get quarter_path(district: districts(:hamburg_nord), quarter: 'barmbek-nord')

    assert_not_includes @response.body, 'feed.rss?district='
  end

  test 'GET show does not serve RSS itself' do
    get quarter_path(district: districts(:hamburg_nord), quarter: 'barmbek-nord', format: :rss)

    assert_response :not_acceptable
  end

  test 'GET show as JSON returns the boundary and the markers for the page' do
    get quarter_path(district: districts(:hamburg_nord), quarter: 'barmbek-nord', format: :json)

    assert_response :success
    body = JSON.parse(@response.body)

    assert_equal %w[boundary bounds markers], body.keys.sort
    assert_kind_of Array, body['boundary']
    assert_equal 4, body['bounds'].flatten.size
  end

  test 'GET show as JSON only pins locations that lie in this Quarter' do
    get quarter_path(district: districts(:hamburg_nord), quarter: 'gross-borstel', format: :json)

    names = JSON.parse(@response.body)['markers'].pluck('name')

    assert_includes names, locations(:julius_vosseler).name
    assert_not_includes names, locations(:heilwigstrasse).name
  end

  # Only Hamburg-Nord exists in districts.yml, so Lokstedt (Bezirk 3) has no
  # District to build a canonical URL from, and therefore no page.
  test 'GET show 404s for a Quarter whose Bezirk has no District' do
    get "/#{districts(:hamburg_nord).to_param}/lokstedt"

    assert_response :not_found
  end

  # The bare single-segment form is matched by the district root, not by this
  # controller, so an unroutable Quarter falls back to the default district
  # rather than 404ing.
  test 'the bare slug of an unroutable Quarter falls back to the first district' do
    get '/lokstedt'

    assert_redirected_to root_with_district_path(district: District.first)
  end

  test 'GET show keeps a Quarter without documents renderable' do
    get quarter_path(district: districts(:hamburg_nord), quarter: 'ohlsdorf')

    assert_response :success
    assert_includes @response.body, 'keine Drucksachen erfasst'
  end

  test 'GET show with a topic narrows the list and is not indexed' do
    documents(:document_7).update_columns(topics: %w[strassenverkehr]) # rubocop:disable Rails/SkipsModelValidations
    documents(:document_227).update_columns(topics: %w[kultur]) # rubocop:disable Rails/SkipsModelValidations

    get quarter_path(district: districts(:hamburg_nord), quarter: 'barmbek-nord', topic: 'kultur')

    assert_response :success
    assert_includes @response.body, documents(:document_227).number
    assert_not_includes @response.body, documents(:document_7).number
    assert_includes @response.body, 'noindex'
    assert_includes @response.body, CGI.escapeHTML(feed_path(format: :rss, district: nil, quarters: ['Barmbek-Nord'], topics: ['kultur']))
  end

  test 'GET show offers the topics of its documents with counts' do
    documents(:document_7).update_columns(topics: %w[strassenverkehr]) # rubocop:disable Rails/SkipsModelValidations

    get quarter_path(district: districts(:hamburg_nord), quarter: 'barmbek-nord')

    assert_includes @response.body, CGI.escapeHTML(quarter_path(district: districts(:hamburg_nord), quarter: 'barmbek-nord', topic: 'strassenverkehr'))
    assert_not_includes @response.body, 'noindex'
  end
end
