require "test_helper"

class WithheldTest < ActiveSupport::TestCase
  test "it has a version number" do
    assert Withheld::VERSION
  end

  test "keeps the text and reasons of redactions out of parameter logs" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)

    assert_equal(
      { "text" => "[FILTERED]", "context" => "intake", "redactions" => [ { "text" => "[FILTERED]", "reason" => "[FILTERED]", "category" => "Name" } ] },
      filter.filter("text" => "512-44-9087", "context" => "intake", "redactions" => [ { "text" => "Margaret Whitfield", "reason" => "Patient Margaret Whitfield", "category" => "Name" } ])
    )
  end
end
