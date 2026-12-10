require "test_helper"

module Withheld
  class DocumentsControllerTest < ActionDispatch::IntegrationTest
    include Engine.routes.url_helpers
    include ActionView::RecordIdentifier

    setup do
      @routes = Engine.routes
    end

    test "index lists every document" do
      get documents_path

      assert_response :success
      Document.find_each { |document| assert_select "##{dom_id(document)}" }
    end

    test "create stores the upload, names it after the file, and queues extraction" do
      assert_enqueued_with(job: ExtractJob) do
        post documents_path, params: { document: { title: "", original: fixture_file_upload("settlement.pdf", "application/pdf") } }
      end

      document = Document.order(:id).last
      assert_equal "settlement", document.title
      assert document.original.attached?
      assert_redirected_to document_path(document)
    end

    test "create re-renders the form when the upload is not a PDF" do
      assert_no_difference "Document.count" do
        post documents_path, params: { document: { title: "Scan", original: fixture_file_upload("page.png", "image/png") } }
      end

      assert_response :unprocessable_content
      assert_select "form[action=?]", documents_path
    end

    test "show renders pages and redactions for a reviewable document" do
      document = withheld_documents(:settlement)

      get document_path(document)

      assert_response :success
      assert_select "meta[http-equiv=refresh]", count: 0
      document.pages.each { |page| assert_select "##{dom_id(page)} img[src=?]", document_page_path(document, page.number) }
      document.redactions.each { |redaction| assert_select "##{dom_id(redaction)}" }
      assert_select "form[action=?] input[name=?][value=?]", document_suggestions_path(document), "ids[]", withheld_redactions(:ssn).id.to_s
      assert_select "form[action=?] button[disabled]", document_redacted_pdf_path(document)
    end

    test "show links the redacted PDF once a document is redacted" do
      document = withheld_documents(:lease)

      get document_path(document)

      assert_response :success
      assert_select "a[href=?]", document_redacted_pdf_path(document)
    end

    test "show refreshes without listing pages while a document is pending or applying, and hides pages when failed" do
      document = withheld_documents(:settlement)

      { "pending" => 1, "applying" => 1, "failed" => 0 }.each do |status, refreshes|
        document.update!(status:, failure_message: ("Could not read the PDF" if status == "failed"))

        get document_path(document)

        assert_response :success
        assert_select "meta[http-equiv=refresh]", count: refreshes
        assert_select "##{dom_id(document.pages.first)}", count: 0
      end
    end

    test "destroy deletes the document" do
      assert_difference "Document.count", -1 do
        delete document_path(withheld_documents(:settlement))
      end

      assert_redirected_to documents_path
    end
  end
end
