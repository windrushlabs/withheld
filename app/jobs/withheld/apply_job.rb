module Withheld
  class ApplyJob < ApplicationJob
    def perform(document)
      document.apply!
    end
  end
end
