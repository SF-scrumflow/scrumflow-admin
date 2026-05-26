class Admin::PlansController < Admin::BaseController
  def index
    @plans = Admin::Plan.all
    @plans = @plans.order(created_at: :desc) if Admin::Plan.column_names.include?("created_at")
    @plans = @plans.page(params[:page]).per(25)
  end
end
