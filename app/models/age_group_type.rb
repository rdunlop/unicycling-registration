# == Schema Information
#
# Table name: age_group_types
#
#  id          :integer          not null, primary key
#  name        :string
#  description :string
#  created_at  :datetime
#  updated_at  :datetime
#
# Indexes
#
#  index_age_group_types_on_name  (name) UNIQUE
#

class AgeGroupType < ApplicationRecord
  validates :name, presence: true, uniqueness: true

  has_many :age_group_entries, -> { order "age_group_entries.position" }, dependent: :destroy, inverse_of: :age_group_type
  has_many :competitions, dependent: :restrict_with_error

  accepts_nested_attributes_for :age_group_entries, allow_destroy: true
  validates_uniqueness :age_group_entries, attribute_name: :short_description
  validate :entries_unchanged_while_combined

  after_commit :update_competitor_age_group_entries, on: %i[create update]
  after_touch :update_competitor_age_group_entries

  default_scope { order(:name) }

  # Touch all age groups so that it triggers updates
  # to all competitors age group entries
  def self.update_all
    Apartment.tenant_names.each do |tenant|
      Apartment::Tenant.switch(tenant) do
        AgeGroupType.all.find_each do |age_group_type|
          age_group_type.touch
        end
      end
    end
  end

  # The combinations, of any competition, of the entries of this age group type
  def age_group_combinations
    AgeGroupCombination.where(
      id: AgeGroupCombinationEntry.joins(:age_group_entry).where(age_group_entries: { age_group_type_id: id }).select(:age_group_combination_id)
    )
  end

  # Combinations rely on the entries, which therefore cannot be modified
  def combined?
    persisted? && age_group_combinations.exists?
  end

  def combined_error
    combinations = age_group_combinations.includes(:competition, :age_group_entries).map do |combination|
      I18n.t("activerecord.errors.models.age_group_type.combination", competition: combination.competition.to_s, combination: combination.to_s)
    end

    I18n.t("activerecord.errors.models.age_group_type.combined", age_group_type: to_s, combinations: combinations.to_sentence)
  end

  def mixed_gender_age_groups?
    if age_group_entries.loaded?
      age_group_entries.any? { |entry| entry.gender == "Mixed" }
    else
      age_group_entries.exists?(gender: "Mixed")
    end
  end

  def age_group_entries_by_age_gender
    age_group_entries.reorder(:gender, :start_age)
  end

  # Return the age group entry that meets the given age requirements
  def age_group_entry_for(age, gender, default_wheel_size_id = nil)
    entries = age_group_entries.where("(start_age <= :age AND :age <= end_age) AND " \
                                      "(gender = 'Mixed' OR gender = :gender) AND " \
                                      "(wheel_size_id IS NULL or wheel_size_id = :wheel_size_id)",
                                      age: age, gender: gender, wheel_size_id: default_wheel_size_id)
    entries.first
  end

  def as_json(_options = {})
    options = {
      except: %i[id updated_at created_at],
      methods: [:age_group_entries]
    }
    super(options)
  end

  def to_s
    name
  end

  private

  # Validated here (rather than only in AgeGroupEntry callbacks),
  # so that the age group type form displays a single error instead of failing to save
  def entries_unchanged_while_combined
    return unless age_group_entries.any? { |entry| entry.marked_for_destruction? || entry.locked_changes? }
    return unless combined?

    errors.add(:base, combined_error)
  end

  def update_competitor_age_group_entries
    competitions.includes(:competitors).find_each do |competition|
      competition.competitors.each do |competitor|
        competitor.update_age_group_entry
      end
    end
  end
end
