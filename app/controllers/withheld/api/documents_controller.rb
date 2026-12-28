module Withheld
  module Api
    class DocumentsController < BaseController
      def create
        document = Document.create!(title: params[:title], original: params.expect(:file))

        render json: document_json(document), status: :created
      end

      def show
        render json: document_json(Document.find(params[:id]))
      end

      private

      def document_json(document)
        {
          id: document.id,
          title: document.title,
          status: document.status,
          failure_message: document.failure_message,
          pages: document.pages.map { |page| { number: page.number, width: page.width, height: page.height, text: page.text, words: page.unique_words } },
          redactions: document.redactions.includes(:page).map { |redaction| redaction_json(redaction) }
        }
      end
    end
  end
end
