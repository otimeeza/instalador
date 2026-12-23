#!/usr/bin/env bash
# ════════════════════════════════════════════════════════════════════════════
#  OTIMEEZA · Instalador automático
#  Docker Swarm + Traefik (SSL) + Portainer + Postgres (pgvector) + Redis
#  + n8n (modo fila) + Chatwoot + OtiWA (API de WhatsApp)
#
#  Uso:  bash <(curl -sSL https://raw.githubusercontent.com/otimeeza/instalador/main/instalador.sh)
#  Testado em Ubuntu 22.04 / 24.04 e Debian 12 (VPS limpa, rodando como root)
# ════════════════════════════════════════════════════════════════════════════
set -Eeuo pipefail

VERSAO="1.0.0"
BASE_DIR="/opt/otimeeza"
STACKS_DIR="$BASE_DIR/stacks"
CUSTOM_DIR="$BASE_DIR/n8n-custom"   # nós próprios do n8n (ex.: OtiWA)
RAW_REPO="${RAW_REPO:-https://raw.githubusercontent.com/otimeeza/instalador/main}"
CRED_FILE="$BASE_DIR/credenciais.env"
LOG_FILE="$BASE_DIR/instalador.log"
REDE="otimeeza_net"
TZ_PADRAO="America/Sao_Paulo"

# Imagens (pode sobrescrever via variável de ambiente antes de rodar)
IMG_TRAEFIK="${IMG_TRAEFIK:-traefik:v3.6}"
IMG_PORTAINER="${IMG_PORTAINER:-portainer/portainer-ce:lts}"
IMG_AGENT="${IMG_AGENT:-portainer/agent:lts}"
IMG_POSTGRES="${IMG_POSTGRES:-pgvector/pgvector:pg16}"
IMG_REDIS="${IMG_REDIS:-redis:7-alpine}"
IMG_N8N="${IMG_N8N:-n8nio/n8n:latest}"
IMG_CHATWOOT="${IMG_CHATWOOT:-chatwoot/chatwoot:latest}"
IMG_OTIWA="${IMG_OTIWA:-ghcr.io/otimeeza/otiwa:latest}"

# ───────────────────────────── visual ─────────────────────────────
VERDE='\033[1;32m'; AMARELO='\033[1;33m'; VERMELHO='\033[1;31m'; AZUL='\033[1;36m'; CINZA='\033[0;37m'; NC='\033[0m'

banner() {
  clear || true
  echo -e "${AZUL}"
  cat <<'EOF'
   ██████╗ ████████╗██╗███╗   ███╗███████╗███████╗███████╗ █████╗
  ██╔═══██╗╚══██╔══╝██║████╗ ████║██╔════╝██╔════╝╚══███╔╝██╔══██╗
  ██║   ██║   ██║   ██║██╔████╔██║█████╗  █████╗    ███╔╝ ███████║
  ██║   ██║   ██║   ██║██║╚██╔╝██║██╔══╝  ██╔══╝   ███╔╝  ██╔══██║
  ╚██████╔╝   ██║   ██║██║ ╚═╝ ██║███████╗███████╗███████╗██║  ██║
   ╚═════╝    ╚═╝   ╚═╝╚═╝     ╚═╝╚══════╝╚══════╝╚══════╝╚═╝  ╚═╝
EOF
  echo -e "${NC}${CINZA}                 Instalador automático · v${VERSAO}${NC}\n"
}

ok()    { echo -e "  ${VERDE}✔${NC} $*"; }
info()  { echo -e "  ${AZUL}➜${NC} $*"; }
aviso() { echo -e "  ${AMARELO}!${NC} $*"; }
erro()  { echo -e "  ${VERMELHO}✖ $*${NC}"; }
morrer(){ erro "$*"; echo -e "  Log completo em: ${LOG_FILE}"; exit 1; }

trap 'erro "Falha na linha $LINENO. Veja o log em $LOG_FILE"' ERR

# lê sempre do terminal (funciona com bash <(curl) e com curl | bash)
perguntar() { # perguntar VAR "Texto" [padrão]
  local __var="$1" __txt="$2" __def="${3:-}" __r
  if [[ -n "$__def" ]]; then
    read -r -p "$(echo -e "  ${AZUL}?${NC} ${__txt} ${CINZA}[${__def}]${NC}: ")" __r </dev/tty || true
    __r="${__r:-$__def}"
  else
    while [[ -z "${__r:-}" ]]; do
      read -r -p "$(echo -e "  ${AZUL}?${NC} ${__txt}: ")" __r </dev/tty || true
    done
  fi
  printf -v "$__var" '%s' "$__r"
}

confirmar() { # confirmar "Texto" → 0 se sim
  local r
  read -r -p "$(echo -e "  ${AMARELO}?${NC} $1 ${CINZA}(s/n)${NC}: ")" r </dev/tty || true
  [[ "${r,,}" == s* || "${r,,}" == y* ]]
}

segredo() { openssl rand -hex "${1:-16}"; }
senha_forte() { openssl rand -base64 24 | tr -dc 'A-Za-z0-9' | head -c "${1:-20}"; }

rodar() { # executa silenciosamente e manda tudo para o log
  echo "+ $*" >>"$LOG_FILE"
  "$@" >>"$LOG_FILE" 2>&1
}

# ───────────────────────────── credenciais ─────────────────────────────
carregar_cred() { [[ -f "$CRED_FILE" ]] && set -a && . "$CRED_FILE" && set +a || true; }

salvar_cred() { # salvar_cred CHAVE valor
  local k="$1" v="$2"
  touch "$CRED_FILE"; chmod 600 "$CRED_FILE"
  if grep -q "^${k}=" "$CRED_FILE"; then
    sed -i "s|^${k}=.*|${k}='${v//|/\\|}'|" "$CRED_FILE"
  else
    echo "${k}='${v}'" >>"$CRED_FILE"
  fi
  printf -v "$k" '%s' "$v"
}

garantir_cred() { # garantir_cred CHAVE gerador... (só gera se ainda não existir)
  local k="$1"; shift
  if [[ -z "${!k:-}" ]]; then salvar_cred "$k" "$("$@")"; fi
}

# ───────────────────────────── checagens ─────────────────────────────
checar_sistema() {
  [[ $EUID -eq 0 ]] || morrer "Rode como root (sudo -i)."
  mkdir -p "$BASE_DIR" "$STACKS_DIR"; touch "$LOG_FILE"
  if ! command -v jq >/dev/null 2>&1 || ! command -v curl >/dev/null 2>&1 || ! command -v openssl >/dev/null 2>&1; then
    info "Instalando ferramentas básicas (curl, jq, openssl)…"
    DEBIAN_FRONTEND=noninteractive rodar apt-get update -y
    DEBIAN_FRONTEND=noninteractive rodar apt-get install -y curl jq openssl ca-certificates
  fi
  . /etc/os-release
  case "$ID" in
    ubuntu|debian) ok "Sistema: $PRETTY_NAME" ;;
    *) aviso "Sistema $PRETTY_NAME não testado."; confirmar "Continuar mesmo assim?" || exit 1 ;;
  esac
  local mem; mem=$(awk '/MemTotal/ {print int($2/1024)}' /proc/meminfo)
  if (( mem < 3500 )); then
    aviso "Servidor com ${mem}MB de RAM. Recomendado: 4GB+ para a stack completa (Chatwoot é pesado)."
    confirmar "Continuar?" || exit 1
  else
    ok "Memória: ${mem}MB"
  fi
}

ip_publico() {
  curl -fsS4 --max-time 5 https://api.ipify.org 2>/dev/null \
    || curl -fsS4 --max-time 5 https://ifconfig.me 2>/dev/null \
    || hostname -I | awk '{print $1}'
}

checar_dns() { # checar_dns dominio
  local d="$1" ip
  command -v resolvectl >/dev/null 2>&1 && resolvectl flush-caches >/dev/null 2>&1 || true
  ip=$(getent ahostsv4 "$d" 2>/dev/null | awk '{print $1; exit}' || true)
  if [[ -z "$ip" ]]; then
    aviso "$d ainda não resolve. Crie um registro A apontando para ${SERVER_IP}."
    return 1
  elif [[ "$ip" != "$SERVER_IP" ]]; then
    aviso "$d aponta para $ip, mas este servidor é ${SERVER_IP} (se usar proxy do Cloudflare, deixe a nuvem cinza)."
    return 1
  fi
  ok "$d → $ip"
}

