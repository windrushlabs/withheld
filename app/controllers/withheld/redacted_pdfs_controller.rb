module Withheld
  class RedactedPdfsController < ApplicationController
    include DocumentScoped

    def show
      return head :not_found unless @document.redacted? && @document.redacted.attached?

      send_data @document.redacted.download, filename: @document.redacted.filename.to_s, type: "application/pdf", disposition: "attachment"
    end

    def create
      @document.queue_apply!
      redirect_to @document
    end
  end
end
