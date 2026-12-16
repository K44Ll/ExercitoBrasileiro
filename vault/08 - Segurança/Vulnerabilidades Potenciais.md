---
tags: [segurança, vulnerabilidades, auditoria]
status: analisado
---

# Vulnerabilidades Potenciais

Auditoria estática do jogo "Exército Brasileiro [EB]". Nada foi explorado, executado ou alterado: as conclusões vêm apenas da leitura de código, de consultas puras ao DataModel e de documentação pública das APIs.

## Identificação
- **Objetivo:** registrar fragilidades potenciais com gravidade, evidência e impacto.
- **Localização (instâncias):** `ServerScriptService`, `ReplicatedStorage`, `StarterPlayer`, `StarterGui`, `Workspace.HD Admin`.
- **Arquivos/scripts envolvidos:** `ACS_Server`, `ACS_Framework`, `ACS_EventHandler`, `StatusUI.Main`, `SegurarService`, `PrisaoServer`, `HeistJoalheriaV2`, `ArmarioService`, `TorreServer`, `MainMenuService`, `MoneyService`, `KaliShopService`, `radioconfig`, `PrivateServerService`, `PrivateServer.Config`, `LS`, `CDA Revision AC`, `AntiCheatClient`, `Economia`, `CodigosService`, `CodigosModule`, `HD Admin`.

## Classificação de gravidade
- **Crítica:** compromete diretamente o jogo inteiro ou a economia sem pré-requisito relevante.
- **Alta:** abuso relevante (dano em massa, apreensão de jogadores, perda de dados) ou bypass de sistema.
- **Média:** impacto limitado, requer condição/rank, ou afeta experiência/segurança operacional.
- **Baixa:** bugs, resíduos e riscos teóricos.

---

## CRÍTICAS

### C-01 · Dano de combate controlado pelo cliente (matar qualquer jogador)
- **Onde:** `ServerScriptService.ACS_Server` → `Damage` (`Evt.Damage.OnServerInvoke = Damage`) e `CalculateDMG`.
- **Evidência (trecho):**
  ```lua
  local function Damage(SKP_0, SKP_1, SKP_2, SKP_3, SKP_4, SKP_5, SKP_6, SKP_7, SKP_8, SKP_9)
  ...
  if SKP_9 == (ACS_0.."-"..SKP_0.UserId) then
  ...
      if SKP_1 then
          local skp_0 = secureSettings(SKP_0,SKP_1, SKP_5)
          if not skp_0 or not SKP_2 then return; end;
          CalculateDMG(SKP_0, SKP_2, SKP_3, SKP_4, SKP_5, SKP_6)
  ```
  e
  ```lua
  local skp_2 = SKP_5.MinDamage * SKP_6.minDamageMod
  ...
  skp_1 = math.max(skp_2 ,(skp_3 * SKP_6.DamageMod) - (SKP_2/25) * SKP_5.DamageFallOf)
  ```
- **Problema:** o servidor não verifica se o tiro ocorreu. A vítima (`SKP_2` Humanoid), o membro (`SKP_4`), a distância (`SKP_3`) e a tabela de modificadores (`SKP_6`) vêm do cliente. `ModTable.DamageMod` multiplica o dano sem limite. A checagem `secureSettings` compara apenas 10 campos de `WeaponData` e não cobre `ModTable`.
- **Impacto:** um cliente malicioso com qualquer arma ACS em mãos pode aplicar dano arbitrário em qualquer Humanoid do servidor (jogadores e NPCs), inclusive one-shot, sem estar olhando ou perto da vítima.
- **Pré-requisitos:** ter uma Tool ACS no personagem (a FN FAL é entregue a todo não-Civil por `PatenteService`), ler a configuração em `ReplicatedStorage.Armas` e chamar o RemoteFunction.
- **Mitigações presentes que não bastam:** código `ACS_0-UserId` (obtível), `secureSettings` (não cobre ModTable), heurística `LogDamage` (kick após 4 chamadas rápidas; um único tiro já mata).
- **Recomendação:** validar o acerto no servidor (raycast a partir da origem/mira do atacante, distância real, linha de visão), calibrar o dano apenas com `ACS_Settings` do servidor e descartar `ModTable` do cliente.

