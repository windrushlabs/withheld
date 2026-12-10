require "test_helper"

module Withheld
  class RedactionTest < ActiveSupport::TestCase
    include ActiveJob::TestHelper

    test "saves the covered text on create and refreshes it only when the geometry changes" do
      redaction = withheld_pages(:settlement_first).redactions.create!(x: 0.29, y: 0.12, width: 0.15, height: 0.03)
      assert_equal "whose Social", redaction.reload.text

      redaction.update_column(:text, "Edited by reviewer")
      redaction.update!(status: "rejected")
      assert_equal "Edited by reviewer", redaction.reload.text

      redaction.update!(x: 0.6, width: 0.14)
      assert_equal "512-44-9087.", redaction.reload.text
    end

    test "rejects a rect that extends beyond the page" do
      page = withheld_pages(:settlement_first)

      {
        { x: 0.9, y: 0.1, width: 0.2, height: 0.01 } => :width,
        { x: 0.1, y: 0.95, width: 0.2, height: 0.1 } => :height
      }.each do |rect, attribute|
        redaction = page.redactions.build(rect)

        assert_not redaction.valid?
        assert_includes redaction.errors[attribute], "extends beyond the page"
      end
    end

    test "can't change while its document is applying" do
      withheld_documents(:settlement).update!(status: "applying")
      redaction = withheld_redactions(:ssn)

      assert_not redaction.valid?
      assert_raises(Error) { redaction.destroy }
      assert Redaction.exists?(redaction.id)
    end

    test "changing a redaction of a redacted document returns it to ready and purges the redacted file" do
      assert_reopens_lease { withheld_redactions(:lease_address).update!(status: "rejected") }
    end

    test "destroying a redaction of a redacted document returns it to ready and purges the redacted file" do
      assert_reopens_lease { withheld_redactions(:lease_address).destroy! }
    end

    private

    def assert_reopens_lease(&action)
      document = withheld_documents(:lease)

      assert_enqueued_with(job: ActiveStorage::PurgeJob, args: [ document.redacted.blob ], &action)
      assert document.reload.ready?
      assert_not document.redacted.attached?
    end
  end
end
