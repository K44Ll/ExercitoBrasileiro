---
tags: [auditoria, bugs, problemas]
status: analisado
---

# Bugs Identificados

Passada de consistência do Agente 9: cada documento do vault foi cruzado com o código do DataModel no Roblox Studio (somente leitura: `script_read`, `script_grep` e `execute_luau` puro). Esta nota reúne defeitos concretos - erro em runtime, comportamento errado ou risco de perda de dados. Funcionalidade ausente fica em [[Sistemas Incompletos]]; duplicação, código morto e documentação desatualizada ficam em [[Dívidas Técnicas]].

## Convenções

- **[C]** confirmado nesta auditoria lendo o código/DataModel.
- **[D]** reportado por outro documento do vault e não reverificado em detalhe nesta passada.
- **[I]** inferido a partir do código, sem playtest (não houve playtest nesta missão).
- **Gravidade:** *Crítica* (sistema não inicia ou falha para todos) · *Alta* (função principal quebrada, exploração relevante ou risco de dados) · *Média* (defeito condicional/parcial) · *Baixa* (cosmético, manutenção).

## Resumo

| ID | Gravidade | Defeito | Evidência principal | Documentos divergentes |
|---|---|---|---|---|
| B-01 | Crítica | Assalto à Joalheria não inicia (servidor e cliente) | `HeistJoalheriaV2` l. 8; `HeistClientSystem` l. 274 | [[Visão Geral]], [[Catálogo de Arquivos]] |
| B-02 | Crítica | PIX/Banco inacessível | `BankSystemServer` l. 22 | [[Catálogo de Arquivos]] |
| B-03 | Crítica | Prisão não prende ninguém | `PrisaoServer` l. 62-66 / 98-102 / 210-215 | [[Regras]], [[Visão Geral]], [[Catálogo de Arquivos]] |
| B-04 | Crítica | Dois escritores `SetAsync` em `PlayerData` (perda/duplicação) | `Economia` l. 61; `CodigosService` l. 268 | - |
| B-05 | Alta | `portaconfig` aborta na Joalheria | `Joalheria.Porta` é `Model` | [[Heist Joalheria]], [[Catálogo de Arquivos]] |
| B-06 | Alta | Anti-cheat `CDA Revision AC` não bane | `plr.Banned` inexistente | - |
| B-07 | Alta | Gamepass 2x Dinheiro sem efeito | `MoneyService` l. 15 | - |
| B-08 | Alta | PIX: `Knit.OnStart()` do cliente nunca resolve | `PixClientSystem` l. 132 | - |
| B-09 | Alta | Fome/Sede e GPS quebram no `require` | `ServerConfigs` inexistente | [[Catálogo de Arquivos]] |
| B-10 | Alta | Menu de interação do ACS com erros de runtime | `StatusUI.Main` (`Human`, `Sis`, `Rappel`) | - |
| B-11 | Alta | Portão da muralha nunca abre | `game.Workspace["Portao-base"]` é nil | - |
| B-12 | Alta | Botões da Loja chamam API de servidor no cliente | 3 `LocalScript`s da `Loja` | - |
| B-13 | Alta | `AntiCheatClient` inerte | `AntiCheatConfig` inexistente | [[Catálogo de Arquivos]] |
| B-14 | Alta [I] | `SoftShutdown` pode causar rollback de dados | `SoftShutdown` + `Economia` | - |
| B-15 | Média | Dano de queda quebrado | `ACS_Server` l. 212 antes de l. 268 | - |
| B-16 | Média | Heurística "kill all" nunca dispara | `getLog(LogDamage[SKP_0])` | - |
| B-17 | Média | Ban temporário do ACS ineficaz | compara `Player` com `string` | - |
| B-18 | Média | Comparações de patente/time que nunca casam | `[Cb] Cabo`; `[Gd] Graduados` | - |
| B-19 | Média | Torres: duas pistas fantasmas | `parkur5` / `parkour5` | - |
| B-20 | Média | Prisão: ramo `Model` e Tool no `StarterGear` após rebaixamento | `PrisaoServer` | - |
| B-21 | Média | `LoadingUI` pode travar em 90% para sempre | `while patente == "CARREGANDO..."` sem timeout | - |
| B-22 | Média | Recrutamento aceita índices 69/70 sem fala | `MAX_LINE_INDEX = 70` | - |
| B-23 | Média | Armadilhas `Breach`/`Refil` punem uso legítimo | `ACS_Server` + `StatusUI.Main` | - |
| B-24 | Baixa | `Equip` expulsa por critério arbitrário (`i > 75`) | `ACS_Server` l. 565-571 | - |
| B-25 | Baixa | Detector de fly com precedência errada | `ACS_Framework` l. 341 | - |
| B-26 | Baixa | Abertura da GUI do armário conectada em dobro | `AbreGUI` + 24 prompts | - |