### C-02 · "Código de acesso" do ACS não é segredo
- **Onde:** `ServerScriptService.ACS_Server` → `AccessID`; `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework` → `Evt.AcessId:InvokeServer(plr.UserId)`.
- **Evidência:**
  ```lua
  local function AccessID(SKP_0,SKP_1)
      if SKP_0.UserId ~= SKP_1 then
          SKP_0:kick("Exploit Protocol"); ...
      end;
      return ACS_0;
  end;
  ```
- **Problema:** o servidor devolve o GUID `ACS_0` para quem chama com o próprio UserId. Os remotes sensíveis aceitam `ACS_0.."-"..UserId`. Qualquer cliente obtém os dois valores.
- **Impacto:** o handshake não impede exploração; remove apenas scripts genéricos que não conheçam o esquema.
- **Recomendação:** não usar GUID como segredo; manter validações reais no servidor (C-01).

### C-03 · Código de resgate "DEVTEST" com 1 bilhão de dinheiro exposto ao cliente
- **Onde:** `ReplicatedStorage.CodigosModule` (ModuleScript replicado), resgatado por `ServerScriptService.CodigosService`.
- **Evidência:**
  ```lua
  ["DEVTEST"] = {
      rewardType = 'money',
      amount = 10^9,
      description = "Teste de Dev"
  },
  ```
- **Problema:** o módulo está em `ReplicatedStorage` (todo cliente pode ler), e o serviço aceita qualquer código existente na tabela, uma vez por conta.
- **Impacto:** qualquer jogador que ler o módulo resgata R$ 1.000.000.000, quebrando a economia; o dinheiro é salvo em `PlayerData` ao resgatar.
- **Recomendação:** remover códigos de teste da tabela publicada e manter a tabela de códigos no servidor (`ServerStorage`/`ServerScriptService`).

---

## ALTAS

### A-01 · `DoorEvent`: abrir/desbloquear qualquer porta do mapa
- **Onde:** `ServerScriptService.ACS_Server` → `Evt.DoorEvent.OnServerEvent`.
- **Evidência:**
  ```lua
  elseif Mode == 4 then
      if Door:FindFirstChild("Locked") ~= nil and Door.Locked.Value == true then
          Door.Locked.Value = false
      end
  ```
  e, no Mode 1:
  ```lua
  if Character:FindFirstChild(Key) ~= nil or Player.Backpack:FindFirstChild(Key) ~= nil then
  ```
- **Problema:** `Door` é qualquer instância do cliente; não há checagem de que pertence a `ACS_WorkSpace.Doors`, nem distância, nem permissão. `Key` também vem do cliente. Mode 4 (acionado pelo botão "Lockpick" da HUD) desbloqueia qualquer `Locked`; Mode 1 aceita qualquer item possuído como "chave".
- **Impacto:** acesso a áreas restritas (prisão, armarias, joalheria, salas de comando) sem chave ou autorização.
- **Recomendação:** validar a instância contra a lista de portas do servidor, exigir proximidade e checar a chave real (`Door.RequiresKey.Value`) no servidor; remover/limitar o Mode 4.

### A-02 · `SegurarEvent`: qualquer jogador pode imobilizar qualquer jogador/NPC
- **Onde:** `ServerScriptService.services.SegurarService` → `SegurarEvent.OnServerEvent`; cliente `ReplicatedStorage.Gd.Segurar.Segurar`.
- **Evidência:**
  ```lua
  SegurarEvent.OnServerEvent:Connect(function(player, action, targetEntity)
      if action == "Toggle" then
          if holding[player] then release(player)
          elseif targetEntity then
              local targetChar = nil
              if typeof(targetEntity) == "Instance" and targetEntity:IsA("Player") then
                  targetChar = targetEntity.Character
              elseif typeof(targetEntity) == "Instance" and targetEntity:IsA("Model") then
                  targetChar = targetEntity
              end
              if targetChar and targetChar ~= player.Character and not heldBy[targetChar] then
                  grab(player, targetChar)
  ```
