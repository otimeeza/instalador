import type { IAuthenticateGeneric, ICredentialTestRequest, ICredentialType, INodeProperties } from 'n8n-workflow';

export class OtiWaApi implements ICredentialType {
	name = 'otiWaApi';
	displayName = 'OtiWA API';
	icon = 'file:otiwa.svg' as const;
	documentationUrl = 'https://otimeeza.com.br';
	properties: INodeProperties[] = [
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
	authenticate: IAuthenticateGeneric = {
		type: 'generic',
		properties: { headers: { apikey: '={{$credentials.apiKey}}' } },
	};
	test: ICredentialTestRequest = {
		request: { baseURL: '={{$credentials.baseUrl.replace(/\\/+$/, "")}}', url: '/instance/fetchInstances' },
	};
}
