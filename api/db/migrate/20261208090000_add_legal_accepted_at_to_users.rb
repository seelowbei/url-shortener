class AddLegalAcceptedAtToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :legal_accepted_at, :datetime
  end
end