- **Problema:** não há verificação de rank, de time, de distância nem de posse da Tool `Segurar`. O servidor solda o alvo ao HRP do autor, zera `WalkSpeed`/`JumpPower`, ativa `PlatformStand`, `Massless` e desliga colisão.
- **Impacto:** qualquer jogador pode sequestrar/travar outro jogador (ou NPC) indefinidamente e spammar webhooks do Discord a cada grab. A vítima só é liberada quando o autor solta, morre ou sai.
- **Recomendação:** exigir a Tool equipada, ranking/time permitido, proximidade, e limitar tempo; validar o alvo no servidor.

### A-03 · Heist: resultado do hack decidido pelo cliente
- **Onde:** `ServerScriptService.HeistJoalheriaV2` → `r_HackSubmit.OnServerEvent`.
- **Evidência:**
  ```lua
  r_HackSubmit.OnServerEvent:Connect(function(player, success)
      if not state.isRobberyActive then return end
      if success and not state.isDoorHacked then
          state.isDoorHacked = true
          ...
          part.Transparency = 1
          part.CanCollide = false
  ```
- **Problema:** o cliente envia `true/false` após o anagrama; o servidor confia.
- **Impacto:** qualquer cliente destranca a porta de aço e habilita a coleta de joias sem resolver o minigame (basta iniciar o assalto pelo ProximityPrompt).
- **Recomendação:** gerar/validar o desafio no servidor (estado do anagrama e resposta correta server-side, com tempo limite).

### A-04 · Persistência de dinheiro sem `UpdateAsync`/session lock e com dois escritores
- **Onde:** `ServerScriptService.Economia` (`PlayerData` `SetAsync`), `ServerScriptService.CodigosService` (também escreve `PlayerData` via `SetAsync`), `ArmarioService` (`AutoEquip_v2`), `PrisaoServer` (`PrisaoEB_v1` a cada 10 s).
- **Evidência:**
  ```lua
  pcall(function()
      store:SetAsync(plr.UserId, dadosParaSalvar)
  end)
  ```
  e, em `CodigosService`:
  ```lua
  ecoStore:SetAsync(player.UserId, { Dinheiro = dinheiro.Value })
  ```
- **Problema:** `SetAsync` sobrescreve o valor inteiro; sem lock de sessão, dois servidores (rejoin rápido/teleporte) podem ler o mesmo dado e gravar por último-que-escreve; o resgate de código grava a economia em paralelo ao fluxo normal.
- **Impacto:** perda ou duplicação de dinheiro e itens; dados de um servidor sobrescrevem os de outro.
- **Recomendação:** `UpdateAsync` com versionamento, session lock (ex.: ProfileStore), um único dono da chave `PlayerData`.

### A-05 · Anti-cheat inerte e ausência de validação de movimento no servidor
- **Onde:** `StarterPlayer.StarterPlayerScripts.AntiCheatClient`; `ServerScriptService.CDA Revision AC`; detector de fly em `ACS_Framework`.
- **Evidência:** `AntiCheatClient` faz `require(ReplicatedStorage:WaitForChild("AntiCheatConfig"))` e `AntiCheatRemote`; uma varredura completa do DataModel não encontrou nenhum dos dois módulos, e nenhum script do servidor consome `EXECUTOR_DETECTED`/`PLAYER_GUI_ADDITION`. Também não há checagem de `WalkSpeed` no servidor (fora de Admin/Segurar).
- **Problema:** a proteção é 100% client-side (pode ser desligada/removida), depende de módulos inexistentes e não tem receptor no servidor. `CDA Revision AC` tenta `plr.Banned.Value`, mas `Banned` não existe no DataModel. `_G.TempBannedPlayers` guarda instâncias `Player`, mas a checagem compara com `player.Name`, então nunca casa.
- **Impacto:** speed, fly, teleport, noclip e outros cheats de movimento não são detectados pelo jogo. O detector de fly do ACS (BodyGyro/BodyVelocity) é local, contornável e sujeito a falso-positivo.
- **Recomendação:** validação de movimento no servidor (distância/tempo, colisão, velocidade máxima), anti-cheat server-side, remover dependências mortas.

