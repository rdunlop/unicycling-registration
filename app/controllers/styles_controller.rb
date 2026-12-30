# A page which shows every style and interaction in the app.
# None of these actions saves or changes any data.
class StylesController < ApplicationController
  before_action :authenticate_user!
  before_action :skip_authorization

  def index; end

  # A select box which opens itself on page load, so it can't live on the index page
  def auto_focus; end

  # The contents of the pop-up window examples
  def popup
    render layout: false
  end

  # Receives whatever the examples send, and answers without doing anything
  def demo
    if params[:fail_save]
      render plain: "This is an example of a failed save.", status: :unprocessable_content
    elsif request.format.js?
      render :demo
    elsif request.xhr?
      head :ok
    else
      redirect_back fallback_location: styles_path, notice: "Example only: nothing was saved.", status: :see_other
    end
  end
end
