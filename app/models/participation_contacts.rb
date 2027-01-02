# frozen_string_literal: true

# Where to turn to in one Bezirk: petitions (Eingaben), councils (Beiräte) and
# funding, from config/participation.yml, whose header explains the fields.
class ParticipationContacts
  CONFIG = Rails.root.join('config/participation.yml')

  Entry = Struct.new(:name, :text, :label, :url, :email, :address, :contact, :source, :checked, keyword_init: true)

  attr_reader :petitions, :councils, :funding

  def self.for(district)
    @all ||= YAML.safe_load_file(CONFIG, permitted_classes: [Date]).transform_values { |sections| new(sections) }.freeze

    @all.fetch(district.to_param)
  end

  def initialize(sections)
    @petitions = Entry.new(**sections['petitions'])
    @councils = sections['councils'].map { |entry| Entry.new(**entry) }
    @funding = sections['funding'].map { |entry| Entry.new(**entry) }
  end
end
