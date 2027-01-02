# frozen_string_literal: true

require 'application_system_test_case'

# What NavigationTest in test/integration cannot see: menus that open, the
# phone layout and the keyboard.
class NavigationSystemTest < ApplicationSystemTestCase
  setup do
    @nord = districts(:hamburg_nord)
    @altona = District.create!(name: 'Altona', order: 2, allris_base_url: 'https://example.test')
    forget_districts
  end

  teardown { forget_districts }

  test 'a resident gets to the topics without choosing a Bezirk' do
    visit root_path

    within('#navbar-menu') { click_on 'Themen' }

    assert_selector 'h1', text: 'Themen'
    assert_current_path '/themen'
    assert_no_selector '.district-nav'
  end

  test 'switching the Bezirk keeps the page' do
    visit committees_path(district: @nord)

    click_on 'Bezirk: Hamburg-Nord'
    click_on 'Altona'

    assert_current_path committees_path(district: @altona)
    assert_button 'Bezirk: Altona'
    assert_selector '.district-nav [aria-current=page]', text: 'Gremien'
  end

  test 'the Bezirk menu works from the keyboard' do
    visit committees_path(district: @nord)

    send_keys :tab, :tab

    assert_equal 'district-menu', evaluate_script('document.activeElement.id')

    send_keys :enter

    assert_link 'Welcher Bezirk ist meiner?'
  end

  test 'on a phone the pages of the Bezirk stay in view, scrolled to the current one' do
    use_phone
    visit statistics_path(district: @nord)

    within('.district-nav') { assert_link 'Statistik', obscured: false }
    assert_selector '.district-nav .more-before:not(.more-after)'
    assert_no_selector '#navbar-menu'
    assert_no_sideways_scroll
  end

  test 'on a phone the main menu opens' do
    use_phone
    visit committees_path(district: @nord)

    assert_no_selector '#navbar-menu'
    click_on 'Menü'
    within('#navbar-menu') { click_on 'Termine' }

    assert_current_path calendar_path(district: @nord)
    assert_no_selector '#navbar-menu'
  end

  test 'on a phone the search opens and its suggestions fit the screen' do
    use_phone
    visit committees_path(district: @nord)

    click_on 'Suche'
    fill_in 'Suche', with: 'Heilwigstraße'

    assert_selector '.tt-suggestion', text: '21-4776'
    assert_fits_screen '.tt-menu'
  end

  test 'on a phone the search button leads to the field of a page that has its own' do
    use_phone

    [root_path, root_with_district_path(district: @nord)].each do |path|
      visit path
      click_on 'Suche'

      assert_selector '#hero-search:focus', obscured: false
    end
  end

  test 'a search without suggestions offers to search all Drucksachen and minutes' do
    visit about_path

    fill_in 'Suche', with: 'xyzzy'

    assert_link '"xyzzy" in allen Drucksachen suchen'
    assert_link '"xyzzy" in allen Protokollen suchen'
  end

  test 'a search term from a link is shown as text, not run as HTML' do
    visit search_path(q: '<img src=x onerror="window.injected = true">')

    find_by_id('hero-search').click

    assert_link 'in allen Drucksachen suchen'
    assert_link 'in allen Protokollen suchen'
    assert_no_selector '.tt-menu img', visible: :all
    assert_nil evaluate_script('window.injected')
  end

  test 'suggestions show markup in a title as text' do
    documents(:document_7).update!(title: 'Heilwigstraße &amp; <img src=x onerror="window.injected = true"> Umgebung')
    visit about_path

    fill_in 'Suche', with: 'Heilwigstraße'

    assert_selector '.tt-suggestion .title', text: 'Heilwigstraße & Umgebung'
    assert_nil evaluate_script('window.injected')
  end

  test 'the Bezirk menu keeps the filters set on the map' do
    visit map_path(district: @nord)

    select Topic.find('kultur').label, from: 'Thema'
    click_on 'Bezirk: Hamburg-Nord'
    click_on 'Altona'

    assert_current_path "#{map_path(district: @altona)}?zeitraum=aktuell&thema=kultur"
    assert_select 'Thema', selected: Topic.find('kultur').label
  end

  test 'on a phone the main menu is closed again on the way back' do
    use_phone
    visit committees_path(district: @nord)
    click_on 'Menü'
    within('#navbar-menu') { click_on 'Termine' }
    assert_selector 'h1', text: 'Termine'

    page.go_back

    assert_selector 'h1', text: 'Gremien'
    assert_no_selector '#navbar-menu'
    click_on 'Menü'
    assert_selector '#navbar-menu'
  end

  test 'the Bezirk menu scrolls where it is longer than the screen' do
    7.times { |i| District.create!(name: "Bezirk #{i}", order: 9, allris_base_url: 'https://example.test') }
    use_phone width: 844, height: 360
    visit committees_path(district: @nord)

    click_on 'Bezirk: Hamburg-Nord'

    assert_operator find('.dropdown-menu.show').evaluate_script('this.getBoundingClientRect().bottom'), :<=, 360
  end

  test 'the suggestions of the narrow search field stay on the screen' do
    visit committees_path(district: @nord)

    fill_in 'Suche', with: 'Heilwigstraße'

    assert_selector '.tt-suggestion', text: '21-4776'
    assert_fits_screen '.tt-menu'
  end

  private

  # The test server shares the process, and with it the memos of District.
  def forget_districts
    District.instance_variable_set(:@districts, nil)
    District.reset_shapes!
  end
end
