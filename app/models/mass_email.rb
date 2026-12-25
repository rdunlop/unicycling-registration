# == Schema Information
#
# Table name: mass_emails
#
#  id                          :integer          not null, primary key
#  sent_by_id                  :integer          not null
#  sent_at                     :datetime
#  subject                     :string
#  body                        :text
#  email_addresses             :text             is an Array
#  email_addresses_description :string
#  created_at                  :datetime         not null
#  updated_at                  :datetime         not null
#  additional_reply_to_emails  :string
#
# Indexes
#
#  index_mass_emails_on_email_addresses  (email_addresses) USING gin
#

class MassEmail < ApplicationRecord
  belongs_to :sent_by, class_name: "User"
  has_rich_text :body

  attr_accessor :include_my_email

  validates :sent_by, presence: true
  validates :subject, :body, presence: true

  # SES limits how many recipients can be sent to per second, so the jobs
  # are scheduled to stay under mass_email_recipients_per_second.
  def send_emails
    if Rails.configuration.individual_email_sending
      # send emails individually
      addresses.each_with_index do |address, index|
        opt_out_code = MailOptOut.create_if_not_present(address).opt_out_code
        Notifications.send_mass_email(subject, body, [address], opt_out_code, reply_to_addresses).deliver_later(wait: send_delay(index))
      end
    else
      # Send emails in groups of 40
      addresses.each_slice(40).with_index do |group, index|
        Notifications.send_mass_email(subject, body, group, nil, reply_to_addresses).deliver_later(wait: send_delay(index * 40))
      end
    end
  end

  def include_my_email?
    ActiveModel::Type::Boolean.new.cast(include_my_email)
  end

  def reply_to_emails_to_store(current_user)
    addresses = parsed_additional_reply_to_emails
    addresses << current_user.email if include_my_email?
    addresses.uniq.join(", ")
  end

  def reply_to_addresses
    ([EventConfiguration.singleton.contact_email] + parsed_additional_reply_to_emails).uniq
  end

  private

  # How long to wait before sending, given how many recipients are ahead in line
  def send_delay(recipients_before)
    (recipients_before / Rails.configuration.mass_email_recipients_per_second).seconds
  end

  def addresses
    ([sent_by.email] + email_addresses).uniq
  end

  def parsed_additional_reply_to_emails
    additional_reply_to_emails.to_s.split(",").map(&:strip).reject(&:blank?)
  end
end
