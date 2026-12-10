require "test_helper"

module Withheld
  module Api
    class DocumentsControllerTest < ActionDispatch::IntegrationTest
      include Engine.routes.url_helpers

      setup do
        @routes = Engine.routes
      end

      test "create stores the upload, names it after the file, and queues extraction" do
        assert_enqueued_with(job: ExtractJob) do
          post api_documents_path, params: { file: fixture_file_upload("settlement.pdf", "application/pdf") }
        end

        assert_response :created
        document = Document.order(:id).last
        assert_equal({ "id" => document.id, "title" => "settlement", "status" => "pending", "failure_message" => nil, "pages" => [], "redactions" => [] }, response.parsed_body)
      end

      test "errors are JSON" do
        get api_document_path(0)

        assert_response :not_found
        assert_equal "Not found", response.parsed_body["error"]

        post api_documents_path

        assert_response :bad_request
        assert response.parsed_body["error"].present?
      end

      test "show returns pages with their words and every redaction" do
        document = withheld_documents(:settlement)

        get api_document_path(document)

        assert_response :success
        body = response.parsed_body
        assert_equal [ document.id, document.title, "ready", nil ], body.values_at("id", "title", "status", "failure_message")
        assert_equal [ 1, 2 ], body["pages"].pluck("number")

        first_page = withheld_pages(:settlement_first)
        assert_equal({ "number" => 1, "width" => 612.0, "height" => 792.0, "text" => first_page.text, "words" => first_page.words }, body["pages"].first)
        assert_equal document.redactions.ids.sort, body["redactions"].pluck("id").sort
        assert_includes body["redactions"], { "id" => withheld_redactions(:ssn).id, "page" => 1, "x" => 0.61, "y" => 0.13, "width" => 0.12, "height" => 0.015,
                                              "status" => "suggested", "source" => "agent", "category" => "Government ID", "reason" => "Social Security number", "text" => "512-44-9087." }
      end
    end
  end
end
