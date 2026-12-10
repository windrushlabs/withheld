module Withheld
  class DocumentsController < ApplicationController
    before_action :set_document, only: %i[show destroy]

    def index
      @documents = Document.order(created_at: :desc)
      @page_counts = Page.where(document: @documents).group(:document_id).count
    end

    def new
      @document = Document.new
    end

    def create
      @document = Document.new(document_params)

      if @document.save
        redirect_to @document
      else
        render :new, status: :unprocessable_content
      end
    end

    def show
      @pages = @document.pages.includes(:redactions)
    end

    def destroy
      @document.destroy!
      redirect_to documents_path, notice: "#{@document.title} was deleted."
    end

    private

    def set_document
      @document = Document.find(params[:id])
    end

    def document_params
      params.expect(document: [ :title, :original ])
    end
  end
end
