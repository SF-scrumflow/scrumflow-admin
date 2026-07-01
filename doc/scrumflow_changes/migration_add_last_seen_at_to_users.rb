# ARQUIVO DE REFERÊNCIA — copiar para db/migrate/ no projeto ScrumFlow.
# NÃO rodar a partir do Admin.
# Ajustar o timestamp (YYYYMMDDHHMMSS) conforme convenção do projeto ScrumFlow.
#
# O que faz: adiciona a coluna last_seen_at na tabela users.
# Risco: BAIXO. Operação aditiva, não altera dados existentes.
# Reversão: rails db:migrate:down VERSION=XXXXXX (remove a coluna, nenhum dado perdido).

class AddLastSeenAtToUsers < ActiveRecord::Migration[7.x]
  def change
    add_column :users, :last_seen_at, :datetime
    add_column :users, :last_login_at, :datetime  # opcional — separa login de atividade

    add_index :users, :last_seen_at
    add_index :users, [ :enterprise_id, :last_seen_at ]  # útil para a query do Admin
  end
end
