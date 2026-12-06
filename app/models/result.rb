# == Schema Information
#
# Table name: results
#
#  id             :integer          not null, primary key
#  competitor_id  :integer
#  result_type    :string
#  result_subtype :integer
#  place          :integer
#  status         :string
#  created_at     :datetime
#  updated_at     :datetime
#
# Indexes
#
#  index_results_on_competitor_id_and_result_type  (competitor_id,result_type) UNIQUE
#

class Result < ApplicationRecord
  include CachedSetModel
  include CachedModel

  def self.cache_set_field
    :competitor_id
  end

  belongs_to :competitor, inverse_of: :results

  validates :competitor, :place, :result_type, presence: true
  validates :competitor_id, uniqueness: { scope: [:result_type] }

  delegate :competition, to: :competitor

  def self.age_group
    where(result_type: "AgeGroup")
  end

  def self.overall
    where(result_type: "Overall")
  end

  # Filter Results to display only those which are marked as "Awarded" in the Database
  def self.awarded
    joins(competitor: [:competition]).merge(Competition.awarded)
  end

  def self.update_last_data_update_time(competition, datetime = Time.current)
    Rails.cache.write("/competition/#{competition.id}/last_data_update_time", datetime)
  end

  def self.update_last_calc_places_time(competition, datetime = Time.current)
    Rails.cache.write("/competition/#{competition.id}/last_calc_places_time", datetime)
  end

  def self.last_data_update_time(competition)
    Rails.cache.fetch("/competition/#{competition.id}/last_data_update_time")
  end

  def self.last_calc_places_time(competition)
    Rails.cache.fetch("/competition/#{competition.id}/last_calc_places_time")
  end

  def self.competition_calc_needed?(competition)
    ldut = last_data_update_time(competition)
    lcpt = last_calc_places_time(competition)
    lcpt.nil? || (ldut.present? && (ldut > lcpt))
  end

  def age_group_type?
    result_type == "AgeGroup"
  end

  def use_for_awards?
    if age_group_type?
      competition.has_age_group_entry_results?
    else
      # this comparison is used many many places, can we find a good name for it?
      competition.has_experts? || !competition.has_age_group_entry_results?
    end
  end

  # Methods for use in describing this result for awards

  def competitor_name(registrant)
    res = "#{registrant.first_name} #{registrant.last_name}"
    if competitor.active_members.size == 2
      partner = (competitor.registrants - [registrant]).first

      res += " & #{partner.first_name} #{partner.last_name}"
    end
    res
  end

  def competition_name
    competition.award_title_name
  end

  delegate :team_name, to: :competitor

  def category_name
    if competition.has_experts? && !age_group_type?
      if competitor.active_members.size > 1
        "Expert"
      else
        "Expert #{competitor.gender}"
      end
    else
      if competitor.competition.age_group_type.present?
        competitor.age_group_entry_description
      else
        competitor.competition.award_subtitle_name
      end
    end
  end

  def details
    competitor.result
  end

  # END OF awards-related methods

  def to_s
    return "DQ" if status == "DQ"

    if place.zero? || place.nil?
      "-"
    else
      place
    end
  end

  # Save the given places, in bulk.
  # `places` is an array of [competitor, new_place, result_type, result_subtype],
  # where new_place is an Integer or "DQ".
  # The competitors must have their `age_group_result` and `overall_result` associations loaded:
  # only the results which changed are written.
  def self.save_places!(places)
    now = Time.current
    rows = places.filter_map do |competitor, new_place, result_type, result_subtype|
      status = new_place == "DQ" ? "DQ" : nil
      new_place = 0 if new_place == "DQ"
      # Compare with the value that the database would store
      result_subtype = type_for_attribute(:result_subtype).cast(result_subtype)
      existing_result = result_type == "AgeGroup" ? competitor.age_group_result : competitor.overall_result
      next if existing_result && existing_result.place == new_place && existing_result.status == status && existing_result.result_subtype == result_subtype

      { competitor_id: competitor.id, result_type: result_type, place: new_place, status: status, result_subtype: result_subtype, created_at: now, updated_at: now }
    end
    # Should a result be given twice, keep the last one (as successive saves would have)
    rows = rows.index_by { |row| row.values_at(:competitor_id, :result_type) }.values
    return if rows.empty?

    # created_at is only set on insert: on conflict, only the other columns are updated
    upsert_all(rows, unique_by: %i[competitor_id result_type], update_only: %i[place status result_subtype updated_at], record_timestamps: false)

    # Bulk writes skip the callbacks: invalidate the caches as `after_save` would have
    timestamp = render_timestamp(now)
    Rails.cache.write_multi(rows.to_h { |row| [cache_set_key_base(row[:competitor_id]), timestamp] })
    touch
  end
end
