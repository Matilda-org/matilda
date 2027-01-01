# Matilda agent notes

## Project

Ruby on Rails project management app. Uses Hotwire, Stimulus, Bootstrap, Sprockets, import maps.

## Environment

- Ruby version: see `.ruby-version`
- Install: `bundle install`
- Test: `bin/rails test`
- System test: `bin/rails test:system` (`test/system`, headless Chrome, no network: JS libraries are vendored in `vendor/javascript` and pages must not load scripts from a CDN; `HEADED=1` shows the browser). They cover the flows that live in JavaScript: a change to a Stimulus controller there comes with its system test. The AI is always stubbed (`with_chat_answer`)

## API

- JSON API under `/api/v1` (`app/controllers/api/v1`), authenticated with a per-user API key (`X-API-Key` header). The key authenticates a real user, so `Users::Policy` checks and the `only_data_projects_as_member` scoping apply to API requests too.
- Users generate/regenerate their key from their profile page ("Rigenera API Key", which shows the new key once alongside the MCP endpoint); the key is shown only once. Connection parameters for `/mcp` (endpoint URL and Bearer auth header) are always accessible without revealing the key via "Connessione MCP" in the profile dropdown, the AI assistant header (`bi-plug`), and Strumenti → Integrazioni.
- Project notes can be created via `POST /api/v1/projects/:id/logs` (policy `projects_manage_logs`, `content` is rich text HTML, `date` defaults to today).
- OpenAPI spec lives in `config/openapi/v1.yaml`, served at `/api/v1/openapi` with Swagger UI at `/api/v1/docs`. Swagger UI is served by the app (`public/swagger-ui-<version>`, untouched copy of `swagger-ui-dist`). A test (`test/controllers/api/v1/docs_test.rb`) fails if a route is missing from the spec — update the YAML when adding endpoints.

## Tasks

- Comment activity does NOT touch a task's `updated_at`; the `unresolved` flag tracks it instead (true when the last comment is not the assignee's).
- `unresolved`, `tasks_comments_count` and `last_comment_user_id` on `tasks` are denormalized by `Tasks::Comment` (see `sync_task_comment_state`), so task cards render comment info without a query per card. `unresolved` is API-only: the card shows the comment count and the last author instead.

## Credentials

- `credentials.last_viewed_at` tracks the last time anyone opened a credential ("Visualizza"). Written by `Credential#log_view!` via `update_column`, so it never touches `updated_at` (which means "last edit") and never purges the views cache.
- Logging runs in a `before_action` on `CredentialsController#actions`, *before* `caches_action`, otherwise a cached response would skip it. It ignores requests carrying `X-Sec-Purpose: prefetch`, and the "Visualizza" link sets `data-turbo-prefetch="false"` so hovering it neither tracks a view nor serves the next click from Turbo's prefetch cache (which would skip the request, and the tracking with it).
- Cards show a colored badge (`stale_view_color` / `last_view_label`: never seen or older than `STALE_URGENT_DAYS` = danger, older than `STALE_WARNING_DAYS` = warning) and the index has a "Meno usate" sort (`least_recently_viewed`, never-seen first). Badge staleness is bounded by the hourly action-cache key.
- Per-user view history stays separate (`User#log_credential` → `users_logs`).

## CRM (contacts / campaigns / communications)

