module Withheld
  module Api
    class RedactionsController < BaseController
      def create
        document = Document.find(params[:document_id])
        items = params.expect(redactions: [ [ :text, :page, :x, :y, :width, :height, :category, :reason ] ])
        raise Error, "Every redaction must be an object" unless items.size == params[:redactions].size

        redactions = Document.transaction do
          items.flat_map do |item|
            if item[:text].present?
              document.suggest_text(item[:text], category: item[:category], reason: item[:reason])
            else
              page = document.pages.find_by(number: item[:page]) or raise Error, "A redaction needs text or the number of a page in the document"
              page.redactions.create!(item.slice(:x, :y, :width, :height, :category, :reason).merge(status: "suggested", source: "agent"))
            end
          end
        end
        unmatched = items.select { |item| item[:text].present? && !document.includes_text?(item[:text]) }

        render json: { redactions: redactions.map { |redaction| redaction_json(redaction) }, unmatched: unmatched.map(&:to_h) }, status: :created
      end
    end
  end
end
