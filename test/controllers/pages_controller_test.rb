# frozen_string_literal: true

require 'test_helper'

class PagesControllerTest < ActionDispatch::IntegrationTest
  test 'GET root' do
    get root_path
    assert_response :success
  end

  test 'GET root compares the Bezirke on a map leading to their pages' do
    get root_path

    map = css_select('[data-controller=choropleth]').first
    paths = JSON.parse(map['data-choropleth-features-value']).pluck('path')

    assert_includes paths, root_with_district_path(district: districts(:hamburg_nord))
    assert_select 'a[href=?]', statistics_path(district: nil, anchor: 'orte')
  end

  test 'GET root lists the topics of all districts with counts' do
    Document.update_all(topics: [])
    documents(:document_7).update_columns(topics: %w[radverkehr]) # rubocop:disable Rails/SkipsModelValidations

    get root_path

    assert_select "a[href='#{topic_path(topic: 'radverkehr', district: nil)}']", text: /Radverkehr\s*1/
    assert_select "a[href='#{topic_path(topic: 'kultur', district: nil)}']", count: 0
  end

  test 'GET root lists the next plenary session of each district, not its committees' do
    meetings(:bv_oct).update!(date: 3.days.from_now.to_date)
    meetings(:bv_oct).dup.tap { |later| later.update!(allris_id: nil, date: 10.days.from_now.to_date) }
    meetings(:rega_ewi_oct).update!(date: 1.day.from_now.to_date)

    get root_path

    assert_select '.list-group-item', count: 1
    assert_select '.list-group-item', text: /Hamburg-Nord\s*in 3 Tagen/
    assert_select ".list-group-item a.stretched-link[href='#{meeting_path(meetings(:bv_oct), district: districts(:hamburg_nord))}']"
  end

  test 'GET root links each district with its number of documents' do
    get root_path

    count = districts(:hamburg_nord).documents.complete.count
    assert_select "a[href='#{root_with_district_path(districts(:hamburg_nord))}']", text: 'Hamburg-Nord'
    assert_select '.card-text', text: /#{count}\s*Drucksachen/
  end

  test 'GET root has only its own search field, with the typeahead endpoints' do
    get root_path

    assert_select 'input.search-input', count: 1
    assert_select "input#hero-search.search-input[data-suggest-documents='#{suggest_documents_path(q: 'QUERY')}']"
  end

  test 'sub pages keep the search field in the navbar' do
    get about_path

    assert_select 'nav input.search-input', count: 1
  end

  test 'participation without a Bezirk leads to the sections of each Bezirk' do
    get participation_path

    assert_select 'h1', text: 'Mitmachen'
    assert_select '#oeffentliche-sitzungen', count: 1
    assert_select "a[href='/hamburg-nord/participation']", text: 'Hamburg-Nord'
    %w[eingaben beiraete foerderung].each do |section|
      assert_select "##{section}", count: 1
      assert_select "a[href='/hamburg-nord/participation##{section}']", count: 1
    end
    assert_select "a[href='#andere-stellen']", count: 1
    assert_select '#andere-stellen', count: 1
    assert_select 'dt', text: 'Falschparker', count: 1
    assert_select 'dd a', text: 'Melde-Michel', count: 1
    assert_select "a[href^='mailto:']", count: 0
  end

  test 'participation in a Bezirk shows its own contacts only' do
    get participation_path(district: districts(:hamburg_nord))

    assert_select 'h1', text: 'Mitmachen in Hamburg-Nord'
    assert_select 'title', text: /Hamburg-Nord/
    assert_select '#oeffentliche-sitzungen', count: 1
    assert_select "a[href='mailto:bezirksversammlung@hamburg-nord.hamburg.de']", count: 1
    assert_select "a[href^='mailto:']", count: 1
    assert_select 'a', text: 'hamburg.de – Sondermittel Hamburg-Nord'
    assert_select 'a', text: 'hamburg.de – Fördermittel Harburg', count: 0
  end

  test 'participation links the Bebauungspläne in progress of each Bezirk, or of the current one' do
    plans = ParticipationContacts.for(districts(:hamburg_nord)).plans.url

    get participation_path
    assert_select '#bebauungsplaene', count: 1
    assert_select 'a[href=?]', plans, count: 1

    get participation_path(district: districts(:hamburg_nord))
    assert_select 'a[href=?]', plans, text: 'Bebauungspläne im Verfahren in Hamburg-Nord', count: 1
  end

  test 'participation lists the councils of a Bezirk, and a Drucksache for those without a website' do
    eimsbuettel = District.create!(name: 'Eimsbüttel', allris_base_url: 'https://example.org')
    District.instance_variable_set(:@districts, nil)

    get participation_path(district: eimsbuettel)

    assert_select 'strong', text: 'Quartiersbeirat Eidelstedt-Nord', count: 1
    assert_select 'a[href=?]', search_path(district: eimsbuettel, q: '22-1111'), count: 1
  ensure
    District.instance_variable_set(:@districts, nil)
  end

  test 'participation in a Bezirk lists its next public meetings with their question time' do
    meeting = meetings(:bv_oct)
    meeting.update!(date: 3.days.from_now.to_date)
    meeting.agenda_items.destroy_all
    meeting.agenda_items.create!(number: 'Ö 2', title: 'Öffentliche Fragestunde')
    closed = meeting.dup.tap { |copy| copy.update!(allris_id: nil, title: 'Nichtöffentliche Sitzung') }

    get participation_path(district: districts(:hamburg_nord))

    assert_select ".list-group a[href='#{meeting_path(meeting, district: districts(:hamburg_nord))}']", count: 1
    assert_select '.list-group-item', text: /Öffentliche Fragestunde \(TOP Ö 2\)/
    assert_select ".list-group a[href='#{meeting_path(closed, district: districts(:hamburg_nord))}']", count: 0
  end

  test 'participation in a Bezirk marks a cancelled meeting and shows when the public part begins' do
    meeting = meetings(:bv_oct)
    meeting.update!(date: 3.days.from_now.to_date, note: 'Der öffentliche Teil beginnt um 19:30 Uhr')
    get participation_path(district: districts(:hamburg_nord))

    assert_select '.list-group-item', text: /Der öffentliche Teil beginnt um 19:30 Uhr/
    assert_select '.list-group-item .badge', count: 0

    meeting.update!(title: 'ENTFÄLLT! Sitzung der Bezirksversammlung')
    get participation_path(district: districts(:hamburg_nord))

    assert_select '.list-group-item .badge', text: 'Entfällt', count: 1
    assert_select '.list-group-item', text: /findet nicht statt/
    assert_select '.list-group-item', text: /Zuhören ist möglich|Fragestunde/, count: 0
  end

  test 'district politics in a Bezirk lists the committees that meet, and points to the general page' do
    meetings(:rega_ewi_oct).update!(date: 1.month.ago)
    gone = districts(:hamburg_nord).committees.create!(name: 'Ausschuss von früher')

    get district_politics_path(district: districts(:hamburg_nord))

    assert_select 'h1', text: 'Bezirkspolitik erklärt'
    assert_select 'main li a, .container li a', text: 'Regionalausschuss Eppendorf-Winterhude', count: 1
    assert_select 'a', text: gone.name, count: 0
    assert_select "link[rel=canonical][href='#{district_politics_url(district: nil)}']", count: 1
    assert_select 'a[href=?]', districts(:hamburg_nord).allris_start_url
  end

  test 'district politics without a Bezirk lists the ALLRIS of each and has no canonical link' do
    get district_politics_path

    assert_select 'link[rel=canonical]', count: 0
    assert_select 'td a[href=?]', districts(:hamburg_nord).allris_start_url
  end

  test 'the pages for residents are a 404 in an unknown Bezirk' do
    %w[/gibtsnicht/participation /gibtsnicht/district-politics].each do |path|
      get path

      assert_response :not_found
    end
  end

  test 'the other pages still drop the Bezirk' do
    get about_path(district: 'hamburg-nord')

    assert_redirected_to about_path
  end

  %i[imprint privacy about transparency mcp district_politics participation].each do |action|
    test "GET #{action}" do
      get send(:"#{action}_path")
      assert_response :success
    end
  end
end