- Three models: `Contact` (anagrafica), `Campaign`, `Communication` (the contact↔campaign relation, unique per pair) + `Communications::Log` (rich text notes on a communication, `has_rich_text :content`). Sections mirror the Projects structure (explicit routes, `actions` modal dispatcher).
- The whole section is gated by the single `crm` policy (like `settings`/`tools`). One "Crm" nav dropdown (Dashboard `/crm` + Contatti + Campagne); `CrmController#index` is the summary dashboard (stats, active campaigns, to-send / waiting lists).
- Contacts and campaigns are archivable like projects (`archived` boolean, archive/unarchive policies and actions, index filter defaults to non-archived, dark card when archived). Contact cards only show `Communication.ongoing` badges (to_send/sent).
- `Communication` states are forward-only (`Communication::TRANSITIONS`): `to_send → sent → lost|won`. Moving to `sent` confirms and stores `sent_date`; closing stores `closed_date`. No going back — delete and recreate instead. Each step runs once from its own state (`mark_sent`/`mark_closed` refuse to rewrite a confirmed date and add the error to the record), and follow-ups are dated records (`Communications::FollowUp`, `follow_ups_count` is their counter cache) registered only while `sent`, listed in the communication detail overlay and undoable one by one.
- API: contacts and campaigns are readable (plus contact creation and communication enqueuing), and `/api/v1/communications/:id` exposes a communication with its state transitions (`send`, `close`, `follow_up`) and its notes (`logs` GET/POST, `logs/:log_id` DELETE) and its follow-ups (`follow_up` POST, `follow_ups/:follow_up_id` DELETE). Note content is rich text: `as_json(with_content: true)` opts into the HTML, same pattern as `Task`.
- Campaign show is a 4-column board (`campaigns/_kanban`, `c-comm-board*`, no drag) with a segmented distribution bar; each column reads in its own order (`Communication.board_order`: oldest queued/waiting first, latest outcomes on top) and cards show how long a sent one has been silent (`days_since_last_activity`: from the send or the latest follow-up, whichever is newer — warning after `SILENCE_WARNING_DAYS`, danger after `SILENCE_URGENT_DAYS`). A silent communication is flagged on its card, counted in the board stats and gets an alert in the overlay with the two ways out (sollecita / registra esito).
- Board cards carry no menu: the whole card opens the detail overlay, which holds every action (send, outcome, follow-up, delete) plus the state timeline and the Follow-up / Note tabs. In the Note tab the notes read as a `c-timeline` and the Trix composer is anchored at the bottom, outside the scroller (only the timeline scrolls) — Trix inside a scrolling container makes the scroll glitch.
- Editing follow-ups or notes answers with turbo streams replacing both the `action` frame (the overlay stays open on the tab the action came from, via `@active_tab`) and the `campaign-kanban` frame.
- `Project belongs_to :contact` (optional, `dependent: :nullify` on the contact side). Contact select in the project form, "Progetti" module with link/unlink on the contact page (policy `contacts_edit`). Project cards show the contact via `Project#cached_contact_name` (Rails-cache, invalidated on contact rename/destroy and on `contact_id` change).

## AI assistant

