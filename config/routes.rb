Rails.application.routes.draw do
  namespace :api do
    namespace :public do
      resources :chat, only: [:create]
      resources :leads, only: [:create]
    end
  end
  devise_for :admins

  root to: redirect("/admins/sign_in")

  namespace :admin do
    get :me, to: "auth#me"
    root "dashboard#index"

    resources :enterprises, only: [ :index, :show ] do
      member do
        get :edit_billing
        patch :update_billing
        get :register_payment
        patch :register_payment, action: :update_register_payment
        patch :grant_trial
        patch :remove_trial
        patch :renew_trial
        patch :disable
      end
    end
    resources :users, only: [ :index, :show ]
    resources :projects, only: [ :index, :show ]
    resources :subscriptions, only: [ :index ] do
      member do
        patch :change_plan
      end
    end
    resources :plans, only: [ :index ]
    resources :payments, only: [ :index ]
    resources :feature_flags, only: [ :index, :edit, :update ]
    resources :metrics, only: [ :index ]
    resources :admin_logs, only: [ :index ]
  end

  get "up" => "rails/health#show", as: :rails_health_check
end
