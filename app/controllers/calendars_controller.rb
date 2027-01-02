# frozen_string_literal: true

class CalendarsController < ApplicationController
  def show
    @date = requested_month || Time.zone.today.beginning_of_month
    @meetings = (@district&.meetings || Meeting.all).includes(:district, :committee)
    limit_to_years_with_meetings

    ordering = @district ? Committee.by_order : District.by_order
    @meetings = @meetings.joins(:district).in_month(@date).merge(ordering).group_by(&:date)

    render @district ? :show_for_district : :show
  end

  private

  def requested_month
    Date.new(params[:year].to_i, params[:month].to_i, 1)
  rescue Date::Error
    nil
  end

  # Outside the years with meetings, the calendar shows the closest month that
  # has some.
  def limit_to_years_with_meetings
    first, last = @meetings.pick('MIN(meetings.date)', 'MAX(meetings.date)').map { |date| (date || @date).beginning_of_month }
    @years = (first.year..last.year)
    @date = @date.clamp(first, last) unless @years.include?(@date.year)
  end
end
