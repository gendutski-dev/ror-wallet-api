class ApplicationController < ActionController::API
  include ApiResponder
  include Authenticatable
end
