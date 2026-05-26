class Admin::AuditLogService
  def self.call(admin:, action:, resource:, metadata: {})
    AdminLog.create!(
      admin_email: admin&.email || "system",
      action: action,
      resource_type: resource.class.name,
      resource_id: resource.id,
      metadata: metadata
    )
  end
end
