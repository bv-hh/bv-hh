# frozen_string_literal: true

# A page per Quarter, listing the Drucksachen that mention a location in it.
#
# Same FeedQuery as the configurable feed, just with one Quarter selected. The
# RSS icon links straight to FeedsController rather than serving a feed from
# here: it is the same feed, and one implementation means one caching policy.
class QuartersController < ApplicationController
  PER_PAGE = 25

  def show
    @quarter = Quarter.lookup(params[:quarter])
    # Without a District there is no canonical URL to redirect to, so a
    # Quarter in a district that has not been onboarded is simply not a page.
    raise ActiveRecord::RecordNotFound if @quarter.blank? || @quarter.district.blank?

    redirect_to(canonical_path, status: :moved_permanently) and return unless request.path == canonical_path

    # ?topic= narrows the page to one topic. The combination is a filter, not a
    # page of its own: only the plain Quarter page is indexed.
    @topic = Topic.lookup(params[:topic]) if params[:topic].present?
    @query = FeedQuery.new(quarters: [@quarter.name], topics: [@topic&.key].compact)

    respond_to do |format|
      format.html { show_html }
      format.json { render json: map_data }
    end
  end

  private

  # Feeds the map beside the listing. Only the locations of the documents on the
  # current page, so the map always shows exactly what the list shows.
  def map_data
    {
      boundary: @quarter.geometry,
      bounds: [[@quarter.min_lat, @quarter.min_lng], [@quarter.max_lat, @quarter.max_lng]],
      markers: markers,
    }
  end

  # The popup comes rendered, from the same partial as on the map page, so the
  # names and titles in it are escaped there.
  def markers
    document_locations = quarter_locations.where(document_id: page_documents.map(&:id))
                                          .includes({ location: :district }, document: Document::LIST_ASSOCIATIONS)

    document_locations.group_by(&:location).map do |location, entries|
      documents = entries.map(&:document).uniq

      {
        position: [location.latitude, location.longitude],
        name: location.name,
        count: documents.size,
        popup: render_to_string(partial: 'maps/popup', formats: [:html],
                                locals: { location:, documents: documents.first(MapQuery::POPUP_DOCUMENTS),
                                          total: documents.size }),
      }
    end
  end

  def page_documents
    @page_documents ||= @query.relation(limit: nil, order: :created_at).page(params[:page]).per(PER_PAGE)
  end

  # A Quarter belongs to exactly one district, so there is exactly one correct
  # URL for it — /altona/langenhorn redirects to /hamburg-nord/langenhorn.
  def canonical_path
    # Keep whatever format was asked for, or the redirect would bounce
    # /x.json and /x.rss back to the HTML page forever.
    @canonical_path ||= quarter_path(district: @quarter.district, quarter: @quarter.slug,
                                     format: request.format.html? ? nil : request.format.symbol)
  end

  def show_html
    @title = "Drucksachen zu #{@quarter.name}#{" · #{@topic.label}" if @topic} — Bezirkspolitik in Hamburg"
    @noindex = true if @topic
    @meta_description = "Aktuelle Drucksachen der Bezirksversammlung, die Orte in #{@quarter.name} erwähnen."
    # created_at rather than document number. A Stadtteil collects documents from
    # every district that mentions a place in it, and numbers only run in
    # sequence within one district, so there is nothing to compare across them.
    # Same order as the feed.
    @documents = page_documents.for_list
    @places = places_by_document
    @location_count = location_count
    @upcoming = UpcomingQuery.new(@query)
    @councils = ParticipationContacts.for(@quarter.district).councils_in(@quarter)
    @topic_counts = cached_topic_counts(:quarter, @quarter.name) { FeedQuery.new(quarters: [@quarter.name]).relation(limit: nil) }
    @neighbours = @quarter.neighbours.select(&:district).sort_by(&:name)
  end

  # Follows the topic filter, like the list and the map. Cached like the topic
  # counts: the subquery takes a few hundred milliseconds on a busy Stadtteil.
  def location_count
    Rails.cache.fetch(['quarter_location_count', @quarter.name, @topic&.key], expires_in: 1.hour) do
      quarter_locations.where(document_id: @query.matching.select(:id)).distinct.count(:location_id)
    end
  end

  # The links between Drucksachen and the places in this Quarter they mention.
  def quarter_locations
    DocumentLocation.joins(:location).where('locations.quarters @> ARRAY[?]::varchar[]', @quarter.name)
  end

  # Document id => the Locations in this Quarter it mentions, for the place
  # links under each Drucksache. The same places the map pins.
  def places_by_document
    quarter_locations.where(document_id: page_documents.map(&:id)).includes(location: :district)
                     .group_by(&:document_id).transform_values { |links| links.map(&:location).uniq.sort_by(&:name) }
  end
end
