Withheld::Engine.routes.draw do
  root to: "documents#index"

  resources :documents, only: %i[index new create show destroy] do
    resource :original, only: :show
    resource :redacted_pdf, only: %i[show create]
    resource :suggestions, only: %i[update destroy]
    resources :pages, only: :show, param: :number
    resources :redactions, only: %i[create update destroy]
  end

  namespace :api do
    resources :documents, only: %i[create show] do
      resources :redactions, only: :create
    end
  end
end