- Every AI call must be started explicitly by a user (button click, chat message): never from page load, callbacks, jobs, crons or webhooks, so no token is spent unless someone asks for it. AI endpoints are POST only, so Turbo prefetch (GET on hover) can never trigger them.
- Any service via ruby_llm. Provider, base URL, API key and model are chosen in the settings and live in `Vectorsearch::Service` (`PROVIDERS`, validation, saving); `Vectorsearch.chat` is the only place that builds the chat: always build it there. Settings go through a per-call `RubyLLM.context`, and `Vectorsearch.configured?` decides whether the AI is shown.
- Default: OpenAI (Responses API) with `CHAT_MODEL`; the other providers need an explicit model. "Altro" (`openai_compatible`) uses the OpenAI provider with chat completions on its own URL.
- The stored key must never reach another service: changing provider or URL requires entering it again (`Vectorsearch::Service#update`), the form never prints it, and `Service.current` reads all the settings with one uncached query (not `Setting.get`), so key and provider always match. The key setting is still named `vectorsearch_openai_key` whatever the provider, to keep existing installations working without a migration.
- Reasoning is turned off only for the models that allow it. The temperature is sent only when the RubyLLM registry says the model accepts it (or OpenAI with reasoning off), never to Gemini. Models missing from the registry get neither.
- JSON answers (`Vectorsearch.ask(json: true)`): only OpenAI gets a forced format, for every provider the object is extracted by `Vectorsearch.parse_json`, so the instructions must ask for a JSON object.
- Tool classes declare functions with `define_function`/`property` (`VectorsearchTools::Definition`); `#ruby_llm_tools` turns each function into a `RubyLLM::Tool` bound to the instance. A function that raises answers the model with `{ error: }` instead of breaking the turn, and a blank final answer becomes the error message, so the chat never shows an empty bubble.
- Chat assistant & MCP server: `Mcp::Server` (`app/models/mcp/server.rb`) exposes `VectorsearchTools::QueryDatabaseTool` (reads) + `VectorsearchTools::ActionsTool` (writes) over JSON-RPC 2.0, enforcing the same policies as the controllers (`VectorsearchTools::Access`). External clients reach it over Streamable HTTP at `/mcp` (`McpController`, stateless, cookie-free, `Origin`-checked, authenticated via `Authorization: Bearer <api_key>` or `X-API-Key: <api_key>` in `Mcp::Auth`) where writes run directly after checks and expose MCP tool `annotations` (`readOnlyHint` / `destructiveHint`). Inside the portal, `Vectorsearch#send_message` connects to the same MCP server via `Mcp::Client` (`RubyLLM::MCP` over `Mcp::Transport`) with `propose_writes: true`. Read results are capped at `RESULTS_LIMIT` rows (tool results are re-sent on every step of the loop); prefer a new filter on an existing tool over a new tool, since every tool schema is sent with every request.
- Portal writes are never run by the model: in `propose: true` mode, `ActionsTool` checks the request and stores a proposal in the user's cache namespace (`Vectorsearch.action_cache_key`), the chat shows it as "Conferma" / "Annulla" buttons and `Vectorsearch#confirm_action` runs it without AI, re-running the checks (`Vectorsearch#reject_action` dismisses it). Labels are built from the stored data, so the button shows exactly what will run. This is the guard against prompt injection from pages fetched by `BrowserWebTool`.
- Project actions: `projects_create` (the user joins as member), `projects_update` (only the given fields, budget included), `projects_duplicate` and `projects_log_create` (policy `projects_manage_logs`). The time budget only takes the values of `Project::BUDGET_TIMES`, the options of the project form select, so editing the project from the form never overwrites it. A board never belongs to more than one project, so the duplicate clones each board as a new empty one (same columns and automations, no tasks) and copies contact, folder and members; members and boards follow `projects_manage_members` / `projects_manage_procedures`.
- Task actions mirror `TasksController`: `tasks_update` (`tasks_edit`), `tasks_uncomplete`, `tasks_track` (manual track as the confirming user), `tasks_check` (sets the given state, never toggles). `tasks_move` follows `ProceduresController#move_item_action` (`procedures_edit`, `accessible_procedures`, `Procedures::Item#move` so the status automations run) and only moves within the board the task is in; the task read output carries board, status and checklist IDs for it.
- CRM actions mirror the API: `crm_contact_create`, `crm_communication_create` (enqueue), `crm_communication_send` / `crm_communication_close` (forward-only via `mark_sent` / `mark_closed`; the label says it cannot be undone).
- Form helpers (`VectorsearchController`: checklist, url → post, CRM communication draft, text → task, text/image → contact) use `Vectorsearch.ask` (single call, `json: true` for structured output) and answer JSON to small Stimulus controllers. UI shows them only when `Vectorsearch.configured?`.
- Tests stub `Vectorsearch.ask` (see `test/controllers/vectorsearch_controller_test.rb`) or send the real ruby_llm requests to a local server (`LlmServerHelper`, see `test/models/vectorsearch/service_test.rb`, which covers every provider): no network calls.

## Conventions

- Ruby strings use double quotes.
- Prefer Bootstrap utility classes and existing shared partials.
- Keep accessibility attributes on icon-only controls.
- JavaScript follows Standard Style: no semicolons, single quotes, 2-space indent.

## Security and access

