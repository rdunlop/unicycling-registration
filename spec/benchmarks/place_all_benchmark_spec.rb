require 'spec_helper'

# Benchmark of Competition#place_all on a realistic, large competition.
#
# Excluded from the default test run. Run it with:
#   BENCHMARK=1 bundle exec rspec spec/benchmarks/place_all_benchmark_spec.rb
#
# Set BENCHMARK_SNAPSHOT=/path/to/file.json to dump the computed places,
# so that two implementations can be compared for identical output.
describe "Competition#place_all benchmark", :benchmark do
  num_competitors = Integer(ENV.fetch("BENCHMARK_COMPETITORS", 1_000))
  female_ratio = 0.3
  age_ranges = [[0, 12], [13, 15], [16, 18], [19, 29], [30, 39], [40, 100]].freeze # 6 per gender => 12 categories

  def measure
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    yield
    Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
  end

  def count_queries(&block)
    queries = Hash.new(0)
    counter = lambda do |_name, _start, _finish, _id, payload|
      next if %w[SCHEMA TRANSACTION].include?(payload[:name]) || payload[:sql].start_with?("SAVEPOINT", "RELEASE")

      queries[payload[:sql].gsub(/\$\d+|\b\d+\b|'[^']*'/, "?").squish.truncate(150)] += 1
    end
    elapsed = nil
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
      elapsed = measure(&block)
    end
    # Set BENCHMARK_QUERIES=1 to see the most frequent queries
    if ENV["BENCHMARK_QUERIES"]
      queries.sort_by { |_sql, n| -n }.first(8).each { |sql, n| puts "  #{n.to_s.rjust(6)} x #{sql}" }
    end
    [elapsed, queries.values.sum]
  end

  def snapshot(competitors)
    index_by_id = competitors.each_with_index.to_h { |c, i| [c.id, i] }
    rows = Result.where(competitor_id: index_by_id.keys).map do |r|
      [index_by_id[r.competitor_id], r.result_type, r.result_subtype, r.place, r.status]
    end
    rows.sort_by { |row| row.map(&:to_s) }
  end

  def create_age_group_entries(age_ranges)
    age_group_type = FactoryBot.create(:age_group_type)
    %w[Female Male].each do |gender|
      age_ranges.each do |start_age, end_age|
        FactoryBot.create(:age_group_entry, age_group_type: age_group_type, gender: gender, start_age: start_age, end_age: end_age,
                                            short_description: "#{gender} #{start_age}-#{end_age}")
      end
    end
    age_group_type
  end

  def create_competitor(index, competition, user, rng, age_ranges, female_ratio)
    start_age, end_age = age_ranges[rng.rand(age_ranges.size)]
    registrant = FactoryBot.create(:registrant, :minor,
                                   gender: rng.rand < female_ratio ? "Female" : "Male",
                                   birthday: rng.rand(start_age..[end_age, 70].min).years.ago - 1.month,
                                   ineligible: (index % 50).zero?) # 2% ineligible
    competitor = Competitor.create!(competition: competition)
    FactoryBot.create(:member, competitor: competitor, registrant: registrant) # assigns the age group entry

    # ~2% without results, otherwise times between 1:00.000 and 1:30.000 at 1/100s (so that there are ties)
    unless (index % 47).zero?
      FactoryBot.create(:time_result, competitor: competitor, entered_by: user, minutes: 1,
                                      seconds: rng.rand(30), thousands: rng.rand(100) * 10,
                                      status: (index % 97).zero? ? "DQ" : "active")
    end
    competitor
  end

  it "ranks #{num_competitors} competitors" do
    rng = Random.new(42)
    FactoryBot.create(:event_configuration)
    age_group_type = create_age_group_entries(age_ranges)
    competition = FactoryBot.create(:timed_competition, age_group_type: age_group_type)
    user = FactoryBot.create(:user)

    setup_time = measure do
      @competitors = Array.new(num_competitors) { |i| create_competitor(i, competition, user, rng, age_ranges, female_ratio) }
    end
    puts "\nSetup of #{num_competitors} competitors: #{setup_time.round(1)}s"
    puts "Competitors per age group: #{competition.competitors.reload.includes(:age_group_entry).group_by(&:age_group_entry_description).transform_values(&:size).sort.to_h}"

    competition.reload
    Rails.cache.clear
    elapsed, queries = count_queries { competition.place_all }
    puts "place_all (cold cache, no existing results): #{elapsed.round(2)}s, #{queries} queries"

    competition.reload
    Rails.cache.clear
    elapsed, queries = count_queries { competition.place_all }
    puts "place_all (cold cache, unchanged results):   #{elapsed.round(2)}s, #{queries} queries"

    competition.reload
    elapsed, queries = count_queries { competition.place_all }
    puts "place_all (warm cache, unchanged results):   #{elapsed.round(2)}s, #{queries} queries"

    entry = age_group_type.age_group_entries.find_by!(gender: "Male", start_age: 19)
    competition.reload
    Rails.cache.clear
    elapsed, queries = count_queries { competition.place_age_group(competition.age_group_for(entry)) }
    puts "place_age_group (cold cache):                #{elapsed.round(2)}s, #{queries} queries"

    results = snapshot(@competitors)
    expect(results.size).to eq(2 * num_competitors)
    if ENV["BENCHMARK_SNAPSHOT"].present?
      File.write(ENV["BENCHMARK_SNAPSHOT"], JSON.pretty_generate(results.map { |row| row.join(",") }))
    end
  end
end
