---
tags: [revisao, rodada-1, rp-progressao]
status: concluido
---

# RP e Progressão - Sofia Ramalho

## Resumo

Revisei os 19 caminhos atribuídos (20 leituras, incluindo o módulo `Falas`) em modo somente leitura, sem playtest. O sistema de prisão está **inoperante no estado atual do lugar**: as celas vivem em `Workspace.PRISAO` e o servidor as procura em `Workspace`. Armário, Prancheta, Recrutamento, Segurar, KillLog/Billboard e progressão funcionam, mas com perda de dados possível no Armário, validações parciais em Segurar/Prisão e segredos embutidos. O snapshot existente de `SegurarService` em `game-source` é de uma revisão antiga do script (ver Inventário).

## Findings

| ID | Gravidade | Título | Local | Evidência | Impacto | Correção proposta |
|----|-----------|--------|-------|-----------|---------|-------------------|
| R-01 | Alta | Prisão nunca coloca o preso na cela (caminho errado) | `ServerScriptService.PrisaoServer` → `getPorta`, `getCelaSpawnCFrame`, `prenderJogador` | `local cela = workspace:FindFirstChild("Cela" .. celaIndex)` e `if not cf then warn("[PrisaoServer] Cela" .. celaIndex .. " não encontrada!") return end`. Consulta ao DataModel: `Workspace` não tem filhos `CelaN`; `Workspace.PRISAO` tem `Cela1..Cela8` (Model) com `Porta`. | Nenhuma prisão é aplicada. A pena salva em `PrisaoEB_v1` nunca é cumprida nem limpa, e a punição de reentrada tenta de novo a cada join. O oficial gasta o cooldown de 30 s do motivo à toa. | Buscar dentro de `Workspace.PRISAO` (ex.: `workspace.PRISAO:FindFirstChild("Cela" .. i)`) e validar no servidor antes de teleportar. |
| R-02 | Alta | Segredos embutidos: webhook do Discord e senha da API de patentes | `ServerScriptService.services.SegurarService`, `ServerScriptService.services.KillLogService`, `ServerScriptService.LS` | `local WEBHOOK_URL = "<segredo>"` nos dois primeiros; `local API_PASSWORD = "<segredo>"` no `LS`, com a API em `http://` (HTTP puro, sem TLS). | Qualquer vazamento do place expõe o webhook (spam/derrubada) e a API de patentes (forjar patente/time). O tráfego HTTP pode ser interceptado. | Rotacionar os segredos, guardá-los fora do place (config privada/Open Cloud) e migrar a API para HTTPS. Já documentado em [[Progressão]], [[Segurar]] e [[KillLog e Billboard]]; confirmado no código atual. |
| R-03 | Média | Prisão aceita `Model` arbitrário; personagem enviado como Model burla a checagem de "já preso" e prende sem UI | `PrisaoServer.SolicitarAlvo.OnServerEvent` + `prenderJogador` (ramo Model) | `if typeof(alvo) == "Instance" and alvo:IsA("Model") and not alvo:IsA("Player") then aguardandoConfirmacao[oficial.UserId] = alvo; AbrirGUI:FireClient(oficial, alvo.Name, 0); return end`. O ramo Model teleporta o HRP e inicia countdown sem `UpdateCountdown`/`LiberarPreso`; o loop de "já preso" compara `celaState[i].preso == alvo` (Player ≠ Model). | Um oficial (ou exploit no cliente de oficial) pode teleportar e imobilizar um jogador sem GUI, sem motivo filtrado e sem estado de cela coerente. | Se `Players:GetPlayerFromCharacter(alvo)` existir, tratar como Player ou rejeitar. Aceitar Model só para NPC com Humanoid vivo e PrimaryPart. Notificar o preso. |
| R-04 | Média | Prisão sem validação de distância nem de alvo vivo na confirmação | `PrisaoServer.ConfirmarPrisao.OnServerEvent` | Não há checagem de magnitude entre oficial e alvo em nenhum ponto do fluxo; o alvo vem do clique da Tool, mas a confirmação pode ocorrer segundos depois, com o alvo longe ou morto. | Oficial pode prender remotamente qualquer jogador online. Abuso de autoridade indetectável no RP. | Revalidar no `ConfirmarPrisao`: distância máxima (ex.: 15 studs), `Humanoid.Health > 0` e `alvo.Parent == Players`. |
| R-05 | Média | `escolherCela` pode devolver cela ocupada → dois presos na mesma cela e estado sobrescrito | `PrisaoServer.escolherCela` / `iniciarCountdown` | O fallback "menor contagem" devolve uma cela já ocupada quando todas estão cheias; `celaState[celaIndex].preso = preso` sobrescreve o primeiro; o thread do segundo, ao terminar, faz `celaState[celaIndex].ocupado = false; celaState[celaIndex].preso = nil; abrirPorta(celaIndex)`. | O primeiro preso pode ser liberado antes do tempo (porta abre) e o estado do segundo é apagado; dois countdowns escrevem na mesma cela. | Não prender quando todas as celas estão ocupadas (ou manter fila) e usar token por preso (só limpar a cela se `celaState[i].preso == preso`). |
| R-06 | Média | Rebaixamento não remove a Tool de prisão do `StarterGear` | `PrisaoServer.darTool` → handler de `pat:GetPropertyChangedSignal("Value")` | O código remove a Tool apenas do `Backpack` (`local bpNow = plr:FindFirstChild("Backpack") ... t:Destroy()`); `StarterGear` não é tocado. | Oficial rebaixado continua recebendo a Tool ao respawnar e pode prender mesmo sem patente. | Remover também de `StarterGear`. |
| R-07 | Média | Pena de prisão sem session-lock, sem `BindToClose` e cela presa no `PlayerRemoving` | `PrisaoServer.salvarPendencia` / `Players.PlayerRemoving` | `SetAsync` a cada 10 s sem lock; `PlayerRemoving` deixa `celaState[i].ocupado = true`; não há `game:BindToClose` no script. | Crash do servidor perde até 10 s de pena; rejoin rápido pode sobrescrever a pena com valor antigo; a cela fica ocupada até o thread terminar. | `UpdateAsync` com lock por UserId, `BindToClose` salvando as penas restantes e liberar a cela no `PlayerRemoving`. |
| R-08 | Média | `isOficial` por lista de exclusão: patente desconhecida ganha a Tool de prisão | `PrisaoServer.isOficial` / `NAO_OFICIAIS` | `return not NAO_OFICIAIS[pat.Value]`. | `[Al] Aluno`, `[Dev]`, grafias com `º`/`°` ou patentes novas passam como oficiais e recebem a Tool. | Usar lista de inclusão das patentes de oficial (ou derivar de `Player.Team`). |
| R-09 | Média | Armário: falha de leitura do DataStore apaga a lista de auto-equip no `PlayerRemoving` | `ArmarioService.readSaved` / `Players.PlayerRemoving` | Em falha de `GetAsync`: `sessionData[player.UserId] = {}`. Depois: `local data = sessionData[player.UserId]; if data then pcall(function() autoEquipStore:SetAsync(tostring(player.UserId), data) end) end`. | Perda da lista de auto-equip do jogador se o DataStore falhar (throttle/queda) naquela sessão. | Marcar a sessão como "não carregada" e não salvar; usar `UpdateAsync` e tentar de novo. |
| R-10 | Média | Armário: tipo do acessório por substring ("CAPA" vira Head) e limite de 9 conta acessórios padrão/Radio | `ArmarioService.accessoryKind` / `countEquippedAccessories` | `string.find(lowerName, "cap")`, `"bone"`; `countEquippedAccessories` conta todo `Accessory` do personagem. | Equipar capa destrói capacete/boina e vice-versa; o limite de 9 esgota com acessórios do avatar e o `Radio`. | Tabela explícita de tipo por item (ou atributo no acessório) e contar só os itens gerenciados pelo sistema. Já documentado em [[Armário]]. |
| R-11 | Média | Armário: bônus de vida com base fixa 100 sobrescreve `MaxHealth` de outros sistemas | `ArmarioService.applyBuffs` | `local newMaxHealth = 100 * multiplier; humanoid.MaxHealth = newMaxHealth`. | Buffs de farda/gamepass/ACS são apagados ao equipar ou remover um acessório. | Aplicar como multiplicador sobre a base atual ou registrar o bônus em atributo separado. Já documentado em [[Armário]]. |
| R-12 | Média | Recrutamento: gate do servidor valida só o índice, não o conteúdo | `RecrutamentoChatService.OnServerInvoke` + `ReplicatedStorage.Gd.Recrutamento.LocalScript.sendChatMessage` | O servidor checa `lineIndex` (1..70), posse da Tool e rate-limit; o texto enviado é o local: `channel:SendAsync(msg)`. | Qualquer cliente pode mandar qualquer texto ao chat (o filtro do Roblox ainda se aplica); a posse da Tool não protege conteúdo. | O servidor deveria resolver `Falas[lineIndex]` e enviar a mensagem, ou validar o texto contra a fala esperada. Já documentado em [[Recrutamento]]. |
| R-13 | Média | Segurar: qualquer não-civil com a Tool algema qualquer alvo (inclusive oficiais), sem hierarquia nem cooldown por alvo | `SegurarService.SegurarEvent.OnServerEvent` → `isAllowedToGrab` | `isAllowedToGrab` só rejeita `[C] Civil`/`[C]`; não olha a patente do alvo. `MAX_HOLD_SECONDS = 30`, mas nada impede re-algemar logo em seguida. | Soldado pode imobilizar general; a vítima fica 30 s sem colisão e pode ser arrastada para fora da base. | Comparar hierarquia (patente do alvo), exigir alvo rendido/preso ou permissão, e cooldown por par. |
| R-14 | Média | Segurar: liberação restaura `WalkSpeed = 16` e `JumpPower = 50` fixos | `SegurarService.release` | `hum.WalkSpeed = 16; hum.JumpPower = 50; hum.PlatformStand = false`. | O alvo perde velocidade/jump de farda, buff ou item. | Salvar os valores originais em atributos (como já faz com `Massless`/`CanCollide`) e restaurar. |
| R-15 | Baixa | Prompt do Armário indexa a GUI sem `WaitForChild` | `Workspace.Build-EB.Armario-armario.Lockers.Locker.PROMPT.ProximityPrompt.LocalScript` (24 cópias) | `local armarioGUI = player.PlayerGui["Armario-Armario"]` e, no `Triggered`, `armarioGUI.Enabled = true`. | Se o `PlayerGui` ainda não replicou a ScreenGui, o prompt dá erro e o armário não abre na primeira interação. | `player.PlayerGui:WaitForChild("Armario-Armario")`. |
| R-16 | Baixa | Recrutamento: cooldown local inicia antes da aprovação; `MAX_LINE_INDEX` (70) maior que o número de falas (68) | `ReplicatedStorage.Gd.Recrutamento.LocalScript` (btnSend) / `RecrutamentoChatService` | `lastSent = now` antes de `sendChatMessage(i, fala)`; `MAX_LINE_INDEX = 70` com 68 entradas em `Falas`. | Instrutor vê "OK!" e fica 30 s bloqueado mesmo quando o servidor negou; índices 69–70 não têm botão mas são aceitos no gate. | Marcar o cooldown só se o gate aprovar e derivar o limite de `#Falas`. |
| R-17 | Baixa | Billboard: jogador fica sem tag se o `VIP` demorar mais de 30 s; `Dispositivo` conectado sem uso | `ServerScriptService.Billboard` | `vip = player:WaitForChild("VIP", 30)` e `if not vip then warn(...) return end`; `dispositivo:GetPropertyChangedSignal("Value"):Connect(atualizar)`, mas `atualizar` não lê o valor. | Sem tag pelo resto da sessão; conexão e espera inúteis. | Após o timeout, seguir sem VIP (sem dourado) e remover a conexão do `Dispositivo`. Já documentado em [[KillLog e Billboard]]. |
| R-18 | Baixa | Prancheta: nota digitada com vírgula decimal vira 0 | `StarterGui.Prancheta.PranchetaManager` → `scoreBox.FocusLost` | `local val = tonumber(scoreBox.Text); playerScores[name] = val or 0`. | Instrutor digita "5,5" (teclado pt-BR) e o candidato é avaliado como 0. | Normalizar vírgula para ponto antes de `tonumber`. |
| R-19 | Baixa | GUI do preso não atualiza motivo/oficial numa segunda pena e não é limpa na morte | `StarterPlayer.StarterPlayerScripts.PrisaoClient` → `UpdateCountdown.OnClientEvent` | `if not presoGui then criarGUIPreso(tempoRestante, motivo, nomeOficial) end`; depois só `countdownLabel.Text` muda. Não há tratamento de `Humanoid.Died`/`CharacterRemoving`. | Indicador desatualizado e sobrevivendo à morte/respawn. | Atualizar motivo/oficial sempre e destruir a GUI em `Died`/`CharacterRemoving`. |
| R-20 | Info | Código morto na área | `PrisaoServer` (`local pendencias = {}`), `PrisaoClient` (`local countdownThread = nil`) | As duas variáveis são declaradas e nunca lidas. | Ruído de leitura; nada funcional. | Remover. |

