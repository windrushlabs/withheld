module Withheld
  class RedactionsController < ApplicationController
    include DocumentScoped
    include RedactionJson

    before_action :set_redaction, only: %i[update destroy]

    def create
      if params.key?(:text)
        suggest
      else
        draw
      end
    end

    def update
      if @redaction.update(params.expect(redaction: [ :status, :x, :y, :width, :height ]))
        respond_to do |format|
          format.html { redirect_to @document }
          format.json { render json: redaction_json(@redaction) }
        end
      else
        respond_with_errors
      end
    end

    def destroy
      @redaction.destroy!

      respond_to do |format|
        format.html { redirect_to @document }
        format.json { head :no_content }
      end
    end

    private

    def set_redaction
      @redaction = @document.redactions.find(params[:id])
    end

    def suggest
      redactions = @document.suggest_text(params[:text], source: "user")

      respond_to do |format|
        format.html do
          if redactions.empty?
            flash[:alert] = "No new matches were found for “#{params[:text]}”."
          else
            flash[:notice] = "#{helpers.pluralize(redactions.size, "suggestion")} added for “#{params[:text]}”. Each one needs your decision."
          end
          redirect_to @document
        end
        format.json { render json: { redactions: redactions.map { |redaction| redaction_json(redaction) } }, status: :created }
      end
    end

    def draw
      attributes = params.expect(redaction: [ :page_number, :x, :y, :width, :height ])
      page = @document.pages.find_by!(number: attributes.delete(:page_number))
      @redaction = page.redactions.new(attributes.merge(status: "accepted", source: "user"))

      if @redaction.save
        respond_to do |format|
          format.html { redirect_to @document }
          format.json { render json: redaction_json(@redaction), status: :created }
        end
      else
        respond_with_errors
      end
    end

    def respond_with_errors
      respond_to do |format|
        format.html { redirect_to @document, alert: @redaction.errors.full_messages.to_sentence }
        format.json { render json: { errors: @redaction.errors.full_messages }, status: :unprocessable_content }
      end
    end
  end
end
