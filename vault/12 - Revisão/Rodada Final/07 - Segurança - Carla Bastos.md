---
tags: [revisao, rodada-final, seguranca]
status: concluido
---

# Segurança - Carla Bastos (Rodada Final)

## Resumo / Veredito

**Fechamento: 20 findings classificados - 12 CORRIGIDOS, 6 RISCO ACEITO, 2 AÇÃO DO DONO, 0 sem classificação.** (Na varredura original: 2 Alta, 9 Média, 9 Baixa; nenhum Crítico.) Nesta rodada de fechamento apliquei apenas uma correção segura (F-13, geração do timer do Segurar); o restante foi revalidado no estado atual do jogo.

Os patches de segurança das rodadas anteriores continuam aplicados e compilando, e as correções dos outros agentes nos scripts da minha área (LS, LoadingUI, Economia, CodigosService, MoneyService, MainMenuService, PrisaoServer, SegurarService) foram validadas uma a uma: nenhuma regressão de segurança introduzida.

## O que foi verificado agora (evidência)

- `loadstring(Source)` em Edit mode, 13/13 OK: `ACS_Server`, `SegurarService`, `HeistJoalheriaV2`, `HeistClientSystem`, `PrisaoServer`, `AdminService`, `CDA Revision AC`, `LS`, `LoadingUI`, `Economia`, `CodigosService`, `CodigosModule`, `MoneyService`.
- Patches S-01..S-05, S-10 e CDA presentes (`[SEGURANCA]` em `ACS_Server` linhas 136/179/214/273/282/360/948; `hackChallenge` no Heist; `MAX_PRISON_DISTANCE` em `PrisaoServer`).
- `DEVTEST` ausente do catálogo (só resta o comentário de remoção).
- `PlayerData` tem **um único escritor**: `Economia` (`ds:GetDataStore("PlayerData")`); `CodigosService` não escreve mais direto.
- Propriedade inválida `.Banned` de `Player` não existe mais em nenhum script (só comentários do CDA e `_G.TempBannedPlayers` do ACS).
- Segredos expostos: `script_grep` ainda acha 5 webhooks e a senha da API; `GetSecret` sem nenhum uso.

## Findings remanescentes

