-- ServerSecrets (ServerScriptService)
-- [SEGURANCA] Segredos server-only: NAO replicam para o cliente.
-- O webhook abaixo ja esteve exposto e DEVE ser rotacionado pelo dono do jogo.
--
-- [REDIGIDO NA CÓPIA: valor removido; original presente no Studio]

local ServerSecrets = {}

-- Webhook unico do jogo (consolidado). DEVE ser rotacionado pelo dono: ja foi exposto.
ServerSecrets.WebhookUrl = "<segredo>"

return ServerSecrets
