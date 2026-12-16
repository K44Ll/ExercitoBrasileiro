---
tags: [comunicação, remotes, rede]
status: analisado
---

# RemoteFunctions

## Identificação
- **Objetivo:** inventariar todos os `RemoteFunction` do jogo, seus contratos e validações.
- **Localização (instâncias):** `ReplicatedStorage.Eventos.Check`, `ReplicatedStorage.ACS_Engine.Events.AcessId`, `.Damage`, `.Breach`. Total confirmado no DataModel Edit: **4**.
- **Criadas em runtime:** `ReplicatedStorage.RecrutamentoChatGate` (`RecrutamentoChatService`), `ReplicatedStorage.PrivateServer.Events.CreateServer` e `JoinServer` (`PrivateServerService`), e as funções de serviço do Knit, ex. `ReplicatedStorage.Packages.Knit.Services.MoneyService.RF.SendPix` (`MoneyService` via `KnitServer`).
- **Arquivos/scripts envolvidos:** `ServerScriptService.ACS_Server`, `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework`, `ReplicatedStorage.ACS_Engine.HUD.StatusUI.Main`, `ServerScriptService.RecrutamentoChatService`, `ServerScriptService.PrivateServerService`, `ServerScriptService.services.MoneyService`, `StarterPlayer.StarterPlayerScripts.PixClientSystem`, `StarterPlayer.StarterPlayerScripts.PrivateServerClient`, `ReplicatedStorage.Gd.Recrutamento.LocalScript`.

## Funcionamento

### 1. `ReplicatedStorage.Eventos.Check`
- **Quem dispara:** ninguém. Nenhuma referência ao nome em nenhum script (varredura completa do `Source`).
- **Quem escuta:** ninguém. Não há `OnServerInvoke` atribuído.
- **Argumentos:** desconhecidos. **Efeitos:** nenhum.
- **Estado:** órfão/legado (**inferido**). Um cliente que invocar essa função não recebe resposta útil.

### 2. `ReplicatedStorage.ACS_Engine.Events.AcessId`
- **Quem dispara:** cliente `ACS_Framework` (`local SKP_01 = Evt.AcessId:InvokeServer(plr.UserId)`).
- **Quem escuta:** servidor `ACS_Server` (`Evt.AcessId.OnServerInvoke = AccessID`).
- **Argumentos:** `SKP_1` = UserId enviado pelo cliente.
- **Validações:**
  - `if SKP_0.UserId ~= SKP_1 then SKP_0:kick("Exploit Protocol") ... end` (compara com o UserId real do jogador).
- **Retorno:** `ACS_0`, um GUID gerado no servidor (`HttpService:GenerateGUID(true)`), igual para todos os jogadores daquele servidor.
- **Efeitos:** nenhum no jogo; serve de "handshake" para os demais remotes do ACS.
- **Problema central:** o próprio cliente que chama recebe o GUID. O "código" esperado por `Damage`, `Grenade` etc. é `ACS_0 .. "-" .. UserId`; ambos os componentes são conhecidos pelo cliente. Não é um segredo e não impede exploração (ver [[Vulnerabilidades Potenciais]]).

### 3. `ReplicatedStorage.ACS_Engine.Events.Damage`
- **Quem dispara:** cliente `ACS_Framework` (na detecção de acerto):
  - `Evt.Damage:InvokeServer(WeaponTool, VitimaHuman, TotalDistTraveled, 1, WeaponData, ModTable, nil, nil, SKP_02)` (cabeça)
  - idem com `2` (torso) e `3` (membros)
  - auto-dano: `Evt.Damage:InvokeServer(nil, nil, nil, nil, nil, nil, true, damage, SKP_02)`
