"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.OtiWa = void 0;
// ── helpers de definição ────────────────────────────────────────────────
const show = (resource, operation) => ({ show: { resource: [resource], operation } });
const instanceField = {
    displayName: 'Instância',
    name: 'instanceName',
    type: 'options',
    typeOptions: { loadOptionsMethod: 'getInstances' },
    default: '',
    required: true,
    description: 'Escolha na lista ou use uma expressão (ex.: {{ $json.body.instance }})',
    displayOptions: { hide: { resource: ['instance'], operation: ['create', 'fetchInstances'] } },
};
const numberField = (resource, ops) => ({
    displayName: 'Número / JID',
    name: 'number',
    type: 'string',
    default: '',
    required: true,
    placeholder: '5515999999999',
    description: 'Número com DDI e DDD, JID (5515...@s.whatsapp.net) ou ID de grupo (...@g.us)',
    displayOptions: show(resource, ops),
});
const sendOptions = (ops) => ({
    displayName: 'Opções',
    name: 'options',
    type: 'collection',
    placeholder: 'Adicionar opção',
    default: {},
    displayOptions: show('message', ops),
    options: [
        { displayName: 'Atraso (ms)', name: 'delay', type: 'number', default: 1200, description: 'Mostra "digitando..." por esse tempo antes de enviar' },
        { displayName: 'Responder à Mensagem (ID)', name: 'quotedId', type: 'string', default: '', description: 'ID da mensagem que será citada' },
        { displayName: 'Mencionar Todos', name: 'mentionsEveryOne', type: 'boolean', default: false, description: 'Whether to mention everyone (groups only)' },
        { displayName: 'Mencionar Números', name: 'mentioned', type: 'string', default: '', description: 'Números separados por vírgula' },
    ],
});
const mediaSource = (resource, ops, label) => [
    {
        displayName: 'Origem do Arquivo',
        name: 'source',
        type: 'options',
        options: [
            { name: 'URL ou Base64', value: 'url' },
            { name: 'Arquivo Binário Do Nó Anterior', value: 'binary' },
        ],
        default: 'url',
        displayOptions: show(resource, ops),
    },
    {
        displayName: label,
        name: 'media',
        type: 'string',
        default: '',
        required: true,
        placeholder: 'https://... ou base64',
        displayOptions: { show: { resource: [resource], operation: ops, source: ['url'] } },
    },
    {
        displayName: 'Campo Binário',
        name: 'binaryPropertyName',
        type: 'string',
        default: 'data',
        required: true,
        displayOptions: { show: { resource: [resource], operation: ops, source: ['binary'] } },
    },
];
// ── nó ──────────────────────────────────────────────────────────────────
class OtiWa {
    constructor() {
        this.description = {
            displayName: 'OtiWA',
            name: 'otiWa',
            icon: 'file:otiwa.png',
            group: ['output'],
            version: 1,
            subtitle: '={{$parameter["operation"] + ": " + $parameter["resource"]}}',
            description: 'WhatsApp pela OtiWA (API da Otimeeza)',
            defaults: { name: 'OtiWA' },
            inputs: ['main'],
            outputs: ['main'],
            usableAsTool: true,
            credentials: [{ name: 'otiWaApi', required: true }],
            properties: [
                {
                    displayName: 'Recurso',
                    name: 'resource',
                    type: 'options',
                    noDataExpression: true,
                    options: [
                        { name: 'Mensagem', value: 'message' },
                        { name: 'Chat', value: 'chat' },
                        { name: 'Grupo', value: 'group' },
                        { name: 'Instância', value: 'instance' },
                        { name: 'Webhook', value: 'webhook' },
                    ],
                    default: 'message',
                },
                // ─ operações ─
                {
                    displayName: 'Operação',
                    name: 'operation',
                    type: 'options',
                    noDataExpression: true,
                    displayOptions: { show: { resource: ['message'] } },
                    options: [
                        { name: 'Enviar Texto', value: 'sendText', action: 'Enviar texto' },
                        { name: 'Enviar Mídia', value: 'sendMedia', action: 'Enviar imagem v deo ou documento' },
                        { name: 'Enviar Áudio (Gravado)', value: 'sendAudio', action: 'Enviar audio como gravado na hora' },
                        { name: 'Enviar Figurinha', value: 'sendSticker', action: 'Enviar figurinha' },
                        { name: 'Enviar Localização', value: 'sendLocation', action: 'Enviar localiza o' },
                        { name: 'Enviar Contato', value: 'sendContact', action: 'Enviar contato' },
                        { name: 'Enviar Enquete', value: 'sendPoll', action: 'Enviar enquete' },
                        { name: 'Reagir', value: 'sendReaction', action: 'Reagir a uma mensagem' },
                        { name: 'Editar Mensagem', value: 'updateMessage', action: 'Editar uma mensagem enviada' },
                        { name: 'Apagar Para Todos', value: 'deleteMessage', action: 'Apagar mensagem para todos' },
                    ],
                    default: 'sendText',
                },
                {
                    displayName: 'Operação',
                    name: 'operation',
                    type: 'options',
                    noDataExpression: true,
                    displayOptions: { show: { resource: ['chat'] } },
                    options: [
                        { name: 'Verificar Números', value: 'checkNumbers', action: 'Verificar se n meros t m whats app' },
                        { name: 'Marcar Como Lida', value: 'markAsRead', action: 'Marcar mensagem como lida' },
                        { name: 'Mostrar Digitando/Gravando', value: 'sendPresence', action: 'Mostrar digitando ou gravando' },
                        { name: 'Baixar Mídia (Base64)', value: 'getBase64', action: 'Baixar m dia de uma mensagem' },
                        { name: 'Foto de Perfil', value: 'profilePicture', action: 'Buscar foto de perfil' },
                        { name: 'Buscar Mensagens', value: 'findMessages', action: 'Buscar mensagens' },
                        { name: 'Buscar Contatos', value: 'findContacts', action: 'Buscar contatos' },
                    ],
                    default: 'checkNumbers',
                },
                {
                    displayName: 'Operação',
                    name: 'operation',
                    type: 'options',
                    noDataExpression: true,
                    displayOptions: { show: { resource: ['group'] } },
                    options: [
                        { name: 'Listar Grupos', value: 'fetchAll', action: 'Listar grupos' },
                        { name: 'Dados Do Grupo', value: 'info', action: 'Buscar dados do grupo' },
                        { name: 'Participantes', value: 'participants', action: 'Listar participantes' },
                        { name: 'Link De Convite', value: 'inviteCode', action: 'Buscar link de convite' },
                        { name: 'Criar Grupo', value: 'create', action: 'Criar grupo' },
                        { name: 'Adicionar/Remover Participantes', value: 'updateParticipant', action: 'Alterar participantes' },
                        { name: 'Alterar Nome', value: 'updateSubject', action: 'Alterar nome do grupo' },
                        { name: 'Alterar Descrição', value: 'updateDescription', action: 'Alterar descri o do grupo' },
                    ],
                    default: 'fetchAll',
                },
                {
                    displayName: 'Operação',
                    name: 'operation',
                    type: 'options',
                    noDataExpression: true,
                    displayOptions: { show: { resource: ['instance'] } },
                    options: [
                        { name: 'Listar Instâncias', value: 'fetchInstances', action: 'Listar inst ncias' },
                        { name: 'Criar Instância', value: 'create', action: 'Criar inst ncia' },
                        { name: 'Conectar (QR / Código)', value: 'connect', action: 'Conectar inst ncia' },
                        { name: 'Status Da Conexão', value: 'connectionState', action: 'Ver status da conex o' },
                        { name: 'Reiniciar', value: 'restart', action: 'Reiniciar inst ncia' },
                        { name: 'Desconectar', value: 'logout', action: 'Desconectar o whats app' },
                        { name: 'Excluir', value: 'delete', action: 'Excluir inst ncia' },
                    ],
                    default: 'connectionState',
                },
                {
                    displayName: 'Operação',
                    name: 'operation',
                    type: 'options',
                    noDataExpression: true,
                    displayOptions: { show: { resource: ['webhook'] } },
                    options: [
                        { name: 'Configurar', value: 'set', action: 'Configurar webhook' },
                        { name: 'Ver Configuração', value: 'find', action: 'Ver webhook' },
                    ],
                    default: 'find',
                },
                instanceField,
                // ─ mensagem ─
                numberField('message', ['sendText', 'sendMedia', 'sendAudio', 'sendSticker', 'sendLocation', 'sendContact', 'sendPoll', 'updateMessage']),
                {
                    displayName: 'Texto',
                    name: 'text',
                    type: 'string',
                    typeOptions: { rows: 4 },
                    default: '',
                    required: true,
                    displayOptions: show('message', ['sendText', 'updateMessage']),
                },
                {
                    displayName: 'Tipo De Mídia',
                    name: 'mediatype',
                    type: 'options',
                    options: [
                        { name: 'Imagem', value: 'image' },
                        { name: 'Vídeo', value: 'video' },
                        { name: 'Documento', value: 'document' },
                        { name: 'Áudio (Arquivo)', value: 'audio' },
                    ],
                    default: 'image',
                    displayOptions: show('message', ['sendMedia']),
                },
                ...mediaSource('message', ['sendMedia'], 'Mídia'),
                ...mediaSource('message', ['sendAudio'], 'Áudio'),
                ...mediaSource('message', ['sendSticker'], 'Figurinha'),
                {
                    displayName: 'Legenda',
                    name: 'caption',
                    type: 'string',
                    typeOptions: { rows: 2 },
                    default: '',
                    displayOptions: { show: { resource: ['message'], operation: ['sendMedia'], mediatype: ['image', 'video', 'document'] } },
                },
                {
                    displayName: 'Nome Do Arquivo',
                    name: 'fileName',
                    type: 'string',
                    default: '',
                    placeholder: 'orcamento.pdf',
                    displayOptions: { show: { resource: ['message'], operation: ['sendMedia'], mediatype: ['document'] } },
                },
                { displayName: 'Latitude', name: 'latitude', type: 'number', typeOptions: { numberPrecision: 7 }, default: 0, displayOptions: show('message', ['sendLocation']) },
                { displayName: 'Longitude', name: 'longitude', type: 'number', typeOptions: { numberPrecision: 7 }, default: 0, displayOptions: show('message', ['sendLocation']) },
                { displayName: 'Nome Do Local', name: 'locName', type: 'string', default: '', displayOptions: show('message', ['sendLocation']) },
                { displayName: 'Endereço', name: 'address', type: 'string', default: '', displayOptions: show('message', ['sendLocation']) },
                { displayName: 'Nome Do Contato', name: 'contactName', type: 'string', default: '', required: true, displayOptions: show('message', ['sendContact']) },
                { displayName: 'Telefone Do Contato', name: 'contactPhone', type: 'string', default: '', required: true, placeholder: '5515999999999', displayOptions: show('message', ['sendContact']) },
                { displayName: 'Empresa', name: 'contactOrg', type: 'string', default: '', displayOptions: show('message', ['sendContact']) },
                { displayName: 'Pergunta', name: 'pollName', type: 'string', default: '', required: true, displayOptions: show('message', ['sendPoll']) },
                { displayName: 'Opções Da Enquete', name: 'pollValues', type: 'string', default: '', required: true, placeholder: 'Sim, Não, Talvez', description: 'Separadas por vírgula', displayOptions: show('message', ['sendPoll']) },
                { displayName: 'Respostas Por Pessoa', name: 'selectableCount', type: 'number', default: 1, displayOptions: show('message', ['sendPoll']) },
                {
                    displayName: 'Chat (RemoteJid)',
                    name: 'remoteJid',
                    type: 'string',
                    default: '',
                    required: true,
                    placeholder: '5515999999999@s.whatsapp.net',
                    displayOptions: show('message', ['sendReaction', 'deleteMessage']),
                },
                { displayName: 'ID Da Mensagem', name: 'messageId', type: 'string', default: '', required: true, displayOptions: show('message', ['sendReaction', 'deleteMessage', 'updateMessage']) },
                { displayName: 'Mensagem É Minha', name: 'fromMe', type: 'boolean', default: true, description: 'Whether the message was sent by this number', displayOptions: show('message', ['sendReaction', 'deleteMessage']) },
                { displayName: 'Reação', name: 'reaction', type: 'string', default: '👍', description: 'Emoji. Vazio remove a reação.', displayOptions: show('message', ['sendReaction']) },
                sendOptions(['sendText', 'sendMedia', 'sendAudio', 'sendSticker', 'sendLocation', 'sendContact', 'sendPoll']),
                // ─ chat ─
                { displayName: 'Números', name: 'numbers', type: 'string', default: '', required: true, placeholder: '5515999999999, 5511988887777', description: 'Separados por vírgula', displayOptions: show('chat', ['checkNumbers']) },
                numberField('chat', ['sendPresence', 'profilePicture']),
                {
                    displayName: 'Presença',
                    name: 'presence',
                    type: 'options',
                    options: [
                        { name: 'Digitando', value: 'composing' },
                        { name: 'Gravando Áudio', value: 'recording' },
                        { name: 'Parar', value: 'paused' },
                        { name: 'Online', value: 'available' },
                    ],
                    default: 'composing',
                    displayOptions: show('chat', ['sendPresence']),
                },
                { displayName: 'Duração (ms)', name: 'delay', type: 'number', default: 3000, displayOptions: show('chat', ['sendPresence']) },
                { displayName: 'Chat (RemoteJid)', name: 'remoteJid', type: 'string', default: '', required: true, displayOptions: show('chat', ['markAsRead']) },
                { displayName: 'ID Da Mensagem', name: 'messageId', type: 'string', default: '', required: true, displayOptions: show('chat', ['markAsRead', 'getBase64']) },
                { displayName: 'Converter Áudio Para MP4', name: 'convertToMp4', type: 'boolean', default: false, description: 'Whether to convert voice notes to mp4', displayOptions: show('chat', ['getBase64']) },
                { displayName: 'Filtrar Por Chat (RemoteJid)', name: 'filterJid', type: 'string', default: '', displayOptions: show('chat', ['findMessages', 'findContacts']) },
                { displayName: 'Limite', name: 'limit', type: 'number', typeOptions: { minValue: 1 }, default: 50, description: 'Max number of results to return', displayOptions: show('chat', ['findMessages']) },
                // ─ grupo ─
                { displayName: 'Trazer Participantes', name: 'getParticipants', type: 'boolean', default: false, description: 'Whether to include participants', displayOptions: show('group', ['fetchAll']) },
                { displayName: 'ID Do Grupo', name: 'groupJid', type: 'string', default: '', required: true, placeholder: '1203630...@g.us', displayOptions: show('group', ['info', 'participants', 'inviteCode', 'updateParticipant', 'updateSubject', 'updateDescription']) },
                { displayName: 'Nome Do Grupo', name: 'subject', type: 'string', default: '', required: true, displayOptions: show('group', ['create', 'updateSubject']) },
                { displayName: 'Descrição', name: 'groupDescription', type: 'string', default: '', displayOptions: show('group', ['create', 'updateDescription']) },
                { displayName: 'Participantes', name: 'participants', type: 'string', default: '', required: true, placeholder: '5515999999999, 5511988887777', description: 'Separados por vírgula', displayOptions: show('group', ['create', 'updateParticipant']) },
                {
                    displayName: 'Ação',
                    name: 'action',
                    type: 'options',
                    options: [
                        { name: 'Adicionar', value: 'add' },
                        { name: 'Remover', value: 'remove' },
                        { name: 'Tornar Admin', value: 'promote' },
                        { name: 'Tirar Admin', value: 'demote' },
                    ],
                    default: 'add',
                    displayOptions: show('group', ['updateParticipant']),
                },
                // ─ instância ─
                { displayName: 'Nome Da Instância', name: 'newInstanceName', type: 'string', default: '', required: true, placeholder: 'cliente', description: 'Use letras minúsculas, sem espaço', displayOptions: show('instance', ['create']) },
                { displayName: 'Número (Para Código De Pareamento)', name: 'pairNumber', type: 'string', default: '', placeholder: '5515999999999', description: 'Se preencher, a resposta traz um código de 8 dígitos em vez de usar só o QR', displayOptions: show('instance', ['create', 'connect']) },
                { displayName: 'URL Do Webhook', name: 'createWebhook', type: 'string', default: '', placeholder: 'http://n8n_webhook:5678/webhook/index', displayOptions: show('instance', ['create']) },
                // ─ webhook ─
                { displayName: 'Ativo', name: 'enabled', type: 'boolean', default: true, description: 'Whether the webhook is enabled', displayOptions: show('webhook', ['set']) },
                { displayName: 'URL', name: 'url', type: 'string', default: '', required: true, placeholder: 'http://n8n_webhook:5678/webhook/index', displayOptions: show('webhook', ['set']) },
                {
                    displayName: 'Eventos',
                    name: 'events',
                    type: 'multiOptions',
                    options: [
                        { name: 'Mensagem Recebida (MESSAGES_UPSERT)', value: 'MESSAGES_UPSERT' },
                        { name: 'Mensagem Enviada Pela API (SEND_MESSAGE)', value: 'SEND_MESSAGE' },
                        { name: 'Mensagem Atualizada (MESSAGES_UPDATE)', value: 'MESSAGES_UPDATE' },
                        { name: 'Mensagem Apagada (MESSAGES_DELETE)', value: 'MESSAGES_DELETE' },
                        { name: 'Conexão (CONNECTION_UPDATE)', value: 'CONNECTION_UPDATE' },
                        { name: 'QR Code (QRCODE_UPDATED)', value: 'QRCODE_UPDATED' },
                        { name: 'Contatos (CONTACTS_UPSERT)', value: 'CONTACTS_UPSERT' },
                        { name: 'Grupos (GROUPS_UPSERT)', value: 'GROUPS_UPSERT' },
                        { name: 'Chamadas (CALL)', value: 'CALL' },
                    ],
                    default: ['MESSAGES_UPSERT'],
                    displayOptions: show('webhook', ['set']),
                },
                { displayName: 'Enviar Mídia Em Base64', name: 'base64', type: 'boolean', default: true, description: 'Whether to include media as base64 in the webhook', displayOptions: show('webhook', ['set']) },
            ],
        };
        this.methods = {
            loadOptions: {
                async getInstances() {
                    const c = await this.getCredentials('otiWaApi');
                    const list = (await this.helpers.httpRequestWithAuthentication.call(this, 'otiWaApi', {
                        method: 'GET',
                        url: String(c.baseUrl).replace(/\/+$/, '') + '/instance/fetchInstances',
                        json: true,
                    }));
                    return (list || []).map((i) => ({
                        name: `${i.name}${i.connectionStatus ? ' (' + i.connectionStatus + ')' : ''}`,
                        value: String(i.name),
                    }));
                },
            },
        };
    }
    async execute() {
        var _a, _b, _c, _d, _e, _f, _g, _h, _j, _k, _l, _m, _o, _p;
        const items = this.getInputData();
        const out = [];
        const cred = await this.getCredentials('otiWaApi');
        const base = String(cred.baseUrl).replace(/\/+$/, '');
        for (let i = 0; i < items.length; i++) {
            try {
                const resource = this.getNodeParameter('resource', i);
                const operation = this.getNodeParameter('operation', i);
                const inst = () => encodeURIComponent(this.getNodeParameter('instanceName', i));
                const p = (n, d = '') => this.getNodeParameter(n, i, d);
                const list = (s) => String(s || '').split(',').map((x) => x.trim()).filter(Boolean);
                const opts = () => {
                    const o = p('options', {});
                    const r = {};
                    if (o.delay !== undefined)
                        r.delay = o.delay;
                    if (o.quotedId)
                        r.quoted = { key: { id: o.quotedId } };
                    if (o.mentionsEveryOne)
                        r.mentionsEveryOne = true;
                    if (o.mentioned)
                        r.mentioned = list(o.mentioned);
                    return r;
                };
                const media = async () => {
                    if (p('source', 'url') === 'binary') {
                        const prop = p('binaryPropertyName', 'data');
                        const bin = this.helpers.assertBinaryData(i, prop);
                        const buf = await this.helpers.getBinaryDataBuffer(i, prop);
                        return { data: buf.toString('base64'), mime: bin.mimeType, name: bin.fileName };
                    }
                    return { data: p('media') };
                };
                let method = 'POST';
                let path = '';
                let body;
                let qs;
                if (resource === 'message') {
                    const number = () => p('number');
                    switch (operation) {
                        case 'sendText':
                            path = `/message/sendText/${inst()}`;
                            body = { number: number(), text: p('text'), ...opts() };
                            break;
                        case 'sendMedia': {
                            const m = await media();
                            const mediatype = p('mediatype');
                            path = `/message/sendMedia/${inst()}`;
                            body = { number: number(), mediatype, media: m.data, ...opts() };
                            if (m.mime)
                                body.mimetype = m.mime;
                            if (mediatype !== 'audio' && p('caption'))
                                body.caption = p('caption');
                            const fn = mediatype === 'document' ? p('fileName') || m.name : m.name;
                            if (fn)
                                body.fileName = fn;
                            break;
                        }
                        case 'sendAudio': {
                            const m = await media();
                            path = `/message/sendWhatsAppAudio/${inst()}`;
                            body = { number: number(), audio: m.data, ...opts() };
                            break;
                        }
                        case 'sendSticker': {
                            const m = await media();
                            path = `/message/sendSticker/${inst()}`;
                            body = { number: number(), sticker: m.data, ...opts() };
                            break;
                        }
                        case 'sendLocation':
                            path = `/message/sendLocation/${inst()}`;
                            body = { number: number(), latitude: p('latitude'), longitude: p('longitude'), name: p('locName') || undefined, address: p('address') || undefined, ...opts() };
                            break;
                        case 'sendContact':
                            path = `/message/sendContact/${inst()}`;
                            body = {
                                number: number(),
                                contact: [{ fullName: p('contactName'), phoneNumber: p('contactPhone'), wuid: String(p('contactPhone')).replace(/\D/g, ''), organization: p('contactOrg') || undefined }],
                                ...opts(),
                            };
                            break;
                        case 'sendPoll':
                            path = `/message/sendPoll/${inst()}`;
                            body = { number: number(), name: p('pollName'), values: list(p('pollValues')), selectableCount: p('selectableCount', 1), ...opts() };
                            break;
                        case 'sendReaction':
                            path = `/message/sendReaction/${inst()}`;
                            body = { key: { remoteJid: p('remoteJid'), fromMe: p('fromMe', true), id: p('messageId') }, reaction: p('reaction') };
                            break;
                        case 'updateMessage':
                            path = `/chat/updateMessage/${inst()}`;
                            {
                                const n = String(number());
                                const jid = n.includes('@') ? n : n.replace(/\D/g, '') + '@s.whatsapp.net';
                                body = { number: n, text: p('text'), key: { remoteJid: jid, id: p('messageId'), fromMe: true } };
                            }
                            break;
                        case 'deleteMessage':
                            method = 'DELETE';
                            path = `/chat/deleteMessageForEveryone/${inst()}`;
                            body = { id: p('messageId'), remoteJid: p('remoteJid'), fromMe: p('fromMe', true) };
                            break;
                    }
                }
                else if (resource === 'chat') {
                    switch (operation) {
                        case 'checkNumbers':
                            path = `/chat/whatsappNumbers/${inst()}`;
                            body = { numbers: list(p('numbers')) };
                            break;
                        case 'markAsRead':
                            path = `/chat/markMessageAsRead/${inst()}`;
                            body = { readMessages: [{ remoteJid: p('remoteJid'), fromMe: false, id: p('messageId') }] };
                            break;
                        case 'sendPresence':
                            path = `/chat/sendPresence/${inst()}`;
                            body = { number: p('number'), presence: p('presence'), delay: p('delay', 0) };
                            break;
                        case 'getBase64':
                            path = `/chat/getBase64FromMediaMessage/${inst()}`;
                            body = { message: { key: { id: p('messageId') } }, convertToMp4: p('convertToMp4', false) };
                            break;
                        case 'profilePicture':
                            path = `/chat/fetchProfilePictureUrl/${inst()}`;
                            body = { number: p('number') };
                            break;
                        case 'findMessages': {
                            path = `/chat/findMessages/${inst()}`;
                            const jid = p('filterJid');
                            body = { where: jid ? { key: { remoteJid: jid } } : {}, limit: p('limit', 50) };
                            break;
                        }
                        case 'findContacts': {
                            path = `/chat/findContacts/${inst()}`;
                            const jid = p('filterJid');
                            body = { where: jid ? { id: jid } : {} };
                            break;
                        }
                    }
                }
                else if (resource === 'group') {
                    const g = () => p('groupJid');
                    switch (operation) {
                        case 'fetchAll':
                            method = 'GET';
                            path = `/group/fetchAllGroups/${inst()}`;
                            qs = { getParticipants: String(p('getParticipants', false)) };
                            break;
                        case 'info':
                            method = 'GET';
                            path = `/group/findGroupInfos/${inst()}`;
                            qs = { groupJid: g() };
                            break;
                        case 'participants':
                            method = 'GET';
                            path = `/group/participants/${inst()}`;
                            qs = { groupJid: g() };
                            break;
                        case 'inviteCode':
                            method = 'GET';
                            path = `/group/inviteCode/${inst()}`;
                            qs = { groupJid: g() };
                            break;
                        case 'create':
                            path = `/group/create/${inst()}`;
                            body = { subject: p('subject'), description: p('groupDescription') || undefined, participants: list(p('participants')) };
                            break;
                        case 'updateParticipant':
                            path = `/group/updateParticipant/${inst()}`;
                            qs = { groupJid: g() };
                            body = { groupJid: g(), action: p('action'), participants: list(p('participants')) };
                            break;
                        case 'updateSubject':
                            path = `/group/updateGroupSubject/${inst()}`;
                            qs = { groupJid: g() };
                            body = { groupJid: g(), subject: p('subject') };
                            break;
                        case 'updateDescription':
                            path = `/group/updateGroupDescription/${inst()}`;
                            qs = { groupJid: g() };
                            body = { groupJid: g(), description: p('groupDescription') };
                            break;
                    }
                }
                else if (resource === 'instance') {
                    switch (operation) {
                        case 'fetchInstances':
                            method = 'GET';
                            path = '/instance/fetchInstances';
                            break;
                        case 'create': {
                            path = '/instance/create';
                            body = { instanceName: p('newInstanceName'), integration: 'WHATSAPP-BAILEYS', qrcode: true };
                            if (p('pairNumber'))
                                body.number = p('pairNumber');
                            if (p('createWebhook'))
                                body.webhook = { url: p('createWebhook'), enabled: true, base64: true, events: ['MESSAGES_UPSERT'] };
                            break;
                        }
                        case 'connect':
                            method = 'GET';
                            path = `/instance/connect/${inst()}`;
                            if (p('pairNumber'))
                                qs = { number: p('pairNumber') };
                            break;
                        case 'connectionState':
                            method = 'GET';
                            path = `/instance/connectionState/${inst()}`;
                            break;
                        case 'restart':
                            path = `/instance/restart/${inst()}`;
                            break;
                        case 'logout':
                            method = 'DELETE';
                            path = `/instance/logout/${inst()}`;
                            break;
                        case 'delete':
                            method = 'DELETE';
                            path = `/instance/delete/${inst()}`;
                            break;
                    }
                }
                else if (resource === 'webhook') {
                    if (operation === 'set') {
                        path = `/webhook/set/${inst()}`;
                        body = { webhook: { enabled: p('enabled', true), url: p('url'), events: p('events', []), base64: p('base64', true), byEvents: false } };
                    }
                    else {
                        method = 'GET';
                        path = `/webhook/find/${inst()}`;
                    }
                }
                if (!path)
                    throw new Error(`Operação não suportada: ${resource}/${operation}`);
                const req = { method, url: base + path, json: true };
                if (body)
                    req.body = JSON.parse(JSON.stringify(body)); // remove undefined
                if (qs)
                    req.qs = qs;
                let res;
                try {
                    res = await this.helpers.httpRequestWithAuthentication.call(this, 'otiWaApi', req);
                }
                catch (e) {
                    const d = (_e = (_b = (_a = e === null || e === void 0 ? void 0 : e.response) === null || _a === void 0 ? void 0 : _a.data) !== null && _b !== void 0 ? _b : (_d = (_c = e === null || e === void 0 ? void 0 : e.cause) === null || _c === void 0 ? void 0 : _c.response) === null || _d === void 0 ? void 0 : _d.data) !== null && _e !== void 0 ? _e : e === null || e === void 0 ? void 0 : e.description;
                    const msg = (_j = (_h = (_g = (_f = d === null || d === void 0 ? void 0 : d.response) === null || _f === void 0 ? void 0 : _f.message) !== null && _g !== void 0 ? _g : d === null || d === void 0 ? void 0 : d.message) !== null && _h !== void 0 ? _h : d === null || d === void 0 ? void 0 : d.error) !== null && _j !== void 0 ? _j : e === null || e === void 0 ? void 0 : e.message;
                    const status = (_m = (_l = (_k = e === null || e === void 0 ? void 0 : e.response) === null || _k === void 0 ? void 0 : _k.status) !== null && _l !== void 0 ? _l : e === null || e === void 0 ? void 0 : e.httpCode) !== null && _m !== void 0 ? _m : (_p = (_o = e === null || e === void 0 ? void 0 : e.cause) === null || _o === void 0 ? void 0 : _o.response) === null || _p === void 0 ? void 0 : _p.status;
                    throw new Error(`OtiWA${status ? ' ' + status : ''}: ${Array.isArray(msg) ? msg.join('; ') : typeof msg === 'string' ? msg : JSON.stringify(msg)}`);
                }
                const arr = Array.isArray(res) ? res : [res !== null && res !== void 0 ? res : { success: true }];
                for (const r of arr)
                    out.push({ json: (typeof r === 'object' && r !== null ? r : { result: r }), pairedItem: { item: i } });
            }
            catch (error) {
                if (this.continueOnFail()) {
                    out.push({ json: { error: error.message }, pairedItem: { item: i } });
                    continue;
                }
                throw error;
            }
        }
        return [out];
    }
}
exports.OtiWa = OtiWa;
