require "test_helper"

module Withheld
  class ExtractJobTest < ActiveJob::TestCase
    test "extracts the document" do
      document = withheld_documents(:intake)
      document.expects(:extract!)

      ExtractJob.perform_now(document)
    end
  end
end