---

## Críticos

### B-01 · Assalto à Joalheria não inicia (servidor e cliente)

- **Gravidade:** Crítica.
- **Evidência (confirmado):**
  ```lua
  -- ServerScriptService.HeistJoalheriaV2 (linha 8)
  local joalheria = Workspace:WaitForChild("Joalheria")
  ```
  ```lua
  -- StarterPlayer.StarterPlayerScripts.HeistClientSystem (linha 274)
  local kaliModel = Workspace:WaitForChild("Kali")
  ```
  Verificação no DataModel: `Workspace:FindFirstChild("Joalheria") == nil`, `Workspace:FindFirstChild("Kali") == nil`; ambos existem em `Workspace.LADO DE FORA` (`LADO DE FORA.Joalheria = true`, `LADO DE FORA.Kali = true`).
- **Efeito:** o script do servidor fica suspenso no `WaitForChild` e nunca cria prompts, remotes ou estado do assalto. O cliente também trava antes de conectar a loja da Kali. Nenhum `ProximityPrompt` do heist é montado.
- **Sistemas afetados:** [[Heist Joalheria]], [[Economia]] (venda de joias), [[PIX]] (dinheiro do heist), [[HUD]] (HUD do heist), [[Estados]].
- **Documentos:** [[Heist Joalheria]] está correto (marca inativo). [[Visão Geral]] e [[Catálogo de Arquivos]] classificam o heist e o `HeistClientSystem` como "Ativo" - **incorreto**.

### B-02 · PIX/Banco inacessível: `WaitForChild` no lugar errado

- **Gravidade:** Crítica.
- **Evidência (confirmado):**
  ```lua
  -- ServerScriptService.BankSystemServer (linha 22)
  local bank = Workspace:WaitForChild("BankBuild")
  ```
  O modelo está em `Workspace.LADO DE FORA.BankBuild` (2 modelos, 4 `CaixaEletronico` cada; `Workspace:FindFirstChild("BankBuild") == nil`).
- **Efeito:** nenhum `PixPrompt` é criado; `PixClientSystem` nunca abre a GUI. Somado a B-08, o PIX tem **dois bloqueios independentes**.
- **Sistemas afetados:** [[PIX]], [[Economia]], [[HUD]], [[Mundo]].
- **Documentos:** [[PIX]] e [[Economia]] estão corretos. [[Catálogo de Arquivos]] marca `BankSystemServer` como "Ativo" - **incorreto**.

### B-03 · Prisão não prende ninguém: celas procuradas na raiz do Workspace

- **Gravidade:** Crítica.
- **Evidência (confirmado):**
  ```lua
  -- ServerScriptService.PrisaoServer (linhas 62-66 e 98-102)
  local cela = workspace:FindFirstChild("Cela" .. celaIndex)
  if not cela then return nil end
  ```
  ```lua
  -- ServerScriptService.PrisaoServer (linhas 210-215)
  local cf = getCelaSpawnCFrame(celaIndex)
  if not cf then
      warn("[PrisaoServer] Cela" .. celaIndex .. " não encontrada!")
      return
  end
  ```
  As celas existem em `Workspace.PRISAO.Cela1..Cela8` (8 confirmadas); `Workspace:FindFirstChild("Cela1") == nil`. Nenhum script cria ou reparenta `CelaN` para a raiz: a única referência literal a `Cela` no código é o próprio `PrisaoServer`.
