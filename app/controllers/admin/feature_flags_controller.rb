class Admin::FeatureFlagsController < Admin::BaseController
  before_action :set_plan, only: [ :edit, :update ]

  def index
    @plans = Admin::Plan.all
    @plans = @plans.order(:name) if Admin::Plan.column_names.include?("name")
    @plans = @plans.page(params[:page]).per(25)
  end

  def edit
  end

  def update
    result = Admin::Plans::UpdateFeaturesService.call(
      plan_id: @plan.id,
      features_json: params.require(:plan).fetch(:features, "{}"),
      admin: current_admin
    )

    if result.success?
      redirect_to admin_feature_flags_path, notice: "Features atualizadas com sucesso."
    else
      @errors = result.errors
      render :edit, status: :unprocessable_entity
    end
  end

  private

  def set_plan
    @plan = Admin::Plan.find(params[:id])
  end
end
