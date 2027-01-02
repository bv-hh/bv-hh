# frozen_string_literal: true

require 'test_helper'

class NavigationTest < ActionDispatch::IntegrationTest
  setup do
    @nord = districts(:hamburg_nord)
    @other = District.create!(name: 'Altona', order: 2, allris_base_url: 'https://sitzungsdienst-altona.hamburg.de')
    forget_districts
  end

  teardown { forget_districts }

  test 'without a district nothing is disabled and the district row is missing' do
    get about_path

    assert_select 'header .disabled', count: 0
    assert_select '.district-nav', count: 0
    assert_select '#district-menu', text: /Alle Bezirke/
    ['/map', '/themen', '/calendar', '/participation', '/district-politics'].each do |path|
      assert_select "#navbar-menu a[href='#{path}']", count: 1
    end
  end

  test 'within a district the main links keep it and its own row shows' do
    get committees_path(district: @nord)

    assert_select "#navbar-menu a[href='#{map_path(district: @nord)}']"
    assert_select "#navbar-menu a[href='#{topics_path(district: @nord)}']"
    assert_select "#navbar-menu a[href='/hamburg-nord/participation']", text: 'Mitmachen'
    assert_select "#navbar-menu a[href='/hamburg-nord/district-politics']", text: 'Bezirkspolitik erklärt'
    assert_select "footer a[href='/hamburg-nord/participation']"
    assert_select ".district-nav a[href='#{documents_path(district: @nord)}']"
    assert_select '.district-nav a.active[aria-current=page]', text: 'Gremien', count: 1
  end

  test 'a page below a section marks the section' do
    get document_path(documents(:document_7), district: @nord)

    assert_select '.district-nav a.active[aria-current=true]', text: 'Drucksachen', count: 1
  end

  test 'the district menu keeps an index page, and leads to the start page where Hamburg has none' do
    get committees_path(district: @nord)

    assert_menu committees_path(district: @other), @other.name
    assert_menu root_path, 'Alle Bezirke'
  end

  test 'the district menu keeps the pages for residents' do
    %w[participation district-politics].each do |page|
      get "/hamburg-nord/#{page}"

      assert_select '#navbar-menu a.active[aria-current=page]', count: 1
      assert_menu "/altona/#{page}", @other.name
      assert_menu "/#{page}", 'Alle Bezirke'
    end
  end

  test 'the district menu leads from a single record to the other district' do
    get document_path(documents(:document_7), district: @nord)

    assert_menu root_with_district_path(district: @other), @other.name
  end

  test 'the district menu keeps topic, search and month, but not the page' do
    get topic_path(topic: 'kultur', district: @nord, page: 2)

    assert_menu topic_path(topic: 'kultur', district: @other), @other.name
    assert_menu '/themen/kultur', 'Alle Bezirke'

    get search_path(district: @nord, q: 'Radweg', topic: 'kultur', page: 2)

    assert_menu search_path(district: @other, q: 'Radweg', topic: 'kultur'), @other.name

    get search_path(district: @nord, q: 'Radweg', tab: 'protokolle')

    assert_menu search_path(district: @other, q: 'Radweg', tab: 'protokolle'), @other.name

    get calendar_path(year: 2020, month: 3)

    assert_menu calendar_path(district: @nord, year: 2020, month: 3), @nord.name
  end

  test 'calendar and list of a district link to each other' do
    get calendar_path(district: @nord)
    assert_select ".btn-group a[href='#{meetings_path(district: @nord)}']", text: 'Liste'

    get meetings_path(district: @nord, page: 1)
    assert_select ".btn-group a[href='#{calendar_path(district: @nord)}']", text: 'Kalender'
  end

  private

  def forget_districts
    District.instance_variable_set(:@districts, nil)
    District.reset_shapes!
  end

  def assert_menu(path, label)
    links = css_select('.dropdown-menu a.dropdown-item').select { |link| link.text.strip == label }

    assert_equal [path], links.pluck('href')
  end
end
