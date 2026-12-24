# Deleting a registrant only marks it as deleted, so that it can be undeleted.
module SoftDeletion
  extend ActiveSupport::Concern

  included do
    validate :no_payments_when_deleted
  end

  # Only the rules about deleting are checked, so that an incomplete
  # or otherwise invalid registrant can still be deleted.
  def soft_delete
    self.deleted = true
    errors.clear
    no_payments_when_deleted
    return false if errors.any?

    save(validate: false)
  end

  private

  def no_payments_when_deleted
    if paid_details.count.positive? && deleted?
      errors.add(:base, "Cannot delete a registration which has completed payments (refund them before deleting the registrant)")
    end
  end
end
