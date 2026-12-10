module Withheld
  class Configuration
    attr_accessor :parent_controller, :authenticate, :authenticate_api, :ocr_languages

    def initialize
      @parent_controller = "ActionController::Base"
      @ocr_languages = "eng"
    end
  end
end
