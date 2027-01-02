# frozen_string_literal: true

require 'test_helper'

class ParticipationContactsTest < ActiveSupport::TestCase
  test 'every Bezirk has complete contacts' do
    District::ORDER.each do |name|
      contacts = ParticipationContacts.for(District.new(name:))

      assert_predicate contacts.petitions.email, :present?, name
      assert_predicate contacts.petitions.address, :present?, name
      assert_operator contacts.councils.size, :>, 0, name
      assert_operator contacts.quarter_councils.size, :>, 0, name
      assert_includes contacts.councils.map(&:name), 'Bezirks-Seniorenbeirat', name
      assert_operator contacts.funding.size, :>, 0, name

      [contacts.petitions, contacts.plans, *contacts.councils, *contacts.funding].each do |entry|
        assert entry.label.present? && entry.url.start_with?('http') && entry.source.present?, "#{name}: #{entry.to_h}"
        assert_kind_of Date, entry.checked
      end
    end
  end

  test 'a council of a Stadtteil has a website or a Drucksache naming it' do
    District::ORDER.each do |name|
      ParticipationContacts.for(District.new(name:)).quarter_councils.each do |council|
        assert council.url&.start_with?('http') || council.document.present?, "#{name}: #{council.to_h}"
      end
    end
  end

  test 'a council of a Stadtteil names the official Stadtteile it covers' do
    official = Population::RESIDENTS.keys.flat_map { |name| name.split(' und ') }

    District::ORDER.each do |name|
      ParticipationContacts.for(District.new(name:)).quarter_councils.each do |council|
        next if council.label == 'Zur Übersicht'

        assert_predicate council.quarters, :present?, council.name
        assert_empty council.quarters - official, council.name
      end
    end
  end

  test 'a Stadtteil has the councils that cover it' do
    contacts = ParticipationContacts.for(District.new(name: 'Wandsbek'))

    assert_equal ['Stadtteilbeirat Hohenhorst', 'Stadtteilkonferenz Jenfeld'], contacts.councils_in(Quarter.new(name: 'Jenfeld')).map(&:name)
    assert_empty contacts.councils_in(Quarter.new(name: 'Sasel'))
  end
end
