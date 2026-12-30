# Columns of the dashboard and of the user profile.
module UsersHelper
  COLUMN_TITLES = User::DASHBOARD_COLUMNS.transform_values { |column| column[:title] }.merge(
    "projects_shared" => "Progetti in comune",
    "projects_others" => "Altri progetti"
  ).freeze

  # Locals of the shared/page-card that shows a column next to the assigned tasks
  def user_column_card(column, data)
    { title: COLUMN_TITLES[column] }.merge(user_column_content(column, data))
  end

  # Actions of the user menu grouped by topic, only the ones the session user can
  # run. On the own page MCP setup and API key are always there.
  def user_menu_groups(user, dashboard:)
    own = user.id == @session_user.id
    edit, permissions, access, destroy = %w[users_edit users_edit_policies users_edit_password users_destroy].map { |policy| policy?(policy) }

    [
      [
        ({ type: "dashboard-columns", label: "Personalizza dashboard", icon: "layout-three-columns" } if dashboard),
        ({ type: "edit", label: "Modifica profilo", icon: "person" } if edit),
        ({ type: "edit-policies", label: "Modifica permessi", icon: "shield-check" } if permissions)
      ],
      [
        ({ type: "regenerate-password", label: "Rigenera password", icon: "key" } if access),
        ({ type: "reset-otp", label: "Reimposta 2FA", icon: "phone" } if access && user.otp_enabled?),
        ({ type: "mcp", label: "Connessione MCP", icon: "plug" } if access || own),
        ({ type: "regenerate-api-key", label: "Rigenera API Key", icon: "arrow-repeat" } if access || own)
      ],
      [
        ({ type: "destroy", label: "Elimina utente", icon: "trash", class: "text-danger" } if destroy)
      ]
    ].map(&:compact).reject(&:empty?)
  end

  private

  def user_column_content(column, data)
    case column
    when "tracks"
      { render_content: "users/shared/module-tracks", render_content_args: { tracks: data } }
        .merge(column_footer("Vai al tracking", tasks_tracks_path, "tasks_index"))
    when "projects", "projects_shared", "projects_others"
      { counter: data.length, render_content: "users/shared/module-projects", render_content_args: { projects: data, key: column.dasherize } }
        .merge(column_footer("Vai ai progetti", projects_path, "projects_index"))
    when "followed", "unresolved"
      { counter: data.length, counter_id: "module-tasks-#{column}-counter",
        render_content: "users/shared/module-tasks", render_content_args: { tasks: data, type: column } }
    when "posts"
      { render_content: "users/shared/module-posts", render_content_args: { posts: data } }
        .merge(column_footer("Vai alla bacheca", posts_path, "posts_index"))
    when "crm"
      { counter: data.values.sum(&:size), render_content: "users/shared/module-crm", render_content_args: data }
        .merge(column_footer("Vai al CRM", crm_path, "crm"))
    end
  end

  # Links to the full sections: on the dashboard only
  def column_footer(label, href, policy)
    return {} unless @_is_dashboard

    { render_footer: "users/shared/module-link-action", render_footer_args: { label: label, href: href, policy: policy } }
  end
end
