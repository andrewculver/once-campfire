class AddBeingDestroyedToUser < ActiveRecord::Migration[6.0]
  def change
    add_column :users, :being_destroyed, :boolean
  end
end
