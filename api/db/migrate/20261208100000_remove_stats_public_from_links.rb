class RemoveStatsPublicFromLinks < ActiveRecord::Migration[8.1]
  def change
    remove_column :links, :stats_public, :boolean, null: false, default: true
  end
end
