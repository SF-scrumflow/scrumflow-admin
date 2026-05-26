class Admin::CreditCard < ScrumflowReadonlyRecord
  self.table_name = "credit_cards"

  belongs_to :enterprise, class_name: "Admin::Enterprise", optional: true

  def attribute_value(attribute)
    return unless has_attribute?(attribute)

    value = read_attribute(attribute)
    value if value.present?
  end
end
