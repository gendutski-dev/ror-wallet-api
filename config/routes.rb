Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  namespace :api do
    namespace :v1 do
      post   "sessions", to: "sessions#create"
      delete "sessions", to: "sessions#destroy"

      resources :wallets, only: :show do
        member do
          get  :transactions
          post :deposit
          post :withdraw
        end
      end

      resources :transfers, only: :create

      resources :stock_prices, only: [] do
        collection do
          get :price
          get :prices
          get :price_all
        end
      end
    end
  end
end
