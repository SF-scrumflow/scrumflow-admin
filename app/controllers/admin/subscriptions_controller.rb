class Admin::SubscriptionsController < Admin::BaseController
  def index
    @subscriptions = Admin::Subscription.all
    @subscriptions = @subscriptions.order(created_at: :desc) if Admin::Subscription.column_names.include?("created_at")
    @subscriptions = @subscriptions.page(params[:page]).per(25)
    @plans = Admin::Plan.all
  end

  def change_plan
    result = Admin::Subscriptions::ChangePlanService.call(
      enterprise_id: subscription_params[:enterprise_id],
      new_plan_id: subscription_params[:new_plan_id],
      admin_id: current_admin.id
    )

    if result.success?
      redirect_to admin_subscriptions_path, notice: "Plano ativo alterado para #{result.active_plan.display_name}."
    else
      redirect_to admin_subscriptions_path, alert: result.errors.join(", ")
    end
  end

  private

  def subscription_params
    params.require(:subscription).permit(:enterprise_id, :new_plan_id)
  end
end