### A-06 · Prisão: `SolicitarAlvo` aceita qualquer Model e não valida distância
- **Onde:** `ServerScriptService.PrisaoServer` → `SolicitarAlvo.OnServerEvent` e `prenderJogador`.
- **Evidência:**
  ```lua
  if typeof(alvo) == "Instance" and alvo:IsA("Model") and not alvo:IsA("Player") then aguardandoConfirmacao[oficial.UserId] = alvo; AbrirGUI:FireClient(oficial, alvo.Name, 0); return end
  ```
  e, em `prenderJogador`:
  ```lua
  if typeof(preso) == "Instance" and preso:IsA("Model") then local hrp = preso:FindFirstChild("HumanoidRootPart") or preso.PrimaryPart; if hrp then hrp.CFrame = cf * CFrame.new(0,3,0) end; celaState[celaIndex].ocupado = true ...
  ```
- **Problema:** o oficial pode mandar um Model qualquer (inclusive o próprio personagem, um NPC, um veículo ou parte do mapa com PrimaryPart) e ele será teleportado para a cela e travado; o ramo Model não envia `UpdateCountdown`, não usa o fluxo normal e não persiste pena. Também não há verificação de distância entre oficial e alvo.
- **Impacto:** abuso por detentores de patente de oficial: teleporte/travamento de modelos e jogadores à distância, sem consentimento.
- **Recomendação:** aceitar apenas `Player` presentes no servidor, validar distância e linha de visão e remover o ramo Model improvisado.

---

## MÉDIAS

### M-01 · Granada: posição, direção e potência do cliente
- **Onde:** `ServerScriptService.ACS_Server` → `Evt.Grenade.OnServerEvent`.
- **Evidência:** `skp_0.PrimaryPart.CFrame = SKP_3` e `skp_0.PrimaryPart:ApplyImpulse(SKP_4 * SKP_5 * skp_0.PrimaryPart:GetMass())`.
- **Problema:** há code + `secureSettings` + `Type == "Grenade"`, mas `CFrame`, `LookVector` e `Power` não têm limites. Valores extremos causam física explosiva/lag; vetores inválidos geram erro no handler.
- **Impacto:** griefing e possível DoS de física.

### M-02 · `Equip`: tabelas `Settings`/`Anim` do cliente aplicadas no servidor
- **Onde:** `ACS_Server` → `Evt.Equip.OnServerEvent`; `loadAttachment`.
- **Evidência:** `ruaw.C0 = Anim.SV_RightArmPos`; `loadAttachment(ServerGun,Settings)` clona `AttModels[Settings.SightAtt]`.
- **Problema:** cliente escolhe attachments "de graça", pode causar erro no handler com tabelas malformadas e alterar juntas do personagem no servidor.
- **Impacto:** cosmético/abuso leve, spam de erros.

### M-03 · `Whizz`/`Suppression`: assédio direcionado sem rate limit
- **Onde:** `ACS_Server` → handlers de `Whizz` e `Suppression`.
- **Evidência:** `Evt.Whizz:FireClient(Victim)` e `Evt.Suppression:FireClient(Victim,Mode,Intensity,Time)`.
- **Problema:** `Victim`, `Time` e intensidade vêm do cliente; nenhuma validação ou limite.
- **Impacto:** tocar sons continuamente em qualquer jogador, com duração arbitrária.

### M-04 · `MainMenuEvent` permite respawn forçado a cada 4 s
- **Onde:** `ServerScriptService.MainMenuService`.
- **Evidência:** `if action ~= "Play" then return end ... player:LoadCharacter()`.
- **Problema:** qualquer cliente pede recarga do personagem; o debounce é de 4 s.
- **Impacto:** fuga física de prisão/apreensão, reposicionamento, resets repetidos.

### M-05 · `LoadingFinished` sem rate limit
- **Onde:** `PatenteService` e `GamepassesService`.
- **Problema:** cada chamada repete entrega de farda/arma, consulta `TriggerAutoEquip` e `UserOwnsGamePassAsync`.
- **Impacto:** spam de processamento e reequipamentos.

