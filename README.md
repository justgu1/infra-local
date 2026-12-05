# infra-local

Base de desenvolvimento compartilhada por projetos de qualquer stack (Node, Python, Go, Laravel...). Cada projeto continua com o próprio Docker e usa daqui o banco, o cache, o armazenamento, o e-mail e o roteamento. Só para desenvolvimento local.

## O que sobe

| Serviço | Dentro da rede | No navegador ou host |
|---|---|---|
| Traefik 3.7 | | porta 80, painel em `traefik.test` |
| PostgreSQL 17 + pgvector | `infra-postgres:5432` | `127.0.0.1:5432` |
| Redis 8.0 | `infra-redis:6379` | `127.0.0.1:6379` |
| MinIO | `infra-minio:9000` | `minio.test` (console), `s3.minio.test` |
| RustFS | `infra-rustfs:9000` | `rustfs.test/rustfs/console/`, `s3.rustfs.test` |
| Mailpit | `infra-mailpit:1025` (SMTP) | `mail.test`, `127.0.0.1:1025` |

MinIO e RustFS sobem juntos para comparar os dois: um projeto troca de um para o outro mudando só o endpoint.

Nos projetos, use os nomes `infra-*`. Um nome curto como `redis` pode colidir com um serviço do próprio projeto.

## Uso

Requer Linux ou WSL2 com Docker Engine e Compose.

```bash
./up.sh                      # sobe tudo; repetir é seguro
./up.sh --watch              # idem, e acompanha os logs (Ctrl+C não para os containers)
./provision.sh meu-projeto   # cria o que o projeto precisa; repetir é seguro
```

`up.sh` gera o `.env` com senhas aleatórias na primeira vez. `provision.sh` grava as credenciais e URLs do projeto em `projects/<nome>.env`. Os dois arquivos ficam fora do git.

Para cada projeto são criados:

- role e banco PostgreSQL com o nome do projeto (`CREATEROLE`, para o projeto criar o próprio usuário restrito) e as extensões `vector`, `pg_trgm`, `pgcrypto` e `unaccent`;
- usuário Redis restrito às chaves `<nome>_*`;
- um bucket no MinIO e outro no RustFS (`_` vira `-`).

O usuário do S3 é o administrador, compartilhado entre os projetos.

## Domínios `.test` no Windows

Com os containers no ar, no PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File \\wsl.localhost\<distro>\<caminho>\infra-local\hosts.ps1
```

O script pede elevação e grava no `hosts` os domínios declarados nos containers. Rode de novo quando um projeto novo declarar um domínio. Em Linux sem Windows, acrescente os domínios ao `/etc/hosts`.

## Ligar um projeto

Veja [`examples/hello`](examples/hello):

1. Só o nginx do projeto entra na rede externa `dev-infra-pessoal` para receber tráfego, com os labels do Traefik.
2. O nginx expõe o app e apenas as rotas de API escolhidas; `nginx/proxy.conf` é a base de proxy.
3. Serviços que precisam de banco ou cache entram também em `dev-infra-pessoal`.

```bash
cd examples/hello && docker compose up -d
curl -H 'Host: hello.test' http://127.0.0.1/api/health
```

## WSL2 e containers parados

O WSL2 encerra a distro quando não há nenhum terminal aberto, e os containers param junto. Para mantê-la ligada, no arquivo `%UserProfile%\.wslconfig`:

```ini
[general]
instanceIdleTimeout=-1

[wsl2]
vmIdleTimeout=-1
```

## Apagar tudo

```bash
docker compose down -v    # remove também os dados
```
