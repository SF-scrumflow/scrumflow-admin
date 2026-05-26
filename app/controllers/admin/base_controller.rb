class Admin::BaseController < ApplicationController
  before_action :authenticate_admin!
  around_action :use_scrumflow_readonly_connection

  private

  def use_scrumflow_readonly_connection(&action)
    ScrumflowWritableRecord.connected_to(role: :reading, prevent_writes: true) do
      ScrumflowReadonlyRecord.connected_to(role: :reading, prevent_writes: true, &action)
    end
  end
end
