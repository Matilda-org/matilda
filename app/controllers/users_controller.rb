# frozen_string_literal: true

# UsersController.
class UsersController < ApplicationController
  before_action :validate_session_user!
  before_action do
    @_navbar = "users"
  end
  before_action :user_finder_for_show, only: :show

  caches_action :index, cache_path: -> { current_cache_action_path }, layout: false
  def index
    return unless validate_policy!("users_index")

    query = User.all
    query = query.where("LOWER(name) LIKE :search OR LOWER(surname) LIKE :search OR LOWER(email) LIKE :search", search: "%#{params[:search].downcase}%") unless params[:search].blank?
    query = query.order(surname: :asc, name: :asc)
    @users = paginate_query(query)
  end

  caches_action :show, cache_path: -> { current_cache_action_path }, layout: false
  def show
    return unless @_is_dashboard || validate_policy!("users_show")

    # Same data limits as the task and project pages, on the other users too
    tasks = query_tasks_for_policy.where(user_id: @user.id).not_completed
    @tasks_projects = Project.joins(:tasks).where(tasks: { id: tasks.select(:id) }).includes(folders_item: :folder).select("projects.*, COUNT(tasks.id) AS _total_tasks").group("projects.id").sort_by { |p| p._total_tasks }.reverse
    @tasks = sorted_tasks(tasks.includes(:project, :procedures_as_item))
    @tasks = @tasks.where(project_id: params[:tasks_project_id]) if params[:tasks_project_id].present?

    @columns = visible_columns.index_with { |column| column_data(column) }
  end

  # Gate the modal dispatcher before caches_action, so cached responses are gated too
  before_action :authorize_actions, only: :actions
  caches_action :actions, cache_path: -> { current_cache_action_path }, layout: false
  def actions
    @type = params[:type]
    @user = params[:id].present? ? User.find(params[:id]) : User.new

    return render "users/actions/create" if @type == "create"
    return render "users/actions/edit" if @type == "edit"
    return render "users/actions/edit_policies" if @type == "edit-policies"
    return render "users/actions/regenerate_password" if @type == "regenerate-password"
    return render "users/actions/regenerate_api_key" if @type == "regenerate-api-key"
    return render "users/actions/mcp" if @type == "mcp"
    return render "users/actions/reset_otp" if @type == "reset-otp"
    return render "users/actions/destroy" if @type == "destroy"
    return render "users/actions/dashboard_columns" if @type == "dashboard-columns"

    render partial: "shared/action-error"
  end

  def create_action
    return unless validate_policy!("users_create")

    password = SecureRandom.hex(8).upcase
    @user = User.new(user_params.merge(password: password, password_confirmation: password))
    return render "users/actions/create" unless @user.save

    render partial: "shared/action-feedback", locals: {
      title: "Nuovo utente",
      turbo_frame: "page-index",
      feedback_args: {
        title: "Utente creato",
        subtitle: "L'utente #{ERB::Util.h(@user.complete_name)} è stato creato con successo. La sua password di accesso è <b>#{ERB::Util.h(password)}</b>.".html_safe,
        render_content: "users/shared/card",
        render_content_args: { user: @user },
        type: "success"
      }
    }
  end

  def edit_action
    return unless validate_policy!("users_edit")
    return unless user_finder

    return render "users/actions/edit" unless @user.update(user_params)

    render partial: "shared/action-feedback", locals: {
      title: "Modifica profilo",
      turbo_frame: "page-header",
      feedback_args: {
        title: "Profilo aggiornato",
        subtitle: "Il profilo di #{@user.complete_name} è stato aggiornato con successo.",
        render_content: "users/shared/card",
        render_content_args: { user: @user },
        type: "success"
      }
    }
  end

  def edit_policies_action
    return unless validate_policy!("users_edit_policies")
    return unless user_finder

    return render "users/actions/edit" unless @user.update_policies(params.permit(policies: [])[:policies])

    render partial: "shared/action-feedback", locals: {
      title: "Modifica permessi",
      turbo_frame: "page-header",
      feedback_args: {
        title: "Permessi utente aggiornati",
        subtitle: "I permessi di #{@user.complete_name} sono stati aggiornati con successo.",
        type: "success"
      }
    }
  end

  def destroy_action
    return unless validate_policy!("users_destroy")
    return unless user_finder

    @user.destroy

    render partial: "shared/action-feedback", locals: {
      title: "Elimina utente",
      turbo_frame: "_top",
      feedback_args: {
        title: "Utente eliminato",
        subtitle: "L'utente #{@user.complete_name} è stato eliminato e non potrà più accedere.",
        type: "success"
      }
    }
  end

  def regenerate_password_action
    return unless validate_policy!("users_edit_password")
    return unless user_finder

    password = SecureRandom.hex(8).upcase
    @user.update(password: password, password_confirmation: password)

    render partial: "shared/action-feedback", locals: {
      title: "Rigenera password",
      turbo_frame: "_top",
      feedback_args: {
        title: "Password rigenerata",
        subtitle: "La password di #{ERB::Util.h(@user.complete_name)} è stata rigenerata con successo. La nuova password è <b>#{ERB::Util.h(password)}</b>.".html_safe,
        type: "success"
      }
    }
  end

  # Lost phone recovery: only an admin (same trust level as passwords) can
  # reset the 2FA. The user is signed out and sets it up again at next login.
  def reset_otp_action
    return unless validate_policy!("users_edit_password")
    return unless user_finder

    @user.reset_otp!

    render partial: "shared/action-feedback", locals: {
      title: "Reimposta verifica in due passaggi",
      turbo_frame: "_top",
      feedback_args: {
        title: "Verifica in due passaggi reimpostata",
        subtitle: "#{@user.complete_name} dovrà configurare di nuovo l'app di autenticazione al prossimo accesso.",
        type: "success"
      }
    }
  end

  # Regenerate the personal API key: allowed on your own profile, or on other
  # users with the users_edit_password policy (same trust level as passwords).
  # The key is shown only here, right after generation (never stored in views).
  def regenerate_api_key_action
    return unless user_finder
    return redirect_to(root_path) unless @user.id == @session_user_id || @session_user.policy?("users_edit_password")

    @user.regenerate_api_key

    render partial: "shared/action-feedback", locals: {
      title: "Rigenera API Key",
      turbo_frame: "_top",
      feedback_args: {
        title: "API Key rigenerata",
        subtitle: "La nuova API Key di #{ERB::Util.h(@user.complete_name)} è pronta per API REST e server MCP.",
        render_content: "users/shared/mcp-config",
        render_content_args: { user: @user, api_key: @user.api_key },
        type: "success"
      }
    }
  end

  # DASHBOARD
  ################################################################################

  def dashboard_columns_action
    return render "users/actions/dashboard_columns" unless @session_user.update(dashboard_columns: params.permit(columns: [])[:columns].to_a)

    render partial: "shared/action-feedback", locals: {
      title: "Personalizza dashboard",
      turbo_frame: "_top",
      feedback_args: {
        title: "Dashboard aggiornata",
        subtitle: "Le colonne scelte sono visibili su tutti i tuoi dispositivi.",
        type: "success"
      }
    }
  end

  # PREFERS
  ################################################################################

  def toggle_prefer_action
    prefer = @session_user.users_prefers.find_by(resource_id: params[:resource_id], resource_type: params[:resource_type])
    if prefer
      prefer.destroy

      render partial: "shared/action-feedback", locals: {
        title: "Rimuovi preferito",
        turbo_frame: "_top",
        feedback_args: {
          title: "Preferito rimosso",
          subtitle: "Hai tolto il preferito.",
          type: "success"
        }
      }
    else
      @session_user.users_prefers.create(resource_id: params[:resource_id], resource_type: params[:resource_type])

      render partial: "shared/action-feedback", locals: {
        title: "Aggiungi preferito",
        turbo_frame: "_top",
        feedback_args: {
          title: "Preferito aggiunto",
          subtitle: "Hai aggiunto il preferito.",
          type: "success"
        }
      }
    end
  end

  private

  # Columns after the assigned tasks: chosen by the user on their dashboard,
  # fixed on a profile, where only who manages the users sees the tracked time
  def visible_columns
    return @user.visible_dashboard_columns if @_is_dashboard

    @session_user.manages_users? ? %w[tracks projects] : %w[projects_shared projects_others]
  end

  def column_data(column)
    case column
    when "tracks" then recent_tracks
    when "projects" then active_projects
    when "projects_shared" then active_projects.select { |project| @session_user.projects_as_member_ids.include?(project.id) }
    when "projects_others" then active_projects.reject { |project| @session_user.projects_as_member_ids.include?(project.id) }
    when "followed" then sorted_tasks(Task.not_completed.where(id: @user.tasks_followers.select(:task_id)))
    when "unresolved" then sorted_tasks(@user.tasks.not_completed.where(unresolved: true))
    when "posts" then Post.with_attached_image.order(created_at: :desc).limit(10)
    when "crm" then { to_send: Communication.to_send_queue, waiting: Communication.waiting_queue }
    end
  end

  def active_projects
    @active_projects ||= @user.projects_as_member.not_archived.where(id: query_projects_for_policy.select(:id))
      .order(name: :asc).sort_by { |project| project.user_prefer?(@session_user) ? -1 : 1 }
  end

  def recent_tracks
    tracks = @user.tasks_tracks.includes(task: :project).where(start_at: 6.days.ago.beginning_of_day..Time.current.end_of_day)
    @_is_dashboard ? tracks : tracks.where(task_id: query_tasks_for_policy.select(:id))
  end

  def sorted_tasks(tasks)
    tasks.includes(:tasks_checks).order(deadline: :asc, alghoritmic_order: :asc, title: :asc)
  end

  # Own profile actions (edit, password, API key) need no policy; anything else
  # on another user needs users_show, creating one needs users_create
  def authorize_actions
    return if params[:id].present? && params[:id].to_s == @session_user_id.to_s

    validate_policy!(params[:id].present? ? "users_show" : "users_create")
  end

  def user_params
    params.permit(:name, :surname, :email, :description, :image_profile)
  end

  def user_finder
    return true if @user

    # HACK: Save a query
    if @session_user_id == params[:id]&.to_i
      @user = @session_user
      return true
    end

    @user = User.find_by(id: params[:id])
    unless @user
      flash[:danger] = "Utente non trovato"
      redirect_to users_path
      return false
    end

    true
  end

  def user_finder_for_show
    return unless user_finder

    @_is_dashboard = @user.id == @session_user_id
    @_navbar = "dashboard" if @_is_dashboard
  end
end
