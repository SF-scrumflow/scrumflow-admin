require "test_helper"

class Api::Public::ChatControllerTest < ActionDispatch::IntegrationTest
  test "should get create" do
    get api_public_chat_create_url
    assert_response :success
  end
end
