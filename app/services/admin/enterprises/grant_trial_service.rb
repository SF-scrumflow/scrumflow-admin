class Admin::Enterprises::GrantTrialService
  ALLOWED_COLUMNS = %w[trial_ends_at active billing_metadata metadata updated_at].freeze

  def self.call(...)
    new(...).call
  end

  def initialize(enterprise_id:, days:, mode:, admin:)
    @enterprise_id = enterprise_id
    @days = days.to_i
    @mode = mode
    @admin = admin
  end

  def call
    ScrumflowWritableRecord.connected_to(role: :writing) do
      ScrumflowWritableRecord.allow_admin_writes do
        enterprise = Admin::Enterprise.find(enterprise_id)

        enterprise.with_lock do
          attributes = whitelisted_columns(enterprise, requested_attributes(enterprise))
          return failure(enterprise, [ "Tabela enterprises não possui campos de trial permitidos." ]) if attributes.blank?

          enterprise.update_columns(attributes)

          Admin::AuditLogService.call(
            admin: admin,
            action: "enterprise.trial.#{mode}",
            resource: enterprise,
            metadata: { changed_columns: attributes.keys, days: days, trial_ends_at: attributes[:trial_ends_at] }
          )
        end

        success(Admin::Enterprise.find(enterprise.id))
      end
    end
  end

  private

  attr_reader :enterprise_id, :days, :mode, :admin

  def requested_attributes(enterprise)
    attributes = {}
    attributes[:trial_ends_at] = trial_ends_at(enterprise) if enterprise.has_attribute?(:trial_ends_at)
    attributes[:active] = true if mode != "remove" && enterprise.has_attribute?(:active)
    attributes[:updated_at] = Time.current if enterprise.has_attribute?(:updated_at)
    attributes
  end

  def trial_ends_at(enterprise)
    case mode
    when "remove"
      nil
    when "renew"
      [ enterprise.attribute_value(:trial_ends_at), Time.current ].compact.max + days.days
    else
      Time.current + days.days
    end
  end

  def whitelisted_columns(record, attributes)
    attributes.stringify_keys.slice(*ALLOWED_COLUMNS).select { |column, _| record.has_attribute?(column) }.symbolize_keys
  end

  def success(record)
    Admin::OperationResult.new(success?: true, record: record, errors: [])
  end

  def failure(record, errors)
    Admin::OperationResult.new(success?: false, record: record, errors: errors)
  end
end