- **Efeito:** `prenderJogador` retorna antes de teleportar. Não há contagem, não há notificação, não há gravação de pena. `verificarPendencia` chama o mesmo caminho, então a pena de fuga de 5 min também não é aplicada. `abrirPorta`/`fecharPorta` também não encontram a porta.
- **Sistemas afetados:** [[Prisão]], [[Estados]], [[Progressão]] (tool de oficial), [[DataStores]] (`PrisaoEB_v1`).
- **Documentos:** [[Prisão]] está correto. [[Regras]] diz (inferido) que "o preso entra na cela, mas a porta não abre/fecha" - **incorreto**: não há teleporte algum. [[Visão Geral]] e [[Catálogo de Arquivos]] marcam a prisão como "Ativo" - **incorreto**.

### B-04 · Dois escritores em `PlayerData` com `SetAsync` (perda/duplicação de dinheiro)

- **Gravidade:** Crítica (risco de dados).
- **Evidência (confirmado):**
  ```lua
  -- ServerScriptService.Economia (linha 61, PlayerRemoving/BindToClose)
  store:SetAsync(plr.UserId, dadosParaSalvar)
  ```
  ```lua
  -- ServerScriptService.CodigosService (linha 268, ao resgatar código)
  ecoStore:SetAsync(player.UserId, { Dinheiro = dinheiro.Value })
  ```
  Os dois usam a mesma store `PlayerData` e a **mesma chave numérica** (`UserId`).
- **Efeito:** *last write wins*. Se o `SetAsync` do resgate chegar depois do save de saída (ou vice-versa), um saldo mais novo é sobrescrito por um mais antigo. Não há `UpdateAsync`, lock de sessão, versão nem retry. O `BindToClose` da Economia ainda espera apenas 1 s.
- **Sistemas afetados:** [[Economia]], [[Códigos e Recompensas]], [[DataStores]], [[Salvamento e Carregamento]].
- **Documentos:** [[DataStores]] e [[Salvamento e Carregamento]] descrevem o risco corretamente; a **chave** está errada em [[DataStores]] (ver [[Dívidas Técnicas]]).

---

## Altos

### B-05 · `portaconfig` aborta na Joalheria (porta é `Model`, não `BasePart`)

- **Gravidade:** Alta.
- **Evidência (confirmado):**
  ```lua
  -- ServerScriptService.portaconfig (linha 22)
  porta.Touched:Connect(function(hit)
  ```
  `Workspace.LADO DE FORA.Joalheria.Porta` é `Model` (filhos `Luz` e `Paredes`), e `Model` não tem evento `Touched`. A ordem de `workspace:GetDescendants()` coloca `Joalheria.Porta` no índice 921 e `PRISAO.Cela1` no índice 36.959: o erro acontece antes de chegar às celas.
- **Efeito:** o script morre na primeira conexão; nenhuma porta giratória é configurada e as celas nunca são conectadas. Se o caminho fosse corrigido, as celas abririam para qualquer um (não há trava por cela/time).
- **Sistemas afetados:** [[Portas e Interações do Mundo]], [[Prisão]], [[Mundo]], [[Estados]].
- **Documentos:** [[Portas e Interações do Mundo]] está correto. [[Heist Joalheria]] afirma que o `portaconfig` gira a `Joalheria.Porta` por toque - **incorreto**. [[Catálogo de Arquivos]] marca `portaconfig` como "Ativo" - **incorreto**.

### B-06 · `CDA Revision AC` não bane ninguém (`plr.Banned` não existe)

- **Gravidade:** Alta.
- **Evidência (confirmado):**
  ```lua
  -- ServerScriptService.CDA Revision AC (linhas 5 e 12)
  if plr.Banned.Value then
  ...
  plr.Banned.Value = true
  ```
  Nenhum script do DataModel cria `plr.Banned`.
