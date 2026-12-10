module Withheld
  class SuggestionsController < ApplicationController
    include DocumentScoped

    def update
      shown_suggestions.each { |redaction| redaction.update!(status: "accepted") }
      redirect_to @document
    end

    def destroy
      shown_suggestions.each { |redaction| redaction.update!(status: "rejected") }
      redirect_to @document
    end

    private

    def shown_suggestions
      @document.redactions.suggested.where(id: params[:ids])
    end
  end
end
