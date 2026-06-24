class EnterpriseCrmProfile < ApplicationRecord
  CRM_STAGES = %w[
    novo_ambiente
    trial
    onboarding
    ativo
    em_risco
    inativo
    cliente_pago
    cancelado
  ].freeze

  CRM_STAGE_LABELS = {
    "novo_ambiente" => "Novo ambiente",
    "trial"         => "Trial",
    "onboarding"    => "Onboarding",
    "ativo"         => "Ativo",
    "em_risco"      => "Em risco",
    "inativo"       => "Inativo",
    "cliente_pago"  => "Cliente pago",
    "cancelado"     => "Cancelado"
  }.freeze

  belongs_to :admin, optional: true

  validates :enterprise_id, presence: true, uniqueness: true
  validates :crm_stage, inclusion: { in: CRM_STAGES }, allow_nil: true

  def display_crm_stage
    CRM_STAGE_LABELS[crm_stage] || crm_stage&.humanize || "N/A"
  end

  def follow_up_overdue?
    next_follow_up_at.present? && next_follow_up_at < Time.current
  end

  def follow_up_today?
    next_follow_up_at.present? && next_follow_up_at.to_date == Date.current
  end

  def days_since_contact
    return nil unless last_contacted_at.present?
    ((Time.current - last_contacted_at) / 1.day).to_i
  end
end
