# frozen_string_literal: true

# Navbar search: `index` is the palette with a few grouped matches per section,
# `results` the page with the full list. Not cached: results must follow edits
# right away and each query string would be its own cache entry anyway.
class SearchController < ApplicationController
  PALETTE_LIMIT = 5

  before_action :validate_session_user!

  def index
    @global_search = global_search(limit: PALETTE_LIMIT)
    @results = load_results(except: :projects_archived)

    render layout: false
  end

  def results
    @_navbar = "search"
    @global_search = global_search
    @results = load_results
    @session_user.log_search(@global_search.search) if @results.except(:projects_archived).values.any?(&:any?)
  end

  private

  def load_results(except: nil)
    results = @global_search.results.except(except)
    # Boards show their project in the result row
    results[:procedures] = results[:procedures].includes(:project) if results[:procedures]
    results.transform_values(&:load_async)
  end

  def global_search(**options)
    GlobalSearch.new(params[:q],
      user: @session_user,
      projects: query_projects_for_policy,
      tasks: query_tasks_for_policy,
      procedures: query_procedures_for_policy,
      **options
    )
  end
end
