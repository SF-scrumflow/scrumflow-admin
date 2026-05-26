class Admin::Enterprise < ScrumflowWritableRecord
  self.table_name = "enterprises"

  belongs_to :plan, class_name: "Admin::Plan", optional: true
  has_one :subscription, -> { order(id: :desc) }, class_name: "Admin::Subscription", foreign_key: :enterprise_id
  has_many :subscriptions, class_name: "Admin::Subscription", foreign_key: :enterprise_id
  has_many :users, class_name: "Admin::User", foreign_key: :enterprise_id
  has_many :projects, class_name: "Admin::Project", foreign_key: :enterprise_id
  has_many :payments, class_name: "Admin::Payment", foreign_key: :enterprise_id
  has_many :credit_cards, class_name: "Admin::CreditCard", foreign_key: :enterprise_id

  has_one :enterprise_billing, foreign_key: :enterprise_id, primary_key: :id
  has_many :billing_histories, foreign_key: :enterprise_id, primary_key: :id

  delegate :charged_value, :financial_status, :next_billing_date, :last_payment_date, :account_status, :internal_notes,
           :billing_cycle, :tolerance_days, :block_after_days, :auto_block_enabled,
           :display_charged_value, :display_financial_status, :display_account_status,
           to: :enterprise_billing, allow_nil: true

  def display_name
    attribute_value(:name) || "Empresa ##{id}"
  end

  def active_status
    return "Inativa" if deleted?
    return "Ativa" if has_attribute?(:active) && active?

    nil
  end

  def active_badge
    active_status == "Ativa" ? "badge-success" : "badge-danger"
  end

  def effective_account_status
    simplified_account_status(account_status.presence || active_account_status)
  end

  def display_effective_account_status
    case effective_account_status
    when "acessivel" then "Acessível"
    when "trial" then "Trial"
    when "sem_acesso" then "Sem acesso"
    else "N/A"
    end
  end

  def effective_account_status_badge
    case effective_account_status
    when "acessivel" then "badge-success"
    when "trial" then "badge-info"
    when "sem_acesso" then "badge-danger"
    else "badge-info"
    end
  end

  def attribute_value(attribute)
    value =
      if has_attribute?(attribute)
        read_attribute(attribute)
      elsif attribute.is_a?(Symbol) && respond_to?(attribute)
        public_send(attribute)
      end

    value if value.present?
  end

  def responsible_name
    users.first&.name || users.first&.display_name
  end

  def responsible_email
    users.first&.email
  end

  def current_plan
    subscription&.plan || enterprise_billing&.plan || plan
  end

  def current_plan_name
    current_plan&.display_name || "N/A"
  end

  private

  def active_account_status
    return "inativa" if deleted?
    return "ativa" if has_attribute?(:active) && active?

    nil
  end

  def deleted?
    has_attribute?(:deleted_at) && deleted_at.present?
  end

  def simplified_account_status(status)
    case status
    when "acessivel", "ativa"
      "acessivel"
    when "trial"
      "trial"
    when "sem_acesso", "bloqueada", "cancelada", "inativa", "suspensa"
      "sem_acesso"
    end
  end
end
