module Withheld
  class PagesController < ApplicationController
    include DocumentScoped

    def show
      page = @document.pages.find_by!(number: params[:number])
      send_data page.image.download, filename: page.image.filename.to_s, type: "image/png", disposition: "inline"
    end
  end
end