| ID | Gravidade | Título | Local | Evidência | Correção sugerida |
|----|-----------|--------|-------|-----------|-------------------|
| F-01 | Alta | Senha da API de patente embutida em HTTP; webhook único (server-only) ainda precisa de rotação | `ServerScriptService.LS`, `ServerScriptService.ServerSecrets` | `local API_PASSWORD = "<segredo>"`; `API_BASE = "http://node62.lunes.host:3233"`; `GetSecret` = 0; `discord.com/api/webhooks` = 1 ocorrência, em `ServerSecrets` (server-only) | Rotacionar o webhook e a senha; `HttpService:GetSecret`; HTTPS na API |
| F-02 | Alta | Prisão continua escapável por `ViagemRapidaEvent` e `SegurarEvent` | `ServerScriptService.ViagemRapidaServer`, `services.SegurarService` | `character:PivotTo(destinoPart.CFrame ...)` sem checar prisão; `part.CanCollide = false` + weld no alvo | Marcar preso (atributo/`celaState`), bloquear teleporte/grab e reaplicar a cela em `CharacterAdded` |
| F-03 | Média | Combate ainda confia no cliente para o momento do tiro | `ACS_Server.Damage` | LOS, alcance (1500/15), dados do servidor e token bucket (20/12 s) aplicados, mas sem cadência/munição/recarga do servidor; 20 acertos em rajada ainda possíveis | Validar cadência e munição por arma no servidor; no limite, hit detection server-side |
| F-04 | Média | `isOficial` falha aberto para patente desconhecida | `PrisaoServer.isOficial` | `return not NAO_OFICIAIS[pat.Value]` - qualquer valor novo da API externa vira oficial | Lista positiva de patentes de oficial |
| F-05 | Média | `Whizz`/`Suppression` sem rate limit e com valores do cliente | `ACS_Server` (handlers `Whizz`/`Suppression`) | `Evt.Whizz:FireClient(Victim)`; `Evt.Suppression:FireClient(Victim,Mode,Intensity,Time)` | Validar `Victim:IsA("Player")`, rate limit, clamp de `Time` |
| F-06 | Média | Compras/venda do Heist sem proximidade, posse ou rate limit | `HeistJoalheriaV2` (`r_BuyJammer`, `r_BuyFAL`, `r_SellJewels`) | `money.Value = money.Value - JAMMER_PRICE` antes de verificar `ServerStorage.Jammer`; FAL comprável repetidamente; joias vendidas de qualquer lugar | Checar distância da Kali, posse, rate limit; debitar só após resolver o item |
| F-07 | Média | `LoadingFinished` sem rate limit | `services.PatenteService`, `services.GamepassesService` | `loadingFinished.OnServerEvent:Connect(... self:BotaFarda(plr); self:DaArma(plr) ...` e consulta `UserOwnsGamePassAsync` a cada disparo | Debounce/rate limit por jogador |
| F-08 | Média | Servidor privado: nome de time errado e permissão fail-open | `ReplicatedStorage.PrivateServer.Config`, `PrivateServerService.canCreateServer` | `"[Gd] Graduados"` (time real `[GD] Graduados`); `if not team then return true end` | Corrigir o nome e falhar fechado sem time |
| F-09 | Média | Sistema de portas/HUD morto | `ReplicatedStorage.ACS_Engine.HUD.StatusUI.Main` (`getNearest`), `ACS_EventHandler`, `Workspace.ACS_WorkSpace` | `local DoorsFolder = ACS_WS:FindFirstChild("Doors"); if not DoorsFolder ... then return nil end` - a pasta não existe; 0 modelos com `Door`+`Locked` no Workspace | Decidir onde as portas devem morar e restaurar a pasta/estrutura |
| F-10 | Média | `AntiCheatClient` sem dependências e sem receptor no servidor | `StarterPlayerScripts.AntiCheatClient` | `require(ReplicatedStorage:WaitForChild("AntiCheatConfig"))` e `AntiCheatRemote` não existem; nenhum handler de `EXECUTOR_DETECTED`/`CLIENT_SPEED_HACK`. (O falso-positivo de BodyGyro foi corrigido: `(BodyGyro or BodyVelocity) and not table.find(...)`.) | Entregar módulos + receptor server-side (equipe de anti-cheat) |
| F-11 | Média | Lock de sessão da Economia pode expulsar reentrada legítima após crash | `ServerScriptService.Economia` | `SESSION_LOCK_TIMEOUT = 300`; 5 retries com backoff e depois `plr:Kick("Problema ao carregar seus dados...")` | Esperar/retentar mais ou orientar o jogador, em vez de kick |
| F-12 | Baixa | Hack do Heist pode ser brute-forçado | `HeistJoalheriaV2` | 6 palavras (`HACK_WORDS`) e 3 tentativas → ~50% de acerto sem resolver | Lista maior ou 1 tentativa por desafio |
| F-13 | Baixa | Timer de soltura do Segurar sem geração | `services.SegurarService` | `task.delay(MAX_HOLD_SECONDS, function() if holding[player] == targetChar then release(player) end end)` - novo grab do mesmo par em <30 s é solto pelo timer antigo | Token/geração por grab |
| F-14 | Baixa | Admin: rank de grupo inútil, ban sem confirmação, freeze sem timeout, speed/jump sem clamp | `AdminService` | `player:GetRankInGroup(0) >= 200`; `pcall(BanAsync) ... target:Kick`; `root.Anchored = true`; `hum.WalkSpeed = spd` | Grupo real, kick só se ban confirmar, timeout de freeze, clamp de speed/jump |
| F-15 | Baixa | Lista de ban temporário ineficaz | `ACS_Server` | `table.insert(_G.TempBannedPlayers, SKP_0)` (Player) vs `if v == player.Name` (string) | Usar UserIds e API de ban nativa |
| F-16 | Baixa | Vazamento de referências de Player em tabelas de segurança | `ACS_Server.damageBuckets`/`LogDamage`, `SegurarService` | `damageBuckets[player]` sem limpeza em `PlayerRemoving` | Limpar em `PlayerRemoving` |
| F-17 | Baixa | Honeypots e remotes órfãos ainda ativos | `ACS_Server` (`Refil`, `Breach`), `ReplicatedStorage.Eventos` | `SendWebhook` dá kick no `Refil`; `AbreUIs`, `Check`, `JoalheriaAlarme`, `Heist_BreakGlass` sem handler | Remover honeypot que pune legítimo (Breach) e remotes mortos |
| F-18 | Baixa | Catálogo de códigos replicado ao cliente | `ReplicatedStorage.CodigosModule` | módulo em `ReplicatedStorage` - todo cliente lê `BEMVINDO`/`MILITAR100` | Mover para `ServerStorage` (agora que DEVTEST saiu o impacto é baixo) |
| F-19 | Baixa | Marca do código antes da recompensa com gap transacional | `ServerScriptService.CodigosService` | `marcarCodigo(uid, codigo)` antes de `CodigosModule.money(...)`; saldo persistido depois pela `Economia` (autosave 15 s) | Recompensar e persistir na mesma transação (ou desmarcar em crash via rechecagem) |
| F-20 | Baixa | `LS` imprime a resposta da API no Output | `ServerScriptService.LS` | `print(response)` (a senha já é redigida por `redact()`) | Remover `print(response)` |

