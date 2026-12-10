require "test_helper"

module Withheld
  class ApplicationControllerTest < ActionDispatch::IntegrationTest
    include Engine.routes.url_helpers

    setup do
      @routes = Engine.routes
    end

    test "fails closed when authentication is not configured or denies the request" do
      Withheld.configuration.stubs(:authenticate).returns(nil)
      get documents_path
      assert_response :unauthorized

      Withheld.configuration.stubs(:authenticate).returns(-> { false })
      get documents_path
      assert_response :unauthorized
    end
  end
end