### M-06 · `TorreEvent`: duração sem limite e permissão persistente
- **Onde:** `ServerScriptService.TorreServer`.
- **Evidência:** `local duration = tonumber(value)` e `data.testEndTime = os.time() + duration`; `courseEditing[plr]` nunca é limpo.
- **Problema:** durações enormes mantêm loops e conexões `Touched` ativos; chamadas repetidas criam loops concorrentes; após acionar o prompt uma vez, o jogador pode iniciar provas de qualquer lugar.
- **Impacto:** DoS de servidor/cliente e provas fantasma.

### M-07 · `CDA Revision AC` quebrado
- **Onde:** `ServerScriptService.CDA Revision AC`.
- **Evidência:** `if plr.Banned.Value then ...` e `plr.Banned.Value = true`; nenhuma instância `Banned` existe no DataModel.
- **Problema:** o detector de fly dispara `Eventos.Ok`, mas o ban sempre erra por índice nil. O sistema de ban de fly nunca funciona.

### M-08 · Lista de ban temporário ineficaz
- **Onde:** `ServerScriptService.ACS_Server`.
- **Evidência:** `table.insert(_G.TempBannedPlayers, SKP_0)` (instâncias Player) e `if v == player.Name then` (string).
- **Problema:** compara tipos diferentes; a lista nunca bloqueia ninguém. Ela ainda guarda referências de Player (vazamento pequeno).

### M-09 · PIX: comparações numéricas sem checagem de NaN/∞
- **Onde:** `ServerScriptService.services.MoneyService` → `SendPix`.
- **Evidência:** `if type(amount) ~= "number" then return ... end`, depois `amount = math.floor(amount)`, `if amount <= 0` e `if dinheiro.Value < amount`.
- **Problema:** `NaN` passa por todas as comparações; `∞` é barrado pelo saldo finito. O efeito de atribuir NaN a IntValue é **incerto** (pode virar 0 ou gerar erro), mas a falta de validação é confirmada.
- **Observação:** o PIX não é acessível ao jogador legítimo porque não há `Knit.Start()` no cliente; um explorador pode invocar a RemoteFunction diretamente.

### M-10 · Compras sem proximidade/posse/rate limit
- **Onde:** `KaliShopService`, `HeistJoalheriaV2` (`BuyJammer`, `BuyFAL`).
- **Problema:** compra pode ser feita de qualquer lugar, sem estar no NPC, sem checar se já possui a arma; `BuyJammer` deduz dinheiro **antes** de verificar se `ServerStorage.Jammer` existe (pode cobrar sem entregar).
- **Impacto:** duplicação de armas, cobrança indevida, automação de compra.

### M-11 · Rádio: asset arbitrário e sem rate limit fora do Play
- **Onde:** `ServerScriptService.Gamepasses.radioconfig`.
- **Problema:** qualquer asset de áudio Roblox válido pode ser tocado (volume máximo 1); `Pause/Volume/Speed/Hide/Show` não têm limite.
- **Impacto:** música imprópria/earrape; spam limitado.

### M-12 · Restrição de servidor privado com nome de time errado
- **Onde:** `ReplicatedStorage.PrivateServer.Config` → `RestrictedTeams`.
- **Evidência:** `"[Gd] Graduados"` (com "d" minúsculo), enquanto o time real é `"[GD] Graduados"`.
- **Problema:** o time não é bloqueado de criar servidores privados; a restrição falha aberta.

### M-13 · HD Admin mantido em `Workspace` (replicado ao cliente)
- **Onde:** `Workspace.HD Admin`.
- **Problema:** a biblioteca de admin de terceiros (com `LoadString`, `RemoteEvent`, `DataStore`) está em um contêiner replicado, expondo código/configuração ao cliente; o próprio README recomenda `ServerScriptService`.
- **Impacto:** superfície de ataque e exposição de configuração administrativa.

### M-14 · Gamepass "2x Dinheiro" não aplica o efeito
- **Onde:** `Economia` cria `2xMoney`; `GamepassesService` seta `2xMoney`; `MoneyService:AddMoney` espera `plr:WaitForChild("Money2x")` e nunca é chamado por ninguém.
- **Problema:** quem compra o gamepass não recebe o dobro (e a função travaria esperando um valor inexistente).
- **Impacto:** monetização enganosa/quebrada.

