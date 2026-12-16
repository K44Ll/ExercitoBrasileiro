local module = {}
local HTTPService = game:GetService('HttpService')
-- Converte a URL do Discord para o proxy hooks.hyra.io (mantido: o proxy faz
-- parte do funcionamento atual do webhook). Retorna nil se a URL não for reconhecida.
local function formatUrl(url)
	local id, token = nil, nil
	if type(url) == 'table' and (url['ID'] and url['TOKEN']) then
		id, token = url['ID'], url['TOKEN']
	elseif type(url) == 'string' and string.match(url, 'discord.com') then
		local splitted = string.split(url, '/')
		id, token = splitted[6], splitted[7]
	end
	if not id or not token then
		return nil
	end
	return ('https://hooks.hyra.io/api/webhooks/%s/%s'):format(id, token)
end

function module.new(url, func)
	local formatted = formatUrl(url)
	if not formatted then
		error("[Webhook] URL inválida: use um webhook do Discord ou { ID = ..., TOKEN = ... }", 2)
	end
	local self = {}
	self.URL = formatted
	self.Func = func
	return setmetatable(self, { __index = module })
end

function module:Post(data)
	local WEBSITE = nil
	local s,e = pcall(function()
		WEBSITE = HTTPService:PostAsync(self.URL, HTTPService:JSONEncode(data))
	end)
	if not s and (string.match(e, 'not enabled')) then
		warn('DISABLED HTTPS, PLEASE ENABLE\ngame.HttpService.HttpEnabled = true\n')
		return
	end
	if s and (type(self.Func) == 'function') then
		self.Func()
	end
	return {['success'] = s, ['data'] = WEBSITE, ['error'] = e}
end
return module
