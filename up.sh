#!/usr/bin/env bash
# Sobe a stack inteira. Pode ser repetido: só cria o que falta.
# Com --watch, fica mostrando os logs dos containers; Ctrl+C sai sem pará-los.
set -euo pipefail
case "$*" in
  "") watch= ;;
  --watch) watch=1 ;;
  *) echo "uso: ./up.sh [--watch]" >&2; exit 1 ;;
esac
source "$(dirname "$0")/lib.sh"

docker info >/dev/null 2>&1 || { echo "Docker não está acessível" >&2; exit 1; }

touch .env
for key in POSTGRES_PASSWORD REDIS_PASSWORD S3_ACCESS_KEY S3_SECRET_KEY; do
  if ! grep -q "^$key=." .env; then
    sed -i "/^$key=/d" .env
    echo "$key=$(random_secret)" >> .env
  fi
done

docker network inspect dev-infra-pessoal >/dev/null 2>&1 || docker network create dev-infra-pessoal >/dev/null
compose up -d --wait --remove-orphans

# recria o que faltar para projetos já registrados (por exemplo, depois de apagar volumes)
for file in projects/*.env; do
  [ -e "$file" ] || continue
  provision_project "$(basename "$file" .env)"
done

compose ps --format 'table {{.Service}}\t{{.Status}}'
echo
echo "http://traefik.test  http://mail.test  http://minio.test  http://rustfs.test/rustfs/console/"
echo "Domínios no Windows: rode hosts.ps1 (veja o README)."

if [ -n "$watch" ]; then
  echo
  echo "Logs (Ctrl+C sai; os containers continuam no ar):"
  compose logs --follow --tail 20
fi