### M-15 · Armadilhas anti-exploit punem o jogador legítimo
- **Onde:** `Breach` (RemoteFunction) e `Refil` (RemoteEvent) em `ACS_Server`.
- **Problema:** `SendWebhook` chama `Player:Kick`. O botão "Breach" da HUD (`StatusUI.Main`) invoca `Breach` e recebe kick; qualquer evento `Refil` com Value+número dá kick.

### M-16 · Segredos embutidos no código
- **Onde:** `ServerScriptService.LS` (base HTTP e senha de API, valor redigido), `ServerScriptService.ACS_Server` (URL de webhook Discord, redigida), `services.SegurarService`, `services.KillLogService`, `Gamepasses.radioconfig` (webhooks), `ReplicatedStorage.PrivateServer.Config` (webhook em módulo **replicado ao cliente**).
- **Problema:** credenciais operacionais ficam no lugar e não podem ser rotacionadas sem publicar; o webhook do treinamento é legível por qualquer cliente e permite spam/deleção de mensagens.
- **Recomendação:** usar `HttpService` + secret store / `Secrets`, e nunca manter webhook em `ReplicatedStorage`.

### M-17 · Detector de fly client-side com falso-positivo
- **Onde:** `ACS_Framework`.
- **Evidência:** `if body:IsA("BodyGyro") or body:IsA("BodyVelocity") and not table.find(ac, body.Name) then game.ReplicatedStorage.Eventos.Ok:FireServer()`.
- **Problema:** precedência de `and`/`or` faz o filtro só valer para BodyVelocity; qualquer BodyGyro (inclusive efeitos legítimos, se adicionados ao personagem) dispara. É contornável e depende do cliente.
- **Impacto:** se o sistema de ban fosse funcional, baniria inocentes; hoje apenas erra.

### M-18 · Permissão de oficial depende de valor externo e falha aberta
- **Onde:** `PrisaoServer.isOficial` / `TorreServer.forbiddenRanks`.
- **Problema:** qualquer `Patente` fora das listas negras é considerada oficial; valores novos/inesperados da API externa viram permissão. A patente vem de HTTP de terceiros.

---

## BAIXAS

- **B-01 · `Surrender` limpa rendição de outro jogador:** `Evt.Surrender` pode setar `Surrender=false` no `ACS_Client` de outro jogador.
- **B-02 · `Drag` é código morto:** depende de `Collapsed`, que nunca é setado; se um dia for, qualquer jogador pode ancorar a vítima.
- **B-03 · Admin: checagem de grupo inútil:** `player:GetRankInGroup(0) >= 200` sempre falha (grupo 0); só os 3 IDs fixos são admins.
- **B-04 · Prisão: `SetAsync` a cada 10 s por preso:** consumo de orçamento de DataStore; sem `UpdateAsync`.
- **B-05 · Comparação de patente morta:** os scripts de portão em `Workspace` comparam `patente.Value == "[Cb] Cabo"`, mas os valores reais produzidos por `LS` são `"[Cb]"`; o atalho para Cabo nunca funciona.
- **B-06 · Proteção balística inoperante (reavaliado):** `SKP_4` é a zona de acerto (número), então `SKP_4 == 1` não é uma comparação inválida; não é bug por si. A proteção continua inoperante porque `VestProtect`/`HelmetProtect` são 0 por padrão e nada os altera.
- **B-07 · Friendly fire total:** `TeamKill = true` e `TeamDmgMult = 1` em `GameRules.Config`.
- **B-08 · Remotes órfãos:** `Eventos.AbreUIs`, `JoalheriaAlarme`, `Heist_BreakGlass`, `Eventos.Check`; superfície morta que ainda pode ser invocada.
- **B-09 · `ServerBullet` filtra NaN por texto:** `string.find(tostring(v), "nan")` pode ser burlado por outros tipos/objetos e não valida tabelas.
- **B-10 · `ViagemRapidaEvent` sem checagem de tipo:** um `destinoName` não string gera erro no `FindFirstChild`.

---

