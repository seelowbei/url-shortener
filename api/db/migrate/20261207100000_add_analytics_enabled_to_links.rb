class AddAnalyticsEnabledToLinks < ActiveRecord::Migration[8.1]
  def change
    add_column :links, :analytics_enabled, :boolean, default: false, null: false
  end
end
