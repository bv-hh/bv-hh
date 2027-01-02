# frozen_string_literal: true

require 'test_helper'

class CalendarsControllerTest < ActionDispatch::IntegrationTest
  test 'GET show without district' do
    get calendar_path
    assert_response :success
  end

  test 'GET show with district' do
    get calendar_path(district: districts.first)
    assert_response :success
  end

  test 'GET show for a specific month' do
    meeting = meetings(:rega_ewi_oct)
    get calendar_path(district: districts.first, year: meeting.date.year, month: meeting.date.month)
    assert_response :success
    assert_includes @response.body, meeting.title
  end

  test 'the list for phones leads past the meetings of the month that are over' do
    meeting = meetings(:rega_ewi_oct)
    later = meeting.dup
    later.update!(allris_id: 999_999, date: meeting.date.end_of_month)
    travel_to later.date.noon

    get calendar_path

    assert_select "a[href='#naechste']"
    assert_select '#naechste h2', text: /Heute/
    assert_select "#naechste a[href='#{meeting_path(later, district: later.district)}']"
  end
end