## ProcessReceipt
Não existe `ProcessReceipt` no jogo e nenhum produto de desenvolvedor é vendido. A monetização é por **game passes** (`MarketplaceService:UserOwnsGamePassAsync` no servidor em `GamepassesService`). Não se aplica, portanto, a vulnerabilidade clássica de recibo não idempotente. Observação: a entrega de itens VIP é feita via `loadingFinished` e `VIP` é reaplicado no respawn; não há recibo por compra de item.

## AntiCheatClient: o que ele realmente protege?
**Nada, no estado atual do código.**
- Depende de `ReplicatedStorage.AntiCheatConfig` e `ReplicatedStorage.AntiCheatRemote`, que **não existem** no DataModel: o script fica preso em `WaitForChild`.
- Mesmo se existissem, ele é um `LocalScript`: pode ser desabilitado/removido pelo jogador; detecta ambiente de executor por `getfenv`/globais (trivialmente contornável), adição de GUIs/scripts e WalkSpeed local.
- Nenhum script do servidor trata as mensagens `EXECUTOR_DETECTED`, `PLAYER_GUI_ADDITION`, `CLIENT_SPEED_HACK` etc. (confirmado por varredura completa do `Source`).
- O que existe de fato é: (a) armadilhas no ACS que dão kick (`Refil`, `Breach`), (b) heurísticas de dano/equipamento que dão kick via webhook, (c) HD Admin como moderação manual, e (d) detecção de fly client-side em `ACS_Framework` ligada a um sistema de ban quebrado (`CDA Revision AC`).

## Dependências
- **Módulos utilizados:** nenhum módulo de segurança central; `TextSafety` cobre apenas texto.
- **Dados consumidos:** argumentos de remotes, atributos server-side, leaderstats, DataStores.

## Integrações
- **Sistemas relacionados:** [[Autoridade do Servidor]], [[Validações]], [[RemoteEvents]], [[RemoteFunctions]], [[Protocolos]].
- **O que acontece se a dependência falhar:** se a API de patente falhar, todos entram como Civil (permissões mínimas); se o DataStore falhar, há kick ou perda silenciosa.

## Implementação
- **Padrão de risco dominante:** confiança em dados do cliente em remotes de alto impacto, ausência de validação de instância/distância e anti-cheat client-side.
- **Limitações conhecidas:** esta auditoria é estática; não mediu exploração real nem comportamento em runtime.

## Estado
Parcial: o jogo tem bons cuidados pontuais (Admin, Prisão textual, PrivateServer, Recrutamento), mas os pontos críticos de combate, portas e economia permanecem abertos.

## Rastreabilidade
- `ServerScriptService.ACS_Server` → `AccessID`, `Damage`, `CalculateDMG`, `Evt.DoorEvent.OnServerEvent`, `Evt.Equip.OnServerEvent`, `Evt.Grenade.OnServerEvent`, `Evt.Refil.OnServerEvent`, `Evt.Breach.OnServerInvoke`, `_G.TempBannedPlayers`.
- `ServerScriptService.PrisaoServer` → `SolicitarAlvo.OnServerEvent`, `prenderJogador`.
- `ServerScriptService.services.SegurarService` → `SegurarEvent.OnServerEvent`/`grab`.
- `ServerScriptService.HeistJoalheriaV2` → `r_HackSubmit.OnServerEvent`, `r_BuyJammer.OnServerEvent`.
- `ServerScriptService.Economia` / `ServerScriptService.CodigosService` → `SetAsync` em `PlayerData`.
- `ReplicatedStorage.CodigosModule` → tabela `Codigos` (`DEVTEST`).
- `StarterPlayer.StarterPlayerScripts.AntiCheatClient` → `require(...AntiCheatConfig)`.
- `ReplicatedStorage.PrivateServer.Config` → `RestrictedTeams`, `TrainingWebhookUrl` (redigido).
- `ServerScriptService.LS` → `API_BASE`, `API_PASSWORD` (redigido).

## Links
[[Autoridade do Servidor]] · [[Validações]] · [[RemoteEvents]] · [[RemoteFunctions]] · [[Eventos Internos]] · [[Protocolos]] · [[Comunicação Cliente-Servidor]]
