"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.OtiWaApi = void 0;
class OtiWaApi {
    constructor() {
        this.name = 'otiWaApi';
        this.displayName = 'OtiWA API';
        this.icon = 'file:otiwa.png';
        this.documentationUrl = 'https://otimeeza.com.br';
        this.properties = [
            {
                displayName: 'URL da OtiWA',
                name: 'baseUrl',
                type: 'string',
                default: 'http://otiwa_api:8080',
                description: 'Na mesma VPS use http://otiwa_api:8080. De fora, use o endereço público (ex.: https://wa.cliente.otimeeza.com.br).',
            },
            {
                displayName: 'API Key',
                name: 'apiKey',
                type: 'string',
                typeOptions: { password: true },
                default: '',
                description: 'Apikey global da OtiWA ou o token da instância',
            },
        ];
        this.authenticate = {
            type: 'generic',
            properties: { headers: { apikey: '={{$credentials.apiKey}}' } },
        };
        this.test = {
            request: { baseURL: '={{$credentials.baseUrl.replace(/\\/+$/, "")}}', url: '/instance/fetchInstances' },
        };
    }
}
exports.OtiWaApi = OtiWaApi;
