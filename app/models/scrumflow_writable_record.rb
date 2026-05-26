class ScrumflowWritableRecord < ApplicationRecord
  self.abstract_class = true

  connects_to database: {
    writing: :scrumflow,
    reading: :scrumflow
  }

  class << self
    def allow_admin_writes
      previous = ActiveSupport::IsolatedExecutionState[:scrumflow_admin_writes]
      ActiveSupport::IsolatedExecutionState[:scrumflow_admin_writes] = true
      yield
    ensure
      ActiveSupport::IsolatedExecutionState[:scrumflow_admin_writes] = previous
    end

    def admin_writes_allowed?
      ActiveSupport::IsolatedExecutionState[:scrumflow_admin_writes] == true
    end

    def ensure_admin_write_allowed!
      return if admin_writes_allowed?

      raise ActiveRecord::ReadOnlyRecord, "#{name} can only write to ScrumFlow inside an admin service"
    end

    %i[
      create create! update update_all delete delete_all destroy destroy_all
      insert insert! insert_all insert_all! upsert upsert_all
    ].each do |method_name|
      define_method(method_name) do |*args, **kwargs, &block|
        ensure_admin_write_allowed!
        super(*args, **kwargs, &block)
      end
    end
  end

  %i[
    save save! update update! update_attribute update_attribute!
    update_column update_columns destroy destroy! delete touch
    increment! decrement! toggle!
  ].each do |method_name|
    define_method(method_name) do |*args, **kwargs, &block|
      self.class.ensure_admin_write_allowed!
      super(*args, **kwargs, &block)
    end
  end
end
