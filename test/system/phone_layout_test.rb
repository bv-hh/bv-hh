# frozen_string_literal: true

require 'application_system_test_case'

class PhoneLayoutTest < ApplicationSystemTestCase
  setup do
    @nord = districts(:hamburg_nord)
    @meeting = meetings(:rega_ewi_oct)
    use_phone
  end

  test 'no page is wider than the screen' do
    pages = [
      root_path, map_path, topics_path, topic_path(topic: 'radverkehr'), calendar_path, statistics_path, participation_path,
      district_politics_path, about_path, feed_path, search_path(q: 'Heilwigstraße'),
      root_with_district_path(district: @nord), calendar_path(district: @nord), documents_path(district: @nord),
      meetings_path(district: @nord, page: 1), committees_path(district: @nord), parties_path(district: @nord),
      document_path(documents(:document_7), district: @nord), meeting_path(@meeting, district: @nord),
      search_path(district: @nord, q: 'Heilwigstraße'), participation_path(district: @nord),
      district_politics_path(district: @nord)
    ]

    pages.each do |path|
      visit path
      assert_no_sideways_scroll
    end
  end

  test 'the calendar of all Bezirke is a list, with the months in a menu' do
    visit calendar_path(year: @meeting.date.year, month: @meeting.date.month)

    assert_link @meeting.committee.name, href: meeting_path(@meeting, district: @nord), count: 1
    assert_no_selector '.months'

    within('.calendar-pager') do
      click_on I18n.l(@meeting.date, format: '%B')
      click_on 'Februar'
    end

    assert_current_path calendar_path(year: @meeting.date.year, month: 2)
    assert_text 'In diesem Monat sind keine Sitzungen bekannt.'
  end
end