- Policy-gated markup uses `policy_guard('policy')` (renders `hidden` when the session user lacks the policy). Broadcast renders have no session user: the helper falls back to the client-side `user-policies` controller. The controllers still enforce every policy.
- Each `actions` modal dispatcher is gated by a `before_action` declared *before* `caches_action`, so cached responses are gated too. Records are looked up through `query_projects_for_policy` / `query_tasks_for_policy` / `query_procedures_for_policy` (membership limit).
- `caches_action` keys include a digest of the user's policies (`current_cache_action_path`).
- Shared partials (`shared/card`, `shared/page-header`, `shared/page-card`, `shared/feedback`) escape `title`/`subtitle`: pass `link_to`/`safe_join` output for HTML, never interpolated strings.
- CSP is enforced (`config/initializers/content_security_policy.rb`): no inline scripts or `on*=` handlers; use Stimulus, or `javascript_tag nonce: true` when unavoidable.
- Sessions: `sign_in`/`sign_out` in `ApplicationController`; the cookie carries `users.session_version`, bumped on every password change so old sessions die.
- 2FA (TOTP, Google Authenticator) is mandatory for web sessions: `login_action` only sets a 10-minute `otp_pending` cookie and `AuthenticationController#otp` asks the code (or shows the QR setup when `otp_enabled_at` is blank). `User#valid_session?` rejects sessions of users without a completed setup. Lost phone: `users_edit_password` admins reset it (`reset_otp_action`, bumps `session_version`). API key auth is not affected. Gated by `config.x.require_otp`: off in development (password-only login, `REQUIRE_OTP=1` to turn it back on), on everywhere else.
- `GET /jobsrun` requires `JOBS_TOKEN` (header `X-Jobs-Token` or `token` param) when that env var is set.

## UI conventions

- Theme: light (default), dark or system, chosen from the user menu on the dashboard and kept in the browser only (`localStorage.theme`, `theme` controller). An inline script in the layout sets `data-bs-theme` before the stylesheet, so no page flashes. Components never use fixed colors: surfaces are `--app-surface` / `--app-page-bg` / `--app-input-bg`, brand-colored text and outlines are `--app-ink` (`--bs-primary` is only for fills under white text), the navbar and card header gradient is `--app-brand-from` / `--app-brand-to`, veils are `--app-shade-rgb`, neutrals are `--bs-gray-*`. `_dark.scss` gives them the dark values and holds the few exceptions.
- Detail modals pass `addressable: true` to `shared/action-container`: their url is mirrored in `?modal=` and reopened on load.
- Reversible actions skip the confirm modal and offer an undo in `shared/feedback` (`undo: { label:, href: }`); `shared/confirmer` takes `danger: true` for destructive ones; `shared/destroyer` (type "ELIMINA") is reserved for records with cascades.
- Form fields with model validations use `field_error_class` / `field_error_feedback` (`FormErrorsHelper`) for per-field Bootstrap errors; required labels get `form-label required` (CSS asterisk). Forms with collapsed sections attach `form-reveal` (`invalid->form-reveal#reveal:capture`) so an invalid field inside a closed collapse is opened and focused.
- Cross-section search lives in `GlobalSearch` (policy scopes passed in by the caller): the navbar palette (`GET /search`, `global-search` controller) and the results page (`GET /search/results`) share it. The navbar field is the only search input; the dashboard never changes while searching.
- User page (`users/show`): "Task assegnati" is always the first column. On the dashboard (own page) the user picks the other two and their order ("Personalizza dashboard", `users.dashboard_columns`, catalog in `User::DASHBOARD_COLUMNS`, optional `policy` per column); on another user's profile they are fixed (`UsersController#visible_columns`): tracked time and projects for who manages users (`User#manages_users?`), shared and other projects for everyone else, always within `query_tasks_for_policy` / `query_projects_for_policy`. A new column needs an entry in the catalog, its data in `column_data` and its card in `UsersHelper`.
- Index bulk actions: `shared/page-index` takes `bulk: { path:, policy:, archive_policy:, unarchive_policy:, move_href:, move_policy: }` for a selection mode (`bulk-select` controller: "Seleziona" toggle, card checkboxes, sticky action bar). The POST endpoint (`projects/bulk-action`, `contacts/bulk-action`, `BulkActions` concern) takes `ids[]` + `operation`, scopes and checks policies like the single-record actions, ignores ids not visible and answers with a feedback carrying the reverse operation as undo. Bulk archiving still asks for confirmation first (`archive_confirm_href`, a `shared/confirmer` modal), by product choice, unlike single reversible actions. Selection clears on every `page-index` frame reload.
