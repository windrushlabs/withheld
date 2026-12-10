module Withheld
  class ApplicationController < Withheld.configuration.parent_controller.constantize
    protect_from_forgery with: :exception
    layout "withheld/application"

    before_action :authenticate_withheld!

    rescue_from Withheld::Error do |error|
      respond_to do |format|
        format.html { redirect_to @document || documents_path, alert: error.message }
        format.json { render json: { error: error.message }, status: :unprocessable_content }
      end
    end

    private

    def authenticate_withheld!
      authenticator = Withheld.configuration.authenticate
      unless authenticator
        render plain: "Withheld authentication is not configured", status: :unauthorized
        return
      end

      result = if authenticator.arity == 1 || authenticator.arity == -1
        authenticator.call(self)
      else
        instance_exec(&authenticator)
      end

      return if performed?

      head :unauthorized unless result
    end
  end
end
