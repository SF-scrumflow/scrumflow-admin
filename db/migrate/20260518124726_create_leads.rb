class CreateLeads < ActiveRecord::Migration[7.2]
  def change
    create_table :leads do |t|
      t.string :name
      t.string :email
      t.string :phone
      t.string :company
      t.text :message

      t.string :source, default: 'quickset_site'
      t.string :status, default: 'novo'

      t.jsonb :metadata, default: {}

      t.timestamps
    end

    add_index :leads, :status
    add_index :leads, :source
    add_index :leads, :created_at
    add_index :leads, :email
  end
end