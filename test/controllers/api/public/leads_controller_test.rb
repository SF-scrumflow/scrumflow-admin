require "test_helper"

class Api::Public::LeadsControllerTest < ActionDispatch::IntegrationTest
  test "should get create" do
    get api_public_leads_create_url
    assert_response :success
  end
end
