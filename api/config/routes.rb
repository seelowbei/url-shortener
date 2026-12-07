Rails.application.routes.draw do
  # Health: used by Kamal, the pipeline smoke tests and uptime monitoring.
  get "up", to: "health#show", as: :health_check

  namespace :api do
    get "health", to: "/health#show"
    resource :session, only: %i[create destroy]
    resource :registration, path: "registrations", only: :create
    resource :me, controller: "me", only: %i[show destroy] do
      resource :password, only: :update
    end
    resource :password_reset, only: %i[create update]
    post "auth/google", to: "google_sessions#create"
    resources :links, param: :code, only: %i[index show create update destroy] do
      get :stats, on: :member, to: "stats#show"
      get :qr, on: :member, defaults: { format: :svg }
    end
    get "public/links/:code/stats", to: "public_stats#show", as: :public_link_stats
  end

  mount LetterOpenerWeb::Engine, at: "/letter_opener" if Rails.env.development?

  # Keep after every /api route and mount.
  match "api(/*path)", to: "api/not_found#show", via: :all, format: false

  constraints(code: /[A-Za-z0-9_-]{3,30}/) do
    get "/:code+", to: "redirects#stats", format: false
    get "/:code", to: "redirects#show", format: false
  end
end
