module Withheld
  class OriginalsController < ApplicationController
    include DocumentScoped

    def show
      send_data @document.original.download, filename: @document.original.filename.to_s, type: "application/pdf", disposition: "inline"
    end
  end
end
