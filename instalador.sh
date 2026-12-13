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
      - "--api.dashboard=false"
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
    command: -H tcp://tasks.agent:9001 --tlsskipverify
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
  - N8N_DIAGNOSTICS_ENABLED=false
  - N8N_PERSONALIZATION_ENABLED=false
  - N8N_DEFAULT_LOCALE=pt-BR
  - GENERIC_TIMEZONE=${TZ_PADRAO}
  - TZ=${TZ_PADRAO}

services:
  editor:
    image: ${IMG_N8N}
    command: start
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

# ───────────────────────────── etapas ─────────────────────────────
coletar_dados() {
  echo -e "\n${AZUL}── Dados da instalação ──${NC}"
  echo -e "  ${CINZA}Antes de continuar, crie no seu DNS um registro A para cada subdomínio apontando para ${SERVER_IP}${NC}\n"
  local base
  perguntar base "Domínio principal do cliente (ex.: cliente.com.br)" "${DOMINIO_BASE:-}"
  salvar_cred DOMINIO_BASE "$base"
  perguntar EMAIL_SSL_IN "E-mail para os certificados SSL" "${EMAIL_SSL:-contato@${base}}"
  salvar_cred EMAIL_SSL "$EMAIL_SSL_IN"

  local p n w c o
  perguntar p "Subdomínio do Portainer" "${DOMINIO_PORTAINER:-painel.${base}}"
  perguntar n "Subdomínio do n8n (editor)" "${DOMINIO_N8N:-n8n.${base}}"
  perguntar w "Subdomínio dos webhooks do n8n" "${DOMINIO_N8N_WEBHOOK:-webhook.${base}}"
  perguntar c "Subdomínio do Chatwoot" "${DOMINIO_CHATWOOT:-chat.${base}}"
  perguntar o "Subdomínio da OtiWA (API WhatsApp)" "${DOMINIO_OTIWA:-wa.${base}}"
  salvar_cred DOMINIO_PORTAINER "$p"; salvar_cred DOMINIO_N8N "$n"; salvar_cred DOMINIO_N8N_WEBHOOK "$w"
  salvar_cred DOMINIO_CHATWOOT "$c"; salvar_cred DOMINIO_OTIWA "$o"

  echo -e "\n${AZUL}── Conferindo DNS ──${NC}"
  local falhou=0
  for d in "$p" "$n" "$w" "$c" "$o"; do checar_dns "$d" || falhou=1; done
  if (( falhou )); then
    aviso "Sem o DNS correto o SSL não será emitido (o resto funciona e o certificado sai quando o DNS propagar)."
    confirmar "Continuar mesmo assim?" || exit 1
  fi

  garantir_cred POSTGRES_SENHA senha_forte 24
  garantir_cred REDIS_SENHA senha_forte 24
  garantir_cred PORTAINER_SENHA senha_forte 20
  garantir_cred N8N_ENCRYPTION_KEY segredo 24
  garantir_cred CHATWOOT_SECRET segredo 64
  garantir_cred OTIWA_APIKEY segredo 20
}

instalar_base() {
  echo -e "\n${AZUL}── Traefik + Portainer ──${NC}"
  stack_traefik;   rodar docker stack deploy -c "$STACKS_DIR/traefik.yml" traefik;     ok "Traefik no ar"
  stack_portainer; rodar docker stack deploy -c "$STACKS_DIR/portainer.yml" portainer; ok "Portainer no ar"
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
  local r
  r=$(portainer_api POST /users/admin/init "{\"Username\":\"admin\",\"Password\":\"${PORTAINER_SENHA}\"}" || true)
  if echo "$r" | jq -e '.Id' >/dev/null 2>&1; then ok "Admin do Portainer criado"
  else aviso "Admin do Portainer já existia ou não respondeu (${r:0:120})"; fi

  # espera o Portainer enxergar o ambiente do Swarm
  i=0; until portainer_login || (( i >= 20 )); do sleep 5; i=$((i + 1)); PORTAINER_JWT=""; done
  if [[ -n "$PORTAINER_SWARM_ID" ]]; then ok "Portainer conectado ao Swarm"
  else aviso "Portainer ainda não conectou; as próximas stacks sobem via docker stack deploy"; fi
}

instalar_bancos() {
  echo -e "\n${AZUL}── Postgres + Redis ──${NC}"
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
  for db in n8n chatwoot otiwa; do
    if ! docker exec "$cid" psql -U postgres -tAc "SELECT 1 FROM pg_database WHERE datname='${db}'" | grep -q 1; then
      rodar docker exec "$cid" psql -U postgres -c "CREATE DATABASE ${db};"
    fi
    ok "Banco ${db} pronto"
  done
  rodar docker exec "$cid" psql -U postgres -d chatwoot -c "CREATE EXTENSION IF NOT EXISTS vector;" || true
}

instalar_n8n() {
  echo -e "\n${AZUL}── n8n (editor + webhook + worker) ──${NC}"
  stack_n8n; deploy_stack n8n "$STACKS_DIR/n8n.yml"
  esperar_servico n8n_editor 400 || true
}

