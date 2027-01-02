# frozen_string_literal: true

# Where to turn to in one Bezirk: petitions (Eingaben), Bebauungspläne,
# councils (Beiräte) and funding, from config/participation.yml, whose header
# explains the fields.
class ParticipationContacts
  CONFIG = Rails.root.join('config/participation.yml')

  Entry = Struct.new(:name, :text, :label, :url, :email, :address, :contact, :note, :document, :quarters, :source, :checked,
                     keyword_init: true)

  attr_reader :petitions, :plans, :councils, :quarter_councils, :funding

  def self.for(district)
    @all ||= YAML.safe_load_file(CONFIG, permitted_classes: [Date]).transform_values { |sections| new(sections) }.freeze

    @all.fetch(district.to_param)
  end

  def initialize(sections)
    @petitions = Entry.new(**sections['petitions'])
    @plans = Entry.new(**sections['plans'])
    @councils = entries(sections['councils'])
    @quarter_councils = entries(sections['quarter_councils'])
    @funding = entries(sections['funding'])
  end

  # The councils of one Stadtteil, for its page.
  def councils_in(quarter)
    quarter_councils.select { |council| council.quarters&.include?(quarter.name) }
  end

  private

  def entries(rows)
    rows.map { |row| Entry.new(**row) }
  end
end
