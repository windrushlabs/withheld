require "test_helper"

module Withheld
  class SuggestionsControllerTest < ActionDispatch::IntegrationTest
    include Engine.routes.url_helpers

    setup do
      @routes = Engine.routes
      @document = withheld_documents(:settlement)
    end

    test "update accepts the suggestions the reviewer was shown and leaves the rest" do
      unseen = withheld_pages(:settlement_second).redactions.create!(x: 0.1, y: 0.5, width: 0.2, height: 0.02, source: "agent")

      patch document_suggestions_path(@document), params: { ids: [ withheld_redactions(:ssn).id ] }

      assert_redirected_to document_path(@document)
      assert withheld_redactions(:ssn).reload.accepted?
      assert withheld_redactions(:exhibit).reload.rejected?
      assert unseen.reload.suggested?
    end

    test "destroy rejects the suggestions the reviewer was shown and leaves the rest" do
      unseen = withheld_pages(:settlement_second).redactions.create!(x: 0.1, y: 0.5, width: 0.2, height: 0.02, source: "agent")

      delete document_suggestions_path(@document), params: { ids: [ withheld_redactions(:ssn).id ] }

      assert_redirected_to document_path(@document)
      assert withheld_redactions(:ssn).reload.rejected?
      assert withheld_redactions(:amount).reload.accepted?
      assert unseen.reload.suggested?
    end
  end
end