- **Efeito:** índice em `nil` no `PlayerAdded` e no handler de `Eventos.Ok`; o ban de fly nunca acontece. Se algum pacote externo criasse `Banned`, qualquer cliente poderia disparar `Eventos.Ok` e banir a si mesmo (o servidor não valida nada).
- **Sistemas afetados:** [[Administração]], [[ACS Framework]] (detector de fly), [[Autoridade do Servidor]].
- **Documentos:** [[Administração]] e [[Vulnerabilidades Potenciais]] estão corretos.

### B-07 · Gamepass 2x Dinheiro sem efeito (`Money2x` × `2xMoney`)

- **Gravidade:** Alta.
- **Evidência (confirmado):**
  ```lua
  -- ServerScriptService.services.MoneyService (linhas 14-17)
  local money2x = plr:WaitForChild("Money2x")
  local dinheiro = plr:WaitForChild("Economia"):WaitForChild("Dinheiro")
  if money2x.Value == true then
  ```
  O valor criado pela `Economia` chama-se `2xMoney` (linha 40). Além disso, `AddMoney` não tem nenhum chamador no lugar.
- **Efeito:** quem compra o gamepass não recebe o dobro; se `AddMoney` fosse chamado, ficaria suspenso para sempre no `WaitForChild`.
- **Sistemas afetados:** [[Economia]], [[Loja e Gamepasses]], [[HUD]].
- **Documentos:** [[Economia]], [[Loja e Gamepasses]] e [[Glossário]] estão corretos.

### B-08 · PIX: `Knit.OnStart()` no cliente nunca resolve

- **Gravidade:** Alta.
- **Evidência (confirmado):**
  ```lua
  -- StarterPlayer.StarterPlayerScripts.PixClientSystem (linha 132)
  Knit.OnStart():andThen(function()
      local MoneyService = Knit.GetService("MoneyService")
  ```
  O único `Knit.Start()` real do jogo está em `ServerScriptService.KnitServer` (linha 7). As ocorrências em `ReplicatedStorage.Packages.Knit.KnitClient` são comentários/exemplos do próprio pacote. Nenhum `LocalScript` do jogo inicia o Knit no cliente.
- **Efeito:** ao clicar em "ENVIAR PIX", `isProcessing = true` e o botão fica em "PROCESSANDO..." indefinidamente; a promessa nunca resolve.
- **Sistemas afetados:** [[PIX]], [[Economia]].
- **Documentos:** [[RemoteFunctions]] e [[Protocolos]] registram corretamente que não há `Knit.Start()` no cliente.

### B-09 · Fome/Sede e GPS quebram no `require`

- **Gravidade:** Alta.
- **Evidência (confirmado):**
  ```lua
  -- ReplicatedStorage.ACS_Engine.HUD.StatusUI.FomeSede (linha 3)
  local ServerConfig = require(Engine.ServerConfigs:WaitForChild("Config"))
  ```
  ```lua
  -- ReplicatedStorage.ACS_Engine.HUD.GPShud.GPS (linha 20)
  local ServerConfig = require(Engine.ServerConfigs:WaitForChild('Config'))
  ```
  `ReplicatedStorage.ACS_Engine.ServerConfigs` não existe; o Config fica em `GameRules.Config`. O GPS ainda espera `Character.Saude`, nome legado (hoje `ACS_Client`).
- **Efeito:** os dois LocalScripts erram ao carregar; fome/sede e radar GPS nunca funcionam.
- **Sistemas afetados:** [[ACS - HUD]], [[Combate]], [[HUD]].
- **Documentos:** [[ACS - HUD]] está correto. [[Catálogo de Arquivos]] marca os dois como "Ativo" - **incorreto**.

### B-10 · Menu de interação do ACS com erros de runtime

