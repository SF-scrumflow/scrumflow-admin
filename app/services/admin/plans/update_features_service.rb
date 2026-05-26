class Admin::Plans::UpdateFeaturesService
  ALLOWED_COLUMNS = %w[features updated_at].freeze

  def self.call(...)
    new(...).call
  end

  def initialize(plan_id:, features_json:, admin:)
    @plan_id = plan_id
    @features_json = features_json
    @admin = admin
  end

  def call
    ScrumflowWritableRecord.connected_to(role: :writing) do
      ScrumflowWritableRecord.allow_admin_writes do
        plan = Admin::Plan.find(plan_id)
        return failure(plan, [ "Tabela plans não possui coluna features." ]) unless plan.has_attribute?(:features)

        plan.with_lock do
          attributes = whitelisted_columns(plan, features: parsed_features)
          plan.update_columns(attributes)

          Admin::AuditLogService.call(
            admin: admin,
            action: "plan.features.update",
            resource: plan,
            metadata: { changed_columns: attributes.keys, feature_keys: attributes[:features].to_h.keys }
          )
        end

        success(Admin::Plan.find(plan.id))
      end
    end
  rescue JSON::ParserError => error
    failure(Admin::Plan.find_by(id: plan_id), [ "JSON inválido: #{error.message}" ])
  end

  private

  attr_reader :plan_id, :features_json, :admin

  def parsed_features
    JSON.parse(features_json.presence || "{}")
  end

  def whitelisted_columns(record, attributes)
    attributes[:updated_at] = Time.current if record.has_attribute?(:updated_at)
    attributes.stringify_keys.slice(*ALLOWED_COLUMNS).select { |column, _| record.has_attribute?(column) }.symbolize_keys
  end

  def success(record)
    Admin::OperationResult.new(success?: true, record: record, errors: [])
  end

  def failure(record, errors)
    Admin::OperationResult.new(success?: false, record: record, errors: errors)
  end
end
