# frozen_string_literal: true

class CreateAdminUsers < ActiveRecord::Migration[7.2]
  def change
    create_table :admin_users do |t|
      t.string :email, null: false, default: ""
      t.string :encrypted_password, null: false, default: ""
      t.string :reset_password_token
      t.datetime :reset_password_sent_at
      t.datetime :remember_created_at
      t.string :role, null: false, default: "admin"

      t.timestamps null: false
    end

    add_index :admin_users, :email, unique: true
    add_index :admin_users, :reset_password_token, unique: true

    reversible do |dir|
      dir.up do
        next unless table_exists?(:admins)

        execute <<~SQL.squish
          INSERT INTO admin_users (email, encrypted_password, reset_password_token, reset_password_sent_at, remember_created_at, role, created_at, updated_at)
          SELECT email, encrypted_password, reset_password_token, reset_password_sent_at, remember_created_at, COALESCE(role, 'admin'), created_at, updated_at
          FROM admins
          ON CONFLICT (email) DO NOTHING
        SQL
      end
    end
  end
end
