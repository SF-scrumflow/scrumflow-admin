class CreateEnterpriseCrmProfiles < ActiveRecord::Migration[7.2]
  def change
    create_table :enterprise_crm_profiles do |t|
      # Referência ao ambiente no banco ScrumFlow (string, igual enterprise_billings)
      t.string :enterprise_id, null: false

      # Estágio CRM manual definido pelo time
      t.string :crm_stage, default: "novo_ambiente"

      # Admin responsável pelo acompanhamento deste cliente
      t.bigint :admin_id

      # Datas de acompanhamento
      t.datetime :last_contacted_at
      t.datetime :next_follow_up_at

      # Origem do lead/ambiente
      t.string :source

      # Tags livres em JSON (ex: ["vip", "indicação", "trial_quente"])
      t.jsonb :tags, default: []

      # Notas internas do time sobre o cliente
      t.text :notes

      # Motivo de perda ou cancelamento (preenchido quando relevante)
      t.string :loss_reason

      t.timestamps
    end

    add_index :enterprise_crm_profiles, :enterprise_id, unique: true
    add_index :enterprise_crm_profiles, :admin_id
    add_index :enterprise_crm_profiles, :crm_stage
    add_index :enterprise_crm_profiles, :next_follow_up_at
    add_index :enterprise_crm_profiles, :tags, using: :gin
  end
end
