# Write tools of the chat assistant. Calling them writes nothing: each call
# stores a proposal and the user runs it with the "Conferma" button
# (Vectorsearch#confirm_action), which needs no AI call. The chat can also read
# web pages, so without the confirmation an instruction hidden in a page could
# act with the user's permissions.
class VectorsearchTools::ActionsTool
  include VectorsearchTools::Definition
  include VectorsearchTools::Access

  default_annotations readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: false

  ACTIONS = %w[
    projects_create projects_update projects_duplicate projects_log_create
    tasks_create tasks_update tasks_move tasks_complete tasks_uncomplete tasks_comment tasks_track tasks_check
    crm_contact_create crm_communication_create crm_communication_send crm_communication_close crm_communication_log_create crm_follow_up_create
  ].freeze
  PROPOSAL_TTL = 1.day
  PROJECT_FIELDS = %i[name year code description contact_id budget_management budget_money budget_time].freeze
  PROJECT_FIELD_LABELS = { name: "nome", year: "anno", code: "codice", description: "descrizione", contact_id: "contatto", budget_management: "gestione budget", budget_money: "budget economico", budget_time: "budget tempo" }.freeze
  CONTACT_FIELD_LABELS = { name: "nome", vat_number: "partita IVA", email: "email", phone: "telefono", website: "sito", address: "indirizzo", description: "descrizione" }.freeze

  # proposals stored during this run, shown as buttons under the answer
  attr_reader :proposals

  def initialize(user, propose: true)
    @user = user
    @propose = propose
    @proposals = []
    @last_action_failed = false
  end

  # Runs a confirmed proposal (or a direct external MCP write). Checks run
  # again: permissions or data may have changed since the proposal.
  def execute(type, data)
    return fail_action("Azione non valida") unless ACTIONS.include?(type.to_s)

    error = send("check_#{type}", data)
    return fail_action(error) if error

    send("perform_#{type}", data)
  end

  # Invokes an action for MCP tools/call and reports [text, is_error].
  def mcp_call(type, data)
    @last_action_failed = false
    result = public_send(type, data)
    [ result, @last_action_failed ]
  end

  # Projects
  ##

  define_function :projects_create,
    description: "Propose a new project, the user confirms it. To start from an existing project use projects_duplicate",
    direct_description: "Create a new project. To start from an existing project use projects_duplicate" do
    property :name, type: "string", description: "Project name", required: true
    property :year, type: "integer", description: "Project year", required: true
    property :code, type: "string", description: "Project code (generated when missing)", required: false
    property :description, type: "string", description: "Project description (max 255 characters)", required: false
    property :contact_id, type: "integer", description: "CRM contact ID of the customer", required: false
    property :budget_management, type: "boolean", description: "Enable the budget management", required: false
    property :budget_money, type: "integer", description: "Money budget in euro", required: false
    property :budget_hours, type: "integer", description: "Time budget in hours (a working day is 8 hours)", enum: Project::BUDGET_TIMES.map { |seconds| seconds / 3600 }, required: false
  end

  def projects_create(data)
    dispatch(:projects_create, data)
  end

  define_function :projects_update,
    description: "Propose changes to a project, only the given fields change, the user confirms it",
    direct_description: "Update a project, only the given fields change" do
    property :project_id, type: "integer", description: "Project ID", required: true
    property :name, type: "string", description: "New project name", required: false
    property :year, type: "integer", description: "New project year", required: false
    property :code, type: "string", description: "New project code", required: false
    property :description, type: "string", description: "New project description (max 255 characters)", required: false
    property :contact_id, type: "integer", description: "New CRM contact ID", required: false
    property :budget_management, type: "boolean", description: "Enable the budget management", required: false
    property :budget_money, type: "integer", description: "Money budget in euro", required: false
    property :budget_hours, type: "integer", description: "Time budget in hours (a working day is 8 hours)", enum: Project::BUDGET_TIMES.map { |seconds| seconds / 3600 }, required: false
  end

  def projects_update(data)
    dispatch(:projects_update, data)
  end

  define_function :projects_duplicate,
    description: "Propose a new project similar to an existing one: same contact, folder and members, and a new empty copy of each of its boards (same columns, no tasks). The user confirms it",
    direct_description: "Duplicate an existing project: copies contact, folder and members, and creates a new empty copy of each of its boards (same columns, no tasks)" do
    property :source_project_id, type: "integer", description: "ID of the project to copy", required: true
    property :name, type: "string", description: "New project name", required: true
    property :year, type: "integer", description: "New project year (default: the source one)", required: false
    property :code, type: "string", description: "New project code (generated when missing)", required: false
    property :description, type: "string", description: "New project description (default: the source one)", required: false
  end

  def projects_duplicate(data)
    dispatch(:projects_duplicate, data)
  end

  define_function :projects_log_create,
    description: "Propose a note on a project, the user confirms it",
    direct_description: "Create a note on a project" do
    property :project_id, type: "integer", description: "Project ID", required: true
    property :title, type: "string", description: "Note title", required: true
    property :content, type: "string", description: "Note text", required: false
    property :date, type: "string", description: "Note date (YYYY-MM-DD, default: today)", required: false
  end

  def projects_log_create(data)
    dispatch(:projects_log_create, data)
  end

  # Tasks
  ##

  define_function :tasks_create,
    description: "Propose a new task (use task also for reminder, to-dos ecc.), the user confirms it",
    direct_description: "Create a new task (use task also for reminders, to-dos, etc.)" do
    property :user_id, type: "integer", description: "Assignee user ID", required: true
    property :title, type: "string", description: "Task title", required: true
    property :deadline, type: "string", description: "Task deadline (YYYY-MM-DD)", required: false
    property :checklist, type: "string", description: "Task checklist items (JSON array of strings)", required: false
    property :procedure_id, type: "integer", description: "Board ID where the task should be created (require also procedure_status_id)", required: false
    property :procedure_status_id, type: "integer", description: "Board status ID where the task should be created", required: false
  end

  def tasks_create(data)
    dispatch(:tasks_create, data)
  end

  define_function :tasks_complete,
    description: "Propose to mark a task as completed, the user confirms it",
    direct_description: "Mark a task as completed" do
    property :task_id, type: "integer", description: "Task ID", required: true
  end

  def tasks_complete(data)
    dispatch(:tasks_complete, data)
  end

  define_function :tasks_update,
    description: "Propose changes to a task, only the given fields change, the user confirms it",
    direct_description: "Update a task, only the given fields change" do
    property :task_id, type: "integer", description: "Task ID", required: true
    property :title, type: "string", description: "New task title", required: false
    property :deadline, type: "string", description: "New task deadline (YYYY-MM-DD)", required: false
    property :user_id, type: "integer", description: "New assignee user ID", required: false
    property :time_estimate_minutes, type: "integer", description: "New time estimate in minutes", required: false
  end

  def tasks_update(data)
    dispatch(:tasks_update, data)
  end

  define_function :tasks_move,
    description: "Propose to move a task to another status (column) of the board it is in, the user confirms it. The status automations run as when moving the card by hand",
    direct_description: "Move a task to another status (column) of the board it is in. The status automations run as when moving the card by hand" do
    property :task_id, type: "integer", description: "Task ID", required: true
    property :procedure_status_id, type: "integer", description: "ID of the target board status", required: true
  end

  def tasks_move(data)
    dispatch(:tasks_move, data)
  end

  define_function :tasks_uncomplete,
    description: "Propose to reopen a completed task, the user confirms it",
    direct_description: "Reopen a completed task" do
    property :task_id, type: "integer", description: "Task ID", required: true
  end

  def tasks_uncomplete(data)
    dispatch(:tasks_uncomplete, data)
  end

  define_function :tasks_track,
    description: "Propose to log time worked by the user on a task, the user confirms it",
    direct_description: "Log time worked by the user on a task" do
    property :task_id, type: "integer", description: "Task ID", required: true
    property :minutes, type: "integer", description: "Time worked in minutes", required: true
    property :date, type: "string", description: "Day of the work (YYYY-MM-DD, default: today)", required: false
  end

  def tasks_track(data)
    dispatch(:tasks_track, data)
  end

  define_function :tasks_check,
    description: "Propose to check or uncheck an item of a task checklist, the user confirms it",
    direct_description: "Check or uncheck an item of a task checklist" do
    property :task_id, type: "integer", description: "Task ID", required: true
    property :check_id, type: "integer", description: "Checklist item ID", required: true
    property :checked, type: "boolean", description: "true to check the item, false to uncheck it", required: true
  end

  def tasks_check(data)
    dispatch(:tasks_check, data)
  end

  define_function :tasks_comment,
    description: "Propose a comment on a task, the user confirms it",
    direct_description: "Add a comment on a task" do
    property :task_id, type: "integer", description: "Task ID", required: true
    property :content, type: "string", description: "Comment text (markdown)", required: true
  end

  def tasks_comment(data)
    dispatch(:tasks_comment, data)
  end

  # CRM
  ##

  define_function :crm_contact_create,
    description: "Propose a new CRM contact (customer or lead), the user confirms it",
    direct_description: "Create a new CRM contact (customer or lead)" do
    property :name, type: "string", description: "Contact name", required: true
    property :vat_number, type: "string", description: "VAT number", required: false
    property :email, type: "string", description: "Email", required: false
    property :phone, type: "string", description: "Phone", required: false
    property :website, type: "string", description: "Website", required: false
    property :address, type: "string", description: "Address", required: false
    property :description, type: "string", description: "Description (max 255 characters)", required: false
  end

  def crm_contact_create(data)
    dispatch(:crm_contact_create, data)
  end

  define_function :crm_communication_create,
    description: "Propose to add a contact to a CRM campaign (a new communication to send), the user confirms it",
    direct_description: "Add a contact to a CRM campaign (a new communication to send)" do
    property :campaign_id, type: "integer", description: "Campaign ID", required: true
    property :contact_id, type: "integer", description: "Contact ID", required: true
  end

  def crm_communication_create(data)
    dispatch(:crm_communication_create, data)
  end

  define_function :crm_communication_send,
    description: "Propose to mark a CRM communication as sent, the user confirms it. It cannot be undone",
    direct_description: "Mark a CRM communication as sent. It cannot be undone",
    annotations: { destructiveHint: true } do
    property :communication_id, type: "integer", description: "Communication ID", required: true
    property :date, type: "string", description: "Send date (YYYY-MM-DD, default: today)", required: false
  end

  def crm_communication_send(data)
    dispatch(:crm_communication_send, data)
  end

  define_function :crm_communication_close,
    description: "Propose to register the outcome of a sent CRM communication, the user confirms it. It cannot be undone",
    direct_description: "Register the outcome of a sent CRM communication. It cannot be undone",
    annotations: { destructiveHint: true } do
    property :communication_id, type: "integer", description: "Communication ID", required: true
    property :outcome, type: "string", description: "won or lost", enum: %w[won lost], required: true
    property :date, type: "string", description: "Outcome date (YYYY-MM-DD, default: today)", required: false
  end

  def crm_communication_close(data)
    dispatch(:crm_communication_close, data)
  end

  define_function :crm_communication_log_create,
    description: "Propose a note on a CRM communication, the user confirms it",
    direct_description: "Add a note on a CRM communication" do
    property :communication_id, type: "integer", description: "Communication ID", required: true
    property :content, type: "string", description: "Note text", required: true
  end

  def crm_communication_log_create(data)
    dispatch(:crm_communication_log_create, data)
  end

  define_function :crm_follow_up_create,
    description: "Propose to register a follow-up (reminder sent today) on a sent CRM communication, the user confirms it",
    direct_description: "Register a follow-up (reminder sent today) on a sent CRM communication" do
    property :communication_id, type: "integer", description: "Communication ID", required: true
  end

  def crm_follow_up_create(data)
    dispatch(:crm_follow_up_create, data)
  end

  private

  def dispatch(type, data)
    @propose ? propose(type, data) : execute(type, data)
  end

  def fail_action(message)
    @last_action_failed = true
    message
  end

  def propose(type, data)
    error = send("check_#{type}", data)
    return fail_action(error) if error

    id = SecureRandom.hex(8)
    label = send("label_#{type}", data)
    Rails.cache.write(Vectorsearch.action_cache_key(@user.id, id), { type: type.to_s, data: data, label: label }, expires_in: PROPOSAL_TTL)
    @proposals << { id: id, label: label }

    "Azione proposta: #{label}. Non è ancora eseguita: l'utente deve confermarla con il pulsante sotto la tua risposta."
  end

  # Checks: nil when the action can run, otherwise the reason for the model
  ##

  def check_projects_create(data)
    return "Non hai i permessi per creare progetti" unless @user.policy?("projects_create")
    return "Contatto CRM non trovato" if data[:contact_id].present? && !Contact.exists?(data[:contact_id])
    return budget_error(data) if budget_error(data)

    project_errors(Project.new(project_attributes(data)))
  end

  def check_projects_update(data)
    return "Non hai i permessi per modificare i progetti" unless @user.policy?("projects_edit")
    project = accessible_projects.find_by(id: data[:project_id])
    return "Progetto non trovato" unless project
    return "Nessuna modifica indicata" if project_attributes(data).empty?
    return "Contatto CRM non trovato" if data[:contact_id].present? && !Contact.exists?(data[:contact_id])
    return budget_error(data) if budget_error(data)

    project.assign_attributes(project_attributes(data))
    project_errors(project)
  end

  def check_projects_duplicate(data)
    return "Non hai i permessi per creare progetti" unless @user.policy?("projects_create")
    source = accessible_projects.find_by(id: data[:source_project_id])
    return "Progetto da copiare non trovato" unless source

    project_errors(Project.new(duplicate_attributes(source, data)))
  end

  def check_projects_log_create(data)
    return "Non hai i permessi per aggiungere note ai progetti" unless @user.policy?("projects_manage_logs")
    return "Progetto non trovato" unless accessible_projects.exists?(data[:project_id])
    return "Il titolo della nota è obbligatorio" if data[:title].blank?

    "Data non valida, usa il formato YYYY-MM-DD" if data[:date].present? && !valid_date?(data[:date])
  end

  def check_tasks_create(data)
    return "Non hai i permessi per creare task" unless @user.policy?("tasks_create")
    return "Il titolo del task è obbligatorio" if data[:title].blank?
    return "Utente assegnatario non trovato" unless User.exists?(data[:user_id])
    return "Scadenza non valida, usa il formato YYYY-MM-DD" if data[:deadline].present? && !valid_date?(data[:deadline])
    return "La checklist deve essere un array JSON di stringhe" unless parse_checklist(data[:checklist])
    return nil if data[:procedure_id].blank?

    procedure = Procedure.find_by(id: data[:procedure_id])
    return "Board non trovata" unless procedure
    return "Stato della board non trovato" unless procedure.procedures_statuses.exists?(data[:procedure_status_id])
    # a member-restricted user can only file tasks on boards of projects they can access
    "Non hai i permessi per creare task su questa board" if restricted_to_member_projects? && !accessible_projects.exists?(procedure.project_id)
  end

  def check_tasks_complete(data)
    return "Non hai i permessi per completare task" unless @user.policy?("tasks_complete")
    task = accessible_tasks.find_by(id: data[:task_id])
    return "Task non trovato" unless task

    "Il task è già completato" if task.completed
  end

  def check_tasks_update(data)
    return "Non hai i permessi per modificare i task" unless @user.policy?("tasks_edit")
    task = accessible_tasks.find_by(id: data[:task_id])
    return "Task non trovato" unless task
    return "Nessuna modifica indicata" if task_attributes(data).empty?
    return "Utente assegnatario non trovato" if data[:user_id].present? && !User.exists?(data[:user_id])
    return "Scadenza non valida, usa il formato YYYY-MM-DD" if data[:deadline].present? && !valid_date?(data[:deadline])
    return "La stima non può essere negativa" if data[:time_estimate_minutes].to_i.negative?

    task.assign_attributes(task_attributes(data))
    "Task non valido: #{task.errors.full_messages.to_sentence}" unless task.valid?
  end

  # same policy and board scope as ProceduresController#move_item_action
  def check_tasks_move(data)
    return "Non hai i permessi per spostare i task nelle board" unless @user.policy?("procedures_edit")
    task = accessible_tasks.find_by(id: data[:task_id])
    return "Task non trovato" unless task
    status = Procedures::Status.find_by(id: data[:procedure_status_id])
    return "Stato della board non trovato" unless status && accessible_procedures.exists?(status.procedure_id)

    item = task.procedures_items.find_by(procedure_id: status.procedure_id)
    return "Il task non si trova nella board di questo stato" unless item

    "Il task è già in questo stato" if item.procedures_status_id == status.id
  end

  def check_tasks_uncomplete(data)
    return "Non hai i permessi per riaprire i task" unless @user.policy?("tasks_uncomplete")
    task = accessible_tasks.find_by(id: data[:task_id])
    return "Task non trovato" unless task

    "Il task non è completato" unless task.completed
  end

  def check_tasks_comment(data)
    return "Non hai i permessi per commentare i task" unless @user.policy?("tasks_comment")
    return "Task non trovato" unless accessible_tasks.exists?(data[:task_id])

    "Il commento non può essere vuoto" if data[:content].blank?
  end

  def check_tasks_track(data)
    return "Non hai i permessi per registrare il tempo sui task" unless @user.policy?("tasks_track")
    return "Task non trovato" unless accessible_tasks.exists?(data[:task_id])
    return "La durata deve essere tra 1 e 1440 minuti" unless data[:minutes].to_i.between?(1, 24 * 60)
    return "Data non valida, usa il formato YYYY-MM-DD" if data[:date].present? && !valid_date?(data[:date])

    "Non si registra tempo su giorni futuri" if data[:date].present? && Date.iso8601(data[:date]).future?
  end

  def check_tasks_check(data)
    return "Non hai i permessi per spuntare la checklist" unless @user.policy?("tasks_check")
    task = accessible_tasks.find_by(id: data[:task_id])
    return "Task non trovato" unless task
    check = task.tasks_checks.find_by(id: data[:check_id])
    return "Voce della checklist non trovata" unless check

    "La voce è già #{check.checked ? 'spuntata' : 'da fare'}" if check.checked == !!data[:checked]
  end

  def check_crm_contact_create(data)
    return "Non hai i permessi per usare il CRM" unless can_access_crm?

    contact = Contact.new(contact_attributes(data))
    "Contatto non valido: #{contact.errors.full_messages.to_sentence}" unless contact.valid?
  end

  def check_crm_communication_create(data)
    return "Non hai i permessi per usare il CRM" unless can_access_crm?
    return "Campagna non trovata" unless Campaign.exists?(data[:campaign_id])
    return "Contatto non trovato" unless Contact.exists?(data[:contact_id])

    communication = Communication.new(campaign_id: data[:campaign_id], contact_id: data[:contact_id])
    "Comunicazione non valida: #{communication.errors.full_messages.to_sentence}" unless communication.valid?
  end

  def check_crm_communication_send(data)
    return "Non hai i permessi per usare il CRM" unless can_access_crm?
    communication = Communication.find_by(id: data[:communication_id])
    return "Comunicazione non trovata" unless communication
    return "Data non valida, usa il formato YYYY-MM-DD" if data[:date].present? && !valid_date?(data[:date])

    "La comunicazione è già stata inviata" unless communication.to_send?
  end

  def check_crm_communication_close(data)
    return "Non hai i permessi per usare il CRM" unless can_access_crm?
    communication = Communication.find_by(id: data[:communication_id])
    return "Comunicazione non trovata" unless communication
    return "Esito non valido: usa won o lost" unless %w[won lost].include?(data[:outcome])
    return "Data non valida, usa il formato YYYY-MM-DD" if data[:date].present? && !valid_date?(data[:date])

    "L'esito si registra solo su comunicazioni inviate" unless communication.sent?
  end

  def check_crm_communication_log_create(data)
    return "Non hai i permessi per usare il CRM" unless can_access_crm?
    return "Comunicazione non trovata" unless Communication.exists?(data[:communication_id])

    "La nota non può essere vuota" if data[:content].blank?
  end

  def check_crm_follow_up_create(data)
    return "Non hai i permessi per usare il CRM" unless can_access_crm?
    communication = Communication.find_by(id: data[:communication_id])
    return "Comunicazione non trovata" unless communication

    "I follow-up si registrano solo su comunicazioni inviate" unless communication.sent?
  end

  # Labels: built from the stored data, not from the model's text, so the
  # button shows exactly what will run
  ##

  def label_projects_create(data)
    [ "crea il progetto «#{data[:name]}» (#{data[:year]})", *project_field_labels(project_attributes(data).except(:name, :year)) ].join(", ")
  end

  def label_projects_update(data)
    project = Project.find(data[:project_id])
    "modifica il progetto «#{project.name}»: #{project_field_labels(project_attributes(data)).join(', ')}"
  end

  def label_projects_duplicate(data)
    source = Project.find(data[:source_project_id])
    attributes = duplicate_attributes(source, data)
    copies = duplicate_copies(source)

    [
      "crea il progetto «#{attributes[:name]}» (#{attributes[:year]}) copiando «#{source.name}»",
      ("contatto #{source.contact.name}" if source.contact),
      ("cartella #{source.folder.name}" if source.folder),
      ("#{copies.join(' e ')}" if copies.any?)
    ].compact.join(", ")
  end

  def label_projects_log_create(data)
    [
      "aggiungi la nota «#{data[:title]}» al progetto «#{Project.find(data[:project_id]).name}»",
      ("del #{Date.parse(data[:date]).strftime('%d/%m/%Y')}" if data[:date].present?),
      ("«#{data[:content].truncate(200)}»" if data[:content].present?)
    ].compact.join(", ")
  end

  def label_tasks_create(data)
    procedure = Procedure.find_by(id: data[:procedure_id]) if data[:procedure_id].present?
    checklist = parse_checklist(data[:checklist])

    [
      "crea il task «#{data[:title]}» assegnato a #{User.find(data[:user_id]).complete_name}",
      ("scadenza #{Date.parse(data[:deadline]).strftime('%d/%m/%Y')}" if data[:deadline].present?),
      ("board #{procedure.name}" if procedure),
      ("#{checklist.size} voci di checklist" if checklist.any?)
    ].compact.join(", ")
  end

  def label_tasks_complete(data)
    "completa il task «#{Task.find(data[:task_id]).title}»"
  end

  def label_tasks_update(data)
    changes = task_attributes(data).map do |field, value|
      case field
      when :title then "titolo «#{value.truncate(100)}»"
      when :deadline then "scadenza #{Date.parse(value).strftime('%d/%m/%Y')}"
      when :user_id then "assegnato a #{User.find(value).complete_name}"
      when :time_estimate then "stima #{duration_label(value)}"
      end
    end
    "modifica il task «#{Task.find(data[:task_id]).title}»: #{changes.join(', ')}"
  end

  def label_tasks_move(data)
    status = Procedures::Status.includes(:procedure).find(data[:procedure_status_id])
    "sposta il task «#{Task.find(data[:task_id]).title}» nello stato «#{status.title}» della board #{status.procedure.name}"
  end

  def label_tasks_uncomplete(data)
    "riapri il task «#{Task.find(data[:task_id]).title}»"
  end

  def label_tasks_comment(data)
    "commenta il task «#{Task.find(data[:task_id]).title}»: «#{data[:content].truncate(200)}»"
  end

  def label_tasks_track(data)
    "registra #{duration_label(data[:minutes].to_i * 60)} di lavoro sul task «#{Task.find(data[:task_id]).title}» per il #{action_date(data).strftime('%d/%m/%Y')}"
  end

  def label_tasks_check(data)
    task = Task.find(data[:task_id])
    check = task.tasks_checks.find(data[:check_id])
    "#{data[:checked] ? 'spunta' : 'togli la spunta a'} la voce «#{check.text}» del task «#{task.title}»"
  end

  def label_crm_contact_create(data)
    details = contact_attributes(data).except(:name).map { |field, value| "#{CONTACT_FIELD_LABELS[field]} «#{value.truncate(100)}»" }
    [ "crea il contatto «#{data[:name]}»", *details ].join(", ")
  end

  def label_crm_communication_create(data)
    "aggiungi #{Contact.find(data[:contact_id]).name} alla campagna #{Campaign.find(data[:campaign_id]).name}, da inviare"
  end

  def label_crm_communication_send(data)
    "segna come inviata il #{action_date(data).strftime('%d/%m/%Y')} la comunicazione #{communication_name(data)} (non si può annullare)"
  end

  def label_crm_communication_close(data)
    outcome = Communication.status_string(data[:outcome]).downcase
    "registra l'esito «#{outcome}» del #{action_date(data).strftime('%d/%m/%Y')} sulla comunicazione #{communication_name(data)} (non si può annullare)"
  end

  def label_crm_communication_log_create(data)
    "aggiungi una nota alla comunicazione #{communication_name(data)}: «#{data[:content].truncate(200)}»"
  end

  def label_crm_follow_up_create(data)
    "registra un follow-up con data di oggi sulla comunicazione #{communication_name(data)}"
  end

  # Performs: run only from #execute, after the checks
  ##

  def perform_projects_create(data)
    project = Project.new(project_attributes(data))
    saved = Project.transaction do
      next false unless project.save

      # like the form default: the creator joins the project, so a
      # member-restricted user can still see it
      project.projects_members.create!(user: @user, role: " - ")
      true
    end
    return fail_action("Progetto non creato: #{project.errors.full_messages.to_sentence}") unless saved

    "Progetto «#{project.name}» creato (ID: #{project.id}, codice #{project.code})."
  end

  def perform_projects_update(data)
    project = Project.find(data[:project_id])
    return fail_action("Progetto non modificato: #{project.errors.full_messages.to_sentence}") unless project.update(project_attributes(data))

    "Progetto «#{project.name}» aggiornato."
  end

  # Boards are never shared between projects: each one is cloned as a new,
  # empty board of the new project.
  def perform_projects_duplicate(data)
    source = Project.find(data[:source_project_id])
    project = Project.new(duplicate_attributes(source, data))

    saved = Project.transaction do
      next false unless project.save

      source.folder.folders_items.create!(resource: project) if source.folder
      members = copy_members?(source) ? source.projects_members : []
      members.each { |member| project.projects_members.create!(user_id: member.user_id, role: member.role) }
      project.projects_members.create!(user: @user, role: " - ") unless project.projects_members.exists?(user_id: @user.id)
      boards_to_copy(source).each { |board| project.procedures.new.clone(board, board.name) }
      true
    end
    return fail_action("Progetto non creato: #{project.errors.full_messages.to_sentence}") unless saved

    "Progetto «#{project.name}» creato copiando «#{source.name}» (ID: #{project.id}, codice #{project.code})."
  end

  def perform_projects_log_create(data)
    project = Project.find(data[:project_id])
    # rich text: simple_format keeps the line breaks and sanitizes the text
    log = project.projects_logs.create(
      title: data[:title],
      date: data[:date].presence || Date.today,
      content: (ActionController::Base.helpers.simple_format(data[:content]) if data[:content].present?),
      user: @user
    )
    return fail_action("Nota non salvata: #{log.errors.full_messages.to_sentence}") unless log.persisted?

    "Nota «#{log.title}» aggiunta al progetto «#{project.name}»."
  end

  def perform_tasks_create(data)
    task = Task.new(
      user_id: data[:user_id],
      title: data[:title],
      deadline: data[:deadline],
      tasks_checks_texts: parse_checklist(data[:checklist])
    )
    # same acceptance rule as TasksController#create_action
    task.accepted = false if Setting.get("functionalities_task_acceptance") && !@user.policy?("tasks_acceptance")

    # the board placement rolls back with the task
    saved = Task.transaction do
      next false unless task.save

      task.procedures_items.create!(procedure_id: data[:procedure_id], procedures_status_id: data[:procedure_status_id]) if data[:procedure_id].present?
      true
    end
    return fail_action("Task non creato: #{task.errors.full_messages.to_sentence}") unless saved

    "Task «#{task.title}» creato (ID: #{task.id})."
  end

  def perform_tasks_complete(data)
    task = Task.find(data[:task_id])
    return fail_action("Task non completato: #{task.errors.full_messages.to_sentence}") unless task.update(completed: true)

    "Task «#{task.title}» completato."
  end

  def perform_tasks_update(data)
    task = Task.find(data[:task_id])
    return fail_action("Task non modificato: #{task.errors.full_messages.to_sentence}") unless task.update(task_attributes(data))
    # same acceptance rule as TasksController#edit_action
    task.update(accepted: true) if @user.policy?("tasks_acceptance") && !task.accepted

    "Task «#{task.title}» aggiornato."
  end

  def perform_tasks_move(data)
    task = Task.find(data[:task_id])
    status = Procedures::Status.find(data[:procedure_status_id])
    item = task.procedures_items.find_by!(procedure_id: status.procedure_id)
    # on top of the column, like a card dropped there; the automations run inside #move
    return fail_action("Task non spostato: #{item.errors.full_messages.to_sentence}") unless item.move(status.id, 1)

    "Task «#{task.title}» spostato nello stato «#{status.title}»."
  end

  def perform_tasks_uncomplete(data)
    task = Task.find(data[:task_id])
    return fail_action("Task non riaperto: #{task.errors.full_messages.to_sentence}") unless task.update(completed: false)

    "Task «#{task.title}» riaperto."
  end

  def perform_tasks_track(data)
    task = Task.find(data[:task_id])
    duration = data[:minutes].to_i * 60
    task.add_manual_track!(user: @user, date: action_date(data), duration: duration)

    "Registrati #{duration_label(duration)} di lavoro sul task «#{task.title}»."
  end

  def perform_tasks_check(data)
    task = Task.find(data[:task_id])
    check = task.tasks_checks.find(data[:check_id])
    check.update!(checked: !!data[:checked])

    "Voce «#{check.text}» #{check.checked ? 'spuntata' : 'riaperta'}."
  end

  def perform_tasks_comment(data)
    task = Task.find(data[:task_id])
    comment = task.tasks_comments.create(content: data[:content], user_id: @user.id)
    return fail_action("Commento non salvato: #{comment.errors.full_messages.to_sentence}") unless comment.persisted?

    "Commento aggiunto al task «#{task.title}»."
  end

  def perform_crm_contact_create(data)
    contact = Contact.new(contact_attributes(data))
    return fail_action("Contatto non creato: #{contact.errors.full_messages.to_sentence}") unless contact.save

    "Contatto «#{contact.name}» creato (ID: #{contact.id})."
  end

  def perform_crm_communication_create(data)
    communication = Communication.new(campaign_id: data[:campaign_id], contact_id: data[:contact_id])
    return fail_action("Comunicazione non creata: #{communication.errors.full_messages.to_sentence}") unless communication.save

    "Comunicazione #{communication_name(communication_id: communication.id)} creata (ID: #{communication.id})."
  end

  def perform_crm_communication_send(data)
    communication = Communication.find(data[:communication_id])
    return fail_action("Comunicazione non inviata: #{communication.errors.full_messages.to_sentence}") unless communication.mark_sent(action_date(data))

    "Comunicazione #{communication_name(data)} segnata come inviata."
  end

  def perform_crm_communication_close(data)
    communication = Communication.find(data[:communication_id])
    return fail_action("Esito non registrato: #{communication.errors.full_messages.to_sentence}") unless communication.mark_closed(data[:outcome], action_date(data))

    "Esito «#{communication.status_string.downcase}» registrato sulla comunicazione #{communication_name(data)}."
  end

  def perform_crm_communication_log_create(data)
    communication = Communication.find(data[:communication_id])
    # rich text: simple_format keeps the line breaks and sanitizes the text
    log = communication.communications_logs.create(content: ActionController::Base.helpers.simple_format(data[:content]), user: @user)
    return fail_action("Nota non salvata: #{log.errors.full_messages.to_sentence}") unless log.persisted?

    "Nota aggiunta alla comunicazione #{communication_name(data)}."
  end

  def perform_crm_follow_up_create(data)
    communication = Communication.find(data[:communication_id])
    return fail_action("Follow-up non registrato: #{communication.errors.full_messages.to_sentence}") unless communication.register_follow_up(Date.today, @user)

    "Follow-up registrato sulla comunicazione #{communication_name(data)}."
  end

  # Helpers
  ##

  # only the fields the model gave, so an update leaves the others untouched
  def project_attributes(data)
    data = data.to_h.symbolize_keys
    data[:budget_time] = data[:budget_hours].to_i * 3600 if data[:budget_hours].present?
    data.slice(*PROJECT_FIELDS).compact
  end

  def task_attributes(data)
    {
      title: data[:title].presence,
      deadline: data[:deadline].presence,
      user_id: data[:user_id].presence,
      time_estimate: (data[:time_estimate_minutes].to_i * 60 unless data[:time_estimate_minutes].nil?)
    }.compact
  end

  def contact_attributes(data)
    data.to_h.symbolize_keys.slice(*CONTACT_FIELD_LABELS.keys).compact_blank
  end

  def duplicate_attributes(source, data)
    {
      name: data[:name],
      year: data[:year].presence || source.year,
      code: data[:code],
      description: data[:description].presence || source.description,
      contact_id: source.contact_id
    }
  end

  # members and boards follow the same policies the project page asks for
  def copy_members?(source)
    @user.policy?("projects_manage_members") && source.projects_members.any?
  end

  def boards_to_copy(source)
    @user.policy?("projects_manage_procedures") ? source.procedures.not_archived : Procedure.none
  end

  def duplicate_copies(source)
    members = copy_members?(source) ? source.projects_members.count : 0
    boards = boards_to_copy(source).count

    [
      ("#{members} #{members == 1 ? "membro" : "membri"}" if members.positive?),
      ("#{boards} #{boards == 1 ? "board vuota" : "board vuote"}" if boards.positive?)
    ].compact
  end

  def budget_error(data)
    if data[:budget_hours].present? && Project::BUDGET_TIMES.exclude?(data[:budget_hours].to_i * 3600)
      return "Budget tempo non valido, scegli tra queste ore: #{Project::BUDGET_TIMES.map { |seconds| seconds / 3600 }.join(', ')}"
    end

    "Il budget economico non può essere negativo" if data[:budget_money].to_i.negative?
  end

  def project_field_labels(attributes)
    attributes.map do |field, value|
      value = case field
      when :contact_id then Contact.find_by(id: value)&.name || "nessuno"
      when :code then value.to_s.upcase
      when :budget_management then value ? "attiva" : "disattivata"
      when :budget_money then "#{value} €"
      when :budget_time then Project.budget_time_label(value)
      else value.to_s.truncate(100)
      end
      "#{PROJECT_FIELD_LABELS[field]} «#{value}»"
    end
  end

  def project_errors(project)
    "Progetto non valido: #{project.errors.full_messages.to_sentence}" unless project.valid?
  end

  def communication_name(data)
    communication = Communication.includes(:contact, :campaign).find(data[:communication_id])
    "con #{communication.contact.name} (campagna #{communication.campaign.name})"
  end

  def action_date(data)
    data[:date].present? ? Date.iso8601(data[:date]) : Date.today
  end

  def duration_label(seconds)
    hours, minutes = (seconds / 60).divmod(60)
    [ ("#{hours}h" if hours.positive?), ("#{minutes}m" if minutes.positive?) ].compact.join(" ").presence || "0m"
  end

  def valid_date?(value)
    Date.iso8601(value.to_s)
    true
  rescue Date::Error
    false
  end

  # [] when blank, nil when it is not a JSON array of strings
  def parse_checklist(value)
    return [] if value.blank?

    items = JSON.parse(value)
    items if items.is_a?(Array) && items.all?(String)
  rescue JSON::ParserError
    nil
  end
end
