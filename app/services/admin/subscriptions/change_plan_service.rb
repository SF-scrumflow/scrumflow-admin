class Admin::Subscriptions::ChangePlanService
  Result = Data.define(:success?, :subscription, :enterprise, :active_plan, :errors)

  REQUIRED_SUBSCRIPTION_COLUMNS = %w[
    plan_id pending_plan_id previous_plan_id downgraded_at updated_at
  ].freeze

  def self.call(...)
    new(...).call
  end

  def initialize(enterprise_id:, new_plan_id:, admin_id:)
    @enterprise_id = enterprise_id
    @new_plan_id = new_plan_id
    @admin_id = admin_id
  end

  def call
    ScrumflowWritableRecord.connected_to(role: :writing) do
      ScrumflowWritableRecord.allow_admin_writes do
        enterprise = Admin::Enterprise.find(enterprise_id)
        subscription = current_subscription_for(enterprise)
        new_plan = Admin::Plan.find(new_plan_id)
        old_plan = subscription.plan

        return failure(subscription: subscription, enterprise: enterprise, errors: [ "Assinatura sem plano atual." ]) if old_plan.blank?

        missing_columns = REQUIRED_SUBSCRIPTION_COLUMNS.reject { |column| subscription.has_attribute?(column) }
        return failure(subscription: subscription, enterprise: enterprise, errors: [ "Colunas ausentes em subscriptions: #{missing_columns.join(', ')}" ]) if missing_columns.any?

        subscription.with_lock do
          subscription.update_columns(
            plan_id: new_plan.id,
            pending_plan_id: nil,
            previous_plan_id: old_plan.id,
            downgraded_at: nil,
            updated_at: Time.current
          )

          create_runtime_audit_log!(enterprise, subscription, old_plan, new_plan)
        end

        subscription.reload
        enterprise.reload
        subscription.association(:plan).reset
        enterprise.association(:subscription).reset if enterprise.association_cached?(:subscription)
        enterprise.association(:plan).reset if enterprise.association_cached?(:plan)

        success(subscription: subscription, enterprise: enterprise, active_plan: subscription.plan)
      end
    end
  rescue ActiveRecord::RecordNotFound => error
    failure(subscription: nil, enterprise: nil, errors: [ error.message ])
  end

  private

  attr_reader :enterprise_id, :new_plan_id, :admin_id

  def current_subscription_for(enterprise)
    scope = Admin::Subscription.where(enterprise_id: enterprise.id)
    active_scope = scope.where(status: "active") if Admin::Subscription.column_names.include?("status")
    subscription = active_scope&.order(id: :desc)&.first || scope.order(id: :desc).first

    subscription || raise(ActiveRecord::RecordNotFound, "Assinatura não encontrada para enterprise ##{enterprise.id}")
  end

  def create_runtime_audit_log!(enterprise, subscription, old_plan, new_plan)
    Admin::AuditLog.create!(
      enterprise_id: enterprise.id,
      user_id: admin_id,
      source: "admin_panel",
      action: "plan_changed",
      auditable_type: "Subscription",
      auditable_id: subscription.id,
      data: {
        old_plan_id: old_plan.id,
        new_plan_id: new_plan.id
      }
    )
  end

  def success(subscription:, enterprise:, active_plan:)
    Result.new(
      success?: true,
      subscription: subscription,
      enterprise: enterprise,
      active_plan: active_plan,
      errors: []
    )
  end

  def failure(subscription:, enterprise:, errors:)
    Result.new(
      success?: false,
      subscription: subscription,
      enterprise: enterprise,
      active_plan: nil,
      errors: errors
    )
  end
end
