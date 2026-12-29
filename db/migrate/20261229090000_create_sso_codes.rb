class CreateSsoCodes < ActiveRecord::Migration[8.1]
  def change
    create_table :sso_codes do |t|
      t.integer :user_id, null: false
      # The only convention which may redeem the code
      t.integer :tenant_id, null: false
      t.string :code_digest, null: false
      t.string :state, null: false
      t.text :return_path, null: false
      t.string :locale, null: false
      t.datetime :expires_at, null: false
      t.datetime :used_at
      t.timestamps
    end

    add_index :sso_codes, :code_digest, unique: true
    add_index :sso_codes, :expires_at
    add_index :sso_codes, :user_id
    add_foreign_key :sso_codes, :users, on_delete: :cascade
  end
end
