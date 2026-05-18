class Api::Public::LeadsController < ApplicationController
  skip_before_action :verify_authenticity_token
  before_action :authenticate_public_request!

  def create
    lead = Lead.new(lead_params)

    if lead.save
      render json: {
        success: true,
        message: "Lead criado com sucesso"
      }, status: :created
    else
      render json: {
        success: false,
        errors: lead.errors.full_messages
      }, status: :unprocessable_entity
    end
  end

  private

  def authenticate_public_request!
    token = request.headers["X-API-KEY"]

    unless ActiveSupport::SecurityUtils.secure_compare(
      token.to_s,
      "quickset_dev_token_2026"
    )
      render json: { error: "Unauthorized" }, status: :unauthorized
    end
  end

  def lead_params
    params.require(:lead).permit(
      :name,
      :email,
      :phone,
      :company,
      :message
    )
  end
end