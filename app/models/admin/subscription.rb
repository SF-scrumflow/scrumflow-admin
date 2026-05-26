class Admin::Subscription < ScrumflowWritableRecord
  self.table_name = "subscriptions"

  belongs_to :enterprise, class_name: "Admin::Enterprise", optional: true
  belongs_to :plan, class_name: "Admin::Plan", optional: true

  def attribute_value(attribute)
    return unless has_attribute?(attribute)

    value = public_send(attribute)
    value if value.present?
  end

  def display_status
    attribute_value(:status) || "N/A"
  end

  def display_billing_period
    case attribute_value(:billing_period)
    when "monthly"
      "Mensal"
    when "annual", "yearly"
      "Anual"
    else
      attribute_value(:billing_period) || "N/A"
    end
  end
end
