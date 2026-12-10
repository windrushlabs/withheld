require "test_helper"

module Withheld
  module Api
    class BaseControllerTest < ActionDispatch::IntegrationTest
      include Engine.routes.url_helpers

      setup do
        @routes = Engine.routes
      end

      test "fails closed when API authentication is not configured or denies the request" do
        Withheld.configuration.stubs(:authenticate_api).returns(nil)
        get api_document_path(withheld_documents(:settlement))
        assert_response :unauthorized
        assert response.parsed_body["error"].present?

        Withheld.configuration.stubs(:authenticate_api).returns(-> { false })
        get api_document_path(withheld_documents(:settlement))
        assert_response :unauthorized
      end
    end
  end
end
