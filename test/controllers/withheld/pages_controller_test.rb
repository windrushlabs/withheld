require "test_helper"

module Withheld
  class PagesControllerTest < ActionDispatch::IntegrationTest
    include Engine.routes.url_helpers

    setup do
      @routes = Engine.routes
    end

    test "show sends the page preview" do
      get document_page_path(withheld_documents(:settlement), 2)

      assert_response :success
      assert_equal "image/png", response.media_type
      assert_equal file_fixture("page.png").binread, response.body
    end
  end
end