- **Quem escuta:** servidor `ACS_Server` (`Evt.Damage.OnServerInvoke = Damage`).
- **Argumentos:** `SKP_1` arma (Tool), `SKP_2` Humanoid da vítima, `SKP_3` distância percorrida pela bala, `SKP_4` membro atingido (1/2/3), `SKP_5` tabela de configuração da arma, `SKP_6` tabela de modificadores, `SKP_7` flag de auto-dano, `SKP_8` dano de auto-dano, `SKP_9` código de acesso.
- **Validações existentes:**
  - jogador e personagem existem e estão vivos (`SKP_0.Character`, Humanoid > 0);
  - `SKP_9 == ACS_0 .. "-" .. SKP_0.UserId`;
  - se `SKP_1` existe, o nome da arma deve existir no personagem do atacante;
  - `secureSettings`: a arma deve ter `ACS_Settings` e a tabela enviada deve coincidir em `gunName`, `Type`, `ShootRate`, `Bullets`, `LimbDamage`, `TorsoDamage`, `HeadDamage`;
  - heurística `LogDamage` (conta invocações e tenta kickar após 4).
- **O que NÃO é validado:**
  - se a vítima é realmente alcançável/visível/atingida (não há raycast no servidor);
  - se a distância enviada é real;
  - `ModTable` (`DamageMod`, `minDamageMod`) é totalmente do cliente e multiplica o dano;
  - o membro atingido (`SKP_4`) é escolhido pelo cliente;
  - a vítima pode ser qualquer Humanoid do servidor.
- **Retorno:** `nil`.
- **Efeitos:** aplica dano via `Humanoid:TakeDamage`, com `creator` para kill feed, e multiplicadores de proteção lidos de `ACS_Client.Protecao` (valores server-side).
- **Snippet:**
  ```lua
  local skp_2 = SKP_5.MinDamage * SKP_6.minDamageMod
  ...
  local skp_3 = math.random(SKP_5.HeadDamage[1], SKP_5.HeadDamage[2])
  skp_1 = math.max(skp_2 ,(skp_3 * SKP_6.DamageMod) - (SKP_2/25) * SKP_5.DamageFallOf)
  ```
  `SKP_6.DamageMod` vem do cliente.

### 4. `ReplicatedStorage.ACS_Engine.Events.Breach`
- **Quem dispara:** cliente `StatusUI.Main` (`Evt.Breach:InvokeServer(2, nearestDoor, Pos, Norm, Hit)`).
- **Quem escuta:** servidor `ACS_Server` (`Evt.Breach.OnServerInvoke = function(Player, ...)`).
- **Validações:** nenhuma.
- **Efeitos:** registra um webhook com os argumentos e **dá kick no jogador** (`SendWebhook` chama `Player:Kick`). É uma armadilha anti-exploit; o botão "Breach" da HUD legítima também a dispara.
- **Retorno:** `nil`.

### 5. `ReplicatedStorage.RecrutamentoChatGate` (criada em runtime)
- **Quem dispara:** cliente Tool `Recrutamento` (`chatGate:InvokeServer(lineIndex)`).
- **Quem escuta:** servidor `RecrutamentoChatService`.
- **Validações:** `lineIndex` é número inteiro, 1–70; jogador precisa ter a Tool `Recrutamento` no Backpack ou personagem; rate limit 30 s (`TextSafety.CheckRateLimit`).
- **Retorno:** `true`/`false`.

### 6. `ReplicatedStorage.PrivateServer.Events.CreateServer` / `JoinServer` (criadas em runtime)
- **Quem dispara:** cliente `PrivateServerClient` (`CreateServerFunc:InvokeServer(trainingInfo)`, `JoinServerFunc:InvokeServer(code)`).
- **Quem escuta:** servidor `PrivateServerService`.
- **CreateServer:** cooldown 30 s; restrição de time (`Config.RestrictedTeams`); `trainingInfo` deve ser tabela com `type` string existente em `Config.TrainingTypes`; reserva servidor (`ReserveServer`), gera `shortCode` de 8 caracteres, salva `shortCode → accessCode` no MemoryStore com validade de 48 h e teleporta. **Retorno:** `{ success, error, code?, studio?, trainingType? }`.
- **JoinServer:** `rawCode` deve ser string, normalizada (upper, sem espaços), ≤20; cooldown 30 s; resolve no MemoryStore e teleporta. **Retorno:** `{ success, error?, studio? }`.
- **Observação:** o `accessCode` nunca vai ao cliente; só o `shortCode`.

