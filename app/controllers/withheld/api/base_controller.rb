module Withheld
  module Api
    class BaseController < ActionController::API
      include RedactionJson

      before_action :authenticate_api!

      rescue_from Withheld::Error, ActiveRecord::RecordInvalid do |error|
        render json: { error: error.message }, status: :unprocessable_content
      end

      rescue_from ActiveRecord::RecordNotFound do
        render json: { error: "Not found" }, status: :not_found
      end

      rescue_from ActionController::ParameterMissing do |error|
        render json: { error: error.message }, status: :bad_request
      end

      private

      def authenticate_api!
        authenticator = Withheld.configuration.authenticate_api
        unless authenticator
          render json: { error: "Withheld API authentication is not configured" }, status: :unauthorized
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
end
