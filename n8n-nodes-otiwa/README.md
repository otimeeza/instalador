# n8n-nodes-otiwa

Nó do n8n para a **OtiWA**, a API de WhatsApp da Otimeeza.

**Recursos:** Mensagem (texto, mídia, áudio gravado, figurinha, localização, contato, enquete, reação, editar, apagar),
Chat (verificar números, marcar como lida, digitando/gravando, baixar mídia, foto de perfil, buscar mensagens/contatos),
Grupo (listar, dados, participantes, convite, criar, alterar), Instância (listar, criar, conectar, status, reiniciar,
desconectar, excluir) e Webhook (configurar, ver).

## Instalação na VPS da Otimeeza
Rode o instalador e escolha **10) Instalar/atualizar o nó OtiWA no n8n**. Ele baixa o nó para
`/opt/otimeeza/n8n-custom` e reinicia o n8n com essa pasta montada no editor, webhook e worker.

## Credencial "OtiWA API"
- URL: `http://otiwa_api:8080` (mesma VPS) ou o endereço público da OtiWA
- API Key: apikey global da OtiWA (ou o token da instância)

## Desenvolvimento
```
npm install --ignore-scripts
npm run build
```
