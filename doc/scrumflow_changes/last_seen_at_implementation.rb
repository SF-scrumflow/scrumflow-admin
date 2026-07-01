# ARQUIVO DE REFERÊNCIA — mostra onde e como aplicar no projeto ScrumFlow.
# NÃO executar a partir do Admin.
# Adaptar conforme estrutura real do ScrumFlow (nomes de controller, concern, etc).

# =============================================================================
# 1. CONCERN reutilizável — app/controllers/concerns/tracks_user_activity.rb
# =============================================================================
#
# Centraliza a lógica em um concern para não duplicar nos controllers.

module TracksUserActivity
  extend ActiveSupport::Concern

  LAST_SEEN_THROTTLE = 15.minutes

  private

  def track_last_seen
    return unless defined?(current_user) && current_user.present?
    return unless current_user.respond_to?(:last_seen_at)

    # Throttle: só atualiza se ainda não atualizou nos últimos 15 minutos.
    # Evita um UPDATE a cada requisição em endpoints de polling.
    if current_user.last_seen_at.blank? || current_user.last_seen_at < LAST_SEEN_THROTTLE.ago
      current_user.update_column(:last_seen_at, Time.current)
    end
  rescue ActiveRecord::ActiveRecordError
    # Silencia erros de banco para não derrubar a requisição do usuário
  end
end

# =============================================================================
# 2. BASE CONTROLLER autenticado — ex: Api::BaseController ou ApplicationController
# =============================================================================
#
# Incluir o concern e chamar track_last_seen em todo request autenticado.
#
# class Api::BaseController < ActionController::API  (ou ApplicationController)
#   include TracksUserActivity
#
#   before_action :authenticate_user!
#   after_action  :track_last_seen   # after_action = não atrasa a resposta ao cliente
# end

# =============================================================================
# 3. AUTH CONTROLLER — atualizar no login
# =============================================================================
#
# No método de login bem-sucedido, atualizar TANTO last_login_at QUANTO last_seen_at.
# Exemplo para Api::AuthController ou SessionsController:
#
# def login  # (ou create, ou sign_in)
#   user = User.find_by(email: params[:email])
#
#   if user&.authenticate(params[:password])  # ou authenticate_by_token, Devise, etc.
#     now = Time.current
#     user.update_columns(
#       last_login_at: now,
#       last_seen_at:  now
#     )
#     # ... gerar token, renderizar resposta, etc.
#   end
# end

# =============================================================================
# 4. NOTAS IMPORTANTES
# =============================================================================
#
# - update_column e update_columns NÃO disparam callbacks nem validações.
#   São seguros para uso em after_action (rápidos e diretos ao banco).
#
# - O índice composto (enterprise_id, last_seen_at) criado na migration
#   é essencial para a query do Admin:
#   SELECT enterprise_id, MAX(last_seen_at) FROM users GROUP BY enterprise_id
#
# - Se o ScrumFlow usar Devise, o campo current_sign_in_at já existe.
#   Nesse caso, avaliar se ele é suficiente antes de criar last_seen_at.
#   Diferença:
#     * current_sign_in_at → atualizado só no login (Devise padrão)
#     * last_seen_at       → atualizado a cada uso do sistema (mais preciso)
#
# - O throttle de 15 minutos é uma sugestão. Pode ser ajustado.
#   Valores menores = mais precisão, mais UPDATEs.
#   Valores maiores = menos precisão, menos carga no banco.
