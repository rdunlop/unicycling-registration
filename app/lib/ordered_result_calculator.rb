class OrderedResultCalculator
  attr_reader :competition, :competitors, :lower_is_better

  def initialize(competition, lower_is_better = true)
    @competition = competition

    # TODO: Push this up into the caller, so that we pass in "competitors", and then "include" more'
    calculator = competition.scoring_calculator
    @competitors = calculator.eager_load_results_relations(@competition.competitors)

    @competitors = @competitors.includes(
      # Always need these relations loaded
      :age_group_entry,
      :age_group_result,
      :overall_result,
      members: [registrant: [:competition_wheel_sizes]]
    )
    # Every competitor shares this competition (inverse_of), so load the age group entries once
    # (used to determine each competitor's gender)
    competition.age_group_type&.age_group_entries&.load
    # eager-load other relations, depending on the calculator's needs
    @lower_is_better = lower_is_better
  end

  def get_place_calculator(age_group_desc)
    @place_calculators ||= {}
    @place_calculators[age_group_desc] ||= PlaceCalculator.new
  end

  def update_age_group_results_for(age_group)
    age_group_competitors = competitors.select { |c| age_group.includes_age_group_entry?(c.age_group_entry) }
    with_results_saved { update_age_group_entry_results_with(age_group_competitors) }
  end

  def update_age_group_results
    with_results_saved { update_age_group_entry_results_with(competitors) }
  end

  def update_overall_results
    with_results_saved do
      competitors_in_sorted_order_with_ineligible = CompetitorOrderer.new(competitors, lower_is_better, use_with_ineligible_score: true).sort

      if competition.score_ineligible_competitors?
        competitors_in_sorted_order_with_ineligible.each do |competitor|
          gender_place_calc = get_place_calculator("Overall: #{competitor.gender}") # differentiate between Overall and an age group named "Male"
          new_place = gender_place_calc.place_next(competitor.comparable_score_with_ineligible, tie_break_points: competitor.comparable_tie_break_score, dq: competitor.disqualified?)
          record_place(competitor, new_place, "Overall")
        end
      else
        # score the ineligibles..for fake-y
        competitors_in_sorted_order_with_ineligible.each do |competitor|
          gender_place_calc = get_place_calculator("Overall Ineligible: #{competitor.gender}") # differentiate between Overall and an age group named "Male"
          new_place = gender_place_calc.place_next(competitor.comparable_score_with_ineligible, tie_break_points: competitor.comparable_tie_break_score, dq: competitor.disqualified?, ineligible: competitor.ineligible?)
          record_place(competitor, new_place, "Overall") if competitor.ineligible?
        end

        # score the eligibles
        competitors_in_sorted_order = CompetitorOrderer.new(competitors, lower_is_better, use_with_ineligible_score: false).sort
        competitors_in_sorted_order = competitors_in_sorted_order.reject(&:ineligible?)
        competitors_in_sorted_order.each do |competitor|
          gender_place_calc = get_place_calculator("Overall Eligible: #{competitor.gender}") # differentiate between Overall and an age group named "Male"
          new_place = gender_place_calc.place_next(competitor.comparable_score, tie_break_points: competitor.comparable_tie_break_score, dq: competitor.disqualified?)
          record_place(competitor, new_place, "Overall")
        end
      end
    end
  end

  private

  def update_age_group_entry_results_with(selected_competitors)
    competitors_in_sorted_order_with_ineligible = CompetitorOrderer.new(selected_competitors, lower_is_better, use_with_ineligible_score: true).sort

    if competition.score_ineligible_competitors?
      competitors_in_sorted_order_with_ineligible.each do |competitor|
        gender_place_calc = get_place_calculator("AgeGroup: #{competitor.age_group_entry_description}")
        new_place = gender_place_calc.place_next(competitor.comparable_score_with_ineligible, tie_break_points: competitor.comparable_tie_break_score, dq: competitor.disqualified?)
        record_place(competitor, new_place, "AgeGroup", competitor.age_group_entry_description)
      end
    else
      # score the ineligibles..for fake-y
      competitors_in_sorted_order_with_ineligible.each do |competitor|
        gender_place_calc = get_place_calculator("AgeGroup Ineligible: #{competitor.age_group_entry_description}")
        new_place = gender_place_calc.place_next(competitor.comparable_score_with_ineligible, tie_break_points: competitor.comparable_tie_break_score, dq: competitor.disqualified?, ineligible: competitor.ineligible?)
        record_place(competitor, new_place, "AgeGroup", competitor.age_group_entry_description) if competitor.ineligible?
      end

      # score the eligibles
      competitors_in_sorted_order = CompetitorOrderer.new(selected_competitors, lower_is_better, use_with_ineligible_score: false).sort
      competitors_in_sorted_order = competitors_in_sorted_order.reject(&:ineligible?)
      competitors_in_sorted_order.each do |competitor|
        gender_place_calc = get_place_calculator("AgeGroup Eligible: #{competitor.age_group_entry_description}")
        new_place = gender_place_calc.place_next(competitor.comparable_score, tie_break_points: competitor.comparable_tie_break_score, dq: competitor.disqualified?)
        record_place(competitor, new_place, "AgeGroup", competitor.age_group_entry_description)
      end
    end
  end

  # Collect the places computed in the block, and save them all at once
  def with_results_saved
    @places = []
    yield
    Result.save_places!(@places)
  ensure
    @places = nil
  end

  def record_place(competitor, new_place, result_type, result_subtype = nil)
    @places << [competitor, new_place, result_type, result_subtype]
  end
end