## Correções de rodadas anteriores verificadas intactas

- **S-01/S-03 (`ACS_Server`)**: validação de vítima, LOS, alcance, dados do servidor, teto de dano, bucket, porta real/distância/chave do servidor, Mode 4 negado.
- **S-04 (`SegurarService`)**: Tool equipada, alvo válido, distância, rank (hierarquia adicionada depois), cooldown, soltura automática, webhook limitado.
- **S-05 (`HeistJoalheriaV2`/`HeistClientSystem`)**: servidor gera a palavra, guarda tempo/tentativas e decide; cliente envia a tentativa; `Heist_HUD("Hacked")` fecha a janela.
- **S-10 (`PrisaoServer`)**: alvo tipado, sem auto-alvo, personagem de jogador nunca pelo ramo Model, distância e LOS na solicitação e revalidação na confirmação.
- **CDA**: log-only com rate limit; nenhuma referência inválida a `.Banned` restou.

## Validação dos scripts alterados por outros agentes (minha área)

| Script | Mudança observada | Avaliação de segurança |
|---|---|---|
| `LS` | `redact()` adicionado; prints de URL removidos | Melhorou (senha fora do Output), mas a senha continua hardcoded e o tráfego continua HTTP (F-01) |
| `LoadingUI` | Menu aguarda Patente/`Ready` com deadlines e dispara `LoadingFinished` uma vez | Sem novo risco; `LoadingFinished` continua sem rate limit no servidor (F-07) |
| `Economia` | `UpdateAsync`, session lock, autosave, retries, `BindToClose` de 25 s | Sólido; escritor único de `PlayerData` confirmado; risco de kick pós-crash (F-11) |
| `CodigosService` | `UpdateAsync`, marca antes de recompensar, sem escrita direta em `PlayerData` | Sólido; gap transacional (F-19) |
| `MoneyService` | NaN/∞ rejeitados em `SendPix` e `Pix`; saldo rechecado; atributo `2xMoney` corrigido | Corrigido |
| `MainMenuService` | Exige `LoadingFinished` e só carrega personagem uma vez por sessão | Fecha o vetor de fuga/respawn da prisão por `MainMenuEvent` (M-04) |
| `PrisaoServer`/`SegurarService` | Revalidação na confirmação; hierarquia de patente; restauração de WalkSpeed | Melhorias; F-02/F-04/F-13 permanecem |

## Regressões introduzidas pelas correções

Nenhuma encontrada na minha área. Os patches compilam e não abriram novos caminhos de cliente: não há novo remote, não há novo uso de dado do cliente como verdade e nenhuma propriedade inexistente restou.

## Adendo - redução de exposição de segredos (autorizado)

