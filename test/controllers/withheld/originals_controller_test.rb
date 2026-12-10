require "test_helper"

module Withheld
  class OriginalsControllerTest < ActionDispatch::IntegrationTest
    include Engine.routes.url_helpers

    setup do
      @routes = Engine.routes
    end

    test "show sends the uploaded PDF" do
      get document_original_path(withheld_documents(:settlement))

      assert_response :success
      assert_equal "application/pdf", response.media_type
      assert_equal file_fixture("settlement.pdf").binread, response.body
    end
  end
end
