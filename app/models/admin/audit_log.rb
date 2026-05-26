class Admin::AuditLog < ScrumflowWritableRecord
  self.table_name = "audit_logs"
end
