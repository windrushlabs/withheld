module Withheld
  class Engine < ::Rails::Engine
    isolate_namespace Withheld

    initializer "withheld.assets" do |app|
      if app.config.respond_to?(:assets) && defined?(Sprockets)
        app.config.assets.precompile += %w[
          withheld/application.css
          withheld/application.js
          withheld/controllers/dialog_controller.js
          withheld/controllers/flash_controller.js
          withheld/controllers/refresh_controller.js
          withheld/controllers/review_controller.js
          withheld/vendor/turbo.js
          withheld/vendor/stimulus.js
        ]
      end
    end

    initializer "withheld.filter_parameters" do |app|
      app.config.filter_parameters |= [ /\Atext\z/, "redactions.reason" ]
    end
  end
end
