class Admin::EnterprisesController < Admin::BaseController
  CLIENT_PHONE_ATTRIBUTES = [
    "companyWhatsapp",
    :company_whatsapp,
    :whatsapp,
    :whats_app,
    :whatsapp_number,
    :whatsapp_phone,
    :telefone_whatsapp,
    :phone,
    :phone_number,
    :telephone,
    :telephone_number,
    :telefone,
    :mobile,
    :mobile_phone,
    :cellphone,
    :cell_phone,
    :celular,
    :contact_phone,
    :contact_whatsapp,
    :customer_phone,
    :customer_whatsapp,
    :billing_phone,
    :billing_whatsapp,
    :responsible_phone,
    :responsible_whatsapp,
    :owner_phone,
    :owner_whatsapp,
    "company_whatsapp",
    "whatsapp",
    "whatsApp",
    "whatsappNumber",
    "whatsappPhone",
    "telefoneWhatsapp",
    "phone",
    "phoneNumber",
    "telephone",
    "telephoneNumber",
    "telefone",
    "mobile",
    "mobilePhone",
    "cellphone",
    "cellPhone",
    "celular",
    "contactPhone",
    "contactWhatsapp",
    "customerPhone",
    "customerWhatsapp",
    "billingPhone",
    "billingWhatsapp",
    "responsiblePhone",
    "responsibleWhatsapp",
    "ownerPhone",
    "ownerWhatsapp"
  ].freeze

  CLIENT_PHONE_METADATA_ATTRIBUTES = [
    :metadata,
    :provider_metadata,
    :billing_metadata,
    :customer_metadata,
    :data,
    "metadata",
    "provider_metadata",
    "billingMetadata",
    "customerMetadata"
  ].freeze

  CLIENT_PHONE_ASSOCIATIONS = [
    :users,
    :subscriptions,
    :payments,
    :credit_cards
  ].freeze

  before_action :set_enterprise, only: [
    :show, :edit_billing, :update_billing, :register_payment, :update_register_payment,
    :grant_trial, :remove_trial, :renew_trial, :disable
  ]

  def index
    @filter_options = enterprise_filter_options
    @sort_options = enterprise_sort_options
    @current_sort = permitted_sort
    @current_direction = permitted_direction
    @last_access_available = Admin::EnterpriseHealthPresenter.last_access_available?

    all_enterprises = Admin::Enterprise.all.to_a
    preload_enterprise_associations(all_enterprises)

    enterprise_ids = all_enterprises.map(&:id).compact
    @all_users_count_by_enterprise = association_counts_for(Admin::User, all_enterprises)
    @all_projects_count_by_enterprise = association_counts_for(Admin::Project, all_enterprises)
    @last_access_by_enterprise = calculate_last_access(enterprise_ids)
    @health_by_enterprise = build_health_presenters(all_enterprises)

    enterprises = apply_enterprise_filters(all_enterprises)
    enterprises = sort_enterprises(enterprises)

    @enterprises = Kaminari.paginate_array(enterprises).page(params[:page]).per(25)

    # Expose for views (full hash; views only use paginated ids, so no waste)
    @users_count_by_enterprise = @all_users_count_by_enterprise
    @projects_count_by_enterprise = @all_projects_count_by_enterprise

    @kpis = calculate_kpis(all_enterprises)
  end

  def show
    @subscriptions = @enterprise.subscriptions.includes(:plan)
    @users_count = @enterprise.users.count
    @projects_count = @enterprise.projects.count
    @billing_histories = @enterprise.billing_histories.order(created_at: :desc)
    @client_data = client_data_fields(@enterprise)

    # CRM / Health
    @last_access_available = Admin::EnterpriseHealthPresenter.last_access_available?
    last_access_col = Admin::EnterpriseHealthPresenter.last_access_column
    @enterprise_last_access = last_access_col.present? ?
      Admin::User.where(enterprise_id: @enterprise.id).maximum(last_access_col) : nil

    @health = Admin::EnterpriseHealthPresenter.new(
      enterprise: @enterprise,
      users_count: @users_count,
      projects_count: @projects_count,
      last_access: @enterprise_last_access,
      last_access_available: @last_access_available
    )

    @timeline_events = build_timeline_events
  end

  def edit_billing
    @billing = @enterprise.enterprise_billing || @enterprise.build_enterprise_billing
    @plans = Admin::Plan.all
    @subscription = @enterprise.subscription
    @free_plan = @plans.find { |plan| plan.display_name.to_s.downcase.include?("free") }
  end

  def update_billing
    result = Admin::Enterprises::UpdateBillingService.call(
      enterprise: @enterprise,
      attributes: billing_params,
      change_reason: params[:billing][:change_reason],
      admin: current_admin
    )

    if result.success?
      redirect_to admin_enterprise_path(@enterprise), notice: "Plano e cobrança atualizados com sucesso."
    else
      @billing = result.record
      @plans = Admin::Plan.all
      @subscription = @enterprise.subscription
      @free_plan = @plans.find { |plan| plan.display_name.to_s.downcase.include?("free") }
      render :edit_billing
    end
  end

  def register_payment
    @billing = @enterprise.enterprise_billing || @enterprise.build_enterprise_billing
  end

  def update_register_payment
    result = Admin::Enterprises::RegisterPaymentService.call(
      enterprise: @enterprise,
      attributes: payment_params,
      admin: current_admin
    )

    if result.success?
      redirect_to admin_enterprise_path(@enterprise), notice: "Pagamento registrado com sucesso."
    else
      @billing = result.record
      render :register_payment
    end
  end

  def grant_trial
    trial_result("grant", "Trial concedido com sucesso.")
  end

  def remove_trial
    trial_result("remove", "Trial removido com sucesso.")
  end

  def renew_trial
    trial_result("renew", "Trial renovado com sucesso.")
  end

  def disable
    result = Admin::Enterprises::DisableService.call(
      enterprise_id: @enterprise.id,
      admin: current_admin
    )

    if result.success?
      redirect_to admin_enterprise_path(@enterprise), notice: "Empresa desativada com sucesso."
    else
      redirect_to admin_enterprise_path(@enterprise), alert: result.errors.join(", ")
    end
  end

  private

  # ---------------------------------------------------------------------------
  # Actions auxiliares
  # ---------------------------------------------------------------------------

  def trial_result(mode, success_message)
    result = Admin::Enterprises::GrantTrialService.call(
      enterprise_id: @enterprise.id,
      days: params.fetch(:trial_days, 7),
      mode: mode,
      admin: current_admin
    )

    if result.success?
      redirect_to admin_enterprise_path(@enterprise), notice: success_message
    else
      redirect_to admin_enterprise_path(@enterprise), alert: result.errors.join(", ")
    end
  end

  def set_enterprise
    @enterprise = Admin::Enterprise.includes(:users).find(params[:id])
  end

  def billing_params
    params.require(:billing).permit(
      :plan_id,
      :charged_value,
      :financial_status,
      :next_billing_date,
      :last_payment_date,
      :account_status,
      :billing_cycle,
      :tolerance_days,
      :block_after_days,
      :auto_block_enabled,
      :internal_notes
    )
  end

  def payment_params
    params.require(:billing).permit(
      :payment_date,
      :payment_amount,
      :payment_method,
      :internal_notes,
      :change_reason
    )
  end

  # ---------------------------------------------------------------------------
  # Preload / contagens
  # ---------------------------------------------------------------------------

  def preload_enterprise_associations(enterprises)
    return if enterprises.blank?

    ActiveRecord::Associations::Preloader.new(
      records: enterprises,
      associations: [ :plan, { enterprise_billing: :plan } ]
    ).call
  end

  def association_counts_for(model, enterprises)
    return {} unless model.column_names.include?("enterprise_id")

    enterprise_ids = enterprises.map(&:id).compact
    return {} if enterprise_ids.blank?

    model.where(enterprise_id: enterprise_ids).group(:enterprise_id).count
  end

  def calculate_last_access(enterprise_ids)
    return {} if enterprise_ids.blank?

    col = Admin::EnterpriseHealthPresenter.last_access_column
    return {} unless col.present?

    Admin::User
      .where(enterprise_id: enterprise_ids)
      .group(:enterprise_id)
      .maximum(col)
  rescue StandardError
    # Captura ActiveRecordError e também erros de rede (PG::ConnectionBad, SocketError)
    # para evitar que uma instabilidade no DB ScrumFlow derrube o index inteiro.
    {}
  end

  def build_health_presenters(enterprises)
    enterprises.each_with_object({}) do |enterprise, hash|
      hash[enterprise.id] = Admin::EnterpriseHealthPresenter.new(
        enterprise: enterprise,
        users_count: @all_users_count_by_enterprise[enterprise.id] || 0,
        projects_count: @all_projects_count_by_enterprise[enterprise.id] || 0,
        last_access: @last_access_by_enterprise[enterprise.id],
        last_access_available: @last_access_available
      )
    end
  end

  # ---------------------------------------------------------------------------
  # KPIs
  # ---------------------------------------------------------------------------

  def calculate_kpis(enterprises)
    health  = @health_by_enterprise
    la      = @last_access_by_enterprise
    la_avail = @last_access_available

    kpis = {
      total:                  enterprises.size,
      no_projects:            enterprises.count { |e| (@all_projects_count_by_enterprise[e.id] || 0) == 0 },
      in_trial:               enterprises.count { |e| e.effective_account_status == "trial" },
      accessible:             enterprises.count { |e| e.effective_account_status == "acessivel" },
      overdue:                enterprises.count { |e| %w[pendente atrasado].include?(e.financial_status.to_s) },
      healthy:                enterprises.count { |e| health[e.id]&.health_classification == :saudavel },
      at_risk:                enterprises.count { |e| [ :risco, :critico ].include?(health[e.id]&.health_classification) },
      conversion_opportunity: enterprises.count { |e| health[e.id]&.conversion_opportunity? },
      onboarding_abandoned:   enterprises.count { |e| health[e.id]&.onboarding_abandoned? }
    }

    if la_avail
      kpis[:active_last_7_days] = enterprises.count { |e| la[e.id].present? && la[e.id] >= 7.days.ago }
      # Exclui "nunca acessou" (la.blank?) para não sobrepor com o card próprio abaixo
      kpis[:inactive_30_days]   = enterprises.count { |e| la[e.id].present? && la[e.id] < 30.days.ago }
      kpis[:never_accessed]     = enterprises.count { |e| la[e.id].blank? }
      kpis[:no_tracking]        = 0
    else
      kpis[:active_last_7_days] = nil
      kpis[:inactive_30_days]   = nil
      kpis[:never_accessed]     = nil
      kpis[:no_tracking]        = enterprises.size
    end

    kpis
  end

  # ---------------------------------------------------------------------------
  # Filtros
  # ---------------------------------------------------------------------------

  def apply_enterprise_filters(enterprises)
    enterprises.select do |enterprise|
      matches_search?(enterprise) &&
        matches_plan?(enterprise) &&
        matches_financial_status?(enterprise) &&
        matches_account_status?(enterprise) &&
        matches_next_billing?(enterprise) &&
        matches_charged_value?(enterprise) &&
        matches_created_at?(enterprise) &&
        matches_activity_filter?(enterprise) &&
        matches_health_score_filter?(enterprise) &&
        matches_users_count_filter?(enterprise) &&
        matches_projects_count_filter?(enterprise) &&
        matches_opportunity_filter?(enterprise)
    end
  end

  def matches_search?(enterprise)
    search = params[:search].to_s.strip.downcase
    return true if search.blank?

    [
      enterprise.display_name,
      enterprise.attribute_value(:responsible),
      enterprise.attribute_value(:email)
    ].compact.any? { |value| value.to_s.downcase.include?(search) }
  end

  def matches_plan?(enterprise)
    case params[:plan_filter]
    when "free", "basic", "pro"
      normalize_filter_value(enterprise.current_plan_name).include?(params[:plan_filter])
    when "none"
      enterprise.current_plan.blank?
    else
      true
    end
  end

  def matches_financial_status?(enterprise)
    status = enterprise.financial_status

    case params[:financial_status]
    when "na"
      status.blank?
    when "em_dia", "pendente", "atrasado", "isento", "cancelado"
      status == params[:financial_status]
    else
      true
    end
  end

  def matches_account_status?(enterprise)
    status = enterprise.effective_account_status

    case params[:account_status]
    when "na"
      status.blank?
    when "acessivel", "trial", "sem_acesso"
      status == params[:account_status]
    else
      true
    end
  end

  def matches_next_billing?(enterprise)
    date = enterprise.next_billing_date

    case params[:next_billing]
    when "today"
      date == Date.current
    when "next_7_days"
      date.present? && date.between?(Date.current, 7.days.from_now.to_date)
    when "next_14_days"
      date.present? && date.between?(Date.current, 14.days.from_now.to_date)
    when "overdue"
      date.present? && date < Date.current
    when "none"
      date.blank?
    else
      true
    end
  end

  def matches_charged_value?(enterprise)
    value = enterprise.charged_value

    case params[:charged_value]
    when "zero"
      value.present? && value.to_d.zero?
    when "charged"
      value.present? && value.to_d.positive?
    when "missing"
      value.blank?
    else
      true
    end
  end

  def matches_created_at?(enterprise)
    created_at = enterprise_created_at(enterprise)&.to_date

    case params[:created_at_filter]
    when "today"
      created_at == Date.current
    when "last_7_days"
      created_at.present? && created_at >= 7.days.ago.to_date
    when "last_30_days"
      created_at.present? && created_at >= 30.days.ago.to_date
    when "this_month"
      created_at.present? && created_at.between?(Date.current.beginning_of_month, Date.current.end_of_month)
    when "last_month"
      last_month = Date.current.last_month
      created_at.present? && created_at.between?(last_month.beginning_of_month, last_month.end_of_month)
    else
      true
    end
  end

  def matches_activity_filter?(enterprise)
    return true if params[:activity_filter].blank?

    presenter = @health_by_enterprise[enterprise.id]
    return true if presenter.nil?

    la = @last_access_by_enterprise[enterprise.id]
    local_today = Time.current.in_time_zone("America/Sao_Paulo").to_date

    case params[:activity_filter]
    when "today"
      @last_access_available && la.present? && la.in_time_zone("America/Sao_Paulo").to_date == local_today
    when "last_7_days"
      @last_access_available && la.present? && la >= 7.days.ago
    when "last_30_days"
      @last_access_available && la.present? && la >= 30.days.ago
    when "inactive_7_days"
      !@last_access_available || la.blank? || la < 7.days.ago
    when "inactive_14_days"
      !@last_access_available || la.blank? || la < 14.days.ago
    when "inactive_30_days"
      !@last_access_available || la.blank? || la < 30.days.ago
    when "never_accessed"
      @last_access_available && la.blank?
    when "no_tracking"
      !@last_access_available
    else
      true
    end
  end

  def matches_health_score_filter?(enterprise)
    return true if params[:health_score_filter].blank?

    presenter = @health_by_enterprise[enterprise.id]
    return true if presenter.nil?

    case params[:health_score_filter]
    when "healthy"         then presenter.health_classification == :saudavel
    when "good_activation" then presenter.health_classification == :boa_ativacao
    when "attention"       then presenter.health_classification == :atencao
    when "risk"            then presenter.health_classification == :risco
    when "critical"        then presenter.health_classification == :critico
    when "partial"         then presenter.partial_score?
    else true
    end
  end

  def matches_users_count_filter?(enterprise)
    return true if params[:users_count_filter].blank?

    count = @all_users_count_by_enterprise[enterprise.id] || 0

    case params[:users_count_filter]
    when "one"            then count == 1
    when "two_to_five"    then count.between?(2, 5)
    when "six_to_twenty"  then count.between?(6, 20)
    when "more_than_twenty" then count > 20
    else true
    end
  end

  def matches_projects_count_filter?(enterprise)
    return true if params[:projects_count_filter].blank?

    count = @all_projects_count_by_enterprise[enterprise.id] || 0

    case params[:projects_count_filter]
    when "zero"           then count == 0
    when "one"            then count == 1
    when "two_to_five"    then count.between?(2, 5)
    when "more_than_five" then count > 5
    else true
    end
  end

  def matches_opportunity_filter?(enterprise)
    return true if params[:opportunity_filter].blank?

    presenter = @health_by_enterprise[enterprise.id]
    return true if presenter.nil?

    case params[:opportunity_filter]
    when "conversion_opportunity" then presenter.conversion_opportunity?
    when "onboarding_abandoned"   then presenter.onboarding_abandoned?
    when "needs_attention"        then presenter.needs_attention?
    when "churn_risk"             then presenter.churn_risk?
    else true
    end
  end

  # ---------------------------------------------------------------------------
  # Ordenação
  # ---------------------------------------------------------------------------

  def sort_enterprises(enterprises)
    enterprises.sort do |left, right|
      left_value  = enterprise_sort_value(left, @current_sort)
      right_value = enterprise_sort_value(right, @current_sort)

      if left_value.blank? && right_value.blank?
        0
      elsif left_value.blank?
        1
      elsif right_value.blank?
        -1
      else
        comparison = left_value <=> right_value
        @current_direction == "desc" ? -comparison : comparison
      end
    end
  end

  def enterprise_sort_value(enterprise, sort)
    case sort
    when "name"            then enterprise.display_name.to_s.downcase
    when "plan"            then enterprise.current_plan_name.to_s.downcase
    when "charged_value"   then enterprise.charged_value
    when "financial_status" then enterprise.display_financial_status.to_s.downcase
    when "account_status"  then enterprise.display_effective_account_status.to_s.downcase
    when "last_payment_date" then enterprise.last_payment_date
    when "next_billing_date" then enterprise.next_billing_date
    when "last_access_at"  then @last_access_by_enterprise[enterprise.id]
    when "health_score"    then @health_by_enterprise[enterprise.id]&.health_score
    else                        enterprise_created_at(enterprise)
    end
  end

  def enterprise_created_at(enterprise)
    enterprise.attribute_value(:created_at)
  end

  # ---------------------------------------------------------------------------
  # Timeline (show page)
  # ---------------------------------------------------------------------------

  def build_timeline_events
    events = []

    if (created_at = @enterprise.attribute_value(:created_at))
      events << { date: created_at, label: "Ambiente criado", color: "cyan" }
    end

    first_user = @enterprise.users.min_by { |u| u.attribute_value(:created_at) || Time.current }
    if first_user&.attribute_value(:created_at)
      events << { date: first_user.attribute_value(:created_at), label: "Primeiro usuário criado", color: "blue" }
    end

    first_project = @enterprise.projects.order(Arel.sql("created_at ASC NULLS LAST")).first
    if first_project&.attribute_value(:created_at)
      events << { date: first_project.attribute_value(:created_at), label: "Primeiro projeto criado", color: "emerald" }
    end

    @billing_histories.each do |history|
      label = case history.change_type
              when "payment" then "Pagamento registrado"
              when "trial"   then "Trial alterado"
              else                "Plano/Cobrança alterado"
              end
      events << { date: history.created_at, label: label, color: "violet", detail: history.change_reason }
    end

    if @last_access_available && @enterprise_last_access.present?
      events << { date: @enterprise_last_access, label: "Último acesso registrado", color: "amber" }
    end

    events.sort_by { |e| e[:date].to_time }.reverse
  rescue StandardError
    []
  end

  # ---------------------------------------------------------------------------
  # Dados do cliente / telefone
  # ---------------------------------------------------------------------------

  def client_data_fields(enterprise)
    owner = enterprise.users.first

    [
      [ "ID da empresa", enterprise.id ],
      [ "Responsável", owner&.name || owner&.display_name || "N/A" ],
      [ "E-mail", owner&.email || "N/A" ],
      [ "WhatsApp / Telefone", client_phone(enterprise) ],
      [ "Documento", "N/A" ],
      [ "Domínio", "N/A" ],
      [ "Criada em", enterprise.created_at&.strftime("%d/%m/%Y %H:%M") ],
      [ "Atualizada em", enterprise.updated_at&.strftime("%d/%m/%Y %H:%M") ]
    ]
  end

  def first_present_attribute(record, *attributes)
    return if record.blank?

    attributes.each do |attribute|
      value = record_attribute_value(record, attribute)
      return value if value.present?
    end

    nil
  end

  def client_phone(enterprise)
    formatted_phone(
      first_present_attribute(enterprise, *CLIENT_PHONE_ATTRIBUTES) ||
        first_present_direct_column_attribute(enterprise, *CLIENT_PHONE_ATTRIBUTES) ||
        first_present_metadata_attribute(enterprise, *CLIENT_PHONE_ATTRIBUTES) ||
        first_present_association_phone(enterprise)
    )
  end

  def first_present_direct_column_attribute(record, *attributes)
    return unless record.is_a?(Admin::Enterprise) && record.id.present?

    connection = record.class.connection
    candidate_columns = attributes.map(&:to_s).uniq
    quoted_candidates = candidate_columns.map { |column| connection.quote(column) }.join(", ")

    existing_columns = connection.select_values(<<~SQL.squish)
      SELECT column_name
      FROM information_schema.columns
      WHERE table_name = #{connection.quote(record.class.table_name)}
        AND table_schema = ANY(current_schemas(false))
        AND column_name IN (#{quoted_candidates})
    SQL

    return if existing_columns.blank?

    select_columns = existing_columns.map { |column| connection.quote_column_name(column) }.join(", ")
    row = connection.select_one(<<~SQL.squish)
      SELECT #{select_columns}
      FROM #{connection.quote_table_name(record.class.table_name)}
      WHERE id = #{connection.quote(record.id)}
      LIMIT 1
    SQL

    candidate_columns.each do |column|
      value = row&.[](column)
      return value if value.present?
    end

    nil
  rescue ActiveRecord::ActiveRecordError
    nil
  end

  def first_present_association_phone(record)
    CLIENT_PHONE_ASSOCIATIONS.each do |association|
      association_records(record, association).each do |associated_record|
        value =
          first_present_attribute(associated_record, *CLIENT_PHONE_ATTRIBUTES) ||
          first_present_metadata_attribute(associated_record, *CLIENT_PHONE_ATTRIBUTES)

        return value if value.present?
      end
    end

    nil
  end

  def association_records(record, association)
    return [] if record.blank? || !record.respond_to?(association)

    records = record.public_send(association)
    records.respond_to?(:to_a) ? records.to_a : Array(records)
  rescue ActiveRecord::ActiveRecordError, NoMethodError
    []
  end

  def first_present_metadata_attribute(record, *attributes)
    CLIENT_PHONE_METADATA_ATTRIBUTES.each do |metadata_attribute|
      metadata = record_attribute_value(record, metadata_attribute)
      value = metadata_attribute_value(metadata, attributes)
      return value if value.present?
    end

    nil
  end

  def metadata_attribute_value(metadata, attributes)
    metadata = parse_metadata(metadata)
    return if metadata.blank?

    if metadata.is_a?(Array)
      metadata.each do |item|
        value = metadata_attribute_value(item, attributes)
        return value if value.present?
      end

      return
    end

    return unless metadata.respond_to?(:each)

    normalized_attributes = attributes.map { |attribute| normalize_metadata_key(attribute) }.uniq

    metadata.each do |key, value|
      return value if value.present? && normalized_attributes.include?(normalize_metadata_key(key))

      nested_value = metadata_attribute_value(value, attributes)
      return nested_value if nested_value.present?
    end

    nil
  end

  def parse_metadata(metadata)
    return metadata unless metadata.is_a?(String)

    JSON.parse(metadata)
  rescue JSON::ParserError
    nil
  end

  def normalize_metadata_key(key)
    key.to_s.gsub(/[^a-zA-Z0-9]/, "").downcase
  end

  def record_attribute_value(record, attribute)
    if record.respond_to?(:attribute_value)
      value = record.attribute_value(attribute)
      return value if value.present?
    end

    if record.respond_to?(:has_attribute?) && record.has_attribute?(attribute)
      value = record.read_attribute(attribute)
      return value if value.present?
    end

    if record.respond_to?(:attributes)
      value = record.attributes[attribute.to_s]
      return value if value.present?
    end

    return record.public_send(attribute) if attribute.is_a?(Symbol) && record.respond_to?(attribute)

    nil
  end

  def formatted_phone(value)
    return if value.blank?

    digits = value.to_s.gsub(/\D/, "")
    digits = digits[2..] if digits.length == 13 && digits.start_with?("55")

    case digits.length
    when 11
      "(#{digits[0, 2]}) #{digits[2, 5]}-#{digits[7, 4]}"
    when 10
      "(#{digits[0, 2]}) #{digits[2, 4]}-#{digits[6, 4]}"
    else
      value
    end
  end

  # ---------------------------------------------------------------------------
  # Opções de filtro e ordenação
  # ---------------------------------------------------------------------------

  def normalize_filter_value(value)
    I18n.transliterate(value.to_s).downcase
  end

  def permitted_sort
    enterprise_sort_options.map(&:last).include?(params[:sort]) ? params[:sort] : "created_at"
  end

  def permitted_direction
    %w[asc desc].include?(params[:direction]) ? params[:direction] : "desc"
  end

  def enterprise_filter_options
    {
      plans: [
        [ "Todos", "" ],
        [ "Free", "free" ],
        [ "Basic", "basic" ],
        [ "Pro", "pro" ],
        [ "Sem plano / N/A", "none" ]
      ],
      financial_statuses: [
        [ "Todos", "" ],
        [ "Em dia", "em_dia" ],
        [ "Pendente", "pendente" ],
        [ "Atrasado", "atrasado" ],
        [ "Isento", "isento" ],
        [ "Cancelado", "cancelado" ],
        [ "N/A", "na" ]
      ],
      account_statuses: [
        [ "Todos", "" ],
        [ "Acessível", "acessivel" ],
        [ "Trial", "trial" ],
        [ "Sem acesso", "sem_acesso" ]
      ],
      next_billing: [
        [ "Todas", "" ],
        [ "Vence hoje", "today" ],
        [ "Vence nos próximos 7 dias", "next_7_days" ],
        [ "Vence nos próximos 14 dias", "next_14_days" ],
        [ "Vencidas", "overdue" ],
        [ "Sem próxima cobrança", "none" ]
      ],
      charged_values: [
        [ "Todos", "" ],
        [ "Valor zerado", "zero" ],
        [ "Com valor cobrado", "charged" ],
        [ "Sem valor informado", "missing" ]
      ],
      created_at: [
        [ "Todas", "" ],
        [ "Criadas hoje", "today" ],
        [ "Criadas nos últimos 7 dias", "last_7_days" ],
        [ "Criadas nos últimos 30 dias", "last_30_days" ],
        [ "Criadas neste mês", "this_month" ],
        [ "Criadas no mês passado", "last_month" ]
      ],
      activity: [
        [ "Todos", "" ],
        [ "Acessou hoje", "today" ],
        [ "Acessou nos últimos 7 dias", "last_7_days" ],
        [ "Acessou nos últimos 30 dias", "last_30_days" ],
        [ "Sem acesso há 7+ dias", "inactive_7_days" ],
        [ "Sem acesso há 14+ dias", "inactive_14_days" ],
        [ "Sem acesso há 30+ dias", "inactive_30_days" ],
        [ "Nunca acessou", "never_accessed" ],
        [ "Rastreio indisponível", "no_tracking" ]
      ],
      health_scores: [
        [ "Todos", "" ],
        [ "Saudável (80-100)", "healthy" ],
        [ "Boa ativação (60-79)", "good_activation" ],
        [ "Atenção (40-59)", "attention" ],
        [ "Risco (20-39)", "risk" ],
        [ "Crítico (0-19)", "critical" ],
        [ "Estimativa parcial", "partial" ]
      ],
      users_count: [
        [ "Todos", "" ],
        [ "1 usuário", "one" ],
        [ "2 a 5 usuários", "two_to_five" ],
        [ "6 a 20 usuários", "six_to_twenty" ],
        [ "Mais de 20", "more_than_twenty" ]
      ],
      projects_count: [
        [ "Todos", "" ],
        [ "0 projetos", "zero" ],
        [ "1 projeto", "one" ],
        [ "2 a 5 projetos", "two_to_five" ],
        [ "Mais de 5", "more_than_five" ]
      ],
      opportunity: [
        [ "Todos", "" ],
        [ "Oportunidade de conversão", "conversion_opportunity" ],
        [ "Abandono no onboarding", "onboarding_abandoned" ],
        [ "Precisa de atenção", "needs_attention" ],
        [ "Risco de churn", "churn_risk" ]
      ]
    }
  end

  def enterprise_sort_options
    [
      [ "Nome da empresa", "name" ],
      [ "Plano", "plan" ],
      [ "Valor cobrado", "charged_value" ],
      [ "Status financeiro", "financial_status" ],
      [ "Status da conta", "account_status" ],
      [ "Último pagamento", "last_payment_date" ],
      [ "Próxima cobrança", "next_billing_date" ],
      [ "Data de criação", "created_at" ],
      [ "Último acesso", "last_access_at" ],
      [ "Score de saúde", "health_score" ]
    ]
  end
end
