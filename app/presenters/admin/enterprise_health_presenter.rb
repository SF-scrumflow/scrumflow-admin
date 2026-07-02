class Admin::EnterpriseHealthPresenter
  # Colunas candidatas a "último acesso" no banco real do ScrumFlow, em ordem de preferência.
  LAST_ACCESS_CANDIDATE_COLUMNS = %w[last_seen_at last_sign_in_at current_sign_in_at last_login_at last_access_at].freeze

  attr_reader :enterprise, :users_count, :projects_count, :last_access, :last_access_available

  def initialize(enterprise:, users_count:, projects_count:, last_access:, last_access_available:)
    @enterprise = enterprise
    @users_count = users_count.to_i
    @projects_count = projects_count.to_i
    @last_access = last_access
    @last_access_available = last_access_available
  end

  # Detecta em runtime qual coluna usar; resultado é cacheado na classe (reset em reload).
  # Usa `defined?` em vez de `||=` para cachear corretamente o valor nil
  # quando nenhuma coluna candidata existe no banco.
  def self.last_access_column
    return @last_access_column if defined?(@last_access_column)
    @last_access_column = LAST_ACCESS_CANDIDATE_COLUMNS.find { |col| Admin::User.column_names.include?(col) }
  end

  def self.last_access_available?
    last_access_column.present?
  end

  # --- Atividade ---

  def activity_status
    @activity_status ||= compute_activity_status
  end

  ACTIVITY_LABELS = {
    ativo:            "Ativo",
    em_observacao:    "Em observação",
    em_risco:         "Em risco",
    inativo:          "Inativo",
    nunca_acessou:    "Nunca acessou",
    setup_incompleto: "Setup incompleto",
    sem_rastreio:     "Acesso indisponível"
  }.freeze

  ACTIVITY_BADGES = {
    ativo:            "badge-success",
    em_observacao:    "badge-warning",
    em_risco:         "badge-danger",
    inativo:          "badge-danger",
    nunca_acessou:    "badge-info",
    setup_incompleto: "badge-warning",
    sem_rastreio:     "badge-info"
  }.freeze

  def activity_status_label = ACTIVITY_LABELS[activity_status] || activity_status.to_s
  def activity_status_badge = ACTIVITY_BADGES[activity_status] || "badge-info"

  # --- Score de Saúde (0-100) ---

  def health_score
    @health_score ||= [[base_health_score - risk_penalty, 0].max, 100].min
  end

  def health_classification
    @health_classification ||= case health_score
                                when 80..100 then :saudavel
                                when 60..79  then :boa_ativacao
                                when 40..59  then :atencao
                                when 20..39  then :risco
                                else              :critico
                                end
  end

  HEALTH_LABELS = {
    saudavel:      "Saudável",
    boa_ativacao:  "Boa ativação",
    atencao:       "Atenção",
    risco:         "Risco",
    critico:       "Crítico"
  }.freeze

  HEALTH_BADGES = {
    saudavel:     "badge-success",
    boa_ativacao: "badge-info",
    atencao:      "badge-warning",
    risco:        "badge-danger",
    critico:      "badge-danger"
  }.freeze

  def health_classification_label = HEALTH_LABELS[health_classification] || health_classification.to_s
  def health_badge                 = HEALTH_BADGES[health_classification] || "badge-info"
  def partial_score?               = !last_access_available

  # --- Fatores ---

  def positive_factors
    factors = []
    if last_access_available && last_access.present?
      factors << "Acessou nos últimos 7 dias"  if days_since_access <= 7
      factors << "Acessou nos últimos 14 dias" if days_since_access.between?(8, 14)
    end
    factors << "#{projects_count} projeto(s) criado(s)"     if projects_count >= 1
    factors << "#{users_count} usuário(s) no ambiente"      if users_count >= 2
    factors << "Conta acessível e financeiro em dia"         if account_ok?
    factors << "Em trial ativo"                              if in_trial?
    factors << "Novo ambiente com sinais de uso"             if recently_created_with_usage?
    factors << "Cobrança futura programada"                  if next_billing_future?
    factors << "Pagamento recente registrado"                if recent_payment?
    factors << "Plano pagante configurado"                   if paid_plan?
    factors
  end

  def risk_factors
    factors = []
    if last_access_available
      if last_access.blank?
        factors << "Nenhum usuário acessou o ambiente até agora"
      elsif days_since_access > 30
        factors << "Sem acesso há mais de 30 dias (#{days_since_access} dias)"
      elsif days_since_access > 14
        factors << "Sem acesso recente há #{days_since_access} dias"
      end
    else
      factors << "Último acesso indisponível — campo de rastreio não encontrado no banco"
    end
    factors << "Nenhum projeto cadastrado"                     if projects_count.zero?
    factors << "Apenas #{users_count} usuário(s) no ambiente"  if users_count <= 1
    if %w[pendente atrasado].include?(enterprise.financial_status.to_s)
      factors << "Status financeiro: #{enterprise.display_financial_status}"
    end
    factors << "Conta bloqueada ou sem acesso" if enterprise.effective_account_status == "sem_acesso"
    factors << "Cobrança vencida ou sem próxima data" if billing_risk?
    factors << "Ambiente antigo sem adoção mínima" if stale_without_adoption?
    factors
  end

  # --- Próxima ação sugerida ---

  def next_action
    return "Verificar motivo do bloqueio antes de entrar em contato." if enterprise.effective_account_status == "sem_acesso"
    return "Chamar para onboarding e ajudar a criar o primeiro projeto." if projects_count.zero? && users_count <= 1
    return "Sugerir criação do primeiro projeto no onboarding."           if projects_count.zero?
    return "Sugerir convite do restante do time para o ambiente."          if users_count == 1

    if in_trial? && last_access_available && last_access.present? && days_since_access <= 14
      return "Trial ativo com bom uso. Abordar para conversão em plano pago."
    end

    return "Validar se existe rastreio de acesso antes de classificar uso real." unless last_access_available

    return "Ambiente sem acesso registrado. Entrar em contato para onboarding." if last_access.blank?

    return "Cliente pagante sem acesso recente. Risco de churn — entrar em contato." if days_since_access > 30 && account_ok?
    return "Fazer follow-up para entender possível bloqueio ou desinteresse."          if days_since_access > 14

    return "Ambiente saudável. Monitorar, sem ação urgente." if days_since_access <= 7 && projects_count >= 1 && users_count >= 2

    "Acompanhar evolução do ambiente nos próximos dias."
  end

  # --- Motivo do risco ---

  def risk_reason
    return nil if activity_status == :ativo

    case activity_status
    when :setup_incompleto
      parts = []
      parts << "nenhum projeto cadastrado"   if projects_count.zero?
      parts << "#{users_count} usuário(s)"   if users_count <= 1
      "Setup incompleto: #{parts.join(' e ')}."
    when :nunca_acessou    then "Ambiente criado, mas nenhum usuário acessou ainda."
    when :em_risco         then "Sem acesso recente há #{days_since_access} dias."
    when :inativo
      if in_trial?        then "Trial sem uso significativo."
      elsif account_ok?   then "Cliente pagante sem acesso há #{days_since_access} dias."
      else                     "Inativo há #{days_since_access} dias."
      end
    when :em_observacao    then "Acesso pode estar diminuindo (#{days_since_access} dias sem acesso)."
    when :sem_rastreio     then "Último acesso indisponível: campo de rastreio não encontrado."
    end
  end

  # --- Labels de oportunidade ---

  def conversion_opportunity?
    return false if account_ok? && !in_trial?
    users_count >= 2 && projects_count >= 1 &&
      (!last_access_available || (last_access.present? && days_since_access <= 14))
  end

  def onboarding_abandoned?
    return true if projects_count.zero? && users_count <= 1
    if last_access_available && last_access.present?
      enterprise_days_since_creation <= 30 && days_since_access > 7
    else
      projects_count.zero? || users_count <= 1
    end
  end

  def needs_attention?
    [ :em_risco, :inativo, :nunca_acessou, :setup_incompleto ].include?(activity_status)
  end

  def churn_risk?
    activity_status == :inativo && enterprise.effective_account_status == "acessivel"
  end

  private

  def compute_activity_status
    return :sem_rastreio unless last_access_available

    if last_access.blank?
      (projects_count.zero? || users_count <= 1) ? :setup_incompleto : :nunca_acessou
    elsif days_since_access <= 7
      projects_count >= 1 ? :ativo : :em_observacao
    elsif days_since_access <= 14 then :em_observacao
    elsif days_since_access <= 30 then :em_risco
    else                               :inativo
    end
  end

  def days_since_access
    @days_since_access ||= last_access.present? ? ((Time.current - last_access.to_time) / 1.day).to_i : Float::INFINITY
  end

  def enterprise_created_at
    @enterprise_created_at ||= enterprise.attribute_value(:created_at)
  end

  def enterprise_days_since_creation
    return 999 unless enterprise_created_at.present?
    ((Time.current - enterprise_created_at.to_time) / 1.day).to_i
  rescue
    999
  end

  def account_ok?
    enterprise.effective_account_status == "acessivel" && %w[em_dia isento].include?(enterprise.financial_status.to_s)
  end

  def in_trial?
    enterprise.effective_account_status == "trial"
  end

  def recently_created_with_usage?
    enterprise_days_since_creation <= 7 && (projects_count >= 1 || users_count > 1)
  end

  def paid_plan?
    enterprise.charged_value.to_d.positive?
  rescue NoMethodError
    false
  end

  def next_billing_future?
    enterprise.next_billing_date.present? && enterprise.next_billing_date.to_date >= Date.current
  end

  def billing_overdue?
    enterprise.next_billing_date.present? && enterprise.next_billing_date.to_date < Date.current
  end

  def recent_payment?
    enterprise.last_payment_date.present? && enterprise.last_payment_date.to_date >= 35.days.ago.to_date
  end

  def billing_risk?
    return false if enterprise.financial_status.to_s == "isento"
    %w[pendente atrasado bloqueado cancelado].include?(enterprise.financial_status.to_s) ||
      (enterprise.effective_account_status == "acessivel" && !next_billing_future? && !recent_payment?)
  end

  def stale_without_adoption?
    enterprise_days_since_creation > 30 && (projects_count.zero? || users_count <= 1)
  end

  # --- Componentes do score ---

  def base_health_score
    activity_score +
      adoption_score +
      commercial_score +
      billing_schedule_score +
      lifecycle_score
  end

  def activity_score
    unless last_access_available
      return (projects_count.positive? || users_count > 1) ? 10 : 0
    end

    return 0 unless last_access.present?

    if    days_since_access <= 3  then 25
    elsif days_since_access <= 7  then 22
    elsif days_since_access <= 14 then 16
    elsif days_since_access <= 30 then 8
    else                               0
    end
  end

  def adoption_score
    [projects_score + users_score + adoption_balance_bonus, 25].min
  end

  def projects_score
    if    projects_count >= 5 then 13
    elsif projects_count >= 2 then 10
    elsif projects_count == 1 then 7
    else                           0
    end
  end

  def users_score
    if    users_count >= 6 then 9
    elsif users_count >= 3 then 8
    elsif users_count == 2 then 6
    elsif users_count == 1 then 3
    else                        0
    end
  end

  def adoption_balance_bonus
    return 3 if projects_count >= 2 && users_count >= 3
    return 2 if projects_count >= 1 && users_count >= 2
    return 1 if projects_count >= 1 && users_count >= 1

    0
  end

  def commercial_score
    status    = enterprise.effective_account_status.to_s
    financial = enterprise.financial_status.to_s
    score =
      if    status == "acessivel" && %w[em_dia isento].include?(financial) then 22
      elsif status == "trial"                                               then 12
      elsif status == "acessivel" && financial == "pendente"                then 10
      elsif status == "acessivel"                                           then 7
      elsif financial == "pendente"                                         then 4
      else                                                                       0
      end

    [score + (paid_plan? ? 3 : 0), 25].min
  end

  def billing_schedule_score
    return 10 if enterprise.financial_status.to_s == "isento"

    score = 0
    if next_billing_future?
      score += 7
    elsif enterprise.next_billing_date.present?
      score += 2
    end
    score += 3 if recent_payment?
    [score, 10].min
  end

  def lifecycle_score
    days = enterprise_days_since_creation

    if days <= 7
      recently_created_with_usage? ? 15 : 8
    elsif days <= 30
      (projects_count >= 1 || users_count >= 2) ? 12 : 5
    elsif projects_count >= 1 && users_count >= 2
      12
    elsif projects_count >= 1 || users_count >= 2
      7
    else
      2
    end
  end

  def risk_penalty
    penalty = 0
    penalty += 25 if enterprise.effective_account_status == "sem_acesso"
    penalty += 18 if %w[atrasado bloqueado cancelado].include?(enterprise.financial_status.to_s)
    penalty += 8  if enterprise.financial_status.to_s == "pendente"
    penalty += 10 if billing_overdue?
    penalty += 12 if stale_without_adoption?
    penalty += 10 if last_access_available && last_access.blank? && enterprise_days_since_creation > 7
    penalty += 8  if last_access_available && last_access.present? && days_since_access > 30
    [penalty, 45].min
  end
end
