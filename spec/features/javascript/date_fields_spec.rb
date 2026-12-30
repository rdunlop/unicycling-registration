require 'spec_helper'

# The browser's own date and date-and-time fields, on each page which has one
describe 'The date fields', :js do
  let(:user) { FactoryBot.create(:super_admin_user) }
  # not the application's default zone, so that a value saved in the wrong zone shows
  let(:zone) { ActiveSupport::TimeZone['Pacific Time (US & Canada)'] }

  include_context 'basic event configuration'

  before do
    EventConfiguration.singleton.update!(time_zone: zone.name)
    login_as user
  end

  def open_page(path)
    visit path
    wait_for_page_scripts
  end

  # The value which the field holds, and checks the type of the field
  def date_value(id, type: 'date')
    find("input##{id}[type='#{type}']").value
  end

  def date_time_value(id)
    date_value(id, type: 'datetime-local')
  end

  describe "a competition's scheduled completion" do
    let(:competition) { FactoryBot.create(:competition, scheduled_completion_at: zone.local(2026, 12, 31, 23, 45)) }
    let(:field) { 'competition_scheduled_completion_at' }

    def save
      click_button 'Update Competition'
      expect(page).to have_text('Competition was successfully updated')
    end

    it 'shows the stored time and saves it unchanged' do
      open_page edit_competition_path(competition, locale: :en)
      expect(date_time_value(field)).to eq('2026-12-31T23:45')

      save

      expect(competition.reload.scheduled_completion_at).to eq(zone.local(2026, 12, 31, 23, 45))
    end

    it "saves a new time in the convention's time zone" do
      open_page edit_competition_path(competition, locale: :en)
      fill_in field, with: '2027-01-01T08:05'

      save

      expect(competition.reload.scheduled_completion_at).to eq(zone.local(2027, 1, 1, 8, 5))
    end

    it 'can be blank' do
      open_page edit_competition_path(competition, locale: :en)
      fill_in field, with: ''

      save

      expect(competition.reload.scheduled_completion_at).to be_nil
      open_page edit_competition_path(competition, locale: :en)
      expect(date_time_value(field)).to eq('')
    end
  end

  describe 'new feedback' do
    before do
      open_page new_admin_feedback_path(locale: :en)
      fill_in 'feedback_entered_email', with: 'someone@example.com'
      fill_in 'feedback_subject', with: 'Phone call'
      fill_in 'feedback_message', with: 'Called about lodging'
    end

    def save
      click_button 'Create Feedback'
      expect(page).to have_text('Feedback created successfully')
      Feedback.last
    end

    it "saves the times in the convention's time zone" do
      fill_in 'feedback_created_at', with: '2026-05-20T11:30'
      select 'resolved', from: 'feedback_status'
      fill_in 'feedback_resolved_at', with: '2026-05-21T00:15'
      select2 user.to_s, from: 'feedback_resolved_by_id'
      fill_in 'feedback_resolution', with: 'Answered'

      feedback = save

      expect(feedback.created_at).to eq(zone.local(2026, 5, 20, 11, 30))
      expect(feedback.resolved_at).to eq(zone.local(2026, 5, 21, 0, 15))
    end

    it 'can leave the times blank' do
      expect(date_time_value('feedback_created_at')).to eq('')
      expect(date_time_value('feedback_resolved_at')).to eq('')

      feedback = save

      expect(feedback.created_at).to be_within(1.minute).of(Time.current)
      expect(feedback.resolved_at).to be_nil
    end
  end

  describe 'the important dates' do
    let(:dates) do
      {
        artistic_closed_date: Date.new(2027, 5, 1),
        standard_skill_closed_date: Date.new(2027, 5, 2),
        music_submission_end_date: Date.new(2027, 5, 3),
        event_sign_up_closed_date: Date.new(2027, 5, 4),
        lodging_end_date: Date.new(2027, 5, 31),
        add_expenses_end_date: Date.new(2027, 6, 1),
        age_calculation_base_date: Date.new(2027, 6, 30),
        start_date: Date.new(2027, 7, 1)
      }
    end
    # these three are stored as times: the start of the day in the convention's zone
    let(:time_columns) { %i[lodging_end_date add_expenses_end_date] }

    def stored(name, date)
      time_columns.include?(name) ? zone.local(date.year, date.month, date.day) : date
    end

    def save
      click_button 'Save & Continue'
      expect(page).to have_text('successfully updated')
    end

    def open_important_dates
      open_page important_dates_event_configuration_path(locale: :en)
    end

    it 'saves new dates, shows them, and saves them unchanged' do
      open_important_dates
      dates.each { |name, date| fill_in "event_configuration_#{name}", with: date.iso8601 }

      2.times do
        save

        config = EventConfiguration.singleton.reload
        dates.each { |name, date| expect(config.public_send(name)).to eq(stored(name, date)), "#{name} is #{config.public_send(name)}" }

        open_important_dates
        dates.each { |name, date| expect(date_value("event_configuration_#{name}")).to eq(date.iso8601) }
      end
    end

    it 'can be blank' do
      EventConfiguration.singleton.update!(dates)
      open_important_dates
      optional = dates.keys - %i[start_date]
      optional.each { |name| fill_in "event_configuration_#{name}", with: '' }

      save

      config = EventConfiguration.singleton.reload
      optional.each { |name| expect(config.public_send(name)).to be_nil, "#{name} is #{config.public_send(name)}" }

      open_important_dates
      optional.each { |name| expect(date_value("event_configuration_#{name}")).to eq('') }
    end
  end

  describe 'the last day to add events, in the advanced settings' do
    let(:field) { 'event_configuration_add_event_end_date' }

    def open_settings
      open_page advanced_settings_event_configuration_path(locale: :en)
    end

    def save
      click_button 'Save & Continue'
      expect(page).to have_text('successfully updated')
      EventConfiguration.singleton.reload.add_event_end_date
    end

    it 'saves a new date, shows it, and saves it unchanged' do
      open_settings
      expect(date_value(field)).to eq('')
      fill_in field, with: '2027-05-20'

      expect(save).to eq(zone.local(2027, 5, 20))

      open_settings
      expect(date_value(field)).to eq('2027-05-20')
      expect(save).to eq(zone.local(2027, 5, 20))
    end

    it 'can be blank' do
      EventConfiguration.singleton.update!(add_event_end_date: zone.local(2027, 5, 20))
      open_settings
      fill_in field, with: ''

      expect(save).to be_nil
    end
  end

  describe "a registration cost's period" do
    let(:registration_cost) do
      FactoryBot.create(:registration_cost, :competitor, start_date: Date.new(2030, 1, 31), end_date: Date.new(2030, 2, 28))
    end

    before { open_page edit_registration_cost_path(registration_cost, locale: :en) }

    it 'shows the stored dates and saves them unchanged' do
      expect(date_value('registration_cost_start_date')).to eq('2030-01-31')
      expect(date_value('registration_cost_end_date')).to eq('2030-02-28')

      click_button 'Update Registration Cost'
      expect(page).to have_text('Registration cost was successfully updated')

      expect(registration_cost.reload).to have_attributes(start_date: Date.new(2030, 1, 31), end_date: Date.new(2030, 2, 28))
    end

    it 'asks for a date which is left blank' do
      fill_in 'registration_cost_end_date', with: ''

      click_button 'Update Registration Cost'

      expect(page).to have_text("can't be blank")
      expect(date_value('registration_cost_end_date')).to eq('')
      expect(registration_cost.reload.end_date).to eq(Date.new(2030, 2, 28))
    end
  end

  describe "a lodging room option's days" do
    let(:option) { FactoryBot.create(:lodging_room_option) }
    let!(:lodging_day) { FactoryBot.create(:lodging_day, lodging_room_option: option, date_offered: Date.new(2027, 1, 30)) }

    before { open_page edit_convention_setup_lodging_room_option_path(option, locale: :en) }

    def day_fields
      all("#lodging_days input[type='date']")
    end

    it 'gives each added row the next day, across a month end' do
      expect(day_fields.map(&:value)).to eq(['2027-01-30'])

      2.times { click_link 'add new room option' }

      expect(day_fields.map(&:value)).to eq(%w[2027-01-30 2027-01-31 2027-02-01])

      click_button 'Update Lodging room option'
      expect(page).to have_text('Lodging Room Option was successfully updated')
      expect(option.lodging_days.order(:date_offered).pluck(:date_offered))
        .to eq([Date.new(2027, 1, 30), Date.new(2027, 1, 31), Date.new(2027, 2, 1)])
    end

    it 'gives the next day across a year end and on a leap day' do
      { '2027-12-31' => '2028-01-01', '2028-02-28' => '2028-02-29' }.each do |day, next_day|
        day_fields.last.set(day)

        click_link 'add new room option'

        expect(day_fields.last.value).to eq(next_day)
      end
    end

    it 'leaves the added row blank after a blank row' do
      day_fields.first.set('')

      click_link 'add new room option'

      expect(day_fields.map(&:value)).to eq(['', ''])
    end
  end

  describe "a registrant's lodging" do
    let(:registrant) { FactoryBot.create(:competitor, user: user) }
    let(:option) { FactoryBot.create(:lodging_room_option) }

    before do
      EventConfiguration.singleton.update!(lodging_end_date: zone.now + 1.month)
      [Date.new(2027, 1, 30), Date.new(2027, 1, 31)].each do |date|
        FactoryBot.create(:lodging_day, lodging_room_option: option, date_offered: date)
      end
      open_page registrant_build_path(registrant, :lodging, locale: :en)
    end

    def range_of(id)
      find("input##{id}[type='date']").then { |field| [field['min'], field['max']] }
    end

    def add_lodging
      select option.name, from: 'lodging_form_lodging_room_option_id'
      click_button 'Add Lodging'
    end

    it 'limits both fields to the first day and the day after the last' do
      expect(range_of('lodging_form_check_in_day')).to eq(%w[2027-01-30 2027-02-01])
      expect(range_of('lodging_form_check_out_day')).to eq(%w[2027-01-30 2027-02-01])
    end

    it 'books the chosen days' do
      fill_in 'lodging_form_check_in_day', with: '2027-01-30'
      fill_in 'lodging_form_check_out_day', with: '2027-02-01'

      add_lodging

      expect(page).to have_text('Lodging Added')
      expect(LodgingPackage.last.lodging_package_days.map { |day| day.lodging_day.date_offered })
        .to contain_exactly(Date.new(2027, 1, 30), Date.new(2027, 1, 31))
    end

    it 'asks for days which are left blank' do
      add_lodging

      expect(page).to have_text("Check in day can't be blank")
      expect(LodgingPackage.count).to eq(0)
    end
  end
end
