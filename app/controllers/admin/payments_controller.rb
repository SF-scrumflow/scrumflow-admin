class Admin::PaymentsController < Admin::BaseController
  def index
    @payments = Admin::Payment.all
    @payments = @payments.order(created_at: :desc) if Admin::Payment.column_names.include?("created_at")
    @payments = @payments.page(params[:page]).per(25)
  end
end
