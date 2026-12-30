class AddDashboardColumnsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :dashboard_columns, :json
  end
end
