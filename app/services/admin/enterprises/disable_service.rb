class Admin::Enterprises::DisableService
  ALLOWED_COLUMNS = %w[active billing_metadata metadata updated_at].freeze

  def self.call(...)
    new(...).call
  end

  def initialize(enterprise_id:, admin:, billing_metadata_json: nil)
    @enterprise_id = enterprise_id
    @admin = admin
    @billing_metadata_json = billing_metadata_json
  end

  def call
    ScrumflowWritableRecord.connected_to(role: :writing) do
      ScrumflowWritableRecord.allow_admin_writes do
        enterprise = Admin::Enterprise.find(enterprise_id)

        enterprise.with_lock do
          attributes = whitelisted_columns(enterprise, requested_attributes(enterprise))
          return failure(enterprise, [ "Tabela enterprises não possui campos permitidos para desativação." ]) if attributes.blank?

          enterprise.update_columns(attributes)

          Admin::AuditLogService.call(
            admin: admin,
            action: "enterprise.disable",
            resource: enterprise,
            metadata: { changed_columns: attributes.keys }
          )
        end

        success(Admin::Enterprise.find(enterprise.id))
      end
    end
  rescue JSON::ParserError => error
    failure(Admin::Enterprise.find_by(id: enterprise_id), [ "JSON de billing metadata inválido: #{error.message}" ])
  end

  private

  attr_reader :enterprise_id, :admin, :billing_metadata_json

  def requested_attributes(enterprise)
    attributes = {}
    attributes[:active] = false if enterprise.has_attribute?(:active)

    if billing_metadata_json.present?
      metadata_column = enterprise.has_attribute?(:billing_metadata) ? :billing_metadata : :metadata
      attributes[metadata_column] = JSON.parse(billing_metadata_json)
    end

    attributes[:updated_at] = Time.current if enterprise.has_attribute?(:updated_at)
    attributes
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
