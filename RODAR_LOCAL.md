# Rodar o Scrumflow Admin local

Passo a passo usado para subir a tela administrativa localmente.

## 1. Subir o Postgres local do admin

```bash
docker start scrumflow-postgres
```

Esse container deve expor o Postgres em `127.0.0.1:5433`.

## 2. Entrar no projeto

```bash
cd /home/augusto/projetos/scrumflow-admin
```

## 3. Preparar o banco

Use a `DATABASE_URL` para evitar erro de senha no Postgres:

```bash
DATABASE_URL=postgres://postgres:postgres@127.0.0.1:5433/scrumflow_admin_development bin/rails db:prepare
```

## 4. Subir o admin

```bash
rm -f tmp/pids/server.pid
DATABASE_URL=postgres://postgres:postgres@127.0.0.1:5433/scrumflow_admin_development PORT=3001 bin/dev
```

Abra:

```text
http://localhost:3001/admin/enterprises
```

Se cair na tela de login:

```text
http://localhost:3001/admins/sign_in
```

## 5. Criar ou resetar o admin local

Em outro terminal:

```bash
cd /home/augusto/projetos/scrumflow-admin
DATABASE_URL=postgres://postgres:postgres@127.0.0.1:5433/scrumflow_admin_development bin/rails runner 'admin = Admin.find_or_initialize_by(email: "admin@scrumflow.com.br"); admin.password = "password123"; admin.password_confirmation = "password123"; admin.role = "admin"; admin.save!; puts "OK"'
```

Credenciais:

```text
admin@scrumflow.com.br
password123
```

## Observacoes

- Nao usar o front do `scrumflow-front`; essa tela admin e server-rendered pelo Rails do `scrumflow-admin`.
- Se aparecer `A server is already running`, remova `tmp/pids/server.pid` e suba de novo.
- Nao rodar `docker compose down -v` se nao quiser apagar volumes/bancos locais.
