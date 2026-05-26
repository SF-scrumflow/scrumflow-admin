class Admin::User < ScrumflowReadonlyRecord
  self.table_name = "users"

  belongs_to :enterprise, class_name: "Admin::Enterprise", optional: true

  def display_name
    attribute_value(:name) || attribute_value(:full_name) || attribute_value(:email) || "Usuário ##{id}"
  end

  def display_email
    attribute_value(:email) || "N/A"
  end

  def attribute_value(attribute)
    return unless has_attribute?(attribute)

    value = read_attribute(attribute)
    value if value.present?
  end
end
