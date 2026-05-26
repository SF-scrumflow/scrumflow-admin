class Admin::Enterprises::RegisterPaymentService
  def self.call(...)
    new(...).call
  end

  def initialize(enterprise:, attributes:, admin:)
    @enterprise = enterprise
    @attributes = attributes
    @admin = admin
  end

  def call
    billing = enterprise.enterprise_billing || enterprise.build_enterprise_billing

    with_existing_lock(billing) do
      previous = snapshot(billing)

      billing.financial_status = "em_dia"
      billing.last_payment_date = payment_date
      billing.next_billing_date = billing.next_billing_date_after_payment(payment_date) if payment_date.present?
      billing.account_status = "acessivel" if billing.account_status.in?(%w[sem_acesso bloqueada])

      if billing.save
        create_history(billing, previous)
        create_admin_log(billing)
        Admin::OperationResult.new(success?: true, record: billing, errors: [])
      else
        Admin::OperationResult.new(success?: false, record: billing, errors: billing.errors.full_messages)
      end
    end
  end

  private

  attr_reader :enterprise, :attributes, :admin

  def snapshot(billing)
    {
      financial_status: billing.financial_status,
      account_status: billing.account_status,
      next_billing_date: billing.next_billing_date
    }
  end

  def with_existing_lock(record, &block)
    record.persisted? ? record.with_lock(&block) : yield
  end

  def payment_date
    return if attributes[:payment_date].blank?

    Date.parse(attributes[:payment_date])
  end

  def create_history(billing, previous)
    BillingHistory.create!(
      enterprise_id: enterprise.id,
      admin: admin,
      change_type: "manual",
      plan: billing.plan,
      previous_plan: billing.plan,
      charged_value: billing.charged_value,
      previous_charged_value: billing.charged_value,
      financial_status: billing.financial_status,
      previous_financial_status: previous[:financial_status],
      account_status: billing.account_status,
      previous_account_status: previous[:account_status],
      next_billing_date: billing.next_billing_date,
      previous_next_billing_date: previous[:next_billing_date],
      payment_date: payment_date,
      payment_amount: attributes[:payment_amount],
      payment_method: attributes[:payment_method],
      change_reason: attributes[:change_reason].presence || "Registro de pagamento manual",
      internal_notes: attributes[:internal_notes]
    )
  end

  def create_admin_log(billing)
    Admin::AuditLogService.call(
      admin: admin,
      action: "enterprise.payment.register",
      resource: enterprise,
      metadata: { billing_id: billing.id, payment_date: attributes[:payment_date], payment_amount: attributes[:payment_amount] }
    )
  end
end
