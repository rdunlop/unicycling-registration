# One record per user and convention.
# Runs in the public schema (the one the app uses) and in each convention's schema.
# Deletes nothing: the migration fails if there are duplicate rows.
class AddUniqueIndexToUserConventions < ActiveRecord::Migration[8.1]
  def change
    add_index :user_conventions, %i[user_id subdomain], unique: true
  end
end