## Inventário revisado

- **Scripts lidos:** 20 leituras (19 caminhos atribuídos + o módulo filho `Falas`):
  - `ServerScriptService.ArmarioService`
  - `StarterGui.Armario-Armario.bg.UI.LocalScript` (camada de fluxo)
  - `Workspace.Build-EB.Armario-armario.Part.Script` (representante de 24 cópias)
  - `Workspace.Build-EB.Armario-armario.Lockers.Locker.PROMPT.ProximityPrompt.LocalScript` (representante de 24 cópias)
  - `ServerScriptService.RecrutamentoChatService`
  - `ReplicatedStorage.Gd.Recrutamento.LocalScript`
  - `ReplicatedStorage.Gd.Recrutamento.LocalScript.Falas`
  - `StarterGui.Prancheta.PranchetaManager`
  - `ReplicatedStorage.Gd.Prancheta.Prancheta`
  - `ServerScriptService.PrisaoServer`
  - `StarterPlayer.StarterPlayerScripts.PrisaoClient`
  - `ServerStorage.Prisão.ToolClient`
  - `ReplicatedStorage.Gd.Segurar.Segurar`
  - `ServerScriptService.services.SegurarService`
  - `ServerScriptService.services.KillLogService`
  - `StarterGui.KillFeedGUI.KillFeedClient`
  - `ServerScriptService.Billboard`
  - `StarterPack.Continência.continencia`
  - `StarterPack.Descansar.descansar`
  - `ServerScriptService.LS`
