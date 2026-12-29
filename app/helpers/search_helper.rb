# frozen_string_literal: true

module SearchHelper
  # Sections of the results, in order. Each one says where a result opens and
  # which secondary line goes under its title.
  def search_groups(query)
    projects = {
      key: :projects, label: "Progetti", icon: nav_icon("projects"), frame: "_top",
      href: ->(r) { projects_show_path(r) },
      title: ->(r) { r.name },
      meta: ->(r) { [ search_highlight(r.code, query), r.year, r.cached_contact_name.presence ] }
    }

    [
      projects,
      {
        key: :tasks, label: "Task", icon: nav_icon("tasks"), frame: "action",
        href: ->(r) { tasks_actions_path(type: "show", id: r.id) },
        title: ->(r) { r.title },
        meta: lambda { |r|
          deadline = search_deadline(r)
          [
            r.cached_project_name.presence,
            deadline && tag.span(deadline[:label], class: [ "c-global-search__deadline", ("is-overdue" if deadline[:overdue]) ])
          ]
        }
      },
      {
        key: :procedures, label: "Board", icon: nav_icon("procedures"), frame: "_top",
        href: ->(r) { procedures_show_path(r) },
        title: ->(r) { r.name },
        meta: ->(r) { [ r.project&.name || "Board generale", pluralize(r.items_count, "elemento", plural: "elementi") ] }
      },
      {
        key: :credentials, label: "Credenziali", icon: nav_icon("credentials"), frame: "action",
        href: ->(r) { credentials_actions_path(type: "show", id: r.id) },
        title: ->(r) { r.name },
        meta: ->(r) { [ r.last_view_label ] }
      },
      projects.merge(key: :projects_archived, label: "Progetti archiviati")
    ]
  end

  # The user's latest searches, drawn as one more section of the palette
  def search_recent_group
    {
      key: :recent, label: "Ricerche recenti", icon: tag.i(class: "bi bi-clock-history"), frame: "_top",
      href: ->(value) { search_results_path(q: value) },
      title: ->(value) { value }
    }
  end

  # Marks the searched text inside a result label (escaped, case-insensitive)
  def search_highlight(text, query)
    return text.to_s if text.blank? || query.blank?

    highlight(text.to_s, query, highlighter: '<mark class="c-global-search__match">\1</mark>')
  end

  # Short deadline label for task results: relative when close, a date otherwise
  def search_deadline(task)
    return nil unless task.deadline

    days = (task.deadline - Date.today).to_i
    label = if days.zero?
      "Oggi"
    elsif days == 1
      "Domani"
    elsif days == -1
      "Ieri"
    else
      l(task.deadline, format: "%d %b")
    end

    { label: label, overdue: days.negative? && !task.completed }
  end
end
