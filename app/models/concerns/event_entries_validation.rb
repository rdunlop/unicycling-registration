# Validation of the events a registrant has entered: event choices, category
# combinations, and best times.
module EventEntriesValidation
  extend ActiveSupport::Concern

  included do
    # Set when saving a part of the registration which has no event fields, so
    # that an event choice which was added later does not block that save.
    attr_accessor :skip_event_validations

    validate :choices_combination_valid, if: :validate_events?
    validate :categories_combination_valid, if: :validate_events?
    validates_associated :registrant_best_times, if: :validate_events?
    before_save :mark_incomplete_if_events_invalid, if: -> { skip_event_validations && validated? }
  end

  private

  def validate_events?
    past_step_2? && !skip_event_validations
  end

  # A registration can't be complete while its events are invalid.
  def mark_incomplete_if_events_invalid
    choices_combination_valid
    categories_combination_valid
    self.status = "contact_details" if errors.any? || !registrant_best_times.all?(&:valid?)
    errors.clear
  end

  def choices_combination_valid
    ChoicesValidator.new(self).validate
  end

  def categories_combination_valid
    CategoriesValidator.new(self).validate
  end
end
