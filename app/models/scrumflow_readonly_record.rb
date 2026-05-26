class ScrumflowReadonlyRecord < ApplicationRecord
  self.abstract_class = true

  connects_to database: {
    writing: :scrumflow,
    reading: :scrumflow
  }

  class << self
    def write_guard!
      raise ActiveRecord::ReadOnlyRecord, "#{name} is connected to ScrumFlow in read-only mode"
    end

    %i[
      create create! update update_all delete delete_all destroy destroy_all
      insert insert! insert_all insert_all! upsert upsert_all
    ].each do |method_name|
      define_method(method_name) do |*|
        write_guard!
      end
    end
  end

  def readonly?
    true
  end

  %i[
    save save! update update! update_attribute update_attribute!
    update_column update_columns destroy destroy! delete touch
    increment! decrement! toggle!
  ].each do |method_name|
    define_method(method_name) do |*|
      self.class.write_guard!
    end
  end
end
