module RegistrationHelper
  # The people the user may copy into this convention: their own complete
  # registrations at other conventions, with each person listed once.
  def previous_registrants_for(user)
    records = previous_registration_records(user)
    return [] if records.empty?

    here = user.reload.registrants.not_deleted.map { |registrant| person_attributes(registrant) }

    group_by_person(records).map do |person_records|
      build_previous_person(person_records, here)
    end
  end

  private

  # Newest first
  def previous_registration_records(user)
    records = []
    user.user_conventions.where.not(subdomain: Apartment::Tenant.current).each do |user_convention|
      subdomain = user_convention.subdomain
      Apartment::Tenant.switch(subdomain) do
        user.reload.registrants.active.each do |registrant|
          records << person_attributes(registrant).merge(
            key: RegistrantCopier.build_key(subdomain, registrant.id),
            subdomain: subdomain,
            registrant_type: registrant.registrant_type,
            created_at: registrant.created_at
          )
        end
      end
    end

    records.sort_by { |record| record[:created_at] }.reverse
  end

  def person_attributes(registrant)
    {
      first_name: registrant.first_name,
      last_name: registrant.last_name,
      birthday: registrant.birthday
    }
  end

  # The same name and birthday is the same person. A registration without a
  # birthday (a spectator) joins the others of that name, unless they have
  # different birthdays, when we can't tell who it is.
  def group_by_person(records)
    people = records.group_by { |record| name_key(record) }.values.flat_map do |same_name|
      with_birthday, without_birthday = same_name.partition { |record| record[:birthday] }
      by_birthday = with_birthday.group_by { |record| record[:birthday] }.values

      next [same_name] if by_birthday.size <= 1

      without_birthday.empty? ? by_birthday : by_birthday + [without_birthday]
    end

    people.sort_by { |person_records| person_records.map { |record| record[:created_at] }.max }.reverse
  end

  def name_key(record)
    [record[:first_name], record[:last_name]].map do |part|
      ActiveSupport::Inflector.transliterate(part.to_s).downcase.squish
    end
  end

  def build_previous_person(records, here)
    # Spectators have no birthday or competitive gender, so prefer a
    # registration which can be copied to a competitor.
    source = records.find { |record| record[:birthday] } || records.first

    PreviousPerson.new(
      source.slice(:key, :first_name, :last_name, :birthday, :registrant_type, :subdomain).merge(
        other_subdomains: records.map { |record| record[:subdomain] }.uniq - [source[:subdomain]],
        registered_here: here.any? { |registrant| same_person?(registrant, source) }
      )
    )
  end

  def same_person?(one, other)
    return false unless name_key(one) == name_key(other)

    one[:birthday].nil? || other[:birthday].nil? || one[:birthday] == other[:birthday]
  end
end
