class Admin::Enterprises::UpdateBillingService
  def self.call(...)
    new(...).call
  end

  def initialize(enterprise:, attributes:, change_reason:, admin:)
    @enterprise = enterprise
    @attributes = attributes
    @change_reason = change_reason.presence || "Alteração manual de plano e cobrança"
    @admin = admin
  end

  def call
    billing = enterprise.enterprise_billing || enterprise.build_enterprise_billing
    result = nil

    ActiveRecord::Base.transaction do
      with_existing_lock(billing) do
        previous = snapshot(billing)

        if billing.update(attributes)
          billing.association(:plan).reset
          create_history(billing, previous)
          create_admin_log(billing)
          runtime_plan_result = update_runtime_subscription_plan

          if runtime_plan_result.success?
            result = Admin::OperationResult.new(success?: true, record: billing, errors: [])
          else
            result = Admin::OperationResult.new(success?: false, record: billing, errors: runtime_plan_result.errors)
            raise ActiveRecord::Rollback
          end
        else
          result = Admin::OperationResult.new(success?: false, record: billing, errors: billing.errors.full_messages)
          raise ActiveRecord::Rollback
        end
      end
    end

    result || Admin::OperationResult.new(success?: false, record: billing, errors: billing.errors.full_messages)
  end

  private

  attr_reader :enterprise, :attributes, :change_reason, :admin

  def snapshot(billing)
    {
      plan: billing.plan,
      charged_value: billing.charged_value,
      financial_status: billing.financial_status,
      account_status: billing.account_status,
      next_billing_date: billing.next_billing_date
    }
  end

  def with_existing_lock(record, &block)
    record.persisted? ? record.with_lock(&block) : yield
  end

  def update_runtime_subscription_plan
    return Admin::OperationResult.new(success?: true, record: nil, errors: []) if attributes[:plan_id].blank?

    new_plan = Admin::Plan.find_by(id: attributes[:plan_id])
    return Admin::OperationResult.new(success?: false, record: nil, errors: [ "Plano não encontrado." ]) if new_plan.blank?

    subscription = enterprise.subscription
    return Admin::OperationResult.new(success?: false, record: nil, errors: [ "Assinatura não encontrada para esta empresa." ]) if subscription.blank?

    ScrumflowWritableRecord.connected_to(role: :writing) do
      ScrumflowWritableRecord.allow_admin_writes do
        Admin::Subscription.transaction do
          subscription.with_lock do
            old_plan_id = subscription.plan_id

            subscription.update_columns(
              plan_id: new_plan.id,
              pending_plan_id: nil,
              previous_plan_id: old_plan_id,
              downgraded_at: nil,
              updated_at: Time.current
            )

            subscription.association(:plan).reset
            enterprise.association(:subscription).reset
            enterprise.reload

            Rails.logger.info(
              "[ADMIN PLAN CHANGE] enterprise=#{enterprise.id} old_plan=#{old_plan_id} new_plan=#{new_plan.id}"
            )
            Rails.logger.info("Subscription Update")
          end
        end
      end
    end

    enterprise.reload

    if enterprise.subscription.present?
      enterprise.subscription.reload
      enterprise.subscription.association(:plan).reset
    end

    Admin::OperationResult.new(success?: true, record: subscription, errors: [])
  end

  def create_history(billing, previous)
    BillingHistory.create!(
      enterprise_id: enterprise.id,
      admin: admin,
      change_type: "manual",
      plan: billing.plan,
      previous_plan: previous[:plan],
      charged_value: billing.charged_value,
      previous_charged_value: previous[:charged_value],
      financial_status: billing.financial_status,
      previous_financial_status: previous[:financial_status],
      account_status: billing.account_status,
      previous_account_status: previous[:account_status],
      next_billing_date: billing.next_billing_date,
      previous_next_billing_date: previous[:next_billing_date],
      change_reason: change_reason,
      internal_notes: billing.internal_notes
    )
  end

  def create_admin_log(billing)
    Admin::AuditLogService.call(
      admin: admin,
      action: "enterprise.billing.update",
      resource: enterprise,
      metadata: { billing_id: billing.id, changed_columns: attributes.keys }
    )
  end
end
