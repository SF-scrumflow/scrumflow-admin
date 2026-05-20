class Api::Public::ChatController < ApplicationController
  skip_before_action :verify_authenticity_token
  before_action :authenticate_public_request!

  def create
    message = params[:message].to_s

    lead_data = extract_lead_data(message)

    if lead_data[:phone].present? || lead_data[:email].present?
      begin
        Lead.create!(
          name: lead_data[:name],
          company: lead_data[:company],
          phone: lead_data[:phone],
          email: lead_data[:email],
          message: message,
          source: "quickset_chat",
          status: "new"
        )
      rescue => e
        Rails.logger.error("[ChatController] Falha ao criar lead: #{e.message}")
      end
    end

    response = build_response(message, lead_data)

    render json: {
      success: true,
      response: response
    }
  end

  private

  def authenticate_public_request!
    token = request.headers["X-API-KEY"]

    unless ActiveSupport::SecurityUtils.secure_compare(
      token.to_s,
      "quickset_dev_token_2026"
    )
      render json: { error: "Unauthorized" }, status: :unauthorized
    end
  end

  # def generate_response(message)
  #   prompt = <<~PROMPT
  #     Você é um atendente comercial humano da Quickset.

  #     Seu objetivo é conversar naturalmente e obter:
  #     - nome
  #     - whatsapp ou email

  #     Regras IMPORTANTES:
  #     - nunca pareça um formulário
  #     - seja amigável e direto
  #     - respostas curtas
  #     - não faça consultoria técnica
  #     - não explique demais
  #     - quando o usuário informar apenas o nome:
  #       peça whatsapp ou email
  #     - quando o usuário enviar contato:
  #       agradeça e diga que um especialista da Quickset entrará em contato
  #     - se faltar contato:
  #       continue pedindo educadamente
  #     - nunca invente informações
  #     - máximo 2 frases

  #     Mensagem do usuário:
  #     #{message}
  #   PROMPT

  #   client = OpenAI::Client.new

  #   response = client.chat(
  #     parameters: {
  #       model: "gpt-4.1-mini",
  #       messages: [
  #         {
  #           role: "user",
  #           content: prompt
  #         }
  #       ]
  #     }
  #   )

  #   response.dig("choices", 0, "message", "content")
  # end

  def extract_lead_data(message)
    email = message.match(/\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b/i)&.to_s

    phone = message.gsub(/\D/, '').match(/(\d{10,13})/)&.to_s

    {
      name: extract_name(message),
      company: nil,
      email: email,
      phone: phone
    }
  end

  def extract_name(message)
    return nil if message.include?("@")

    words = message.split(" ")

    ignored_words = %w[
      oi olá ola meu minha queria preciso orçamento orcamento
    ]

    possible_name = words.find do |word|
      clean = word.downcase.gsub(/[^a-zà-ÿ]/i, '')

      clean.match?(/^[a-zà-ÿ]+$/i) &&
        clean.length > 2 &&
        !ignored_words.include?(clean)
    end

    possible_name&.capitalize
  end

  def build_response(message, lead_data)
    has_name = lead_data[:name].present?
    has_contact = lead_data[:phone].present? || lead_data[:email].present?

    if has_name && !has_contact
      "Agora me envie seu WhatsApp ou e-mail para que um especialista da Quickset entre em contato."
    elsif has_contact
      "Recebemos seu contato! Um especialista da Quickset falará com você em breve."
    else
      "Para continuar, me informe seu nome e WhatsApp ou e-mail."
    end
  end
end