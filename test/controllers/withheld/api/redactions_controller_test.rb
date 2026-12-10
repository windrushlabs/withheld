require "test_helper"

module Withheld
  module Api
    class RedactionsControllerTest < ActionDispatch::IntegrationTest
      include Engine.routes.url_helpers

      setup do
        @routes = Engine.routes
        @document = withheld_documents(:settlement)
      end

      test "create suggests agent redactions for text and boxes and lists text it could not find" do
        items = [
          { text: "Marguerite", category: "Name", reason: "Party name" },
          { page: 2, x: 0.1, y: 0.2, width: 0.3, height: 0.02, category: "Address", reason: "Home address" },
          { text: "Nonexistent Person", category: "Name" }
        ]

        assert_difference "Redaction.count", 4 do
          post api_document_redactions_path(@document), params: { redactions: items }, as: :json
        end

        assert_response :created
        redactions = response.parsed_body["redactions"]
        assert_equal [ 1, 1, 2, 2 ], redactions.pluck("page").sort
        assert_equal [ [ "suggested", "agent" ] ], redactions.map { |redaction| redaction.values_at("status", "source") }.uniq
        assert_equal %w[ Address Name Name Name ], redactions.pluck("category").sort
        assert_equal [ { "text" => "Nonexistent Person", "category" => "Name" } ], response.parsed_body["unmatched"]
      end

      test "create saves nothing when any item is invalid" do
        [
          { page: 1, x: 0.1, y: 0.2, width: 0, height: 0.02 },
          { page: 9, x: 0.1, y: 0.2, width: 0.3, height: 0.02 },
          { category: "Name" },
          "Marguerite"
        ].each do |invalid|
          assert_no_difference "Redaction.count", invalid.inspect do
            post api_document_redactions_path(@document), params: { redactions: [ { text: "Marguerite" }, invalid ] }, as: :json
          end

          assert_response :unprocessable_content, invalid.inspect
          assert response.parsed_body["error"].present?
        end
      end
    end
  end
end
