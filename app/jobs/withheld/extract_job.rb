module Withheld
  class ExtractJob < ApplicationJob
    def perform(document)
      document.extract!
    end
  end
end
