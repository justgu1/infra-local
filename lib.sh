# Funções compartilhadas por up.sh e provision.sh.
cd "$(dirname "${BASH_SOURCE[0]}")"
umask 077

random_secret() { openssl rand -hex 24; }

compose() { docker compose "$@"; }

# provision_project <nome>: cria o que faltar e mantém a senha já gerada
provision_project() {
  local name="$1" file="projects/$1.env" password bucket
  [[ "$name" =~ ^[a-z][a-z0-9_-]{1,40}$ ]] || { echo "nome inválido: $name (use a-z, 0-9, _ e -)" >&2; return 1; }
  case "$name" in
    postgres | default | template0 | template1) echo "nome reservado: $name" >&2; return 1 ;;
  esac
  mkdir -p projects
  password=$(sed -n 's/^PROJECT_PASSWORD=//p' "$file" 2>/dev/null || true)
  [ -n "$password" ] || password=$(random_secret)
  bucket=${name//_/-}

  # Postgres: role e banco com o nome do projeto, como em produção
  compose exec -T postgres psql -v ON_ERROR_STOP=1 -qU postgres -v name="$name" -v password="$password" <<'SQL'
SELECT format('CREATE ROLE %I LOGIN', :'name') WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = :'name') \gexec
ALTER ROLE :"name" WITH LOGIN CREATEROLE PASSWORD :'password';
SELECT format('CREATE DATABASE %I OWNER %I', :'name', :'name') WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = :'name') \gexec
SQL
  compose exec -T postgres psql -v ON_ERROR_STOP=1 -qU postgres -d "$name" <<'SQL'
SET client_min_messages = warning;
CREATE EXTENSION IF NOT EXISTS vector;
CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS unaccent;
SQL

  # Redis: mesma regra de ACL da produção (chaves limitadas a "<nome>_*")
  compose exec -T redis redis-cli ACL SETUSER "$name" reset on ">$password" "~${name}_*" "&*" +@all -flushall -flushdb -config -shutdown >/dev/null
  compose exec -T redis redis-cli ACL SAVE >/dev/null

  # um bucket com o mesmo nome nos dois S3
  compose exec -T -e BUCKET="$bucket" minio sh -ec '
    export MC_CONFIG_DIR=/tmp/mc
    for target in minio:http://localhost:9000 rustfs:http://infra-rustfs:9000; do
      alias=${target%%:*}
      for attempt in $(seq 1 30); do
        mc alias set "$alias" "${target#*:}" "$MINIO_ROOT_USER" "$MINIO_ROOT_PASSWORD" >/dev/null 2>&1 && break
        [ "$attempt" -lt 30 ] || { echo "$alias não respondeu" >&2; exit 1; }
        sleep 2
      done
      mc mb --ignore-existing "$alias/$BUCKET" >/dev/null
    done'

  cat > "$file" <<EOF
PROJECT_PASSWORD=$password

# de dentro de um container na rede dev-infra-pessoal
DATABASE_URL=postgresql://$name:$password@infra-postgres:5432/$name
REDIS_URL=redis://$name:$password@infra-redis:6379
REDIS_PREFIX=${name}_
S3_BUCKET=$bucket
S3_ENDPOINT=http://infra-minio:9000
S3_ENDPOINT_RUSTFS=http://infra-rustfs:9000
S3_ACCESS_KEY=$(sed -n 's/^S3_ACCESS_KEY=//p' .env)
S3_SECRET_KEY=$(sed -n 's/^S3_SECRET_KEY=//p' .env)
SMTP_HOST=infra-mailpit
SMTP_PORT=1025
EOF
  echo "projeto $name pronto: $PWD/$file"
}
