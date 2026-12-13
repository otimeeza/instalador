# Instalador Otimeeza

Em uma VPS limpa (Ubuntu 22.04/24.04 ou Debian 12), como **root**:

```bash
bash <(curl -sSL https://raw.githubusercontent.com/otimeeza/instalador/main/instalador.sh)
```

## O que instala
| Serviço | Serviço no Swarm | Acesso |
|---|---|---|
| Traefik v3 + SSL Let's Encrypt | `traefik_traefik` | — |
| Portainer CE (admin criado automaticamente) | `portainer_portainer` | `painel.cliente.com.br` |
| Postgres 16 + pgvector (bancos n8n, chatwoot, otiwa) | `postgres_postgres` | interno |
| Redis 7 (com senha) | `redis_redis` | interno |
| n8n em modo fila (editor + webhook + worker) | `n8n_*` | `n8n.` / `webhook.` |
| Chatwoot (app + sidekiq, migração automática a cada start) | `chatwoot_*` | `chat.` |
| OtiWA (API WhatsApp) | `otiwa_api` | `wa.` |

As stacks sobem **pelo Portainer**, então ficam 100% editáveis lá. As senhas são geradas automaticamente e ficam em `/opt/otimeeza/credenciais.env` e `/opt/otimeeza/RESUMO.txt` (somente root).

## Antes de rodar
Crie registros **A** apontando para o IP da VPS (no Cloudflare, nuvem **cinza**):
`painel`, `n8n`, `webhook`, `chat`, `wa`. O instalador confere o DNS e avisa se algo não bate.

Recomendado: **4 GB de RAM / 2 vCPU** ou mais.

## Menu
1. **Instalação completa**: faz tudo na ordem certa
2. **Instalação passo a passo**: um componente por vez, na ordem **1 → 2 → 3 → 4 → (5, 6, 7 em qualquer ordem)**
    1. Docker + Swarm
    2. Traefik (HTTPS)
    3. Portainer
    4. Postgres + Redis
    5. n8n
    6. Chatwoot
    7. OtiWA
3. **Reparar após reboot**: recria os serviços (scale 0→N) na ordem certa, incluindo o Traefik
4. Atualizar n8n / Chatwoot / OtiWA
5. Backup do Postgres (`pg_dumpall` em `/opt/otimeeza/backups`)
6. Status dos serviços
7. Mostrar acessos e senhas

Cada passo confere se o anterior foi feito (ex.: o n8n só instala com o Postgres no ar).
Rodar de novo é seguro: as senhas existentes são reaproveitadas e as stacks são atualizadas.

## Fixar versões
```bash
IMG_N8N=n8nio/n8n:2.33.1 bash <(curl -sSL https://raw.githubusercontent.com/otimeeza/instalador/main/instalador.sh)
```
Variáveis disponíveis: `IMG_TRAEFIK`, `IMG_PORTAINER`, `IMG_AGENT`, `IMG_POSTGRES`, `IMG_REDIS`, `IMG_N8N`, `IMG_CHATWOOT`, `IMG_OTIWA`.
