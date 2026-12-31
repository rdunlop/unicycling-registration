# == Schema Information
#
# Table name: public.user_conventions
#
#  id                        :integer          not null, primary key
#  user_id                   :integer          not null
#  legacy_user_id            :integer
#  subdomain                 :string           not null
#  legacy_encrypted_password :string(255)
#  created_at                :datetime         not null
#  updated_at                :datetime         not null
#

class UserConvention < ApplicationRecord
  # Roles which mean that the user judges or volunteers at a convention
  VOLUNTEER_ROLES = %i[director data_entry_volunteer race_official data_recording_volunteer track_data_importer].freeze

  validates :user, presence: true
  validates :subdomain, presence: true, uniqueness: { scope: :user_id }

  belongs_to :user

  # The reasons why the user can't leave this convention. Empty when they can.
  def leave_blockers
    Apartment::Tenant.switch(subdomain) do
      {
        # including deleted registrants
        registrants: Registrant.where(user_id: user_id).exists?,
        payments: Payment.where(user_id: user_id).exists?,
        refunds: Refund.where(user_id: user_id).exists?,
        registrant_access: AdditionalRegistrantAccess.where(user_id: user_id).exists?,
        judge_or_volunteer: judge_or_volunteer?
      }.select { |_reason, blocked| blocked }.keys
    end
  end

  private

  def judge_or_volunteer?
    Judge.where(user_id: user_id).exists? || user.roles.where(name: VOLUNTEER_ROLES).exists?
  end
end
