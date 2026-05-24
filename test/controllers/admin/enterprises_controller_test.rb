require "test_helper"

class Admin::EnterprisesControllerTest < ActionController::TestCase
  FakeEnterprise = Struct.new(:attributes, keyword_init: true) do
    def id
      "enterprise-id"
    end

    def attribute_value(attribute)
      attributes[attribute]
    end
  end

  test "client data uses whatsapp number aliases before phone aliases" do
    enterprise = FakeEnterprise.new(
      attributes: {
        name: "Acme",
        phone: "11999990000",
        whatsapp_number: "11988887777"
      }
    )

    phone_field = @controller.send(:client_data_fields, enterprise).detect do |label, _value|
      label == "WhatsApp / Telefone"
    end

    assert_equal "11988887777", phone_field.last
  end

  test "client data accepts portuguese phone alias" do
    enterprise = FakeEnterprise.new(attributes: { telefone: "1133334444" })

    phone_field = @controller.send(:client_data_fields, enterprise).detect do |label, _value|
      label == "WhatsApp / Telefone"
    end

    assert_equal "1133334444", phone_field.last
  end

  test "client data accepts camel case whatsapp alias" do
    enterprise = FakeEnterprise.new(attributes: { "whatsappNumber" => "11977776666" })

    phone_field = @controller.send(:client_data_fields, enterprise).detect do |label, _value|
      label == "WhatsApp / Telefone"
    end

    assert_equal "11977776666", phone_field.last
  end
end
