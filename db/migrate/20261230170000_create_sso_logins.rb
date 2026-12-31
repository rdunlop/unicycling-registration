class CreateSsoLogins < ActiveRecord::Migration[8.1]
  def change
    create_table :sso_logins do |t|
      t.integer :user_id, null: false
      t.string :token_digest, null: false
      t.datetime :created_at, null: false
      t.datetime :ended_at
    end

    add_index :sso_logins, :token_digest, unique: true
    add_index :sso_logins, :created_at
    add_index :sso_logins, :user_id
    add_foreign_key :sso_logins, :users, on_delete: :cascade

    # Codes only live for a minute, so those without a login are simply refused
    add_column :sso_codes, :sso_login_id, :bigint
    add_index :sso_codes, :sso_login_id
    add_foreign_key :sso_codes, :sso_logins, on_delete: :cascade
  end
end
