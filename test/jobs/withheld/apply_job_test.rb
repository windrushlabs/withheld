require "test_helper"

module Withheld
  class ApplyJobTest < ActiveJob::TestCase
    test "applies the document's redactions" do
      document = withheld_documents(:settlement)
      document.expects(:apply!)

      ApplyJob.perform_now(document)
    end
  end
end
