class Admin::MetricsController < Admin::BaseController
  def index
    @metrics = DashboardMetrics.new(params)
    @plans = Admin::Plan.all
    @billing_cycles = EnterpriseBilling::BILLING_CYCLES
    @account_statuses = [
      [ "Acessível", "acessivel" ],
      [ "Trial", "trial" ],
      [ "Sem acesso", "sem_acesso" ]
    ]
  end
end
