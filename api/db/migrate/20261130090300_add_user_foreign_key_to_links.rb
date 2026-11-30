class AddUserForeignKeyToLinks < ActiveRecord::Migration[8.1]
  def change
    add_foreign_key :links, :users
  end
end