instalar_chatwoot() {
  echo -e "\n${AZUL}── Chatwoot ──${NC}"
  stack_chatwoot; deploy_stack chatwoot "$STACKS_DIR/chatwoot.yml"
  info "O primeiro start do Chatwoot cria o banco (pode levar de 2 a 5 minutos)…"
  esperar_servico chatwoot_app 600 || true
}

instalar_otiwa() {
  echo -e "\n${AZUL}── OtiWA (API WhatsApp) ──${NC}"
  stack_otiwa; deploy_stack otiwa "$STACKS_DIR/otiwa.yml"
  esperar_servico otiwa_api 300 || aviso "Confira se a imagem ${IMG_OTIWA} está publicada e acessível."
}

resumo() {
  carregar_cred
  local f="$BASE_DIR/RESUMO.txt"
  cat >"$f" <<EOF
════════════════════ OTIMEEZA · INSTALAÇÃO CONCLUÍDA ════════════════════

PORTAINER     https://${DOMINIO_PORTAINER}
              usuário: admin   senha: ${PORTAINER_SENHA}

N8N           https://${DOMINIO_N8N}   (crie o usuário dono no 1º acesso)
              webhooks: https://${DOMINIO_N8N_WEBHOOK}

CHATWOOT      https://${DOMINIO_CHATWOOT}   (crie a conta admin no 1º acesso)

OTIWA (API)   https://${DOMINIO_OTIWA}
              apikey global: ${OTIWA_APIKEY}

POSTGRES      host interno: postgres_postgres:5432   usuário: postgres
              senha: ${POSTGRES_SENHA}
              bancos: n8n, chatwoot, otiwa
REDIS         host interno: redis_redis:6379   senha: ${REDIS_SENHA}

── URLs internas (use entre os serviços, mais rápido e sem depender de DNS) ──
n8n → OtiWA        http://otiwa_api:8080
n8n → Chatwoot     http://chatwoot_app:3000
OtiWA → Chatwoot   http://chatwoot_app:3000   (campo "url" do /chatwoot/set)

Credenciais salvas em ${CRED_FILE} (somente root).
Para abrir o menu de novo:  bash <(curl -sSL https://raw.githubusercontent.com/otimeeza/instalador/main/instalador.sh)
═════════════════════════════════════════════════════════════════════════
EOF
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

instalar_unico() {
  local d=""
  echo -e "\n  1) n8n   2) Chatwoot   3) OtiWA"
  local op; perguntar op "Qual aplicação" "1"
  carregar_cred
  [[ -n "${POSTGRES_SENHA:-}" ]] || morrer "Faça a instalação completa primeiro (base + bancos)."
  case "$op" in
    1) perguntar d "Subdomínio do n8n" "${DOMINIO_N8N:-}"; salvar_cred DOMINIO_N8N "$d"
       perguntar d "Subdomínio dos webhooks" "${DOMINIO_N8N_WEBHOOK:-}"; salvar_cred DOMINIO_N8N_WEBHOOK "$d"
       garantir_cred N8N_ENCRYPTION_KEY segredo 24; instalar_n8n ;;
    2) perguntar d "Subdomínio do Chatwoot" "${DOMINIO_CHATWOOT:-}"; salvar_cred DOMINIO_CHATWOOT "$d"
       garantir_cred CHATWOOT_SECRET segredo 64; instalar_chatwoot ;;
    3) perguntar d "Subdomínio da OtiWA" "${DOMINIO_OTIWA:-}"; salvar_cred DOMINIO_OTIWA "$d"
       garantir_cred OTIWA_APIKEY segredo 20; instalar_otiwa ;;
  esac
  resumo
}

instalacao_completa() {
  coletar_dados
  instalar_docker
  instalar_base
  instalar_bancos
  instalar_n8n
  instalar_chatwoot
  instalar_otiwa
  resumo
}

# ───────────────────────────── menu ─────────────────────────────
main() {
  banner
  checar_sistema
  carregar_cred
  SERVER_IP="$(ip_publico)"
  ok "IP do servidor: ${SERVER_IP}"
  echo
  echo -e "  ${VERDE}1${NC}) Instalação completa (Traefik, Portainer, Postgres, Redis, n8n, Chatwoot, OtiWA)"
  echo -e "  ${VERDE}2${NC}) Instalar / reinstalar uma aplicação"
  echo -e "  ${VERDE}3${NC}) Reparar serviços após reboot (rede/DNS travado)"
  echo -e "  ${VERDE}4${NC}) Atualizar aplicações"
  echo -e "  ${VERDE}5${NC}) Backup dos bancos"
  echo -e "  ${VERDE}6${NC}) Status dos serviços"
  echo -e "  ${VERDE}7${NC}) Mostrar acessos e senhas"
  echo -e "  ${VERDE}0${NC}) Sair"
  echo
  local op; perguntar op "Escolha uma opção" "1"
  case "$op" in
    1) instalacao_completa ;;
    2) instalar_unico ;;
    3) reparar ;;
    4) atualizar ;;
    5) backup_bancos ;;
    6) status ;;
    7) [[ -f "$BASE_DIR/RESUMO.txt" ]] && resumo || aviso "Nada instalado ainda." ;;
    0) exit 0 ;;
    *) aviso "Opção inválida" ;;
  esac
}

main "$@"
