require "test_helper"

module Withheld
  class RedactedPdfsControllerTest < ActionDispatch::IntegrationTest
    include Engine.routes.url_helpers

    setup do
      @routes = Engine.routes
    end

    test "create queues the apply once every suggestion is resolved" do
      document = withheld_documents(:settlement)
      withheld_redactions(:ssn).update!(status: "rejected")

      assert_enqueued_with(job: ApplyJob, args: [ document ]) do
        post document_redacted_pdf_path(document)
      end

      assert_redirected_to document_path(document)
      assert document.reload.applying?
    end

    test "create refuses while suggestions are pending" do
      document = withheld_documents(:settlement)

      assert_no_enqueued_jobs do
        post document_redacted_pdf_path(document)
      end

      assert_redirected_to document_path(document)
      assert flash[:alert].present?
      assert document.reload.ready?
    end

    test "show sends the redacted PDF" do
      get document_redacted_pdf_path(withheld_documents(:lease))

      assert_response :success
      assert_equal "application/pdf", response.media_type
      assert_equal file_fixture("settlement.pdf").binread, response.body
    end

    test "show is not found until the document is redacted" do
      get document_redacted_pdf_path(withheld_documents(:settlement))

      assert_response :not_found
    end
  end
end
