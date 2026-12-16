-- ServerSecrets (ServerScriptService)
-- [SEGURANCA] Segredos server-only: NAO replicam para o cliente.
-- Os tokens abaixo ja estiveram expostos (Config replicado / codigo embutido)
-- e DEVEM ser rotacionados pelo dono do jogo.
--
-- [REDIGIDO NA CÓPIA: valores removidos; originais presentes no Studio]

local ServerSecrets = {}

ServerSecrets.TrainingWebhookUrl = "<segredo>"
ServerSecrets.RadioWebhookUrl = "<segredo>"

return ServerSecrets
