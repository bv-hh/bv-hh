# frozen_string_literal: true

require 'test_helper'

class ParticipationContactsTest < ActiveSupport::TestCase
  test 'every Bezirk has complete contacts' do
    District::ORDER.each do |name|
      contacts = ParticipationContacts.for(District.new(name:))

      assert_predicate contacts.petitions.email, :present?, name
      assert_predicate contacts.petitions.address, :present?, name
      assert_operator contacts.councils.size, :>, 0, name
      assert_operator contacts.funding.size, :>, 0, name

      [contacts.petitions, *contacts.councils, *contacts.funding].each do |entry|
        assert entry.label.present? && entry.url.start_with?('http') && entry.source.present?, "#{name}: #{entry.to_h}"
        assert_kind_of Date, entry.checked
      end
    end
  end
end