### 7. `ReplicatedStorage.Packages.Knit.Services.MoneyService.RF.SendPix` (criada em runtime pelo Knit)
- **Quem dispara:** cliente `PixClientSystem` via `Knit.GetService("MoneyService"):SendPix(targetName, amount)`.
- **Quem escuta:** servidor `MoneyService.Client:SendPix(player, targetName, amount)`.
- **Validações:** `type(targetName) == "string"`, `type(amount) == "number"`, nome via `ValidateIdentifier` (≤50), rate limit 30 s, `math.floor(amount)`, `amount > 0`, saldo suficiente, jogador de destino existe e não é o próprio.
- **Lacuna:** não há checagem de `NaN`/`math.huge` antes das comparações; em Luau, `amount <= 0` e `saldo < amount` são falsos para `NaN` (ver [[Validações]]).
- **Retorno:** `(true, "Pix enviado com sucesso!")` ou `(false, motivo)`.
- **Nota de disponibilidade:** não existe `Knit.Start()` no cliente em lugar nenhum do jogo; `Knit.OnStart()` do `PixClientSystem` nunca resolve, portanto o PIX não funciona para o jogador legítimo. A RemoteFunction, porém, existe no servidor e pode ser invocada diretamente por exploradores.

## Dependências
- **Módulos utilizados:** `TextSafety` (validação/rate limit), `Knit`, `CodigosModule` (indireto).
- **Dados consumidos:** UserId, tabelas de arma do cliente, código de servidor privado.
- **Dados produzidos:** dano, acesso ao ACS, teleporte, mensagem de chat de recrutamento, transferência de dinheiro.

## Implementação
- **Funções importantes:** `AccessID`, `Damage`, `CalculateDMG`, `secureSettings`, `RecrutamentoChatService.gate.OnServerInvoke`, `PrivateServerService.CreateServerFunc.OnServerInvoke`, `MoneyService.Client:SendPix`.
- **Regras de negócio:** funções de "request/response" retornam tabelas `{ success, error, code }` (PrivateServer) ou tuplas `(bool, msg)` (Knit).
- **Limitações conhecidas:** ver quadro acima; `Check` é órfã; `AcessId` não fornece segredo; `Damage` confia na vítima e nos modificadores do cliente.

## Estado
Ativo e em uso: `AcessId`, `Damage`, `CreateServer`, `JoinServer`, `RecrutamentoChatGate` (quando a Tool é usada). Inerte: `Check`. Armadilha: `Breach`. Potencialmente inacessível ao jogador comum: `SendPix`.

## Rastreabilidade
- `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework` → linha 54 `Evt.AcessId:InvokeServer(plr.UserId)`; linhas 1443/1445/1447/1654/1659/1664/2508 `Evt.Damage:InvokeServer(...)`.
- `ServerScriptService.ACS_Server` → `AccessID`, `Damage`, `CalculateDMG`, `Evt.Breach.OnServerInvoke`.
- `ServerScriptService.RecrutamentoChatService` → `gate.OnServerInvoke`.
- `ServerScriptService.PrivateServerService` → `CreateServerFunc.OnServerInvoke`, `JoinServerFunc.OnServerInvoke`.
- `ServerScriptService.services.MoneyService` → `MoneyService.Client:SendPix`.

## Links
[[RemoteEvents]] · [[Eventos Internos]] · [[Protocolos]] · [[Autoridade do Servidor]] · [[Validações]] · [[Vulnerabilidades Potenciais]] · [[Comunicação Cliente-Servidor]]