- **Gravidade:** Alta.
- **Evidência (confirmado):**
  ```lua
  -- ReplicatedStorage.ACS_Engine.HUD.StatusUI.Main
  local FoundHuman,VitimaHuman = Human(Hit)   -- Human não existe neste script
  Sis.Visible = false                        -- Sis é nil (MedSys removido)
  Evt.Rappel.PlaceEvent:FireServer(...)       -- remote Rappel não existe em ACS_Engine.Events
  ```
  `ACS_Engine.Events` contém 18 RemoteEvents + 3 RemoteFunctions + `NVG` (BindableEvent); não há `Rappel`.
- **Efeito:** erro a cada frame com o menu aberto e mira em um alvo; o botão de médico e o de rappel quebram.
- **Sistemas afetados:** [[ACS - HUD]], [[ACS Framework]], [[HUD]].
- **Documentos:** [[ACS - HUD]] e [[Gargalos]] (G-02) estão corretos.

### B-11 · Portão da muralha nunca abre (caminho `nil`)

- **Gravidade:** Alta.
- **Evidência (confirmado):**
  ```lua
  -- Workspace.segmento-muro.Portao-base.botao-porta.ProximityPrompt.Script (linha 2)
  local porta = game.Workspace["Portao-base"].Portao.Basepart
  ```
  O modelo real é `Workspace.segmento-muro.Portao-base`; `Workspace:FindFirstChild("Portao-base")` é `nil`.
- **Efeito:** ao acionar o prompt, erro de índice em `nil`; o portão nunca abre.
- **Sistemas afetados:** [[Portas e Interações do Mundo]], [[Regras]], [[Mundo]].
- **Documentos:** [[Portas e Interações do Mundo]] e [[Regras]] estão corretos.

### B-12 · Botões da Loja chamam `UserOwnsGamePassAsync` em `LocalScript`

- **Gravidade:** Alta (inferido: API restrita ao servidor; não houve playtest).
- **Evidência (confirmado o código):**
  ```lua
  -- StarterGui.Loja.Frame.VIP.BTN_VIP_COMPRA.VIP (linha 6) - mesmo padrão em DINHEIRO2X e RADIO
  if mks:UserOwnsGamePassAsync(plr.UserId, id) then
  ```
- **Efeito:** `UserOwnsGamePassAsync` é API de servidor; o `LocalScript` tende a errar na primeira chamada e nem conectar o clique de compra. O prompt em si é chamável no cliente, mas o script já abortou.
- **Sistemas afetados:** [[Loja e Gamepasses]], [[Menus]].
- **Documentos:** [[Loja e Gamepasses]] marca o risco como inferido - correto quanto à conclusão.

### B-13 · `AntiCheatClient` inerte (módulos inexistentes)

- **Gravidade:** Alta.
- **Evidência (confirmado):**
  ```lua
  -- StarterPlayer.StarterPlayerScripts.AntiCheatClient (linha 7)
  local AntiCheatConfig = require(ReplicatedStorage:WaitForChild("AntiCheatConfig") :: ModuleScript)
  ```
  `ReplicatedStorage.AntiCheatConfig == false` e `ReplicatedStorage.AntiCheatRemote == false` no DataModel.
- **Efeito:** o script fica suspenso no `WaitForChild`; nenhuma proteção de velocidade/GUI/executor roda. Mesmo se rodasse, é client-side e não tem consumidor no servidor.
- **Sistemas afetados:** [[Administração]], [[Autoridade do Servidor]], [[Vulnerabilidades Potenciais]].
- **Documentos:** [[Vulnerabilidades Potenciais]] está correto. [[Catálogo de Arquivos]] marca "Ativo" - **incorreto**.

### B-14 · `SoftShutdown` pode causar rollback de dados

- **Gravidade:** Alta (inferido a partir do fluxo; não testado).
- **Evidência:**
  ```lua
  -- ServerScriptService.SoftShutdown
  local jobId = TeleportService:ReserveServer(game.PlaceId)
  TeleportService:TeleportToPrivateServer(game.PlaceId, jobId, players)
  while #Players:GetPlayers() > 0 do task.wait(1) end
  ```
  ```lua
  -- ServerScriptService.Economia
  game:BindToClose(function() ... task.wait(1) end)
  ```
