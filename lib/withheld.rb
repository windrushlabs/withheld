require "nokogiri"
require "prawn"

require "withheld/version"
require "withheld/configuration"
require "withheld/engine"

module Withheld
  class Error < StandardError; end
  class VerificationError < Error; end

  class << self
    def configuration
      @configuration ||= Configuration.new
    end

    def configure
      yield(configuration)
    end

    def reset_configuration!
      @configuration = Configuration.new
    end
  end
end
