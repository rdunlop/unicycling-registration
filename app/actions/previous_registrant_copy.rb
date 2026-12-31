# Copies one person from a previous convention into this one
class PreviousRegistrantCopy
  attr_reader :registrant, :warnings, :error

  def initialize(source_key, registrant_type, user)
    @copier = RegistrantCopier.new(source_key, registrant_type)
    @user = user
    @warnings = []
  end

  # The block is asked whether the new registrant is allowed to be created
  def perform
    @registrant = @copier.registrant
    @registrant.user = @user

    return fail_with(I18n.t("registrants.copies.errors.not_open")) unless yield(@registrant)

    save
  rescue StandardError => e
    Rollbar.error(e)
    fail_with(I18n.t("registrants.copies.errors.unexpected"))
  end

  private

  def save
    contact_detail = @copier.contact_detail
    organization_membership = @copier.organization_membership

    # If there's an organization_membership record, the USA checking will happen after
    # that is created.
    @registrant.skip_organization_membership_checking = true if organization_membership
    @registrant.status = "base_details"

    Registrant.transaction(requires_new: true) do
      return fail_with(@registrant.errors.full_messages.to_sentence) unless @registrant.save

      save_contact_detail(contact_detail)
      save_organization_membership(organization_membership)
    end

    true
  end

  def save_contact_detail(contact_detail)
    return unless contact_detail

    contact_detail.registrant = @registrant
    contact_detail.save(validate: false) # the contact_detail may not be valid yet.
  end

  def save_organization_membership(organization_membership)
    if organization_membership
      organization_membership.registrant = @registrant
      warnings << "membership_number" unless organization_membership.save
    elsif @copier.membership_number_left_behind?
      warnings << "membership_number"
    end
  end

  def fail_with(message)
    @error = message
    false
  end
end
