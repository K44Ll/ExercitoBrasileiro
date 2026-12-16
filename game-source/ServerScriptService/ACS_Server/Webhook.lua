local module = {}
local HTTPService = game:GetService('HttpService')
local function formatUrl(url)
	local formatted = {}
	if type(url) == 'table' and (url['ID'] and url['TOKEN']) then
		formatted[1] = url['ID']
		formatted[2] = url['TOKEN']
	end
	if type(url) == 'string' and string.match(url, 'discord.com') then
		local splitted = string.split(url, '/')
		formatted[1] = splitted[6]
		formatted[2] = splitted[7]
	end
	return ('https://hooks.hyra.io/api/webhooks/%s/%s'):format(unpack(formatted))
end

local function _match(tbl, str)
	local matchs = false;
	for i,v in next, tbl do
		if string.match(str, v) then
			matchs = true;
		end
	end
	return matchs
end

function module.new(url, func)
	local self = {}
	self.URL = formatUrl(url)
	self.Func = func or nil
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
