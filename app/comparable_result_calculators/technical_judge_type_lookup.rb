# Finds the "Technical" judge type used to break ties in artistic competitions.
# The lookup is memoized, because tie-breaks are computed for every competitor.
module TechnicalJudgeTypeLookup
  private

  def technical_judge_type(event_class)
    @technical_judge_types ||= {}
    return @technical_judge_types[event_class] if @technical_judge_types.key?(event_class)

    @technical_judge_types[event_class] = JudgeType.find_by(name: "Technical", event_class: event_class) # TODO: this should be properly identified
  end
end
