class Registrants::BuildController < ApplicationController
  include Wicked::Wizard
  before_action :authenticate_user!

  before_action :load_registrant_by_bib_number, except: %i[create create_from_previous]
  before_action :set_steps, except: [:drop_event]
  before_action :setup_wizard, except: [:drop_event]

  before_action :load_categories, only: %i[show update add_events] # rubocop:disable Rails/LexicallyScopedActionFilter
  layout "wizard"

  ALL_STEPS = %i[add_name add_events set_wheel_sizes add_volunteers add_contact_details lodging expenses set_organization_membership].freeze

  rescue_from Wicked::Wizard::InvalidStepError, with: :step_not_found

  def finish_wizard_path
    if @registrant.events_with_music_allowed.any? && policy(Song.new).create?
      registrant_songs_path(@registrant)
    else
      registrant_path(@registrant)
    end
  end

  # redirect to the first step, or back if no steps are allowed
  def index
    skip_authorization
    if steps.any?
      redirect_to registrant_build_path(@registrant, steps.first)
    else
      flash[:alert] = "Unable to Update any Registrant pages"
      redirect_back(fallback_location: root_path)
    end
  end

  def show
    authorize @registrant, "#{wizard_value(step)}?".to_sym

    case wizard_value(step)
    when :add_name # rubocop:disable Lint/EmptyWhen
    when :add_events
      skip_step unless @registrant.competitor?
    when :add_volunteers # rubocop:disable Lint/EmptyWhen
    when :lodging # rubocop:disable Lint/EmptyWhen
    end

    render_wizard
  end

  def update
    authorize @registrant, "#{wizard_value(step)}?".to_sym
    case wizard_value(step)
    when :add_name
      @registrant.status = "base_details" if @registrant.status == "blank"
    when :add_events
      @registrant.status = "events" if @registrant.status == "base_details"
    when :add_volunteers # rubocop:disable Lint/EmptyWhen
    when :add_contact_details
      @registrant.status = "contact_details" if ["events", "base_details"].include?(@registrant.status)
    end
    @registrant.status = 'active' if step == steps.last
    @registrant.skip_event_validations = !saving_events?

    @registrant.update(registrant_params) unless (wizard_value(step) == :lodging) || (wizard_value(step) == :expenses)
    render_wizard @registrant
  end

  def create_from_previous
    copier = RegistrantCopier.new(params[:previous_registrant], params[:registrant][:registrant_type])
    @registrant = copier.registrant
    @contact_detail = copier.contact_detail
    @organization_membership = copier.organization_membership

    @registrant.user = current_user
    authorize @registrant

    # If there's an organization_membership record, the USA checking will happen after
    # that is created.
    @registrant.skip_organization_membership_checking = true if @organization_membership

    @registrant.status = "base_details"
    if @registrant.save
      if @contact_detail
        @contact_detail.registrant = @registrant
        @contact_detail.save(validate: false) # the contact_detail may not be valid yet.
      end
      if @organization_membership
        @organization_membership.registrant = @registrant
        @organization_membership.save
      end
      session[:copy_from_previous_warnings] ||= []
      session[:copy_from_previous_warnings] << @registrant.id

      # drop into the **FIRST** step
      set_steps # reset steps to ensure we get the correct set of steps
      flash[:notice] = "Previous Registrant Copied Successfully, please review and continue"
      redirect_to wizard_path(steps.first, registrant_id: @registrant)
    else
      flash[:alert] = "Unable to create registrant: #{@registrant.errors.full_messages.join(', ')}"
      redirect_to new_registrant_path(registrant_type: @registrant.registrant_type, copy_from_previous: true)
    end
  end

  def create
    @registrant = Registrant.new(registrant_params)

    @registrant.user = current_user
    authorize @registrant

    @registrant.status = "base_details"
    if @registrant.save
      # drop into the second step
      set_steps # reset steps to ensure we get the correct set of steps
      redirect_to wizard_path(steps.second, registrant_id: @registrant)
    else
      flash[:alert] = "Unable to create registrant: #{@registrant.errors.full_messages.join(', ')}"
      redirect_to new_registrant_path(registrant_type: @registrant.registrant_type, copy_from_previous: false)
    end
  end

  # drop out of a single event.
  # useful only when artistic registration has closed, but event registration has not yet closed.
  # DELETE /registrants/:registrant_id/build/drop_event?event_id=:event_id
  def drop_event
    authorize @registrant, :add_events?
    event = Event.find(params[:event_id])
    @registrant.transaction do
      sign_up = @registrant.registrant_event_sign_ups.find_by(event: event)
      choices = @registrant.registrant_choices.includes(event_choice: :event).select { |ec| ec.event_choice.event == event }
      choices.map(&:destroy)
      sign_up.update_attribute(:signed_up, false)
    end
    flash[:notice] = "Successfully dropped #{event}"
    redirect_to registrant_build_path(@registrant.bib_number, :add_events)
  end

  private

  def saving_events?
    wizard_value(step) == :add_events ||
      registrant_params.keys.intersect?(%w[registrant_choices_attributes registrant_event_sign_ups_attributes registrant_best_times_attributes])
  end

  def step_not_found
    flash[:alert] = "Step not found"

    if steps.first
      redirect_to registrant_build_path(@registrant.bib_number, steps.first)
    else
      redirect_to registrant_path(@registrant.bib_number)
    end
  end

  def load_registrant_by_bib_number
    @registrant = Registrant.find_by!(bib_number: params[:registrant_id])
  end

  # Set the steps to those which are currently accessible to my user
  def set_steps
    if @registrant.nil?
      # when creating a registrant
      self.steps = ALL_STEPS
    else
      self.steps = ALL_STEPS.select { |step| policy(@registrant).send("#{step}?") }
    end
  end

  def registrant_type
    params[:registrant_type]
  end

  def load_categories
    if @registrant.competitor?
      @categories = Category.load_for_form
    end
  end

  def attributes
    [:first_name, :pronouns, :other_pronoun, :gender, :last_name, :middle_initial, :birthday, :registrant_type, :volunteer,
     :online_waiver_signature, :online_waiver_acceptance, :wheel_size_id, :rules_accepted,
     :medical_certificate, :medical_questionnaire_filled_out, :medical_questionnaire_attest_all_no,
     volunteer_opportunity_ids: [],
     registrant_choices_attributes: %i[event_choice_id value id],
     registrant_event_sign_ups_attributes: %i[event_category_id signed_up event_id id],
     registrant_best_times_attributes: %i[source_location formatted_value event_id id],
     organization_membership_attributes: %i[id manual_member_number],
     contact_detail_attributes: %i[id email
                                   birthplace italian_fiscal_code
                                   address city country_residence country_representing
                                   mobile phone state_code zip club club_contact
                                   emergency_name emergency_relationship emergency_attending emergency_primary_phone emergency_other_phone
                                   responsible_adult_name responsible_adult_phone]]
  end

  def registrant_params
    params.fetch(:registrant, {}).permit(attributes)
  end
end