- **Efeito:** o teleporte dispara `PlayerRemoving` no servidor antigo enquanto o novo servidor já carrega os dados do jogador. Sem lock nem confirmação de gravação, o save antigo pode sobrescrever o novo.
- **Sistemas afetados:** [[DataStores]], [[Salvamento e Carregamento]], [[Economia]].
- **Documentos:** [[DataStores]] e [[Salvamento e Carregamento]] já classificam o risco; aqui fica registrado como defeito de ciclo de vida.

---

## Médios

### B-15 · Dano de queda quebrado

- **Gravidade:** Média.
- **Evidência (confirmado):**
  ```lua
  -- ServerScriptService.ACS_Server
  if SKP_2.Parent then           -- linha 212, antes de checar a flag de queda
  ...
  if SKP_7 then                  -- linha 268
  ```
  No caminho de dano de queda o cliente envia o Humanoid da vítima como `nil` (ver [[ACS - Servidor]] e [[Combate]]), e `SKP_2.Parent` erra antes da flag.
- **Efeito:** erro no servidor quando `EnableFallDamage` for ligado; hoje `EnableFallDamage = false` mascara.
- **Sistemas afetados:** [[Combate]], [[ACS - Servidor]].
- **Documentos:** [[ACS - Servidor]] e [[Combate]] estão corretos.

### B-16 · Heurística "kill all" nunca dispara

- **Gravidade:** Média.
- **Evidência (confirmado):**
  ```lua
  -- ServerScriptService.ACS_Server (linha 241)
  local Counts, Ticks = getLog(LogDamage[SKP_0])
  ```
  `getLog(player)` indexa `LogDamage[player]`; aqui recebe uma tabela (a lista de tentativas), então cria/consulta outra entrada e `Counts` é sempre 0.
- **Efeito:** o kick/webhook de "tentou dar kill all" nunca acontece.
- **Sistemas afetados:** [[ACS - Servidor]], [[Vulnerabilidades Potenciais]].
- **Documentos:** [[ACS - Servidor]] está correto.

### B-17 · Lista de ban temporário do ACS não bloqueia ninguém

- **Gravidade:** Média.
- **Evidência (confirmado):**
  ```lua
  -- ServerScriptService.ACS_Server (linha 982-983)
  for i,v in ipairs(_G.TempBannedPlayers) do
      if v == player.Name then
  ```
  A lista guarda instâncias `Player` (`table.insert(_G.TempBannedPlayers, SKP_0)`), não nomes.
- **Efeito:** a comparação nunca é verdadeira; jogadores "temporariamente banidos" voltam normalmente. A lista ainda retém referências de `Player`.
- **Sistemas afetados:** [[ACS - Servidor]], [[Administração]].
- **Documentos:** [[Vulnerabilidades Potenciais]] (M-08) está correto.

### B-18 · Comparações de patente/time que nunca casam

- **Gravidade:** Média.
- **Evidência (confirmado):**
  ```lua
  -- Workspace.segmento-muro.Portao-base.botao-porta.ProximityPrompt.Script (linha 38)
  local ehCabo = patente.Value == "[Cb] Cabo"
  ```
  O valor canônico produzido pelo `LS` é `[Cb]` (sem " Cabo").
  ```lua
  -- ReplicatedStorage.PrivateServer.Config (linha 17)
  "[Gd] Graduados",
  ```
  O time real é `[GD] Graduados` (D maiúsculo).
- **Efeito:** Cabo é barrado no portão da muralha; Graduados conseguem criar servidor privado apesar da restrição.
- **Sistemas afetados:** [[Portas e Interações do Mundo]], [[Regras]], [[Private Server]], [[Progressão]].
- **Documentos:** [[Regras]], [[Private Server]], [[Progressão]] e [[Vulnerabilidades Potenciais]] estão corretos.

### B-19 · Torres: duas pistas fantasmas

