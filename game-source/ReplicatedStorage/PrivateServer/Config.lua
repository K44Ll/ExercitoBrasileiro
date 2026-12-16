--[[
	PrivateServer/Config
	ModuleScript — ReplicatedStorage > PrivateServer > Config

	Configurações centrais do sistema de servidores privados.
	Altere aqui para ajustar comportamentos sem precisar modificar
	os scripts de lógica principal.
--]]

local Config = {}

-- ─── Times sem permissão para CRIAR servidores ───────────────────────────────
-- Jogadores nesses times podem ENTRAR em servidores, mas NÃO podem CRIAR.
Config.RestrictedTeams = {
	"[C] Civil",
	"[PR] Praças",
	"[Gd] Graduados",
}

-- ─── Configurações de código ──────────────────────────────────────────────────
-- Tamanho do shortCode exibido ao jogador (ex: "ALFA2B3C")
Config.CodeLength = 8

-- Tempo de vida do código em segundos (padrão: 48 horas)
Config.CodeExpiry = 60 * 60 * 48

-- Charset sem caracteres ambíguos (removidos: 0, O, 1, I, L)
Config.CodeCharset = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"

-- ─── Cooldown de ações ──────────────────────────────────────────────────────
-- Tempo mínimo (em segundos) entre tentativas de criar/entrar em servidor
Config.ActionCooldown = 30

-- ─── Nome do MemoryStore ─────────────────────────────────────────────────────
Config.MemoryStoreName = "PrivateServerCodes_v1"

-- ─── PlaceId ─────────────────────────────────────────────────────────────────
-- Usa o PlaceId atual automaticamente.
Config.PlaceId = game.PlaceId

-- ─── Webhook de Treinamento ──────────────────────────────────────────────────
-- [SEGURANCA] O webhook NAO fica mais neste modulo (replicado ao cliente).
-- Valor server-only em ServerScriptService.ServerSecrets (TrainingWebhookUrl).

-- Quantos segundos até a mensagem do webhook ser deletada automaticamente
Config.WebhookDeleteDelay = 60

-- Template de URL para foto do perfil Roblox (usado como avatar do webhook)
-- %d será substituído pelo UserId do jogador
Config.AvatarUrlTemplate = "https://www.roblox.com/headshot-thumbnail/image?userId=%d&width=420&height=420&format=png"

-- Tipos de treinamento disponíveis e suas configurações de embed
Config.TrainingTypes = {
	["Praças"] = {
		Label   = "Praças",
		Emoji   = "⚔️",
		Color   = 3447003,  -- azul (#3498DB)
		RoleId  = "1502087094502424617", -- Menção do cargo no webhook
	},
	["Graduados"] = {
		Label   = "Graduados",
		Emoji   = "⭐",
		Color   = 16766720, -- dourado (#FFD700)
		RoleId  = "1502087229831512185", -- Menção do cargo no webhook
	},
}

return Config