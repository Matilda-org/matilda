Rails.application.routes.draw do
  root "application#index"
  get "service-worker.js", to: "application#serviceworker", as: "serviceworker"
  get "/up", to: "application#up", as: "up"
  get "cacheclear", to: "application#cacheclear", as: "cacheclear"
  get "jobsrun", to: "application#jobsrun", as: "jobsrun"

  # Authentication
  get "authentication/login", to: "authentication#login", as: "authentication_login"
  get "authentication/recover-password", to: "authentication#recover_password", as: "authentication_recover_password"
  get "authentication/update-password/:id", to: "authentication#update_password", as: "authentication_update_password"
  post "authentication/login-action", to: "authentication#login_action", as: "authentication_login_action"
  get "authentication/otp", to: "authentication#otp", as: "authentication_otp"
  post "authentication/otp-action", to: "authentication#otp_action", as: "authentication_otp_action"
  post "authentication/recover-password-action", to: "authentication#recover_password_action", as: "authentication_recover_password_action"
  post "authentication/update-password-action/:id", to: "authentication#update_password_action", as: "authentication_update_password_action"
  get "authentication/logout", to: "authentication#logout", as: "authentication_logout"
  get "authentication/first-run", to: "authentication#first_run", as: "authentication_first_run"
  post "authentication/first-run-action", to: "authentication#first_run_action", as: "authentication_first_run_action"

  # Search (navbar palette)
  get "search", to: "search#index", as: "search"
  get "search/results", to: "search#results", as: "search_results"

  # User
  get "users", to: "users#index", as: "users"
  get "users/show/:id", to: "users#show", as: "users_show"
  get "users/actions/:type", to: "users#actions", as: "users_actions"
  get "users/actions/:type/:id", to: "users#actions", as: "users_actions_id"
  post "users/create-action", to: "users#create_action", as: "users_create_action"
  post "users/edit-action/:id", to: "users#edit_action", as: "users_edit_action"
  post "users/edit-policies-action/:id", to: "users#edit_policies_action", as: "users_edit_policies_action"
  post "users/regenerate-password-action/:id", to: "users#regenerate_password_action", as: "users_regenerate_password_action"
  post "users/regenerate-api-key-action/:id", to: "users#regenerate_api_key_action", as: "users_regenerate_api_key_action"
  post "users/reset-otp-action/:id", to: "users#reset_otp_action", as: "users_reset_otp_action"
  post "users/destroy-action/:id", to: "users#destroy_action", as: "users_destroy_action"
  post "users/dashboard-columns-action", to: "users#dashboard_columns_action", as: "users_dashboard_columns_action"
  post "users/toggle-prefer-action", to: "users#toggle_prefer_action", as: "users_toggle_prefer_action"

  # Project
  get "projects", to: "projects#index", as: "projects"
  get "projects/show/:id", to: "projects#show", as: "projects_show"
  get "projects/show-attachment/:id", to: "projects#show_attachment", as: "projects_show_attachment"
  get "projects/show-log/:id", to: "projects#show_log", as: "projects_show_log"
  get "projects/actions/:type", to: "projects#actions", as: "projects_actions"
  get "projects/actions/:type/:id", to: "projects#actions", as: "projects_actions_id"
  post "projects/create-action", to: "projects#create_action", as: "projects_create_action"
  post "projects/edit-action/:id", to: "projects#edit_action", as: "projects_edit_action"
  post "projects/archive-action/:id", to: "projects#archive_action", as: "projects_archive_action"
  post "projects/unarchive-action/:id", to: "projects#unarchive_action", as: "projects_unarchive_action"
  post "projects/destroy-action/:id", to: "projects#destroy_action", as: "projects_destroy_action"
  post "projects/bulk-action", to: "projects#bulk_action", as: "projects_bulk_action"
  post "projects/add-procedure-action/:id", to: "projects#add_procedure_action", as: "projects_add_procedure_action"
  post "projects/add-procedures-item-action/:id", to: "projects#add_procedures_item_action", as: "projects_add_procedures_item_action"
  post "projects/add-member-action/:id", to: "projects#add_member_action", as: "projects_add_member_action"
  post "projects/edit-member-action/:id/:member_id", to: "projects#edit_member_action", as: "projects_edit_member_action"
  post "projects/remove-member-action/:id/:member_id", to: "projects#remove_member_action", as: "projects_remove_member_action"
  post "projects/add-log-action/:id", to: "projects#add_log_action", as: "projects_add_log_action"
  post "projects/edit-log-action/:id/:log_id", to: "projects#edit_log_action", as: "projects_edit_log_action"
  post "projects/share-log-action/:id/:log_id", to: "projects#share_log_action", as: "projects_share_log_action"
  post "projects/unshare-log-action/:id/:log_id", to: "projects#unshare_log_action", as: "projects_unshare_log_action"
  post "projects/remove-log-action/:id/:log_id", to: "projects#remove_log_action", as: "projects_remove_log_action"
  post "projects/pin-log-action/:id/:log_id", to: "projects#pin_log_action", as: "projects_pin_log_action"
  post "projects/unpin-log-action/:id/:log_id", to: "projects#unpin_log_action", as: "projects_unpin_log_action"
  post "projects/add-attachment-action/:id", to: "projects#add_attachment_action", as: "projects_add_attachment_action"
  post "projects/edit-attachment-action/:id/:attachment_id", to: "projects#edit_attachment_action", as: "projects_edit_attachment_action"
  post "projects/remove-attachment-action/:id/:attachment_id", to: "projects#remove_attachment_action", as: "projects_remove_attachment_action"
  get "projects/:folder_id", to: "projects#index", as: "projects_for_folder"

  # Procedure
  get "procedures", to: "procedures#index", as: "procedures"
  get "procedures/show/:id", to: "procedures#show", as: "procedures_show"
  get "procedures/actions/:type", to: "procedures#actions", as: "procedures_actions"
  get "procedures/actions/:type/:id", to: "procedures#actions", as: "procedures_actions_id"
  post "procedures/create-action", to: "procedures#create_action", as: "procedures_create_action"
  post "procedures/edit-action/:id", to: "procedures#edit_action", as: "procedures_edit_action"
  post "procedures/archive-action/:id", to: "procedures#archive_action", as: "procedures_archive_action"
  post "procedures/unarchive-action/:id", to: "procedures#unarchive_action", as: "procedures_unarchive_action"
  post "procedures/toggle-show-archived-projects-action/:id", to: "procedures#toggle_show_archived_projects_action", as: "procedures_toggle_show_archived_projects_action"
  post "procedures/remove-archived-projects-action/:id", to: "procedures#remove_archived_projects_action", as: "procedures_remove_archived_projects_action"
  post "procedures/clone-action/:id", to: "procedures#clone_action", as: "procedures_clone_action"
  post "procedures/destroy-action/:id", to: "procedures#destroy_action", as: "procedures_destroy_action"
  post "procedures/add-status-action/:id", to: "procedures#add_status_action", as: "procedures_add_status_action"
  post "procedures/edit-status-action/:id/:status_id", to: "procedures#edit_status_action", as: "procedures_edit_status_action"
  post "procedures/edit-status-assignments-action/:id/:status_id", to: "procedures#edit_status_assignments_action", as: "procedures_edit_status_assignments_action"
  post "procedures/remove-status-action/:id/:status_id", to: "procedures#remove_status_action", as: "procedures_remove_status_action"
  post "procedures/move-status-action/:id/:status_id", to: "procedures#move_status_action", as: "procedures_move_status_action"
  post "procedures/duplicate-status-action/:id/:status_id", to: "procedures#duplicate_status_action", as: "procedures_duplicate_status_action"
  post "procedures/toggle-status-automation-action/:id/:status_id", to: "procedures#toggle_status_automation_action", as: "procedures_toggle_status_automation_action"
  post "procedures/take-tasks-to-status-action/:id/:status_id", to: "procedures#take_tasks_to_status_action", as: "procedures_take_tasks_to_status_action"
  post "procedures/add-item-action/:id", to: "procedures#add_item_action", as: "procedures_add_item_action"
  post "procedures/edit-item-action/:id/:item_id", to: "procedures#edit_item_action", as: "procedures_edit_item_action"
  post "procedures/remove-item-action/:id/:item_id", to: "procedures#remove_item_action", as: "procedures_remove_item_action"
  post "procedures/move-item-action/:id/:item_id", to: "procedures#move_item_action", as: "procedures_move_item_action"

  # CRM dashboard
  get "crm", to: "crm#index", as: "crm"

  # Contacts (CRM)
  get "contacts", to: "contacts#index", as: "contacts"
  get "contacts/show/:id", to: "contacts#show", as: "contacts_show"
  get "contacts/actions/:type", to: "contacts#actions", as: "contacts_actions"
  get "contacts/actions/:type/:id", to: "contacts#actions", as: "contacts_actions_id"
  post "contacts/create-action", to: "contacts#create_action", as: "contacts_create_action"
  post "contacts/edit-action/:id", to: "contacts#edit_action", as: "contacts_edit_action"
  post "contacts/destroy-action/:id", to: "contacts#destroy_action", as: "contacts_destroy_action"
  post "contacts/archive-action/:id", to: "contacts#archive_action", as: "contacts_archive_action"
  post "contacts/unarchive-action/:id", to: "contacts#unarchive_action", as: "contacts_unarchive_action"
  post "contacts/bulk-action", to: "contacts#bulk_action", as: "contacts_bulk_action"
  post "contacts/link-project-action/:id", to: "contacts#link_project_action", as: "contacts_link_project_action"
  post "contacts/unlink-project-action/:id/:project_id", to: "contacts#unlink_project_action", as: "contacts_unlink_project_action"

  # Campaigns (CRM)
  get "campaigns", to: "campaigns#index", as: "campaigns"
  get "campaigns/show/:id", to: "campaigns#show", as: "campaigns_show"
  get "campaigns/actions/:type", to: "campaigns#actions", as: "campaigns_actions"
  get "campaigns/actions/:type/:id", to: "campaigns#actions", as: "campaigns_actions_id"
  post "campaigns/create-action", to: "campaigns#create_action", as: "campaigns_create_action"
  post "campaigns/edit-action/:id", to: "campaigns#edit_action", as: "campaigns_edit_action"
  post "campaigns/destroy-action/:id", to: "campaigns#destroy_action", as: "campaigns_destroy_action"
  post "campaigns/archive-action/:id", to: "campaigns#archive_action", as: "campaigns_archive_action"
  post "campaigns/unarchive-action/:id", to: "campaigns#unarchive_action", as: "campaigns_unarchive_action"
  post "campaigns/add-communication-action/:id", to: "campaigns#add_communication_action", as: "campaigns_add_communication_action"
  post "campaigns/send-communication-action/:id/:communication_id", to: "campaigns#send_communication_action", as: "campaigns_send_communication_action"
  post "campaigns/close-communication-action/:id/:communication_id", to: "campaigns#close_communication_action", as: "campaigns_close_communication_action"
  post "campaigns/follow-up-communication-action/:id/:communication_id", to: "campaigns#follow_up_communication_action", as: "campaigns_follow_up_communication_action"
  post "campaigns/remove-communication-follow-up-action/:id/:communication_id/:follow_up_id", to: "campaigns#remove_communication_follow_up_action", as: "campaigns_remove_communication_follow_up_action"
  post "campaigns/remove-communication-action/:id/:communication_id", to: "campaigns#remove_communication_action", as: "campaigns_remove_communication_action"
  post "campaigns/add-communication-log-action/:id/:communication_id", to: "campaigns#add_communication_log_action", as: "campaigns_add_communication_log_action"
  post "campaigns/remove-communication-log-action/:id/:communication_id/:log_id", to: "campaigns#remove_communication_log_action", as: "campaigns_remove_communication_log_action"

  # Posts
  get "posts", to: "posts#index", as: "posts"
  get "posts/actions/:type", to: "posts#actions", as: "posts_actions"
  post "posts/create-action", to: "posts#create_action", as: "posts_create_action"
  post "posts/edit-action/:id", to: "posts#edit_action", as: "posts_edit_action"
  post "posts/destroy-action/:id", to: "posts#destroy_action", as: "posts_destroy_action"

  # Task
  get "tasks", to: "tasks#index", as: "tasks"
  get "tasks/show/:id", to: "tasks#show", as: "tasks_show"
  get "tasks/actions/:type", to: "tasks#actions", as: "tasks_actions"
  get "tasks/actions/:type/:id", to: "tasks#actions", as: "tasks_actions_id"
  post "tasks/create-action", to: "tasks#create_action", as: "tasks_create_action"
  post "tasks/edit-action/:id", to: "tasks#edit_action", as: "tasks_edit_action"
  post "tasks/update-field-action/:id", to: "tasks#update_field_action", as: "tasks_update_field_action"
  post "tasks/destroy-action/:id", to: "tasks#destroy_action", as: "tasks_destroy_action"
  post "tasks/complete-action/:id", to: "tasks#complete_action", as: "tasks_complete_action"
  post "tasks/postpone-action/:id", to: "tasks#postpone_action", as: "tasks_postpone_action"
  post "tasks/move-action/:id", to: "tasks#move_action", as: "tasks_move_action"
  post "tasks/uncomplete-action/:id", to: "tasks#uncomplete_action", as: "tasks_uncomplete_action"
  post "tasks/start-track-action/:id", to: "tasks#start_track_action", as: "tasks_start_track_action"
  post "tasks/ping-track-action/:id/:track_id", to: "tasks#ping_track_action", as: "tasks_ping_track_action"
  post "tasks/end-track-action/:id/:track_id", to: "tasks#end_track_action", as: "tasks_end_track_action"
  post "tasks/add-track-action/:id", to: "tasks#add_track_action", as: "tasks_add_track_action"
  post "tasks/toggle-check-action/:id/:check_id", to: "tasks#toggle_check_action", as: "tasks_toggle_check_action"
  post "tasks/create-comment-action/:id", to: "tasks#create_comment_action", as: "tasks_create_comment_action"
  post "tasks/destroy-comment-action/:id/:comment_id", to: "tasks#destroy_comment_action", as: "tasks_destroy_comment_action"
  get "tasks/resume-per-inputdate", to: "tasks#resume_per_inputdate", as: "tasks_resume_per_inputdate"
  get "tasks/tracks", to: "tasks#tracks", as: "tasks_tracks"
  post "tasks/destroy-track-action/:track_id", to: "tasks#destroy_track_action", as: "tasks_destroy_track_action"
  post "tasks/update-track-date-action/:track_id", to: "tasks#update_track_date_action", as: "tasks_update_track_date_action"

  # Credentials
  get "credentials", to: "credentials#index", as: "credentials"
  get "credentials/actions/:type", to: "credentials#actions", as: "credentials_actions"
  get "credentials/actions/:type/:id", to: "credentials#actions", as: "credentials_actions_id"
  post "credentials/set-phrase-action", to: "credentials#set_phrase_action", as: "credentials_set_phrase_action"
  post "credentials/create-action", to: "credentials#create_action", as: "credentials_create_action"
  post "credentials/edit-action/:id", to: "credentials#edit_action", as: "credentials_edit_action"
  post "credentials/destroy-action/:id", to: "credentials#destroy_action", as: "credentials_destroy_action"
  get "credentials/:folder_id", to: "credentials#index", as: "credentials_for_folder"

  # Folders
  get "folders", to: "folders#index", as: "folders"
  get "folders/show/:id", to: "folders#show", as: "folders_show"
  get "folders/actions/:type", to: "folders#actions", as: "folders_actions"
  get "folders/actions/:type/:id", to: "folders#actions", as: "folders_actions_id"
  post "folders/create-action", to: "folders#create_action", as: "folders_create_action"
  post "folders/edit-action/:id", to: "folders#edit_action", as: "folders_edit_action"
  post "folders/destroy-action/:id", to: "folders#destroy_action", as: "folders_destroy_action"
  post "folders/manage-resource-action", to: "folders#manage_resource_action", as: "folders_manage_resource_action"

  # Settings
  get "settings", to: "settings#index", as: "settings"
  post "settings/edit-infos-action", to: "settings#edit_infos_action", as: "settings_edit_infos_action"
  post "settings/edit-functionalities-action", to: "settings#edit_functionalities_action", as: "settings_edit_functionalities_action"
  post "settings/edit-vectorsearch-action", to: "settings#edit_vectorsearch_action", as: "settings_edit_vectorsearch_action"
  post "settings/edit-slack-action", to: "settings#edit_slack_action", as: "settings_edit_slack_action"
  post "settings/reset-action", to: "settings#reset_action", as: "settings_reset_action"

  # Tools
  get "tools", to: "tools#index", as: "tools"
  get "project_risks", to: "tools#project_risks", as: "tools_project_risks"
  get "projects_without_procedures", to: "tools#projects_without_procedures", as: "tools_projects_without_procedures"
  get "projects_tasks_tracking", to: "tools#projects_tasks_tracking", as: "tools_projects_tasks_tracking"

  # Slack
  post "slack/search-project-attachment", to: "slack#search_project_attachment", as: "slack_search_project_attachment"
  post "slack/search-project-log", to: "slack#search_project_log", as: "slack_search_project_log"

  # Vectorsearch
  get "vectorsearch/chat", to: "vectorsearch#chat", as: "vectorsearch_chat"
  post "vectorsearch/send-message", to: "vectorsearch#send_message", as: "vectorsearch_send_message"
  post "vectorsearch/clear-messages", to: "vectorsearch#clear_messages", as: "vectorsearch_clear_messages"
  post "vectorsearch/confirm-action", to: "vectorsearch#confirm_action", as: "vectorsearch_confirm_action"
  post "vectorsearch/reject-action", to: "vectorsearch#reject_action", as: "vectorsearch_reject_action"
  post "vectorsearch/text-to-checklist", to: "vectorsearch#text_to_checklist", as: "vectorsearch_text_to_checklist"
  post "vectorsearch/url-to-data", to: "vectorsearch#url_to_data", as: "vectorsearch_url_to_data"
  post "vectorsearch/communication-draft", to: "vectorsearch#communication_draft", as: "vectorsearch_communication_draft"
  post "vectorsearch/text-to-task", to: "vectorsearch#text_to_task", as: "vectorsearch_text_to_task"
  post "vectorsearch/text-to-contact", to: "vectorsearch#text_to_contact", as: "vectorsearch_text_to_contact"

  # MCP Server (Streamable HTTP)
  post "mcp", to: "mcp#create", as: "mcp"
  get "mcp", to: "mcp#show"
  delete "mcp", to: "mcp#destroy"

  # APIs
  ##

  namespace :api do
    namespace :v1 do
      # documentation (public, no api key required)
      get "docs", to: "docs#index"
      get "openapi", to: "docs#openapi", defaults: { format: "yaml" }

      get "me", to: "users#me"
      resources :users, only: [ :index, :show ]
      resources :projects, only: [ :index, :show, :create ] do
        member do
          get :logs
          post :logs, action: :create_log
        end
      end
      resources :tasks, only: [ :index, :show, :create, :update, :destroy ] do
        member do
          post :complete
          post :uncomplete
          post :comments, action: :create_comment
        end
      end
      resources :tracks, only: [ :index ]
      resources :procedures, only: [ :index, :show ]
      resources :posts, only: [ :index, :create ]
      resources :contacts, only: [ :index, :show, :create ]
      resources :campaigns, only: [ :index, :show ] do
        member do
          post :communications, action: :create_communication
        end
      end
      resources :communications, only: [ :show ] do
        member do
          post :send, action: :mark_sent
          post :close, action: :mark_closed
          post :follow_up
          delete "follow_ups/:follow_up_id", action: :destroy_follow_up, as: "remove_follow_up"
          get :logs
          post :logs, action: :create_log
          delete "logs/:log_id", action: :destroy_log, as: "log"
        end
      end
      resources :folders, only: [ :index, :show ]
    end
  end
end
