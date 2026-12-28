# Copies several people from previous conventions at once
class Registrants::CopiesController < ApplicationController
  include RegistrationHelper

  before_action :authenticate_user!
  before_action :authorize_logged_in
  before_action :set_registrants_breadcrumb

  # POST /registrant_copies
  def create
    selected = selected_people
    if selected.empty?
      flash[:alert] = t("registrants.copies.errors.nobody_selected")
      redirect_to new_registrant_path(registrant_type: params[:registrant_type], copy_from_previous: true)
      return
    end

    session[:registrant_copy_results] = copy_people(selected)
    redirect_to registrant_copies_path
  end

  # GET /registrant_copies
  # The summary of what was just copied
  def show
    results = session.delete(:registrant_copy_results)
    return redirect_to(user_registrants_path(current_user)) unless results

    registrants = current_user.registrants.not_deleted.includes(:contact_detail).where(id: results["copied"].map(&:first)).index_by(&:id)
    @copied = results["copied"].filter_map { |id, warnings| [registrants[id], warnings] if registrants[id] }
    @failed = results["failed"]
  end

  private

  def authorize_logged_in
    authorize current_user, :logged_in?
  end

  def set_registrants_breadcrumb
    add_breadcrumb t("my_registrants", scope: "breadcrumbs"), user_registrants_path(current_user)
  end

  # [key, registrant_type] of each checked person
  def selected_people
    people = params.permit(people: %i[key selected registrant_type]).to_h.fetch(:people, {})

    people.values.select { |person| person[:selected] == "1" }
                 .map { |person| [person[:key], person[:registrant_type]] }
                 .uniq(&:first)
  end

  # Stored in the session, so only holds ids, names and short messages
  def copy_people(selected)
    allowed = previous_registrants_for(current_user).index_by(&:key)
    results = { "copied" => [], "failed" => [] }

    selected.each do |key, registrant_type|
      person = allowed[key]
      # Never look up anybody who was not offered to this user
      next results["failed"] << [nil, t("registrants.copies.errors.not_yours")] unless person

      copy_person(person, registrant_type, results)
    end

    session[:copy_from_previous_warnings] = Array(session[:copy_from_previous_warnings]) | results["copied"].map(&:first)

    results
  end

  def copy_person(person, registrant_type, results)
    unless RegistrantType::TYPES.include?(registrant_type)
      return results["failed"] << [person.name, t("registrants.copies.errors.no_type")]
    end

    copy = PreviousRegistrantCopy.new(person.key, registrant_type, current_user)

    if copy.perform { |registrant| policy(registrant).create? }
      warnings = copy.warnings
      warnings += ["already_registered"] if person.registered_here?
      results["copied"] << [copy.registrant.id, warnings]
    else
      results["failed"] << [person.name, copy.error.truncate(200)]
    end
  end
end