- **Gravidade:** Média.
- **Evidência (confirmado):**
  ```lua
  -- ServerScriptService.TorreServer (linha 4)
  local coursesNames = {"torre", ..., "parkur5", "parkour5"}
  ```
  Só existem Parkour 1..4 e Kit-Obby; `parkur5`/`parkour5` não existem.
- **Efeito:** dois `warn("Botão não encontrado para a pista: ...")` no boot; pistas nunca configuráveis.
- **Sistemas afetados:** [[Torres]], [[Parkour e Obby]].
- **Documentos:** [[Torres]] e [[Parkour e Obby]] estão corretos.

### B-20 · Prisão: ramo `Model` improvisado e Tool no `StarterGear` após rebaixamento

- **Gravidade:** Média.
- **Evidência (confirmado):**
  ```lua
  -- ServerScriptService.PrisaoServer (linha 240)
  if typeof(alvo) == "Instance" and alvo:IsA("Model") and not alvo:IsA("Player") then
      aguardandoConfirmacao[oficial.UserId] = alvo
      AbrirGUI:FireClient(oficial, alvo.Name, 0)
      return
  end
  ```
  ```lua
  -- ServerScriptService.PrisaoServer (darTool, ramo de rebaixamento)
  local bpNow = plr:FindFirstChild("Backpack")
  if bpNow then ... t:Destroy() end   -- StarterGear não é limpo
  ```
- **Efeito:** um oficial pode teleportar/travar qualquer `Model` (inclusive outro personagem) sem motivo filtrado, contagem no cliente ou persistência; ao perder a patente, a Tool volta no respawn pelo `StarterGear`.
- **Sistemas afetados:** [[Prisão]], [[Progressão]], [[Autoridade do Servidor]].
- **Documentos:** [[Prisão]] está correto.

### B-21 · `LoadingUI` pode travar em 90% para sempre

- **Gravidade:** Média.
- **Evidência (confirmado):**
  ```lua
  -- StarterPlayer.StarterPlayerScripts.LoadingUI
  while patente.Value == "CARREGANDO..." do
      task.wait(0.1)
  end
  ```
  Não há timeout máximo (os `WaitForChild` de 15 s cobrem só a existência do objeto, não a saída de "CARREGANDO...").
- **Efeito:** se a API de patente nunca responder, o menu principal nunca aparece.
- **Sistemas afetados:** [[Loading]], [[Progressão]], [[Inicialização]].
- **Documentos:** [[Loading]] e [[Inicialização]] estão corretos.

### B-22 · Recrutamento aceita índices 69/70 sem fala

- **Gravidade:** Média.
- **Evidência (confirmado o limite):**
  ```lua
  -- ServerScriptService.RecrutamentoChatService (linha 6)
  local MAX_LINE_INDEX = 70
  ```
  O módulo `Falas` tem 68 entradas (12 cabeçalhos `#` + 56 falas) segundo [[Recrutamento]] [D].
- **Efeito:** um cliente pode invocar índices sem botão correspondente; o gate valida só o índice, não o conteúdo.
- **Sistemas afetados:** [[Recrutamento]].
- **Documentos:** [[Recrutamento]] está correto.

### B-23 · Armadilhas `Breach`/`Refil` punem uso legítimo

- **Gravidade:** Média.
- **Evidência (confirmado):**
  ```lua
  -- ReplicatedStorage.ACS_Engine.HUD.StatusUI.Main
  Evt.Breach:InvokeServer(2, nearestDoor, Pos, Norm, Hit)
  ```
  ```lua
  -- ServerScriptService.ACS_Server (handler de Breach/Refil)
  SendWebhook(...); Player:Kick(...)
  ```
- **Efeito:** o botão "Breach" da HUD legítima expulsa o jogador. O `Refil` expulsa qualquer resposta com Value+número; hoje o servidor não emite `OnClientEvent`, então fica dormente.
- **Sistemas afetados:** [[ACS - Servidor]], [[ACS - HUD]], [[Combate]].
- **Documentos:** [[ACS - Servidor]], [[Combate]] e [[Vulnerabilidades Potenciais]] estão corretos.

