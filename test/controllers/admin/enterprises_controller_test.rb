require "test_helper"

class Admin::EnterprisesControllerTest < ActionController::TestCase
  FakeRecord = Struct.new(:attributes, keyword_init: true) do
    def id
      "enterprise-id"
    end

    def attribute_value(attribute)
      attributes[attribute]
    end

    def users
      attributes[:users] || []
    end

    def subscriptions
      attributes[:subscriptions] || []
    end

    def payments
      attributes[:payments] || []
    end

    def credit_cards
      attributes[:credit_cards] || []
    end

    def name
      attributes[:name]
    end

    def display_name
      attributes[:display_name] || attributes[:name]
    end

    def email
      attributes[:email]
    end

    def created_at
      attributes[:created_at]
    end

    def updated_at
      attributes[:updated_at]
    end

    def blank?
      false
    end
  end

  test "client data reads whatsapp from enterprise aliases" do
    enterprise = FakeRecord.new(attributes: { "whatsappNumber" => "11997357557" })

    phone_field = @controller.send(:client_data_fields, enterprise).detect do |label, _value|
      label == "WhatsApp / Telefone"
    end

    assert_equal "(11) 99735-7557", phone_field.last
  end

  test "client data falls back to owner phone aliases" do
    owner = FakeRecord.new(attributes: { telefone: "1133334444" })
    enterprise = FakeRecord.new(attributes: { users: [ owner ] })

    phone_field = @controller.send(:client_data_fields, enterprise).detect do |label, _value|
      label == "WhatsApp / Telefone"
    end

    assert_equal "(11) 3333-4444", phone_field.last
  end

  test "client data falls back to any enterprise user phone aliases" do
    owner = FakeRecord.new(attributes: {})
    account_admin = FakeRecord.new(attributes: { whatsapp: "11997357557" })
    enterprise = FakeRecord.new(attributes: { users: [ owner, account_admin ] })

    phone_field = @controller.send(:client_data_fields, enterprise).detect do |label, _value|
      label == "WhatsApp / Telefone"
    end

    assert_equal "(11) 99735-7557", phone_field.last
  end

  test "client data prefers companyWhatsapp when present" do
    enterprise = FakeRecord.new(attributes: {
      "companyWhatsapp" => "11999998888",
      "whatsapp" => "11888887777"
    })

    phone_field = @controller.send(:client_data_fields, enterprise).detect do |label, _value|
      label == "WhatsApp / Telefone"
    end

    assert_equal "(11) 99999-8888", phone_field.last
  end

  test "client data reads snake case company whatsapp" do
    enterprise = FakeRecord.new(attributes: { company_whatsapp: "5511997357557" })

    phone_field = @controller.send(:client_data_fields, enterprise).detect do |label, _value|
      label == "WhatsApp / Telefone"
    end

    assert_equal "(11) 99735-7557", phone_field.last
  end

  test "client data reads whatsapp from associated metadata" do
    payment = FakeRecord.new(attributes: {
      provider_metadata: {
        "customer" => {
          "mobilePhone" => "11997357557"
        }
      }
    })
    enterprise = FakeRecord.new(attributes: { payments: [ payment ] })

    phone_field = @controller.send(:client_data_fields, enterprise).detect do |label, _value|
      label == "WhatsApp / Telefone"
    end

    assert_equal "(11) 99735-7557", phone_field.last
  end
end