# ───────────────────────────── base: docker + swarm ─────────────────────────────
instalar_docker() {
  info "Atualizando pacotes e instalando dependências…"
  export DEBIAN_FRONTEND=noninteractive
  rodar apt-get update -y
  rodar apt-get install -y curl jq openssl ca-certificates gnupg lsb-release apache2-utils
  rodar timedatectl set-timezone "$TZ_PADRAO" || true
  ok "Dependências instaladas"

  if ! command -v docker >/dev/null 2>&1; then
    info "Instalando Docker…"
    curl -fsSL https://get.docker.com | sh >>"$LOG_FILE" 2>&1 || morrer "Falha ao instalar o Docker"
    systemctl enable --now docker >>"$LOG_FILE" 2>&1
  fi
  ok "Docker $(docker version --format '{{.Server.Version}}' 2>/dev/null)"

  if [[ "$(docker info --format '{{.Swarm.LocalNodeState}}')" != "active" ]]; then
    info "Iniciando Docker Swarm…"
    rodar docker swarm init --advertise-addr "$SERVER_IP" || morrer "Falha no swarm init"
  fi
  ok "Docker Swarm ativo"

  if ! docker network inspect "$REDE" >/dev/null 2>&1; then
    rodar docker network create --driver overlay --attachable "$REDE"
  fi
  ok "Rede ${REDE} pronta"
}

# ───────────────────────────── deploy ─────────────────────────────
PORTAINER_JWT=""
PORTAINER_EID=""
PORTAINER_SWARM_ID=""

portainer_api() { # portainer_api METODO /rota [json]
  local m="$1" r="$2" d="${3:-}"
  local args=(-sk --max-time 60 --resolve "${DOMINIO_PORTAINER}:443:127.0.0.1" -X "$m"
    -H "Content-Type: application/json")
  [[ -n "$PORTAINER_JWT" ]] && args+=(-H "Authorization: Bearer ${PORTAINER_JWT}")
  [[ -n "${PORTAINER_SETUP_TOKEN:-}" ]] && args+=(-H "X-Setup-Token: ${PORTAINER_SETUP_TOKEN}")
  [[ -n "$d" ]] && args+=(-d "$d")
  curl "${args[@]}" "https://${DOMINIO_PORTAINER}/api${r}"
}

portainer_login() {
  [[ -n "$PORTAINER_JWT" ]] && return 0
  [[ -n "${DOMINIO_PORTAINER:-}" && -n "${PORTAINER_SENHA:-}" ]] || return 1
  PORTAINER_JWT=$(portainer_api POST /auth "{\"username\":\"admin\",\"password\":\"${PORTAINER_SENHA}\"}" | jq -r '.jwt // empty' 2>/dev/null || true)
  [[ -n "$PORTAINER_JWT" ]] || return 1
  PORTAINER_EID=$(portainer_api GET /endpoints | jq -r '.[0].Id // empty' 2>/dev/null || true)
  [[ -n "$PORTAINER_EID" ]] || return 1
  PORTAINER_SWARM_ID=$(portainer_api GET "/endpoints/${PORTAINER_EID}/docker/swarm" | jq -r '.ID // empty' 2>/dev/null || true)
  [[ -n "$PORTAINER_SWARM_ID" ]]
}

# Sobe a stack pelo Portainer (fica 100% editável lá). Se não der, usa docker stack deploy.
deploy_stack() { # deploy_stack nome arquivo
  local nome="$1" arq="$2"
  if portainer_login; then
    local existe
    existe=$(portainer_api GET /stacks | jq -r --arg n "$nome" '.[] | select(.Name==$n) | .Id' 2>/dev/null || true)
    local body
    if [[ -n "$existe" ]]; then
      body=$(jq -n --rawfile c "$arq" '{stackFileContent:$c, prune:false, pullImage:true}')
      if portainer_api PUT "/stacks/${existe}?endpointId=${PORTAINER_EID}" "$body" | jq -e '.Id' >/dev/null 2>&1; then
        ok "Stack ${nome} atualizada (Portainer)"; return 0
      fi
    else
      body=$(jq -n --arg n "$nome" --arg s "$PORTAINER_SWARM_ID" --rawfile c "$arq" \
        '{name:$n, swarmID:$s, stackFileContent:$c}')
      if portainer_api POST "/stacks/create/swarm/string?endpointId=${PORTAINER_EID}" "$body" | jq -e '.Id' >/dev/null 2>&1; then
        ok "Stack ${nome} criada (Portainer)"; return 0
      fi
    fi
    aviso "Portainer recusou a stack ${nome}; usando docker stack deploy"
  fi
  rodar docker stack deploy --prune --resolve-image always -c "$arq" "$nome" || morrer "Falha ao subir a stack ${nome}"
  ok "Stack ${nome} no ar"
}

esperar_servico() { # esperar_servico nome_servico [segundos]
  local s="$1" t="${2:-300}" i=0
  info "Aguardando ${s} ficar pronto…"
  while (( i < t )); do
    local rep
    rep=$(docker service ls --filter "name=${s}" --format '{{.Replicas}}' 2>/dev/null | head -1)
    if [[ "$rep" =~ ^([0-9]+)/([0-9]+) ]] && [[ "${BASH_REMATCH[1]}" == "${BASH_REMATCH[2]}" ]] && [[ "${BASH_REMATCH[1]}" != "0" ]]; then
      ok "${s} rodando"; return 0
    fi
    sleep 5; i=$((i + 5))
  done
  aviso "${s} demorou mais que ${t}s. Confira com: docker service ps ${s} --no-trunc"
  return 1
}

container_de() { docker ps -q -f "name=${1}" | head -1; }

