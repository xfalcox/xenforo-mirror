# frozen_string_literal: true

class AddXfCustomFieldIndexes < ActiveRecord::Migration[8.0]
  disable_ddl_transaction!

  INDEXES = [
    [:topic_custom_fields, "xf_thread_id", "idx_tcf_xf_thread_id"],
    [:post_custom_fields, "xf_post_id", "idx_pcf_xf_post_id"],
    [:user_custom_fields, "xf_user_id", "idx_ucf_xf_user_id"],
    [:user_custom_fields, "xf_username", "idx_ucf_xf_username"],
    [:category_custom_fields, "xf_node_id", "idx_ccf_xf_node_id"],
  ]

  def up
    INDEXES.each do |table, field, name|
      remove_index table, name: name, algorithm: :concurrently, if_exists: true
      add_index(table, :value, where: "name = '#{field}'", name: name, algorithm: :concurrently)
    end
  end

  def down
    INDEXES.each do |table, _field, name|
      remove_index table, name: name, algorithm: :concurrently, if_exists: true
    end
  end
end
