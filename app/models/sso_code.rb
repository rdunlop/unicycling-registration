# == Schema Information
#
# Table name: public.sso_codes
#
#  id           :bigint           not null, primary key
#  user_id      :integer          not null
#  tenant_id    :integer          not null
#  code_digest  :string           not null
#  state        :string           not null
#  return_path  :text             not null
#  locale       :string           not null
#  expires_at   :datetime         not null
#  used_at      :datetime
#  created_at   :datetime         not null
#  updated_at   :datetime         not null
#  sso_login_id :bigint
#
# Indexes
#
#  index_sso_codes_on_code_digest  (code_digest) UNIQUE
#  index_sso_codes_on_expires_at   (expires_at)
#  index_sso_codes_on_sso_login_id (sso_login_id)
#  index_sso_codes_on_user_id      (user_id)
#

# The single-use code which carries a sign-in from the login host to a convention.
# Only its digest is stored.
class SsoCode < ApplicationRecord
  LIFETIME = 60.seconds
  KEEP_FOR = 1.day

  belongs_to :user
  belongs_to :sso_login, optional: true

  validates :tenant_id, :code_digest, :state, :return_path, :locale, :expires_at, presence: true

  # Returns the raw code, which only the redirect to the convention may carry
  def self.issue!(user:, sso_request:, locale:, sso_login:)
    where(expires_at: ...KEEP_FOR.ago).delete_all

    code = SecureRandom.urlsafe_base64(32)
    create!(
      user: user,
      sso_login: sso_login,
      tenant_id: sso_request.tenant.id,
      code_digest: digest(code),
      state: sso_request.state,
      return_path: sso_request.return_path,
      locale: locale.to_s,
      expires_at: LIFETIME.from_now
    )
    code
  end

  # Uses up the code and returns its record, or returns why it was refused.
  # The row stays locked until it is marked, so it can only be used once.
  def self.redeem(code:, tenant:, state:, session_state:)
    transaction do
      record = lock.find_by(code_digest: digest(code))
      next :unknown_code unless record

      refusal = record.refusal(tenant: tenant, state: state, session_state: session_state)
      next refusal if refusal

      record.update!(used_at: Time.current)
      record
    end
  end

  def self.digest(code)
    Digest::SHA256.hexdigest(code.to_s)
  end

  def refusal(tenant:, state:, session_state:)
    return :used if used_at
    return :expired if expires_at <= Time.current
    # Signed out since the code was made
    return :signed_out if sso_login.nil? || sso_login.ended?
    return :other_convention if tenant_id != tenant.id
    return :missing_state if state.blank? || session_state.blank?

    :wrong_state unless same?(state, self.state) && same?(state, session_state)
  end

  private

  def same?(one, other)
    ActiveSupport::SecurityUtils.secure_compare(one.to_s, other.to_s)
  end
end
