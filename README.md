# Instalador Otimeeza

Em uma VPS limpa (Ubuntu 22.04/24.04 ou Debian 12), como **root**:

```bash
bash <(curl -sSL https://raw.githubusercontent.com/otimeeza/instalador/main/instalador.sh)
```

## O que instala
| Serviço | Serviço no Swarm | Acesso |
|---|---|---|
| Traefik v3 + SSL Let's Encrypt (painel com senha) | `traefik_traefik` | `traefik.cliente.otimeeza.com.br` |
| Portainer CE (admin criado automaticamente) | `portainer_portainer` | `portainer.cliente.otimeeza.com.br` |
| Postgres 16 + pgvector (bancos n8n, chatwoot, otiwa) | `postgres_postgres` | interno |
| Redis 7 (com senha) | `redis_redis` | interno |
| n8n em modo fila (editor + webhook + worker) | `n8n_*` | `n8n.cliente.` / `web.cliente.` |
| Chatwoot (app + sidekiq, migração automática a cada start) | `chatwoot_*` | `cliente.otimeeza.com.br` |
| OtiWA (API WhatsApp) | `otiwa_api` | `wa.cliente.` |

As stacks sobem **pelo Portainer**, então ficam 100% editáveis lá. As senhas são geradas automaticamente e ficam em `/opt/otimeeza/credenciais.env` e `/opt/otimeeza/RESUMO.txt` (somente root).

## Antes de rodar
O instalador pergunta o **nome do cliente** (ex.: `bulgaros`) e o domínio base (padrão `otimeeza.com.br`) e monta os endereços sozinho:

| Endereço | Serviço |
| --- | --- |
| `traefik.bulgaros.otimeeza.com.br` | Painel do Traefik (com senha) |
| `portainer.bulgaros.otimeeza.com.br` | Portainer |
| `n8n.bulgaros.otimeeza.com.br` | n8n (editor) |
| `web.bulgaros.otimeeza.com.br` | Webhooks do n8n |
| `bulgaros.otimeeza.com.br` | Chatwoot |
| `wa.bulgaros.otimeeza.com.br` | OtiWA |

**DNS automático:** o instalador pergunta se deve criar os registros no Cloudflare. Basta colar um token da API com permissão *Zone → DNS → Edit* na zona `otimeeza.com.br`. Ele cria (ou atualiza, pedindo confirmação) **2 registros A por cliente** apontando para a VPS, com a nuvem **cinza**: `bulgaros.otimeeza.com.br` e o curinga `*.bulgaros.otimeeza.com.br`, que cobre todos os outros endereços. O token não é salvo no servidor.

Também dá para passar o token direto: `CF_API_TOKEN=xxxx bash <(curl -sSL …)`. Sem token, crie esses 2 registros manualmente. Qualquer endereço pode ser trocado na hora da pergunta.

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
9. Gerar ficha de acessos (TXT com logins, senhas e tokens das instâncias)
8. Criar/atualizar DNS no Cloudflare (todos os endereços do cliente)

Cada passo confere se o anterior foi feito (ex.: o n8n só instala com o Postgres no ar).
Rodar de novo é seguro: as senhas existentes são reaproveitadas e as stacks são atualizadas.

## Fixar versões
```bash
IMG_N8N=n8nio/n8n:2.33.1 bash <(curl -sSL https://raw.githubusercontent.com/otimeeza/instalador/main/instalador.sh)
```
Variáveis disponíveis: `IMG_TRAEFIK`, `IMG_PORTAINER`, `IMG_AGENT`, `IMG_POSTGRES`, `IMG_REDIS`, `IMG_N8N`, `IMG_CHATWOOT`, `IMG_OTIWA`.
