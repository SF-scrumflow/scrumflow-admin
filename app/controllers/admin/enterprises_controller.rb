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

  before_action :set_enterprise, only: [ :show, :edit_billing, :update_billing, :register_payment, :update_register_payment ]

  def index
    @filter_options = enterprise_filter_options
    @sort_options = enterprise_sort_options
    @current_sort = permitted_sort
    @current_direction = permitted_direction

    enterprises = Enterprise.all.to_a
    preload_enterprise_associations(enterprises)

    enterprises = apply_enterprise_filters(enterprises)
    enterprises = sort_enterprises(enterprises)

    @enterprises = Kaminari.paginate_array(enterprises).page(params[:page]).per(25)
    @users_count_by_enterprise = association_counts_for(User, @enterprises)
    @projects_count_by_enterprise = association_counts_for(Project, @enterprises)
  end

  def show
    @subscriptions = @enterprise.subscriptions.includes(:plan)
    @users_count = @enterprise.users.count
    @projects_count = @enterprise.projects.count
    @billing_histories = @enterprise.billing_histories.order(created_at: :desc)
    @client_data = client_data_fields(@enterprise)
  end

  def edit_billing
    @billing = @enterprise.enterprise_billing || @enterprise.build_enterprise_billing
    @plans = Plan.all
  end

  def update_billing
    @billing = @enterprise.enterprise_billing || @enterprise.build_enterprise_billing
    previous_plan = @billing.plan
    previous_charged_value = @billing.charged_value
    previous_financial_status = @billing.financial_status
    previous_account_status = @billing.account_status
    previous_next_billing_date = @billing.next_billing_date

    if @billing.update(billing_params)
      plan_changed = @billing.saved_change_to_plan_id?
      @billing.association(:plan).reset

      update_enterprise_permissions(@enterprise, @billing.plan) if plan_changed

      BillingHistory.create!(
        enterprise_id: @enterprise.id,
        admin: current_admin,
        change_type: "manual",
        plan: @billing.plan,
        previous_plan: previous_plan,
        charged_value: @billing.charged_value,
        previous_charged_value: previous_charged_value,
        financial_status: @billing.financial_status,
        previous_financial_status: previous_financial_status,
        account_status: @billing.account_status,
        previous_account_status: previous_account_status,
        next_billing_date: @billing.next_billing_date,
        previous_next_billing_date: previous_next_billing_date,
        change_reason: params[:billing][:change_reason] || "Alteração manual de plano e cobrança",
        internal_notes: @billing.internal_notes
      )

      redirect_to admin_enterprise_path(@enterprise), notice: "Plano e cobrança atualizados com sucesso."
    else
      @plans = Plan.all
      render :edit_billing
    end
  end

  def register_payment
    @billing = @enterprise.enterprise_billing || @enterprise.build_enterprise_billing
  end

  def update_register_payment
    @billing = @enterprise.enterprise_billing || @enterprise.build_enterprise_billing
    previous_financial_status = @billing.financial_status
    previous_account_status = @billing.account_status
    previous_next_billing_date = @billing.next_billing_date

    payment_date = payment_params[:payment_date].presence && Date.parse(payment_params[:payment_date])
    payment_amount = payment_params[:payment_amount]
    payment_method = payment_params[:payment_method]

    @billing.financial_status = "em_dia"
    @billing.last_payment_date = payment_date
    @billing.next_billing_date = @billing.next_billing_date_after_payment(payment_date) if payment_date.present?
    @billing.account_status = "acessivel" if @billing.account_status.in?(%w[sem_acesso bloqueada])

    if @billing.save
      BillingHistory.create!(
        enterprise_id: @enterprise.id,
        admin: current_admin,
        change_type: "manual",
        plan: @billing.plan,
        previous_plan: @billing.plan,
        charged_value: @billing.charged_value,
        previous_charged_value: @billing.charged_value,
        financial_status: @billing.financial_status,
        previous_financial_status: previous_financial_status,
        account_status: @billing.account_status,
        previous_account_status: previous_account_status,
        next_billing_date: @billing.next_billing_date,
        previous_next_billing_date: previous_next_billing_date,
        payment_date: payment_date,
        payment_amount: payment_amount,
        payment_method: payment_method,
        change_reason: payment_params[:change_reason].presence || "Registro de pagamento manual",
        internal_notes: payment_params[:internal_notes]
      )

      redirect_to admin_enterprise_path(@enterprise), notice: "Pagamento registrado com sucesso."
    else
      render :register_payment
    end
  end

  private

  def set_enterprise
    @enterprise = Enterprise.includes(:users).find(params[:id])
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

  def update_enterprise_permissions(enterprise, plan)
    Rails.logger.info "Updating permissions for enterprise #{enterprise.id} to plan #{plan&.display_name}"
  end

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

  def apply_enterprise_filters(enterprises)
    enterprises.select do |enterprise|
      matches_search?(enterprise) &&
        matches_plan?(enterprise) &&
        matches_financial_status?(enterprise) &&
        matches_account_status?(enterprise) &&
        matches_next_billing?(enterprise) &&
        matches_charged_value?(enterprise) &&
        matches_created_at?(enterprise)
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

  def sort_enterprises(enterprises)
    enterprises.sort do |left, right|
      left_value = enterprise_sort_value(left, @current_sort)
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
    when "name"
      enterprise.display_name.to_s.downcase
    when "plan"
      enterprise.current_plan_name.to_s.downcase
    when "charged_value"
      enterprise.charged_value
    when "financial_status"
      enterprise.display_financial_status.to_s.downcase
    when "account_status"
      enterprise.display_effective_account_status.to_s.downcase
    when "last_payment_date"
      enterprise.last_payment_date
    when "next_billing_date"
      enterprise.next_billing_date
    else
      enterprise_created_at(enterprise)
    end
  end

  def enterprise_created_at(enterprise)
    enterprise.attribute_value(:created_at)
  end

  def normalize_filter_value(value)
    I18n.transliterate(value.to_s).downcase
  end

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
    return unless record.is_a?(Enterprise) && record.id.present?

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
      [ "Data de criação", "created_at" ]
    ]
  end
end