- **`ReplicatedStorage.PrivateServer.Config`:** `TrainingWebhookUrl` removido do módulo replicado (ficou um comentário no lugar). Nenhum campo não-secreto foi alterado. Verifiquei por `script_grep` que nenhum script de cliente lia o módulo: o único consumidor do campo era o `PrivateServerService` (servidor).
- **Novo `ServerScriptService.ServerSecrets` (ModuleScript, server-only):** guarda `TrainingWebhookUrl` e `RadioWebhookUrl`.
- **`PrivateServerService`:** passou a `require` o `ServerSecrets`; `sendTrainingWebhook` e `queueWebhookDeletion` usam `ServerSecrets.TrainingWebhookUrl` (o restante de `Config` continua igual).
- **`Gamepasses.radioconfig`:** o webhook literal virou `require(game:GetService("ServerScriptService"):WaitForChild("ServerSecrets")).RadioWebhookUrl`. Observação: esse script já era server-only (`ServerScriptService`), então aqui não havia exposição ao cliente; a mudança só centraliza o segredo.
- **Verificação:** `loadstring` OK em `ServerSecrets`, `PrivateServer.Config`, `PrivateServerService` e `radioconfig`; `script_grep` de `discord.com/api/webhooks` não retorna mais nada em `ReplicatedStorage` (só em scripts de servidor).
- **Rotação obrigatória:** os tokens já foram expostos (um deles ficava em módulo replicado a todos os clientes). Não rotacionei - ação do dono do jogo. Rotacione os 5 webhooks.
- **Senha da API de patente:** mantida como está por decisão do dono (`LS`, linha 8, com `API_BASE` em HTTP). Registrada como risco aceito.

## Adendo 2 - consolidação em um único webhook (autorizado)

- **Pontos consolidados:** `ACS_Server` (via módulo `Webhook`), `services.KillLogService`, `services.SegurarService`, `PrivateServerService` e `Gamepasses.radioconfig` - todos passaram a usar `require(ServerScriptService.ServerSecrets).WebhookUrl`.
- **Valor mantido:** o webhook que já era usado por `SegurarService` e `KillLogService` (o de maior número de consumidores). Os outros quatro valores foram removidos dos scripts.
- **`ServerScriptService.ServerSecrets`** agora expõe só `WebhookUrl` (server-only): `TrainingWebhookUrl` e `RadioWebhookUrl` deixaram de existir.
- **Verificação:** `loadstring` OK em 6/6 scripts (`ServerSecrets`, `ACS_Server`, `KillLogService`, `SegurarService`, `PrivateServerService`, `radioconfig`); `script_grep` de `discord.com/api/webhooks` retorna **uma única** ocorrência, em `ServerScriptService.ServerSecrets`; zero em `ReplicatedStorage`; nenhum print do token (o módulo `Webhook` também não imprime a URL).
- **Snapshots (redigidos):** `ServerScriptService/ServerSecrets.lua`, `ACS_Server.lua`, `services/SegurarService.lua`, `services/KillLogService.lua`, `PrivateServerService.lua`, `Gamepasses/radioconfig.lua` e `ReplicatedStorage/PrivateServer/Config.lua`.
- **Rotação:** o webhook restante já foi exposto publicamente (ficou em módulo replicado) e **deve ser rotacionado pelo dono**. Não rotacionei.
- **Senha da API de patente:** mantida por decisão do dono (`LS`, linha 8, `API_BASE` em HTTP).

## Fechamento final dos 20 findings

Revalidado no estado atual do jogo (esta tabela substitui a lista anterior). Nenhum item ficou sem classificação.

