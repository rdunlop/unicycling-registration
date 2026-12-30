# Signing out ends a login on every host of the same browser. See Sso::LoginSession
Warden::Manager.after_set_user do |user, warden, options|
  Sso::LoginSession.user_set(user, warden, scope: options[:scope], event: options[:event])
end

Warden::Manager.before_logout do |_user, warden, options|
  Sso::LoginSession.signing_out(warden, scope: options[:scope])
end
