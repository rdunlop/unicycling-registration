# Devise saves the URL of a page that needs sign-in in the session, to return the
# visitor there afterwards. The session is a cookie, which holds 4 KB, so a very
# long URL (bots send them) raises CookieOverflow. Don't save those: the visitor
# lands on the normal page after signing in.
module LimitReturnToSize
  MAX_BYTESIZE = 2048

  protected

  def store_location!
    super if attempted_path.to_s.bytesize <= MAX_BYTESIZE
  end
end

ActiveSupport.on_load(:devise_failure_app) { prepend LimitReturnToSize }