- **Instâncias inspecionadas:** árvore de `Workspace.Build-EB.Armario-armario`; contagem e fontes distintas dos 24 `Part.Script` e 24 `PROMPT.LocalScript` (1 fonte distinta em cada); `Workspace`/`Workspace.PRISAO` (Cela1..8 com Porta); `ReplicatedStorage.Eventos` (22 remotes, `TriggerAutoEquip` ausente no Edit); `ReplicatedStorage.Character` (`Accessories`, `Fardas`, `AcessoriesPE/BAC/FE/CIE`, `Radio`); `Teams` (8 times e cores); `ReplicatedStorage.Character.Fardas` (8 pastas, incluindo `[T] Treino`); `StarterGui.Prancheta.ResetOnSpawn = true`; `ServerStorage.Prisão` (`RequiresHandle = false`, `CanBeDropped = false`); `StarterPack.Continência` (`RequiresHandle = true` no Edit); `ReplicatedStorage.Gd.Segurar/Prancheta/Recrutamento` (propriedades de Tool); `game.CreatorType = User`, `game.CreatorId = 416122579`.
- **Documentos do vault revisados:** [[Armário]] · [[Prancheta]] · [[Recrutamento]] · [[Prisão]] · [[Segurar]] · [[KillLog e Billboard]] · [[Progressão]] · [[Regras]] · [[Estados]].
- **Snapshot gravado em:** `game-source/`
  - **Novos nesta rodada:**
    - `game-source/ReplicatedStorage/Gd/Recrutamento/LocalScript.lua`
    - `game-source/ReplicatedStorage/Gd/Prancheta/Prancheta.lua`
    - `game-source/StarterPlayer/StarterPlayerScripts/PrisaoClient.lua`
    - `game-source/ServerScriptService/services/KillLogService.lua` (webhook redigido como `<segredo>`)
    - `game-source/ServerScriptService/Billboard.lua`
    - `game-source/StarterPack/Continência/continencia.lua`
    - `game-source/StarterPack/Descansar/descansar.lua`
  - **Já existiam e estão idênticos em conteúdo (não regravados):** `ServerScriptService/ArmarioService.lua`, `StarterGui/Armario-Armario/bg/UI/LocalScript.lua`, `Workspace/Build-EB/Armario-armario/Part.lua`, `Workspace/Build-EB/Armario-armario/Lockers/Locker/PROMPT/ProximityPrompt/LocalScript.lua`, `ServerScriptService/RecrutamentoChatService.lua`, `ReplicatedStorage/Gd/Recrutamento/LocalScript/Falas.lua`, `StarterGui/Prancheta/PranchetaManager.lua`, `ServerScriptService/PrisaoServer.lua`, `ServerStorage/Prisão/ToolClient.lua`, `ReplicatedStorage/Gd/Segurar/Segurar.lua`, `StarterGui/KillFeedGUI/KillFeedClient.lua`, `ServerScriptService/LS.lua` (este com a senha já redigida como `<segredo>`).
  - **Divergente (NÃO sobrescrito):** `game-source/ServerScriptService/services/SegurarService.lua` já existia com uma revisão antiga (179 linhas, 5273 bytes) e difere do Studio atual (6782 bytes), que tem o bloco `[SEGURANCA]` (`MAX_GRAB_DISTANCE = 12`, `MAX_HOLD_SECONDS = 30`, `isAllowedToGrab`, exigência da Tool equipada, rate-limit do webhook). O arquivo existente foi mantido; a versão atual do Studio não está gravada.
  - **Representante único para duplicados:** `Workspace/Build-EB/Armario-armario/Part.lua` (24 cópias: 8 em Build-EB, 4 em Base-PE, 4 em Base-CIE, 4 em Base-BAC, 4 em Base-FE) e `Workspace/Build-EB/Armario-armario/Lockers/Locker/PROMPT/ProximityPrompt/LocalScript.lua` (mesma distribuição). O `script_read` falhou para o caminho do prompt por causa dos `Locker` homônimos; li o conteúdo por consulta Luau pura.
  - Nenhuma edição no jogo, nenhum playtest.

