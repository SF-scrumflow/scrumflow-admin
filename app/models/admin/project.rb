class Admin::Project < ScrumflowReadonlyRecord
  self.table_name = "projects"

  belongs_to :enterprise, class_name: "Admin::Enterprise", optional: true

  def display_name
    attribute_value(:name) || attribute_value(:title) || "Projeto ##{id}"
  end

  def attribute_value(attribute)
    return unless has_attribute?(attribute)

    value = public_send(attribute)
    value if value.present?
  end
end
