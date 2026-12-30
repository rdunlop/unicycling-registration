# == Schema Information
#
# Table name: public.sso_logins
#
#  id           :bigint           not null, primary key
#  user_id      :integer          not null
#  token_digest :string           not null
#  created_at   :datetime         not null
#  ended_at     :datetime
#
# Indexes
#
#  index_sso_logins_on_created_at    (created_at)
#  index_sso_logins_on_token_digest  (token_digest) UNIQUE
#  index_sso_logins_on_user_id       (user_id)
#

# One sign-in on the login host. Every convention which it opens shares it,
# so that signing out ends them all, and leaves other browsers signed in.
class SsoLogin < ApplicationRecord
  KEEP_FOR = 3.months

  belongs_to :user

  validates :token_digest, presence: true

  def self.start!(user)
    where(created_at: ...KEEP_FOR.ago).delete_all

    create!(user: user, token_digest: Digest::SHA256.hexdigest(SecureRandom.urlsafe_base64(32)))
  end

  # A login which has been cleaned up counts as ended
  def self.live?(token_digest)
    exists?(token_digest: token_digest, ended_at: nil)
  end

  def self.end!(token_digest)
    where(token_digest: token_digest, ended_at: nil).update_all(ended_at: Time.current)
  end

  def ended?
    ended_at.present?
  end
end
