# Somebody the user has registered at one or more earlier conventions
class PreviousPerson
  include ActiveModel::Model

  # key: identifies the registration to copy from (see RegistrantCopier.build_key)
  attr_accessor :key, :first_name, :last_name, :birthday, :registrant_type, :subdomain, :other_subdomains, :registered_here

  def name
    "#{first_name} #{last_name}"
  end

  def registered_here?
    registered_here
  end
end
