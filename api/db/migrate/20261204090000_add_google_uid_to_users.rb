class AddGoogleUidToUsers < ActiveRecord::Migration[8.1]
  def change
    change_column_null :users, :password_digest, true
    add_column :users, :google_uid, :string
    add_index :users, :google_uid, unique: true
  end
end
