#!/usr/bin/env bash
# Cria banco, role, usuário Redis e buckets de um projeto. Pode ser repetido.
set -euo pipefail
[ $# -eq 1 ] || { echo "uso: ./provision.sh <nome-do-projeto>" >&2; exit 1; }
source "$(dirname "$0")/lib.sh"
provision_project "$1"
