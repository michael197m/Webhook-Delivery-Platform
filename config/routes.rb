Rails.application.routes.draw do
  root "dashboard#index"
  get "/metrics", to: "metrics#index"

  resources :shops, only: %i[index new create show]
  resources :webhook_deliveries, only: %i[index show] do
    member do
      post :retry_now
      post :cancel
    end
  end
  resources :webhook_events, only: %i[index new create show]
  resources :webhook_subscriptions, only: %i[index new create show edit update] do
    member do
      post :activate
      post :deactivate
    end
  end

  if Rails.env.local?
    post "/test_receiver/success", to: "test_receiver#success"
    post "/test_receiver/failure", to: "test_receiver#failure"
    post "/test_receiver/timeout", to: "test_receiver#timeout"
  end

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check
end