| ID | Classificação | Evidência do estado atual | Encaminhamento |
|----|---------------|---------------------------|----------------|
| F-01 | **AÇÃO DO DONO** | `discord.com/api/webhooks` = 1 ocorrência, em `ServerScriptService.ServerSecrets` (server-only); `LS` ainda com `API_PASSWORD = "<segredo>"` e `API_BASE = "http://..."` | Dono: rotacionar o webhook único; decidir sobre HTTPS/rotação da senha da API |
| F-02 | **CORRIGIDO** | `MainMenuService` exige `LoadingFinished` e `playerPlayed`; `ViagemRapidaServer`: `if player:GetAttribute("Preso") then return end`; `PrisaoServer`: `preso:SetAttribute("Preso", true)` + re-cela em `CharacterAdded`; `SegurarService`: `if targetPlayer and targetPlayer:GetAttribute("Preso") then return end` | - |
| F-03 | **CORRIGIDO** | `ACS_Server`: `cadence = (60 / serverData.ShootRate) * 0.85` com `LastShot`, além de LOS, alcance, dados do servidor, teto de dano e bucket | Munição continua no cliente, mas não permite DPS acima da cadência |
| F-04 | **CORRIGIDO** | `PrisaoServer.isOficial`: `return OFICIAIS[pat.Value] == true` (lista positiva) | - |
| F-05 | **CORRIGIDO** | `allowRelay(Player, "Whizz"/"Suppression", 20, 40)` + `bindRemote("acs.whizz"/"acs.suppression", ...)`; schemas em `ACRemoteRegistry` |
| F-06 | **CORRIGIDO** | `isNearKali(player)` em `r_BuyJammer`/`r_BuyFAL`/`r_SellJewels`; débito e entrega atômicos com estorno |
| F-07 | **RISCO ACEITO** | `loadingFinished.OnServerEvent` ainda sem rate limit em `PatenteService`/`GamepassesService` | Entrega é idempotente (checa posse) e `UserOwnsGamePassAsync` é limitado pelo Roblox; rate limit seria melhoria |
| F-08 | **CORRIGIDO** | `Config.RestrictedTeams` agora com `"[GD] Graduados"`; `PrivateServerService` valida os times e bloqueia criação se inválido (fail-closed) |
| F-09 | **AÇÃO DO DONO** | `Workspace.ACS_WorkSpace.Doors` continua inexistente; 0 modelos com `Door`+`Locked`; `getNearest()` retorna `nil` | Dono: restaurar a pasta/portas ou remover o sistema de portas da HUD |
| F-10 | **CORRIGIDO** | `ServerScriptService.AntiCheat` (ACBootstrap, ACRemoteGuard, ACMovement, ACDecisionEngine, ACRateLimiter, ...) | O `AntiCheatClient` legado segue inerte e pode ser removido |
| F-11 | **RISCO ACEITO** | `Economia`: session lock via `UpdateAsync`; se outra sessão segura o lock, o jogador é expulso após os retries | Escolha conservadora: evita dois escritores; timeout de lock é 300 s |
| F-12 | **RISCO ACEITO** | `HACK_WORDS` com 6 palavras e `HACK_MAX_ATTEMPTS = 3`; servidor decide | O anagrama é exibido e o minigame é simples; expandir a lista se quiser |
| F-13 | **CORRIGIDO** (nesta rodada) | `grabGeneration[player]` no `task.delay`: solta só se a geração do grab ainda for a mesma | `loadstring` OK |
| F-14 | **RISCO ACEITO** | `AdminService`/`AdminBarClient`: `GetRankInGroup(0)`, ban expulsa mesmo se `BanAsync` falhar, freeze sem timeout, speed/jump sem clamp | Superfície restrita a `ADMIN_IDS` (sem escalada de cliente); itens são manutenção |
| F-15 | **CORRIGIDO** | `ACS_Server`: `if v == player or v == player.Name or v == player.UserId then` | `_G` continua por legado |
| F-16 | **CORRIGIDO** | `PlayerRemoving` limpa `LogDamage`, `damageBuckets`, `relayBuckets`, `LastShot`, `CD_WEBHOOK` |
| F-17 | **CORRIGIDO** | `Evt.Breach.OnServerInvoke` agora só retorna `nil` (sem webhook/kick); honeypot do `Refil` só é disparável por cliente (nunca legítimo) | Remotes órfãos (`AbreUIs`, `Check`, `JoalheriaAlarme`, `Heist_BreakGlass`) seguem sem handler = superfície morta |
| F-18 | **RISCO ACEITO** | `ReplicatedStorage.CodigosModule` continua replicado | Sem segredos operacionais nem códigos de teste; são códigos promocionais de uso único por conta |
| F-19 | **RISCO ACEITO** | `marcarCodigo` idempotente: `if old[codigo] then return nil end` | Gap de crash entre marcar e premiar é o preço de evitar duplicação |
| F-20 | **CORRIGIDO** | `LS`: `print(response)` removido; erros passam por `redact()` | - |

**Contagem final: 12 corrigidos / 6 risco aceito / 2 ação do dono / 0 abertos sem classificação.**

## Perguntas em aberto

1. O segredo da API e os webhooks serão rotacionados na etapa coordenada? Até lá F-01 continua.
2. As portas do mapa devem existir em `ACS_WorkSpace.Doors`? Sem isso, toda a interação de porta (F-09) está morta.
3. Qual o alcance máximo legítimo de tiro no mapa? Hoje `MAX_GUN_RANGE = 1500`.
4. Quem deve poder prender? `isOficial` hoje aceita qualquer patente fora da lista negra.

## Links

[[Home]] · [[Equipe de Revisão]] · [[Vulnerabilidades Potenciais]] · [[Validações]] · [[Autoridade do Servidor]] · [[RemoteEvents]] · [[Administração]] · [[07 - Segurança - Carla Bastos]]