## Erros na documentação existente

- **[[Segurar]] está desatualizado em relação ao código atual do Studio.** O documento afirma "sem checagem de patente, distância, cooldown ou vida do alvo". O código atual tem: exigência da Tool `Segurar` equipada, `MAX_GRAB_DISTANCE = 12`, `MAX_HOLD_SECONDS = 30`, `isAllowedToGrab` (bloqueia `[C] Civil`) e `targetHum.Health <= 0`. Continua correto que **não** há checagem hierárquica do alvo nem cooldown por par (R-13). O mesmo documento diz "Um exploit pode enviar Model arbitrário ... desde que tenha HumanoidRootPart": o servidor exige `Humanoid` e `HumanoidRootPart` e rejeita Model que seja personagem de jogador (`Players:GetPlayerFromCharacter`). Correção: reescrever os dois itens.
- **[[Estados]]**: o diagrama mostra a transição `Pendente → Preso: reentra (pena de 5 min)`. No lugar atual ela não acontece (R-01) e a pendência salva não é limpa quando a prisão não inicia. Adicionar nota cruzada com [[Prisão]]/[[Regras]].
- **[[Prisão]]**: "não pode já estar preso" é mais frágil do que o texto sugere: a checagem compara `celaState[i].preso == alvo` e não detecta o personagem enviado como `Model` (R-03).
- **Verificado sem erros:** [[Armário]] (24 cópias confirmadas, `Radio` no nível raiz, `TriggerAutoEquip` criado em runtime), [[Prancheta]] (`ResetOnSpawn = true`, 784 linhas), [[Recrutamento]] (`Falas`: 68 entradas = 12 cabeçalhos + 56 falas), [[KillLog e Billboard]] (o `Dispositivo` realmente só é conectado e nunca usado), [[Progressão]] (`CreatorType`/`CreatorId`, 8 times e cores, `[T] Treino` órfã, `[Gd] Graduados` em `RestrictedTeams`), [[Regras]] (defeito da prisão confirmado).

## Perguntas em aberto

1. Qual revisão do `SegurarService` vale: a do Studio (com as validações) ou a antiga, que está no snapshot e em [[Segurar]]?
2. As celas devem continuar em `Workspace.PRISAO` (corrigir o script) ou voltar para `Workspace.CelaN` (corrigir o mapa)? Recomendo corrigir o script.
3. O webhook do Discord e a senha da API de patentes já foram rotacionados? (Não registrei os valores.)
4. A API de patentes vai migrar para HTTPS?
5. Mensagens longas do `SendAsync` (algumas falas passam de 200 caracteres) são aceitas? Não achei limite documentado para o texto da mensagem; precisa de playtest.
6. As Tools de animação (`Continência`, `Descansar`) equipam antes de `RequiresHandle = false` valer? Sem playtest não dá para confirmar.
7. Jogador cujo `VIP` demora mais de 30 s deve receber a tag sem o dourado? Hoje ele fica sem tag nenhuma.

## Links

[[Home]] · [[Equipe de Revisão]] · [[Armário]] · [[Prancheta]] · [[Recrutamento]] · [[Prisão]] · [[Segurar]] · [[KillLog e Billboard]] · [[Progressão]] · [[Regras]] · [[Estados]]