### B-24 · `Equip` expulsa por critério arbitrário

- **Gravidade:** Baixa.
- **Evidência (confirmado):**
  ```lua
  -- ServerScriptService.ACS_Server (linhas 565-571)
  Count = i
  if i > 75 then
      Player:Kick("lol random")
  ```
  `i` conta descendentes do personagem; acessórios e attachments aumentam o número.
- **Efeito:** jogadores com muitos acessórios podem ser expulsos ao equipar uma arma.
- **Sistemas afetados:** [[ACS - Servidor]], [[Armário]].
- **Documentos:** [[ACS - Servidor]] registra o caso.

### B-25 · Detector de fly com precedência errada

- **Gravidade:** Baixa (hoje; Alta se o ban funcionasse).
- **Evidência (confirmado):**
  ```lua
  -- StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework (linha 341)
  if body:IsA("BodyGyro") or body:IsA("BodyVelocity") and not table.find(ac, body.Name) then
  ```
  `and` tem precedência maior que `or`: a whitelist só vale para `BodyVelocity`.
- **Efeito:** qualquer `BodyGyro` dispara `Eventos.Ok`, mesmo os permitidos; hoje só gera erro no CDA.
- **Sistemas afetados:** [[ACS Framework]], [[Administração]].
- **Documentos:** [[Administração]] e [[Vulnerabilidades Potenciais]] estão corretos.

### B-26 · Abertura da GUI do armário conectada em dobro

- **Gravidade:** Baixa.
- **Evidência (confirmado):**
  ```lua
  -- StarterPlayer.StarterPlayerScripts.AbreGUI
  prompt.Triggered:Connect(function(...) openGui() end)
  ```
  ```lua
  -- Workspace.*.Armario-armario.Lockers.Locker.PROMPT.ProximityPrompt.LocalScript (24 cópias)
  script.Parent.Triggered:Connect(function() armarioGUI.Enabled = true end)
  ```
- **Efeito:** o mesmo `ProximityPrompt` abre a GUI por dois caminhos. Hoje é idempotente (setar `Enabled = true` duas vezes), mas é conexão duplicada e dificulta a manutenção.
- **Sistemas afetados:** [[Armário]], [[Menus]].
- **Documentos:** [[Armário]] cita os dois mecanismos separadamente, sem apontar a duplicidade.

---

## Achados reportados por outros documentos (não reverificados)

| Achado | Gravidade | Fonte | Observação |
|---|---|---|---|
| Heist: `robbers` não é limpo quando o jogador sai e `COOLDOWN_TIME` é duração máxima, não cooldown | Média | [[Heist Joalheria]] | O código de `stopRobbery` existe; a limpeza em `PlayerRemoving` não foi verificada nesta passada |
| Scanner só olha o `Backpack`, não a arma equipada | Baixa | [[Portas e Interações do Mundo]] | Lógica de uma linha; não relida |
| `FomeSede` também consome `HungerVal/ThirstVal` sem efeito de dano | Baixa | [[ACS - HUD]] | Depois do require quebrado (B-09) |
| GUIs de prisão ignoram o `celaIndex` recebido | Baixa | [[Prisão]] | Cliente |
| `Armário`: `accessoryKind("CAPA")` classifica como `Head` e destrói capacete | Média | [[Armário]] | Heurística por substring; não testada |
| `Mobile`: três adaptadores disputam as mesmas propriedades | Média | [[Mobile]] | Ordem não determinística |

## Links

[[Sistemas Incompletos]] · [[Dívidas Técnicas]] · [[Catálogo de Arquivos]] · [[DataStores]] · [[RemoteEvents]] · [[RemoteFunctions]] · [[Autoridade do Servidor]] · [[Vulnerabilidades Potenciais]] · [[Heist Joalheria]] · [[Prisão]] · [[PIX]] · [[ACS - Servidor]] · [[Portas e Interações do Mundo]] · [[Home]]