# ───────────────────────────── stacks ─────────────────────────────
stack_traefik() {
  cat >"$STACKS_DIR/traefik.yml" <<EOF
version: "3.8"
services:
  traefik:
    image: ${IMG_TRAEFIK}
    command:
      - "--api.dashboard=true"
      - "--providers.swarm=true"
      - "--providers.swarm.endpoint=unix:///var/run/docker.sock"
      - "--providers.swarm.exposedbydefault=false"
      - "--providers.swarm.network=${REDE}"
      - "--entrypoints.web.address=:80"
      - "--entrypoints.web.http.redirections.entrypoint.to=websecure"
      - "--entrypoints.web.http.redirections.entrypoint.scheme=https"
      - "--entrypoints.web.http.redirections.entrypoint.permanent=true"
      - "--entrypoints.websecure.address=:443"
      - "--entrypoints.websecure.transport.respondingTimeouts.readTimeout=600s"
      - "--certificatesresolvers.letsencryptresolver.acme.httpchallenge=true"
      - "--certificatesresolvers.letsencryptresolver.acme.httpchallenge.entrypoint=web"
      - "--certificatesresolvers.letsencryptresolver.acme.email=${EMAIL_SSL}"
      - "--certificatesresolvers.letsencryptresolver.acme.storage=/etc/traefik/letsencrypt/acme.json"
      - "--log.level=ERROR"
    ports:
      - { target: 80, published: 80, mode: host }
      - { target: 443, published: 443, mode: host }
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock:ro
      - traefik_certificados:/etc/traefik/letsencrypt
    networks: [${REDE}]
    deploy:
      placement:
        constraints: [node.role == manager]
      labels:
        - traefik.enable=true
        - traefik.http.routers.traefik.rule=Host(\`${DOMINIO_TRAEFIK}\`)
        - traefik.http.routers.traefik.entrypoints=websecure
        - traefik.http.routers.traefik.tls.certresolver=letsencryptresolver
        - traefik.http.routers.traefik.service=api@internal
        - traefik.http.routers.traefik.middlewares=traefik-auth
        - traefik.http.middlewares.traefik-auth.basicauth.users=${TRAEFIK_AUTH}
        - traefik.http.services.traefik.loadbalancer.server.port=8080
volumes:
  traefik_certificados:
networks:
  ${REDE}:
    external: true
EOF
}

stack_portainer() {
  cat >"$STACKS_DIR/portainer.yml" <<EOF
version: "3.8"
services:
  agent:
    image: ${IMG_AGENT}
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock
      - /var/lib/docker/volumes:/var/lib/docker/volumes
    networks: [${REDE}]
    deploy:
      mode: global
      placement:
        constraints: [node.platform.os == linux]
  portainer:
    image: ${IMG_PORTAINER}
    command: -H tcp://tasks.agent:9001 --tlsskipverify --setup-token ${PORTAINER_SETUP_TOKEN}
    volumes:
      - portainer_dados:/data
    networks: [${REDE}]
    deploy:
      replicas: 1
      placement:
        constraints: [node.role == manager]
      labels:
        - traefik.enable=true
        - traefik.http.routers.portainer.rule=Host(\`${DOMINIO_PORTAINER}\`)
        - traefik.http.routers.portainer.entrypoints=websecure
        - traefik.http.routers.portainer.tls.certresolver=letsencryptresolver
        - traefik.http.routers.portainer.service=portainer
        - traefik.http.services.portainer.loadbalancer.server.port=9000
volumes:
  portainer_dados:
networks:
  ${REDE}:
    external: true
EOF
}

stack_postgres() {
  cat >"$STACKS_DIR/postgres.yml" <<EOF
version: "3.8"
services:
  postgres:
    image: ${IMG_POSTGRES}
    command: ["postgres", "-c", "max_connections=500", "-c", "shared_buffers=256MB"]
    environment:
      - POSTGRES_PASSWORD=${POSTGRES_SENHA}
      - TZ=${TZ_PADRAO}
    volumes:
      - postgres_dados:/var/lib/postgresql/data
    networks: [${REDE}]
    deploy:
      replicas: 1
      placement:
        constraints: [node.role == manager]
      resources:
        limits: { cpus: "1", memory: 1024M }
volumes:
  postgres_dados:
networks:
  ${REDE}:
    external: true
EOF
}

stack_redis() {
  cat >"$STACKS_DIR/redis.yml" <<EOF
version: "3.8"
services:
  redis:
    image: ${IMG_REDIS}
    command: ["redis-server", "--appendonly", "yes", "--port", "6379", "--requirepass", "${REDIS_SENHA}"]
    volumes:
      - redis_dados:/data
    networks: [${REDE}]
    deploy:
      replicas: 1
      placement:
        constraints: [node.role == manager]
      resources:
        limits: { cpus: "0.5", memory: 512M }
volumes:
  redis_dados:
networks:
  ${REDE}:
    external: true
EOF
}

stack_n8n() {
  cat >"$STACKS_DIR/n8n.yml" <<EOF
version: "3.8"

x-n8n-env: &n8n-env
  - NODE_ENV=production
  - N8N_ENCRYPTION_KEY=${N8N_ENCRYPTION_KEY}
  - DB_TYPE=postgresdb
  - DB_POSTGRESDB_HOST=postgres_postgres
  - DB_POSTGRESDB_PORT=5432
  - DB_POSTGRESDB_DATABASE=n8n
  - DB_POSTGRESDB_USER=postgres
  - DB_POSTGRESDB_PASSWORD=${POSTGRES_SENHA}
  - N8N_HOST=${DOMINIO_N8N}
  - N8N_PROTOCOL=https
  - N8N_PROXY_HOPS=1
  - N8N_EDITOR_BASE_URL=https://${DOMINIO_N8N}/
  - WEBHOOK_URL=https://${DOMINIO_N8N_WEBHOOK}/
  - EXECUTIONS_MODE=queue
  - QUEUE_BULL_REDIS_HOST=redis_redis
  - QUEUE_BULL_REDIS_PORT=6379
  - QUEUE_BULL_REDIS_PASSWORD=${REDIS_SENHA}
  - QUEUE_BULL_REDIS_DB=2
  - OFFLOAD_MANUAL_EXECUTIONS_TO_WORKERS=true
  - N8N_RUNNERS_ENABLED=true
  - EXECUTIONS_DATA_PRUNE=true
  - EXECUTIONS_DATA_MAX_AGE=336
  - N8N_COMMUNITY_PACKAGES_ALLOW_TOOL_USAGE=true
  - N8N_REINSTALL_MISSING_PACKAGES=true
  - N8N_UNVERIFIED_PACKAGES_ENABLED=true
  - N8N_CUSTOM_EXTENSIONS=/home/node/.n8n/custom
  - N8N_DIAGNOSTICS_ENABLED=false
  - N8N_PERSONALIZATION_ENABLED=false
  - N8N_DEFAULT_LOCALE=pt-BR
  - GENERIC_TIMEZONE=${TZ_PADRAO}
  - TZ=${TZ_PADRAO}

services:
  editor:
    image: ${IMG_N8N}
    command: start
    volumes:
      - ${CUSTOM_DIR}:/home/node/.n8n/custom:ro
    environment: *n8n-env
    networks: [${REDE}]
    deploy:
      replicas: 1
      placement:
        constraints: [node.role == manager]
      resources:
        limits: { cpus: "1", memory: 1024M }
      labels:
        - traefik.enable=true
        - traefik.http.routers.n8n_editor.rule=Host(\`${DOMINIO_N8N}\`)
        - traefik.http.routers.n8n_editor.entrypoints=websecure
        - traefik.http.routers.n8n_editor.tls.certresolver=letsencryptresolver
        - traefik.http.routers.n8n_editor.service=n8n_editor
        - traefik.http.services.n8n_editor.loadbalancer.server.port=5678

  webhook:
    image: ${IMG_N8N}
    command: webhook
    volumes:
      - ${CUSTOM_DIR}:/home/node/.n8n/custom:ro
    environment: *n8n-env
    networks: [${REDE}]
    deploy:
      replicas: 1
      placement:
        constraints: [node.role == manager]
      resources:
        limits: { cpus: "1", memory: 1024M }
      labels:
        - traefik.enable=true
        - traefik.http.routers.n8n_webhook.rule=Host(\`${DOMINIO_N8N_WEBHOOK}\`)
        - traefik.http.routers.n8n_webhook.entrypoints=websecure
        - traefik.http.routers.n8n_webhook.tls.certresolver=letsencryptresolver
        - traefik.http.routers.n8n_webhook.service=n8n_webhook
        - traefik.http.services.n8n_webhook.loadbalancer.server.port=5678

  worker:
    image: ${IMG_N8N}
    command: worker --concurrency=10
    volumes:
      - ${CUSTOM_DIR}:/home/node/.n8n/custom:ro
    environment: *n8n-env
    networks: [${REDE}]
    deploy:
      replicas: 1
      placement:
        constraints: [node.role == manager]
      resources:
        limits: { cpus: "1", memory: 1024M }

networks:
  ${REDE}:
    external: true
EOF
}

stack_chatwoot() {
  cat >"$STACKS_DIR/chatwoot.yml" <<EOF
version: "3.8"

x-cw-env: &cw-env
  - INSTALLATION_NAME=Otimeeza
  - NODE_ENV=production
  - RAILS_ENV=production
  - INSTALLATION_ENV=docker
  - SECRET_KEY_BASE=${CHATWOOT_SECRET}
  - FRONTEND_URL=https://${DOMINIO_CHATWOOT}
  - DEFAULT_LOCALE=pt_BR
  - FORCE_SSL=false
  - ENABLE_ACCOUNT_SIGNUP=false
  - POSTGRES_HOST=postgres_postgres
  - POSTGRES_PORT=5432
  - POSTGRES_USERNAME=postgres
  - POSTGRES_PASSWORD=${POSTGRES_SENHA}
  - POSTGRES_DATABASE=chatwoot
  - REDIS_URL=redis://redis_redis:6379/1
  - REDIS_PASSWORD=${REDIS_SENHA}
  - ACTIVE_STORAGE_SERVICE=local
  - RAILS_LOG_TO_STDOUT=true
  - USE_INBOX_AVATAR_FOR_BOT=true
  - RAILS_MAX_THREADS=5
  - TZ=${TZ_PADRAO}
  # SMTP (opcional — preencha depois no Portainer para recuperar senha / convites)
  - MAILER_SENDER_EMAIL=
  - SMTP_ADDRESS=
  - SMTP_PORT=587
  - SMTP_USERNAME=
  - SMTP_PASSWORD=
  - SMTP_AUTHENTICATION=login
  - SMTP_ENABLE_STARTTLS_AUTO=true

services:
  app:
    image: ${IMG_CHATWOOT}
    entrypoint: docker/entrypoints/rails.sh
    # roda as migrações a cada start (evita o "esqueci o db:migrate" em atualizações)
    command: ["sh", "-c", "bundle exec rails db:chatwoot_prepare && bundle exec rails s -p 3000 -b 0.0.0.0"]
    environment: *cw-env
    volumes:
      - chatwoot_storage:/app/storage
    networks: [${REDE}]
    deploy:
      replicas: 1
      placement:
        constraints: [node.role == manager]
      resources:
        limits: { cpus: "1", memory: 1536M }
      labels:
        - traefik.enable=true
        - traefik.http.routers.chatwoot.rule=Host(\`${DOMINIO_CHATWOOT}\`)
        - traefik.http.routers.chatwoot.entrypoints=websecure
        - traefik.http.routers.chatwoot.tls.certresolver=letsencryptresolver
        - traefik.http.routers.chatwoot.service=chatwoot
        - traefik.http.services.chatwoot.loadbalancer.server.port=3000
        - traefik.http.services.chatwoot.loadbalancer.passHostHeader=true
        - traefik.http.middlewares.cw-proto.headers.customrequestheaders.X-Forwarded-Proto=https
        - traefik.http.routers.chatwoot.middlewares=cw-proto

  sidekiq:
    image: ${IMG_CHATWOOT}
    command: ["bundle", "exec", "sidekiq", "-C", "config/sidekiq.yml"]
    environment: *cw-env
    volumes:
      - chatwoot_storage:/app/storage
    networks: [${REDE}]
    deploy:
      replicas: 1
      placement:
        constraints: [node.role == manager]
      resources:
        limits: { cpus: "1", memory: 1024M }

volumes:
  chatwoot_storage:
networks:
  ${REDE}:
    external: true
EOF
}

stack_otiwa() {
  cat >"$STACKS_DIR/otiwa.yml" <<EOF
version: "3.8"
services:
  api:
    image: ${IMG_OTIWA}
    environment:
      - SERVER_URL=https://${DOMINIO_OTIWA}
      - SERVER_PORT=8080
      - AUTHENTICATION_API_KEY=${OTIWA_APIKEY}
      - DATABASE_CONNECTION_URI=postgresql://postgres:${POSTGRES_SENHA}@postgres_postgres:5432/otiwa
      - DATABASE_MESSAGE_RETENTION_DAYS=30
      - CONFIG_SESSION_PHONE_CLIENT=Otimeeza
      - CONFIG_SESSION_PHONE_NAME=Chrome
      - CHATWOOT_ENABLED=true
      - SEND_MIN_INTERVAL_MS=1200
      - TZ=${TZ_PADRAO}
    networks: [${REDE}]
    deploy:
      replicas: 1   # SEMPRE 1: a sessão do WhatsApp não pode rodar em dois containers
      placement:
        constraints: [node.role == manager]
      resources:
        limits: { cpus: "1", memory: 1024M }
      labels:
        - traefik.enable=true
        - traefik.http.routers.otiwa.rule=Host(\`${DOMINIO_OTIWA}\`)
        - traefik.http.routers.otiwa.entrypoints=websecure
        - traefik.http.routers.otiwa.tls.certresolver=letsencryptresolver
        - traefik.http.routers.otiwa.service=otiwa
        - traefik.http.services.otiwa.loadbalancer.server.port=8080
networks:
  ${REDE}:
    external: true
EOF
}

# ───────────────────────────── Cloudflare (DNS automático) ─────────────────────────────
# O token NÃO é salvo no servidor: vale só durante esta execução.
CF_ATIVO=0
CF_PERGUNTADO=0
CF_TOKEN="${CF_API_TOKEN:-}"
CF_ZONA=""

cf_api() { # cf_api METODO /rota [json]
  local args=(-sS --max-time 30 -X "$1" -H "Authorization: Bearer ${CF_TOKEN}" -H "Content-Type: application/json")
  [[ -n "${3:-}" ]] && args+=(-d "$3")
  curl "${args[@]}" "https://api.cloudflare.com/client/v4$2"
}

configurar_cloudflare() {
  [[ "$CF_ATIVO" == 1 || "$CF_PERGUNTADO" == 1 ]] && return 0
  CF_PERGUNTADO=1
  if [[ -z "$CF_TOKEN" ]]; then
    confirmar "Criar os registros de DNS automaticamente no Cloudflare?" || return 0
    echo -e "  ${CINZA}Token do Cloudflare com permissão Zone → DNS → Edit na zona ${DOMINIO_BASE} (não é salvo no servidor)${NC}"
    read -r -s -p "$(echo -e "  ${AZUL}?${NC} Token da API do Cloudflare: ")" CF_TOKEN </dev/tty || true
    echo
  fi
  [[ -n "$CF_TOKEN" ]] || { aviso "Sem token: crie os registros de DNS manualmente."; return 0; }
  local r
  r=$(cf_api GET "/zones?name=${DOMINIO_BASE}" || true)
  CF_ZONA=$(echo "$r" | jq -r '.result[0].id // empty' 2>/dev/null || true)
  if [[ -z "$CF_ZONA" ]]; then
    aviso "Não encontrei a zona ${DOMINIO_BASE} com esse token ($(echo "$r" | jq -r '.errors[0].message // "sem resposta"' 2>/dev/null)). Seguindo sem DNS automático."
    CF_TOKEN=""; return 0
  fi
  CF_ATIVO=1
  ok "Cloudflare conectado (zona ${DOMINIO_BASE})"
}

CF_FEITOS=" "
CF_MUDOU=0
cf_registrar() { # cf_registrar fqdn → cria/atualiza registro A (nuvem cinza) apontando para este servidor
  local nome="$1" r id atual body
  [[ "$CF_ATIVO" == 1 ]] || return 0
  # x.cliente.dominio → usa o curinga *.cliente.dominio (1 registro cobre todos os serviços)
  if [[ -n "${NOME_CLIENTE:-}" && "$nome" == *".${NOME_CLIENTE}.${DOMINIO_BASE}" ]]; then
    nome="*.${NOME_CLIENTE}.${DOMINIO_BASE}"
  fi
  [[ "$CF_FEITOS" == *" ${nome} "* ]] && return 0
  CF_FEITOS+="${nome} "
  [[ "$nome" == *".${DOMINIO_BASE}" || "$nome" == "$DOMINIO_BASE" ]] || { aviso "$nome não é da zona ${DOMINIO_BASE}; crie manualmente."; return 0; }
  body=$(jq -n --arg n "$nome" --arg ip "$SERVER_IP" '{type:"A", name:$n, content:$ip, ttl:1, proxied:false, comment:"Instalador Otimeeza"}')
  r=$(cf_api GET "/zones/${CF_ZONA}/dns_records?type=A&name=$(jq -rn --arg n "$nome" '$n|@uri')" || true)
  id=$(echo "$r" | jq -r '.result[0].id // empty' 2>/dev/null || true)
  atual=$(echo "$r" | jq -r '.result[0].content // empty' 2>/dev/null || true)
  if [[ -z "$id" ]]; then
    r=$(cf_api POST "/zones/${CF_ZONA}/dns_records" "$body" || true)
    echo "$r" | jq -e '.success' >/dev/null 2>&1 && { ok "DNS criado: $nome → $SERVER_IP"; CF_MUDOU=1; } \
      || aviso "Falha ao criar DNS de $nome: $(echo "$r" | jq -r '.errors[0].message // "erro"' 2>/dev/null)"
  elif [[ "$atual" != "$SERVER_IP" ]]; then
    if confirmar "$nome já aponta para $atual. Trocar para $SERVER_IP?"; then
      r=$(cf_api PUT "/zones/${CF_ZONA}/dns_records/${id}" "$body" || true)
      echo "$r" | jq -e '.success' >/dev/null 2>&1 && { ok "DNS atualizado: $nome → $SERVER_IP"; CF_MUDOU=1; } \
        || aviso "Falha ao atualizar DNS de $nome"
    fi
  else
    ok "DNS já correto: $nome → $SERVER_IP"
  fi
}

esperar_dns() { # espera até 90s o registro responder com o IP do servidor
  local d="$1" i=0 ip
  info "Aguardando o DNS de $d responder (até 90 segundos)…"
  command -v resolvectl >/dev/null 2>&1 && resolvectl flush-caches >/dev/null 2>&1 || true
  while (( i < 18 )); do
    ip=$(getent ahostsv4 "$d" 2>/dev/null | awk '{print $1; exit}' || true)
    [[ "$ip" == "$SERVER_IP" ]] && return 0
    sleep 5; i=$((i + 1))
  done
  return 1
}

dns_todos() { # cria/atualiza no Cloudflare todos os endereços já configurados
  carregar_cred
  [[ -n "${DOMINIO_BASE:-}" ]] || morrer "Nenhum endereço configurado ainda."
  configurar_cloudflare
  [[ "$CF_ATIVO" == 1 ]] || return 0
  local v
  for v in DOMINIO_TRAEFIK DOMINIO_PORTAINER DOMINIO_N8N DOMINIO_N8N_WEBHOOK DOMINIO_CHATWOOT DOMINIO_OTIWA; do
    if [[ -n "${!v:-}" ]]; then cf_registrar "${!v}"; fi
  done
  return 0
}

# ───────────────────────────── etapas ─────────────────────────────
MODO_COMPLETO=0

# pergunta um domínio (sugere sub.dominio_base), salva e confere o DNS
pedir_dominio() { # pedir_dominio VAR "Rótulo" sub
  local var="$1" rot="$2" sub="$3" def v
  def="${!var:-}"
  if [[ -n "$def" && "$MODO_COMPLETO" == 1 ]]; then return 0; fi
  if [[ -z "$def" && -n "${DOMINIO_BASE:-}" ]]; then
    if [[ -z "$sub" ]]; then def="${NOME_CLIENTE}.${DOMINIO_BASE}"; else def="${sub}.${NOME_CLIENTE}.${DOMINIO_BASE}"; fi
  fi
  perguntar v "$rot" "$def"
  # digitou só um nome curto (ex.: "chat") → completa para chat.cliente.dominio
  if [[ "$v" != *.* && -n "${NOME_CLIENTE:-}" && -n "${DOMINIO_BASE:-}" ]]; then
    v="${v}.${NOME_CLIENTE}.${DOMINIO_BASE}"
    info "Usando o endereço completo: $v"
  fi
  salvar_cred "$var" "$v"
  configurar_cloudflare
  cf_registrar "$v"
  if [[ "$CF_ATIVO" == 1 && "$CF_MUDOU" == 1 ]]; then
    CF_MUDOU=0
    esperar_dns "$v" && ok "DNS respondendo" || aviso "DNS ainda propagando; o certificado SSL sai sozinho quando terminar."
    return 0
  fi
  if [[ "$MODO_COMPLETO" != 1 ]]; then
    checar_dns "$v" || { aviso "Sem DNS correto o SSL não sai (o resto funciona)."; confirmar "Continuar mesmo assim?" || exit 1; }
  fi
}

pedir_base() {
  local b c
  if [[ -n "${NOME_CLIENTE:-}" && -n "${DOMINIO_BASE:-}" && "$MODO_COMPLETO" == 1 ]]; then return 0; fi
  if [[ -z "${NOME_CLIENTE:-}" || "$MODO_COMPLETO" != 1 ]]; then
    perguntar c "Nome do cliente (minúsculo, sem espaço — ex.: bulgaros)" "${NOME_CLIENTE:-}"
    c=$(echo "$c" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9-')
    salvar_cred NOME_CLIENTE "$c"
  fi
  perguntar b "Domínio base" "${DOMINIO_BASE:-otimeeza.com.br}"
  salvar_cred DOMINIO_BASE "$b"
  info "Padrão dos endereços: n8n.${NOME_CLIENTE}.${DOMINIO_BASE}, wa.${NOME_CLIENTE}.${DOMINIO_BASE}… e ${NOME_CLIENTE}.${DOMINIO_BASE} (Chatwoot)"
  info "DNS: 2 registros por cliente → ${NOME_CLIENTE}.${DOMINIO_BASE} e *.${NOME_CLIENTE}.${DOMINIO_BASE}"
}

pedir_email() {
  local e
  if [[ -n "${EMAIL_SSL:-}" && "$MODO_COMPLETO" == 1 ]]; then return 0; fi
  perguntar e "E-mail para os certificados SSL" "${EMAIL_SSL:-contato@${DOMINIO_BASE:-otimeeza.com.br}}"
  salvar_cred EMAIL_SSL "$e"
}

requer_swarm() {
  command -v docker >/dev/null 2>&1 && [[ "$(docker info --format '{{.Swarm.LocalNodeState}}' 2>/dev/null)" == "active" ]] \
    || morrer "Docker/Swarm não instalado. Rode primeiro o passo 1 (Docker + Swarm)."
  docker network inspect "$REDE" >/dev/null 2>&1 || rodar docker network create --driver overlay --attachable "$REDE"
}

requer_traefik() {
  docker service inspect traefik_traefik >/dev/null 2>&1 \
    || { aviso "Traefik não está instalado: o serviço sobe, mas sem HTTPS/domínio."; confirmar "Continuar?" || exit 1; }
}

requer_bancos() {
  docker service inspect postgres_postgres >/dev/null 2>&1 && [[ -n "${POSTGRES_SENHA:-}" ]] \
    || morrer "Postgres não instalado. Rode antes o passo 4 (Postgres + Redis)."
  docker service inspect redis_redis >/dev/null 2>&1 || morrer "Redis não instalado. Rode antes o passo 4 (Postgres + Redis)."
}

# ── 1. Docker + Swarm ──
passo_docker() {
  echo -e "\n${AZUL}── 1. Docker + Swarm ──${NC}"
  instalar_docker
}

# ── 2. Traefik ──
passo_traefik() {
  echo -e "\n${AZUL}── 2. Traefik (HTTPS) ──${NC}"
  requer_swarm
  pedir_base; pedir_email
  pedir_dominio DOMINIO_TRAEFIK "Endereço do painel do Traefik" traefik
  garantir_cred TRAEFIK_SENHA senha_forte 20
  TRAEFIK_AUTH=$(echo "admin:$(openssl passwd -apr1 "$TRAEFIK_SENHA")" | sed 's/\$/$$/g')
  stack_traefik
  rodar docker stack deploy -c "$STACKS_DIR/traefik.yml" traefik || morrer "Falha ao subir o Traefik"
  esperar_servico traefik_traefik 180 || true
}

# ── 3. Portainer ──
passo_portainer() {
  echo -e "\n${AZUL}── 3. Portainer ──${NC}"
  requer_swarm; requer_traefik
  pedir_base
  pedir_dominio DOMINIO_PORTAINER "Endereço do Portainer" portainer
  garantir_cred PORTAINER_SENHA senha_forte 20
  garantir_cred PORTAINER_SETUP_TOKEN segredo 16
  stack_portainer
  rodar docker stack deploy -c "$STACKS_DIR/portainer.yml" portainer || morrer "Falha ao subir o Portainer"
  esperar_servico portainer_portainer 240 || true

  info "Criando usuário admin do Portainer…"
  local i=0 st
  while (( i < 60 )); do
    st=$(curl -sk -o /dev/null -w '%{http_code}' --resolve "${DOMINIO_PORTAINER}:443:127.0.0.1" "https://${DOMINIO_PORTAINER}/api/system/status" || true)
    [[ "$st" == "200" ]] && break
    st=$(curl -sk -o /dev/null -w '%{http_code}' --resolve "${DOMINIO_PORTAINER}:443:127.0.0.1" "https://${DOMINIO_PORTAINER}/api/status" || true)
    [[ "$st" == "200" ]] && break
    sleep 3; i=$((i + 1))
  done
  # Portainer 2.43+/2.39.4+ exige setup token. Tenta o nosso (--setup-token) e o que aparece no log.
  local r tentativa tok_log t criado=0 reiniciado=0
  for tentativa in $(seq 1 30); do
    tok_log=$(docker service logs --raw --since 30m portainer_portainer 2>&1 | grep -o 'setup_token=[^ "]*' | tail -1 | cut -d= -f2 || true)
    for t in "${PORTAINER_SETUP_TOKEN:-}" "$tok_log"; do
      [[ -z "$t" ]] && continue
      r=$(curl -sk --max-time 20 --resolve "${DOMINIO_PORTAINER}:443:127.0.0.1" -X POST \
          -H "Content-Type: application/json" -H "X-Setup-Token: ${t}" \
          -d "{\"Username\":\"admin\",\"Password\":\"${PORTAINER_SENHA}\"}" \
          "https://${DOMINIO_PORTAINER}/api/users/admin/init" || true)
      if echo "$r" | jq -e '.Id' >/dev/null 2>&1; then criado=1; break 2; fi
      if echo "$r" | grep -qi 'already'; then criado=2; break 2; fi
      if echo "$r" | grep -qi 'timed out\|timeout' && (( reiniciado == 0 )); then
        info "Portainer passou do tempo de configuração; reiniciando…"
        rodar docker service update --force -d portainer_portainer; reiniciado=1; sleep 15
      fi
    done
    sleep 5
  done
  case "$criado" in
    1) ok "Admin do Portainer criado" ;;
    2) ok "Admin do Portainer já existia" ;;
    *) aviso "Não consegui criar o admin do Portainer (${r:0:120}). Crie pelo navegador em https://${DOMINIO_PORTAINER}" ;;
  esac

  i=0; until portainer_login || (( i >= 20 )); do sleep 5; i=$((i + 1)); PORTAINER_JWT=""; done
  if [[ -n "$PORTAINER_SWARM_ID" ]]; then ok "Portainer conectado ao Swarm"
  else aviso "Portainer ainda não conectou; as próximas stacks sobem via docker stack deploy"; fi
}

# ── 4. Postgres + Redis ──
passo_bancos() {
  echo -e "\n${AZUL}── 4. Postgres + Redis ──${NC}"
  requer_swarm
  garantir_cred POSTGRES_SENHA senha_forte 24
  garantir_cred REDIS_SENHA senha_forte 24
  stack_postgres; deploy_stack postgres "$STACKS_DIR/postgres.yml"
  stack_redis;    deploy_stack redis "$STACKS_DIR/redis.yml"
  esperar_servico postgres_postgres 300 || morrer "Postgres não subiu"
  esperar_servico redis_redis 180 || true

  info "Aguardando Postgres aceitar conexões…"
  local i=0 cid=""
  while (( i < 60 )); do
    cid=$(container_de postgres_postgres)
    if [[ -n "$cid" ]] && docker exec "$cid" pg_isready -U postgres >/dev/null 2>&1; then break; fi
    sleep 3; i=$((i + 1))
  done
  [[ -n "$cid" ]] || morrer "Container do Postgres não encontrado"
  for db in n8n chatwoot otiwa agente; do  # agente = memória da IA (n8n_chat_histories)
    if ! docker exec "$cid" psql -U postgres -tAc "SELECT 1 FROM pg_database WHERE datname='${db}'" | grep -q 1; then
      rodar docker exec "$cid" psql -U postgres -c "CREATE DATABASE ${db};"
    fi
    ok "Banco ${db} pronto"
  done
  rodar docker exec "$cid" psql -U postgres -d chatwoot -c "CREATE EXTENSION IF NOT EXISTS vector;" || true
}



# ── 5. n8n ──
passo_n8n() {
  echo -e "\n${AZUL}── 5. n8n (editor + webhook + worker) ──${NC}"
  requer_swarm; requer_bancos; requer_traefik
  pedir_base
  pedir_dominio DOMINIO_N8N "Endereço do n8n (editor)" n8n
  pedir_dominio DOMINIO_N8N_WEBHOOK "Endereço dos webhooks do n8n" web
  garantir_cred N8N_ENCRYPTION_KEY segredo 24
  baixar_no_otiwa
  stack_n8n; deploy_stack n8n "$STACKS_DIR/n8n.yml"
  esperar_servico n8n_editor 400 || true
  credenciais_n8n
}

# Nó OtiWA para o n8n (fica em $CUSTOM_DIR, montado nos 3 serviços do n8n)
baixar_no_otiwa() {
  local d="$CUSTOM_DIR/n8n-nodes-otiwa" f ok_all=1
  mkdir -p "$d/dist/nodes/OtiWa" "$d/dist/credentials"
  for f in package.json dist/nodes/OtiWa/OtiWa.node.js dist/nodes/OtiWa/otiwa.png \
           dist/credentials/OtiWaApi.credentials.js dist/credentials/otiwa.png; do
    if ! curl -fsSL "${RAW_REPO}/n8n-nodes-otiwa/${f}?$(date +%s)" -o "$d/$f.tmp"; then ok_all=0; rm -f "$d/$f.tmp"; continue; fi
    mv -f "$d/$f.tmp" "$d/$f"
  done
  rm -f "$d/dist/nodes/OtiWa/otiwa.svg" "$d/dist/credentials/otiwa.svg"
  chmod -R a+rX "$CUSTOM_DIR"
  if (( ok_all )); then ok "Nó OtiWA baixado para o n8n"; else aviso "Não consegui baixar todos os arquivos do nó OtiWA"; fi
}

# Credenciais padrão no n8n (Postgres Local e OtiWA), já preenchidas com as senhas desta VPS.
# Se já existir uma credencial igual, ela é atualizada no lugar (os fluxos continuam ligados).
cred_n8n() { # cred_n8n "Nome" tipo id_padrao json_data
  local nome="$1" tipo="$2" idp="$3" data="$4" pg n8 id arq
  pg=$(container_de postgres_postgres); n8=$(container_de n8n_editor)
  [[ -n "$pg" && -n "$n8" ]] || { aviso "n8n ou Postgres não encontrados para criar \"$nome\""; return 0; }
  id=$(docker exec "$pg" psql -U postgres -d n8n -tAc \
        "select id from credentials_entity where type='${tipo}' and (name='${nome}' or '${tipo}'='otiWaApi') order by (name='${nome}') desc, \"updatedAt\" desc limit 1" 2>/dev/null | tr -d '[:space:]')
  [[ -n "$id" ]] || id="$idp"
  arq=$(mktemp)
  CN="$nome" CT="$tipo" CI="$id" CD="$data" python3 -c 'import json,os;print(json.dumps([{"id":os.environ["CI"],"name":os.environ["CN"],"type":os.environ["CT"],"data":json.loads(os.environ["CD"])}]))' >"$arq"
  docker cp "$arq" "$n8:/tmp/cred.json" >/dev/null 2>&1
  if docker exec "$n8" n8n import:credentials --input=/tmp/cred.json >/dev/null 2>&1; then
    ok "Credencial \"$nome\" pronta no n8n"
  else
    aviso "Não consegui criar a credencial \"$nome\" no n8n (crie manualmente)"
  fi
  docker exec "$n8" rm -f /tmp/cred.json >/dev/null 2>&1; rm -f "$arq"
}

credenciais_n8n() {
  local pg i=0
  pg=$(container_de postgres_postgres)
  [[ -n "$pg" ]] && { docker exec "$pg" psql -U postgres -tAc "SELECT 1 FROM pg_database WHERE datname='agente'" | grep -q 1 \
    || rodar docker exec "$pg" psql -U postgres -c "CREATE DATABASE agente;"; }
  # espera o n8n terminar de subir (banco migrado)
  while (( i < 40 )) && ! docker exec "$(container_de n8n_editor)" wget -qO- http://127.0.0.1:5678/healthz >/dev/null 2>&1; do sleep 3; i=$((i+1)); done
  cred_n8n "Postgres Local" postgres otmPostgresLocal \
    "$(PS="${POSTGRES_SENHA}" python3 -c 'import json,os;print(json.dumps({"host":"postgres_postgres","database":"agente","user":"postgres","password":os.environ["PS"],"port":5432,"ssl":"disable","allowUnauthorizedCerts":False,"maxConnections":100,"sshTunnel":False}))')"
  if [[ -n "${OTIWA_APIKEY:-}" ]]; then
    cred_n8n "OtiWA" otiWaApi otmOtiWaApiCred1 \
      "$(AK="${OTIWA_APIKEY}" python3 -c 'import json,os;print(json.dumps({"baseUrl":"http://otiwa_api:8080","apiKey":os.environ["AK"]}))')"
  fi
}

instalar_no_otiwa() {
  echo -e "\n${AZUL}── Nó OtiWA no n8n ──${NC}"
  [[ -n "${N8N_ENCRYPTION_KEY:-}" && -n "${DOMINIO_N8N:-}" ]] || { aviso "Instale o n8n primeiro (passo 5)."; return; }
  baixar_no_otiwa
  stack_n8n; deploy_stack n8n "$STACKS_DIR/n8n.yml"
  # o n8n só lê os nós ao iniciar: força o reinício mesmo se a configuração não mudou
  local s; for s in n8n_editor n8n_webhook n8n_worker; do
    rodar docker service update --force --detach=true "$s" >/dev/null 2>&1 || true
  done
  esperar_servico n8n_editor 400 || true
  credenciais_n8n
  ok "Pronto. No n8n já estão o nó \"OtiWA\" e as credenciais \"Postgres Local\" e \"OtiWA\"."
}

# ── 6. Chatwoot ──
passo_chatwoot() {
  echo -e "\n${AZUL}── 6. Chatwoot ──${NC}"
  requer_swarm; requer_bancos; requer_traefik
  pedir_base
  pedir_dominio DOMINIO_CHATWOOT "Endereço do Chatwoot" ""
  garantir_cred CHATWOOT_SECRET segredo 64
  stack_chatwoot; deploy_stack chatwoot "$STACKS_DIR/chatwoot.yml"
  info "O primeiro start do Chatwoot cria o banco (pode levar de 2 a 5 minutos)…"
  esperar_servico chatwoot_app 600 || true
}

# ── 7. OtiWA ──
passo_otiwa() {
  echo -e "\n${AZUL}── 7. OtiWA (API WhatsApp) ──${NC}"
  requer_swarm; requer_bancos; requer_traefik
  pedir_base
  pedir_dominio DOMINIO_OTIWA "Endereço da OtiWA (API WhatsApp)" wa
  garantir_cred OTIWA_APIKEY segredo 20
  stack_otiwa; deploy_stack otiwa "$STACKS_DIR/otiwa.yml"
  esperar_servico otiwa_api 300 || aviso "Confira se a imagem ${IMG_OTIWA} está pública e acessível."
  [[ -n "$(container_de n8n_editor)" ]] && credenciais_n8n
}

resumo() {
  carregar_cred
  local f="$BASE_DIR/RESUMO.txt"
  linha() { [[ -n "${2:-}" ]] && printf '%s\n' "$1"; return 0; }
  {
    echo "════════════════════ OTIMEEZA · ACESSOS ════════════════════"
    echo
    echo "CLIENTE       ${NOME_CLIENTE:-}"
    linha "TRAEFIK       https://${DOMINIO_TRAEFIK:-}   usuário: admin   senha: ${TRAEFIK_SENHA:-}" "${DOMINIO_TRAEFIK:-}"
    linha "PORTAINER     https://${DOMINIO_PORTAINER:-}" "${DOMINIO_PORTAINER:-}"
    linha "              usuário: admin   senha: ${PORTAINER_SENHA:-}" "${DOMINIO_PORTAINER:-}"
    linha "N8N           https://${DOMINIO_N8N:-}   (crie o usuário dono no 1º acesso)" "$(docker service inspect n8n_editor >/dev/null 2>&1 && echo s)"
    linha "              webhooks: https://${DOMINIO_N8N_WEBHOOK:-}" "$(docker service inspect n8n_editor >/dev/null 2>&1 && echo s)"
    linha "CHATWOOT      https://${DOMINIO_CHATWOOT:-}   (crie a conta admin no 1º acesso)" "$(docker service inspect chatwoot_app >/dev/null 2>&1 && echo s)"
    linha "OTIWA (API)   https://${DOMINIO_OTIWA:-}   apikey global: ${OTIWA_APIKEY:-}" "$(docker service inspect otiwa_api >/dev/null 2>&1 && echo s)"
    linha "              painel: https://${DOMINIO_OTIWA:-}/manager" "$(docker service inspect otiwa_api >/dev/null 2>&1 && echo s)"
    linha "POSTGRES      interno: postgres_postgres:5432  usuário: postgres  senha: ${POSTGRES_SENHA:-}" "${POSTGRES_SENHA:-}"
    linha "REDIS         interno: redis_redis:6379  senha: ${REDIS_SENHA:-}" "${REDIS_SENHA:-}"
    echo
    echo "── URLs internas entre serviços ──"
    echo "n8n → OtiWA        http://otiwa_api:8080"
    echo "n8n → Chatwoot     http://chatwoot_app:3000"
    echo "OtiWA → Chatwoot   http://chatwoot_app:3000   (campo \"url\" do /chatwoot/set)"
    echo
    echo "Credenciais: ${CRED_FILE} (somente root)"
    echo "Menu:  bash <(curl -sSL https://raw.githubusercontent.com/otimeeza/instalador/main/instalador.sh)"
    echo "════════════════════════════════════════════════════════════"
  } >"$f"
  chmod 600 "$f"
  echo; cat "$f"; echo
}

# ───────────────────────────── manutenção ─────────────────────────────
reparar() {
  echo -e "\n${AZUL}── Reparar serviços (após reboot / rede travada) ──${NC}"
  info "Recria cada serviço (scale 0 → N) para refazer rede interna e DNS do Swarm."
  local ordem=(postgres_postgres redis_redis otiwa_api chatwoot_app chatwoot_sidekiq n8n_editor n8n_webhook n8n_worker portainer_portainer traefik_traefik)
  local s rep
  for s in "${ordem[@]}"; do
    docker service inspect "$s" >/dev/null 2>&1 || continue
    rep=$(docker service inspect "$s" --format '{{if .Spec.Mode.Replicated}}{{.Spec.Mode.Replicated.Replicas}}{{end}}')
    [[ -z "$rep" ]] && continue
    rodar docker service scale -d "${s}=0"
    sleep 3
    rodar docker service scale -d "${s}=${rep}"
    ok "$s recriado"
    [[ "$s" == postgres_postgres ]] && sleep 10
  done
  ok "Pronto. Aguarde 1–2 minutos para tudo estabilizar."
}

atualizar() {
  echo -e "\n${AZUL}── Atualizar aplicações ──${NC}"
  echo "  1) n8n   2) Chatwoot   3) OtiWA   4) Todos"
  local op; perguntar op "Escolha" "4"
  upd() { local s="$1" img="$2"; docker service inspect "$s" >/dev/null 2>&1 || return 0
    info "Baixando $img…"
    local t; for t in 1 2 3 4 5; do docker pull "$img" && break; aviso "Download falhou (tentativa $t de 5), tentando de novo…"; sleep 5; done
    docker image inspect "$img" >/dev/null 2>&1 || { aviso "Não consegui baixar $img. Verifique a internet da VPS e rode de novo."; return 0; }
    info "Atualizando $s…"; rodar docker service update --force --with-registry-auth --image "$img" "$s"; ok "$s atualizado"; }
  case "$op" in
    1) for s in n8n_editor n8n_webhook n8n_worker; do upd "$s" "$IMG_N8N"; done ;;
    2) upd chatwoot_app "$IMG_CHATWOOT"; upd chatwoot_sidekiq "$IMG_CHATWOOT" ;;
    3) upd otiwa_api "$IMG_OTIWA" ;;
    *) for s in n8n_editor n8n_webhook n8n_worker; do upd "$s" "$IMG_N8N"; done
       upd chatwoot_app "$IMG_CHATWOOT"; upd chatwoot_sidekiq "$IMG_CHATWOOT"; upd otiwa_api "$IMG_OTIWA" ;;
  esac
  info "O Chatwoot roda as migrações sozinho ao reiniciar."
}

status() {
  echo -e "\n${AZUL}── Status dos serviços ──${NC}"
  docker service ls --format 'table {{.Name}}\t{{.Replicas}}\t{{.Image}}'
}

backup_bancos() {
  echo -e "\n${AZUL}── Backup do Postgres ──${NC}"
  local cid; cid=$(container_de postgres_postgres)
  [[ -n "$cid" ]] || morrer "Postgres não está rodando"
  mkdir -p "$BASE_DIR/backups"
  local f="$BASE_DIR/backups/postgres_$(date +%Y%m%d_%H%M).sql.gz"
  docker exec "$cid" pg_dumpall -U postgres | gzip >"$f"
  chmod 600 "$f"
  ok "Backup salvo em $f ($(du -h "$f" | cut -f1))"
}

menu_passos() {
  echo
  echo -e "  ${CINZA}Ordem recomendada: 1 → 2 → 3 → 4 → (5, 6, 7 em qualquer ordem)${NC}"
  echo -e "  ${VERDE}1${NC}) Docker + Swarm"
  echo -e "  ${VERDE}2${NC}) Traefik (HTTPS)"
  echo -e "  ${VERDE}3${NC}) Portainer"
  echo -e "  ${VERDE}4${NC}) Postgres + Redis"
  echo -e "  ${VERDE}5${NC}) n8n"
  echo -e "  ${VERDE}6${NC}) Chatwoot"
  echo -e "  ${VERDE}7${NC}) OtiWA (API WhatsApp)"
  echo -e "  ${VERDE}0${NC}) Voltar"
  local op; perguntar op "Qual passo" "1"
  case "$op" in
    1) passo_docker ;;
    2) passo_traefik ;;
    3) passo_portainer ;;
    4) passo_bancos ;;
    5) passo_n8n ;;
    6) passo_chatwoot ;;
    7) passo_otiwa ;;
    *) return 0 ;;
  esac
  ok "Passo concluído."
  [[ "$op" =~ ^[3567]$ ]] && resumo
  confirmar "Fazer outro passo?" && menu_passos
  return 0
}

instalacao_completa() {
  echo -e "\n${AZUL}── Dados da instalação ──${NC}"
  echo -e "  ${CINZA}Crie antes no DNS (Cloudflare, nuvem cinza) um registro A para cada endereço apontando para ${SERVER_IP}${NC}\n"
  pedir_base; pedir_email
  pedir_dominio DOMINIO_TRAEFIK "Endereço do painel do Traefik" traefik
  pedir_dominio DOMINIO_PORTAINER "Endereço do Portainer" portainer
  pedir_dominio DOMINIO_N8N "Endereço do n8n (editor)" n8n
  pedir_dominio DOMINIO_N8N_WEBHOOK "Endereço dos webhooks do n8n" web
  pedir_dominio DOMINIO_CHATWOOT "Endereço do Chatwoot" ""
  pedir_dominio DOMINIO_OTIWA "Endereço da OtiWA (API WhatsApp)" wa
  MODO_COMPLETO=1
  passo_docker
  passo_traefik
  passo_portainer
  passo_bancos
  passo_n8n
  passo_chatwoot
  passo_otiwa
  resumo
}

ficha_acessos() {
  carregar_cred
  [[ -n "${NOME_CLIENTE:-}${DOMINIO_PORTAINER:-}" ]] || { aviso "Nada instalado ainda."; return 0; }
  local f="$BASE_DIR/ACESSOS_${NOME_CLIENTE:-cliente}_$(date +%Y%m%d).txt" tem
  tem() { docker service inspect "$1" >/dev/null 2>&1; }

  # tokens das instâncias da OtiWA (se estiver rodando)
  local inst=""
  if tem otiwa_api && [[ -n "${OTIWA_APIKEY:-}" && -n "${DOMINIO_OTIWA:-}" ]]; then
    inst=$(curl -sk --max-time 15 --resolve "${DOMINIO_OTIWA}:443:127.0.0.1" -H "apikey: ${OTIWA_APIKEY}" \
      "https://${DOMINIO_OTIWA}/instance/fetchInstances" 2>/dev/null \
      | jq -r '.[] | "Instância: \(.name)  (\(.connectionStatus)\(if .number then " · " + .number else "" end))\nToken: \(.token // "-")\n"' 2>/dev/null || true)
  fi

  {
    echo "════════════════════════════════════════════════"
    echo " OTIMEEZA · FICHA DE ACESSOS"
    echo " Cliente: ${NOME_CLIENTE:-}"
    echo " Servidor (VPS): ${SERVER_IP:-}"
    echo " Gerado em: $(date '+%d/%m/%Y %H:%M')"
    echo "════════════════════════════════════════════════"
    if tem portainer_portainer; then
      echo; echo "PORTAINER"
      echo "https://${DOMINIO_PORTAINER:-}"
      echo "Login: admin"
      echo "Senha: ${PORTAINER_SENHA:-}"
    fi
    if tem traefik_traefik && [[ -n "${DOMINIO_TRAEFIK:-}" ]]; then
      echo; echo "TRAEFIK"
      echo "https://${DOMINIO_TRAEFIK}"
      echo "Login: admin"
      echo "Senha: ${TRAEFIK_SENHA:-}"
    fi
    if tem chatwoot_app; then
      echo; echo "CHATWOOT"
      echo "https://${DOMINIO_CHATWOOT:-}"
      echo "E-mail: (definido no 1º acesso)"
      echo "Senha: (definida no 1º acesso)"
    fi
    if tem n8n_editor; then
      echo; echo "N8N"
      echo "https://${DOMINIO_N8N:-}"
      echo "Webhooks: https://${DOMINIO_N8N_WEBHOOK:-}"
      echo "E-mail: (definido no 1º acesso)"
      echo "Senha: (definida no 1º acesso)"
    fi
    if tem otiwa_api; then
      echo; echo "OTIWA (API WHATSAPP)"
      echo "https://${DOMINIO_OTIWA:-}"
      echo "Painel: https://${DOMINIO_OTIWA:-}/manager"
      echo "Apikey global: ${OTIWA_APIKEY:-}"
      [[ -n "$inst" ]] && { echo; echo "$inst"; }
    fi
    if tem postgres_postgres; then
      echo; echo "POSTGRES (interno)"
      echo "Host: postgres_postgres   Porta: 5432"
      echo "Usuário: postgres"
      echo "Senha: ${POSTGRES_SENHA:-}"
      echo "Bancos: n8n, chatwoot, otiwa, agente (credencial \"Postgres Local\" do n8n usa o banco agente)"
    fi
    if tem redis_redis; then
      echo; echo "REDIS (interno)"
      echo "Host: redis_redis   Porta: 6379"
      echo "Senha: ${REDIS_SENHA:-}"
    fi
    echo; echo "ENDEREÇOS INTERNOS (entre os serviços)"
    echo "n8n → OtiWA:      http://otiwa_api:8080"
    echo "n8n → Chatwoot:   http://chatwoot_app:3000"
    echo "OtiWA → Chatwoot: http://chatwoot_app:3000"
    echo "OtiWA → n8n:      http://n8n_webhook:5678/webhook/..."
    echo
    echo "N8N_ENCRYPTION_KEY: ${N8N_ENCRYPTION_KEY:-}   (guarde: necessária para restaurar credenciais do n8n)"
    echo "════════════════════════════════════════════════"
  } >"$f"
  chmod 600 "$f"
  echo; cat "$f"; echo
  ok "Ficha salva em: $f"
  info "Para baixar: no Bitvise, abra 'New SFTP window' e vá até $BASE_DIR"
  info "Ou selecione o texto acima no terminal e copie."
}

# ───────────────────────────── menu ─────────────────────────────
main() {
  banner
  checar_sistema
  carregar_cred
  SERVER_IP="$(ip_publico)"
  ok "IP do servidor: ${SERVER_IP}"
  echo
  echo -e "  ${VERDE}1${NC}) Instalação completa (tudo, na ordem certa)"
  echo -e "  ${VERDE}2${NC}) Instalação passo a passo (um componente por vez)"
  echo -e "  ${VERDE}3${NC}) Reparar serviços após reboot (rede/DNS travado)"
  echo -e "  ${VERDE}4${NC}) Atualizar aplicações"
  echo -e "  ${VERDE}5${NC}) Backup dos bancos"
  echo -e "  ${VERDE}6${NC}) Status dos serviços"
  echo -e "  ${VERDE}7${NC}) Mostrar acessos e senhas"
  echo -e "  ${VERDE}8${NC}) Criar/atualizar DNS no Cloudflare"
  echo -e "  ${VERDE}9${NC}) Gerar ficha de acessos (TXT com logins, senhas e tokens)"
  echo -e "  ${VERDE}10${NC}) Instalar/atualizar o nó OtiWA e as credenciais padrão no n8n"
  echo -e "  ${VERDE}0${NC}) Sair"
  echo
  local op; perguntar op "Escolha uma opção" "1"
  case "$op" in
    1) instalacao_completa ;;
    2) menu_passos ;;
    3) reparar ;;
    4) atualizar ;;
    5) backup_bancos ;;
    6) status ;;
    7) [[ -f "$CRED_FILE" ]] && resumo || aviso "Nada instalado ainda." ;;
    8) dns_todos ;;
    9) SERVER_IP="${SERVER_IP:-$(ip_publico)}"; ficha_acessos ;;
    10) instalar_no_otiwa ;;
    0) exit 0 ;;
    *) aviso "Opção inválida" ;;
  esac
}

main "$@"
