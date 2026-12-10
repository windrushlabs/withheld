require "test_helper"

module Withheld
  class RedactionsControllerTest < ActionDispatch::IntegrationTest
    include Engine.routes.url_helpers

    setup do
      @routes = Engine.routes
      @document = withheld_documents(:settlement)
    end

    test "create with a box adds an accepted user redaction to that page" do
      assert_difference "Redaction.count", 1 do
        post document_redactions_path(@document), params: { redaction: { page_number: 2, x: 0.5, y: 0.5, width: 0.1, height: 0.02 } }
      end

      redaction = Redaction.order(:id).last
      assert_equal withheld_pages(:settlement_second), redaction.page
      assert_equal [ "accepted", "user" ], [ redaction.status, redaction.source ]
      assert_redirected_to document_path(@document)
    end

    test "create with text suggests a user redaction for every match" do
      post document_redactions_path(@document, format: :json), params: { text: "Marguerite" }

      assert_response :created
      redactions = response.parsed_body["redactions"]
      assert_equal [ 1, 1, 2 ], redactions.pluck("page").sort
      assert_equal [ [ "suggested", "user" ] ], redactions.map { |redaction| [ redaction["status"], redaction["source"] ] }.uniq
    end

    test "create with text that finds nothing new alerts" do
      [ "Nonexistent Person", "   " ].each do |text|
        assert_no_difference "Redaction.count", text.inspect do
          post document_redactions_path(@document), params: { text: }
        end

        assert_redirected_to document_path(@document)
        assert flash[:alert].present?
      end
    end

    test "update changes status and geometry" do
      redaction = withheld_redactions(:ssn)

      patch document_redaction_path(@document, redaction, format: :json), params: { redaction: { status: "accepted", x: 0.6, width: 0.13 } }

      assert_response :success
      assert_equal({ "id" => redaction.id, "page" => 1, "x" => 0.6, "y" => 0.13, "width" => 0.13, "height" => 0.015, "status" => "accepted",
                     "source" => "agent", "category" => "Government ID", "reason" => "Social Security number", "text" => redaction.reload.text },
                   response.parsed_body)
      assert redaction.accepted?
    end

    test "destroy removes the redaction" do
      assert_difference "Redaction.count", -1 do
        delete document_redaction_path(@document, withheld_redactions(:amount))
      end

      assert_redirected_to document_path(@document)
    end

    test "a redaction from another document is not found" do
      patch document_redaction_path(@document, withheld_redactions(:lease_address)), params: { redaction: { status: "rejected" } }

      assert_response :not_found
      assert withheld_redactions(:lease_address).reload.accepted?
    end

    test "changes are refused while the document is applying" do
      @document.update!(status: "applying")

      patch document_redaction_path(@document, withheld_redactions(:ssn), format: :json), params: { redaction: { status: "accepted" } }
      assert_response :unprocessable_content
      assert response.parsed_body["errors"].any?

      delete document_redaction_path(@document, withheld_redactions(:amount), format: :json)
      assert_response :unprocessable_content
      assert response.parsed_body["error"].present?

      assert withheld_redactions(:ssn).reload.suggested?
      assert Redaction.exists?(withheld_redactions(:amount).id)
    end
  end
end
