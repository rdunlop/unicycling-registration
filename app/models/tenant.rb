# == Schema Information
#
# Table name: public.tenants
#
#  id                 :integer          not null, primary key
#  subdomain          :string
#  description        :string
#  created_at         :datetime
#  updated_at         :datetime
#  admin_upgrade_code :string
#
# Indexes
#
#  index_tenants_on_subdomain  (subdomain)
#

class Tenant < ApplicationRecord
  validates :subdomain, :description, :admin_upgrade_code, presence: true
  validates :subdomain, uniqueness: true
  validate :subdomain_has_no_spaces
  # Only checked when the subdomain changes, so that existing tenants still save
  validate :subdomain_is_not_reserved, if: :will_save_change_to_subdomain?
  before_validation :trim_subdomain
  before_validation :lowercase_subdomain

  has_many :tenant_aliases, dependent: :destroy, inverse_of: :tenant
  has_one :convention_series_member, dependent: :destroy, inverse_of: :tenant

  accepts_nested_attributes_for :tenant_aliases, allow_destroy: true

  def self.find_tenant_by_hostname(hostname)
    return nil if hostname.blank?

    TenantAlias.find_by(website_alias: hostname).try(:tenant) || by_first_subdomain(hostname)
  end

  # Hosts which mean something else, so no convention may use them
  def self.reserved_subdomains
    ["www", Rails.configuration.auth_subdomain, Rails.configuration.translations_subdomain].compact_blank.map(&:downcase)
  end

  # The conventions which the user has joined, and which still exist, oldest first
  def self.joined_by(user)
    where(subdomain: user.user_conventions.map(&:subdomain)).order(:id)
  end

  def to_s
    description
  end

  def base_url
    raw_url = tenant_aliases.primary.first.try(:to_s) || permanent_url
    if Rails.configuration.force_ssl
      "https://#{raw_url}"
    else
      "http://#{raw_url}"
    end
  end

  def permanent_url
    "#{subdomain}.#{Rails.configuration.domain}"
  end

  def self.by_first_subdomain(hostname)
    return nil if hostname.blank?

    find_by(subdomain: hostname.split('.')[0])
  end

  private

  def trim_subdomain
    self.subdomain = subdomain&.strip
  end

  def lowercase_subdomain
    self.subdomain = subdomain&.downcase
  end

  def subdomain_has_no_spaces
    if subdomain.present? && subdomain.include?(" ")
      errors.add(:subdomain, "Subdomain cannot have spaces")
    end
  end

  def subdomain_is_not_reserved
    errors.add(:subdomain, :exclusion) if self.class.reserved_subdomains.include?(subdomain)
  end
end
