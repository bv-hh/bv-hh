# frozen_string_literal: true

# The two rows of the navigation. The first is for everyone: every link works
# without a Bezirk, and keeps the current one if there is one. The second holds
# the records of one Bezirk and only shows within it, so that no item is ever
# disabled.
module NavigationHelper
  # Pages that read the same in another Bezirk, so that the Bezirk menu can
  # switch the Bezirk and keep the page. true: the page also exists without a
  # Bezirk, for all of Hamburg.
  SWITCHABLE_PAGES = {
    'maps#show' => true,
    'topics#index' => true,
    'topics#show' => true,
    'calendars#show' => true,
    'statistics#show' => true,
    'search#show' => true,
    'pages#participation' => true,
    'pages#district_politics' => true,
    'documents#index' => false,
    'meetings#index' => false,
    'committees#index' => false,
    'parties#index' => false,
  }.freeze

  # What the switch keeps of the query string: the search, the filters of the
  # map and the month of the calendar, but not the page number.
  SWITCH_PARAMS = %w[q kind topic attachments order tab zeitraum thema year month].freeze

  def main_nav_links
    items = [
      nav_item('Karte', map_path, active: controller_name == 'maps'),
      nav_item('Themen', topics_path, active: controller_name == 'topics'),
      nav_item('Termine', calendar_path, active: controller_name == 'calendars'),
      nav_item('Mitmachen', participation_path, active: action_name == 'participation'),
      nav_item('Bezirkspolitik erklärt', district_politics_path, active: action_name == 'district_politics'),
    ]
    safe_join(items)
  end

  def district_nav_links(district)
    items = [
      nav_item('Übersicht', root_with_district_path(district:), active: controller_name == 'districts'),
      nav_item('Drucksachen', documents_path(district:), active: controller_name == 'documents'),
      nav_item('Sitzungen', meetings_path(district:), active: controller_name == 'meetings'),
      nav_item('Gremien', committees_path(district:), active: controller_name == 'committees'),
      nav_item('Fraktionen', parties_path(district:), active: controller_name == 'parties'),
      nav_item('Statistik', statistics_path(district:), active: controller_name == 'statistics'),
    ]
    safe_join(items)
  end

  # The current page in another Bezirk, or in all of Hamburg for nil. A page
  # that has no counterpart there (a Drucksache, a Sitzung) leads to the start
  # page of the Bezirk or of Hamburg.
  def switch_district_path(district)
    city_wide = SWITCHABLE_PAGES["#{controller_path}##{action_name}"]
    if city_wide.nil? || (district.nil? && !city_wide)
      return district ? root_with_district_path(district:) : root_path(district: nil)
    end

    kept = request.query_parameters.slice(*SWITCH_PARAMS).symbolize_keys
    # Only the minutes tab is a choice to keep, as with the Bezirk links of the search.
    kept.delete(:tab) unless kept[:tab] == 'protokolle'
    kept[:topic] = params[:topic] if controller_name == 'topics' && params[:topic]
    url_for(**kept, district: district&.to_param, only_path: true)
  end

  def district_menu_item(label, district, selected:)
    tag.li do
      link_to label, switch_district_path(district), class: ['dropdown-item', ('active' if selected)],
                                                     'aria-current': ('true' if selected),
                                                     data: { switch_district: '' }
    end
  end

  private

  # aria-current is "page" on the page the link leads to, and "true" on the
  # pages below it, such as a single Drucksache.
  def nav_item(label, path, active:)
    current = (current_page?(path) ? 'page' : 'true') if active
    tag.li(class: 'nav-item') do
      link_to label, path, class: ['nav-link', ('active' if active)], 'aria-current': current
    end
  end
end
