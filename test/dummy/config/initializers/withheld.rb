Withheld.configure do |config|
  config.authenticate = -> { true }
  config.authenticate_api = -> { true }
end
