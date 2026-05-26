class Admin::DashboardController < Admin::BaseController
  def index
    @metrics = ::DashboardMetrics.new(params)

    @total_enterprises = Admin::Enterprise.count
    @active_enterprises = Admin::Enterprise.column_names.include?("active") ? Admin::Enterprise.where(active: true).count : nil

    @total_subscriptions = Admin::Subscription.count
    @active_subscriptions = Admin::Subscription.column_names.include?("status") ? Admin::Subscription.where(status: "active").count : nil

    @total_users = Admin::User.count
    @total_projects = Admin::Project.count

    @recent_enterprises = Admin::Enterprise.order(created_at: :desc).limit(5)
    @recent_logs = AdminLog.order(created_at: :desc).limit(10)

    @plans = Admin::Plan.all
    @billing_cycles = EnterpriseBilling::BILLING_CYCLES
    @account_statuses = [
      [ "Acessível", "acessivel" ],
      [ "Trial", "trial" ],
      [ "Sem acesso", "sem_acesso" ]
    ]
  end
end
