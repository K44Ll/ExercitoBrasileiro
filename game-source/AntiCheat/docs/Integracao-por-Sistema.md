# Integração por Sistema

Como cada sistema existente do **Exército Brasileiro [EB]** conversa com `ACMovement`/`ACGrants`.

- **Staging:** `game-source/AntiCheat/src/` (não instalado no Studio nesta rodada).
- **Contratos:** `game-source/AntiCheat/docs/API-Contratos.md` **não existe** ainda; as interfaces públicas estão definidas na seção 1 deste documento e devem ser promovidas para o `API-Contratos.md` quando o coordenador consolidar os módulos.
- **Regra de ouro:** os sistemas legítimos avisam o validador (`grant`/`setState`); o validador nunca decide punição e nunca confia em valor vindo do cliente.

## 1. Contratos públicos

### 1.1 `ACMovement` (`src/ACMovement.lua`)

| Função | Assinatura | Uso |
|---|---|---|
| `start` | `ACMovement.start(player: Player, character: Model?)` | inicia a amostragem do jogador; idempotente. Liga `CharacterAdded` sozinho. |
| `stop` | `ACMovement.stop(player: Player)` | encerra, desconecta e limpa estados/grants. |
| `grant` | `ACMovement.grant(player, motivo: string, duracao: number?, dados: {[string]: any}?)` | delega ao `ACGrants`. |
| `configure` | `ACMovement.configure(overrides: {[string]: any})` | ajusta thresholds; chamar no bootstrap com `ACConfig`. |
| `report` | `ACMovement.report(anomaly)` | contrato da [[Arquitetura do Anti-Cheat]] para anomalias de outras camadas. |
| `setState` / `clearState` | `(player, nome, dado?)` / `(player, nome)` | atalhos para estados de movimento. |
| `getEvidence` / `getEvidenceIds` | `(player)` | últimos 50 `SecurityEvent` / ids para bundle. |
| `getScore` / `isWatched` | `(player)` | pontuação e flag de observação. |
| `getDebugSnapshot` | `(player)` | tabela curta para testes manuais. |

### 1.2 `ACGrants` (`src/ACGrants.lua`)

| Função | Uso |
|---|---|
| `grant(player, reason, duration, data)` | janela de graça genérica (`data.destination`, `data.radius`). |
| `consume(player, position)` | consumida pelo `ACMovement` quando um teleporte acontece. |
| `allowTeleport(player, reason, destination, radius)` | compatível com o antigo `TrustFlags.allowTeleport`. |
| `setState / clearState / hasState / getState / getStateNames / describe` | estados de movimento (ex.: `Preso`, `Carregado`, `Sentado`). |
| `setSpeedAllowance / getSpeedAllowance` | admin `speed`. |
| `setJumpAllowance / getJumpAllowance` | admin `jump`. |
| `setTrusted / isTrusted` | admin/HD Admin: evidência sem mitigação. |
| `reset(player)` | limpa grants/estados/allowances em personagem novo (mantém `trusted`). |
| `clear(player)` | remove o jogador do registro (chamado no `stop`). |
| `prune()` | descarta grants vencidos (chamado pelo loop). |

Atalhos: `spawn`, `fastTravel`, `prison`, `releasePrison`, `adminTeleport`, `adminSpeed`, `adminJump`, `carried`, `dragged`, `releaseHold`, `seat`, `unseat`, `impulse`.

### 1.3 Evidência (`ACEvidence`)

O `ACMovement` monta cada evento com `ACEvidence.TryNew` (quando o módulo está presente) e recebe de volta um `Evidence` **imutável, sanitizado e com hash**:

```luau
{
  schemaVersion = 1, timestamp = 0, userId = 0,
  category = "Movement", source = "ACMovement",
  ruleId = "MOV_SPEED",
  severity = "info" | "low" | "medium" | "high" | "critical",
  confidence = 0.9, -- invariante de servidor
  data = {
    level = "N2", summary = "Speed medido 41.2 limite 28.2",
    measured = 41.2, allowed = 28.2, ratio = 1.46, ping = 0.18,
    state = "Normal", humanoidState = "Running", floor = "Plastic",
    walkSpeed = 24, jumpPower = 50, position = "100.1,12.0,-50.4",
  },
  redacted = true, hash = "1a2b3c4d", ruleVersion = "acmovement-1",
}
```

- Mapeamento de nível para severidade: N0 → `info`, N1 → `low`, N2 → `medium`, N3 → `high`, N4/N5 → `critical`.
- `hash` (DJB2) é a identidade do evento devolvida por `getEvidenceIds`; **não é hash criptográfico**.
- Sem `ACEvidence` no projeto, o `ACMovement` devolve o mesmo formato com `hash = ""` e continua funcionando.
- Regras já registradas no `ACConfig`: `MOV_SPEED`, `MOV_TELEPORT`, `MOV_FLY_SUSPECT`. As demais (`MOV_NOCLIP`, `MOV_BOND`, `MOV_PRISON_ESCAPE`, `MOV_IMPULSE`, `MOV_INTEGRITY`) precisam ser registradas pela Sônia no `ACConfig` - no motor de decisão, regra desconhecida **não pontua**, mas a evidência continua registrada.
- O `ACEevidenceStore` (Paula) ainda não existe no staging: a persistência é feita fora do `ACMovement`, pelo sink configurado no bootstrap.

## 2. Bootstrap (pseudocódigo)

```luau
-- ServerScriptService.AntiCheat.ACBootstrap (a criar)
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

local AntiCheat = ServerScriptService:WaitForChild("AntiCheat")
local ACMovement = require(AntiCheat:WaitForChild("ACMovement"))
local ACGrants = require(AntiCheat:WaitForChild("ACGrants"))
local ACConfig = require(AntiCheat:WaitForChild("ACConfig"))
local ACEventBus = require(AntiCheat:WaitForChild("ACEventBus"))

local bus = ACEventBus.New({ strictYields = true })

ACMovement.configure({
	mode = if ACConfig.enforce then "enforce" else "shadow",
	evidenceSink = function(event)
		bus:Publish(event) -- Evidence já tem category = "Movement"
	end,
	-- metricsSink = function(ruleId) ACMetrics:Increment(ruleId) end, -- quando ACMetrics existir
})

-- start() já liga CharacterAdded; chamar uma vez por jogador basta.
local function startPlayer(player)
	ACMovement.start(player, player.Character)
end
for _, player in Players:GetPlayers() do
	startPlayer(player)
end
Players.PlayerAdded:Connect(startPlayer)
-- PlayerRemoving: o próprio ACMovement.stop é chamado internamente.
```

- `mode = "shadow"` por padrão: só evidência, nenhuma mitigação. Ligar `"enforce"` só na fase de rollout.
- Configuração **no servidor** (`ServerScriptService`/`ServerStorage`), nunca em `ReplicatedStorage`.

## 3. Integração por sistema

### 3.1 `PrisaoServer` (prisão)

**Onde:** em `prenderJogador`, depois de obter `cf` válido e antes de escrever `hrp.CFrame`; na liberação (fim do countdown) e na saída do jogador.

**Pré-requisito:** hoje `getCelaSpawnCFrame` procura `workspace.CelaN`, mas as celas estão em `Workspace.PRISAO.CelaN` → a prisão nem acontece. Corrigir o caminho primeiro (ver [[Prisão]]).

```luau
-- PrisaoServer (servidor)
local ACMovement = require(...)
local ACGrants = require(...)

local function prenderJogador(preso, celaIndex, tempoSegundos, motivo, nomeOficial)
	local cf = getCelaSpawnCFrame(celaIndex)
	if not cf then return end

	if preso:IsA("Player") then
		-- Estado + grant ANTES de mover (destino conhecido).
		ACGrants.prison(preso, cf.Position, 25)
	end

	local char = preso.Character or preso.CharacterAdded:Wait()
	local hrp = char:WaitForChild("HumanoidRootPart", 5)
	if hrp then
		hrp.CFrame = cf * CFrame.new(0, 3, 0)
	end

	iniciarCountdown(preso, celaIndex, tempoSegundos, motivo, nomeOficial)
end

-- No fim do countdown / liberação:
if preso:IsA("Player") then
	ACGrants.releasePrison(preso)
end
```

- **Não** conceder grant sem destino: a cela é conhecida, use `cf.Position`.
- Se o preso sair no meio da pena (`PlayerRemoving`/`CharacterRemoving`), chamar `ACGrants.releasePrison` ou `ACGrants.clearState(preso, "Preso")`.
- O raio padrão (25 studs) permite andar dentro da cela; sair dele gera `MOV_PRISON_ESCAPE` (evidência, sem ban).

### 3.2 `ViagemRapidaServer` (teleporte rápido)

**Onde:** antes do `character:PivotTo`.

```luau
if destinoPart and destinoPart:IsA("BasePart") then
	local character = player.Character
	if character and character.PrimaryPart then
		ACGrants.fastTravel(player, destinoPart.Position)
		character:PivotTo(destinoPart.CFrame * CFrame.new(0, 4, 0))
	end
end
```

- O grant vale 2 s e só é aceito se a posição final estiver a ≤ 40 studs do destino.
- Mantém as validações atuais (time, exclusividade, combat log). Não ampliar o grant para "qualquer teleporte".

### 3.3 `SegurarService` (algemar/carregar)

**Onde:** em `grab` e `release`.

```luau
-- grab(player, targetChar)
local targetPlayer = Players:GetPlayerFromCharacter(targetChar)
if targetPlayer then
	ACGrants.carried(targetPlayer, player) -- estado + vínculo ao portador
end

-- release(player)
local targetChar = holding[player]
if targetChar then
	local targetPlayer = Players:GetPlayerFromCharacter(targetChar)
	if targetPlayer then
		ACGrants.releaseHold(targetPlayer)
	end
end
```

- O `ACMovement` troca a checagem de velocidade por **distância ao portador** (≤ 10 studs) enquanto o estado durar.
- O alvo pode ser NPC (`Model`): nesse caso não há `Player` e o validador não acompanha - o estado é ignorado.
- Bug adjacente (fora do movimento): `release` restaura `WalkSpeed = 16` em vez do valor salvo do ACS.

### 3.4 `AdminService` (comandos de admin)

```luau
-- to / goto / bring
ACGrants.adminTeleport(target, destinationPosition) -- destino = posição final
pRoot.CFrame = tRoot.CFrame * CFrame.new(0, 0, 3)

-- speed / jump
ACGrants.adminSpeed(target, tonumber(extra))
hum.WalkSpeed = spd

-- freeze / thaw
ACGrants.setState(target, "Congelado")
root.Anchored = true
-- thaw:
ACGrants.clearState(target, "Congelado")
root.Anchored = false
```

- `Congelado` é redundante com `Anchored` (o validador já ignora HRP ancorado), mas deixa a intenção explícita.
- Admins conhecidos devem entrar em modo evidência-apenas no bootstrap: `ACGrants.setTrusted(admin, true)`.
- O `speed` do admin é persistente até troca/respawn (`ACGrants.reset` no personagem novo).

### 3.5 ACS (`ACS_Server` + `ACS_Framework`)

**Posturas (agachar/deitar):** em `Evt.Stance.OnServerEvent`, depois da validação existente:

```luau
Evt.Stance.OnServerEvent:Connect(function(player, stance, virar)
	-- ... validações atuais ...
	if stance == 1 then
		ACGrants.setState(player, "Agachado")
		ACGrants.clearState(player, "Deitado")
	elseif stance == 2 then
		ACGrants.setState(player, "Deitado")
		ACGrants.clearState(player, "Agachado")
	else
		ACGrants.clearState(player, "Agachado")
		ACGrants.clearState(player, "Deitado")
	end
	-- ... tweens existentes ...
end)
```

- O valor vem do cliente: só pode **reduzir** o teto. Nunca usá-lo para autorizar velocidade.
- `Injured`, `Collapsed` e `Surrender` já são lidos direto dos atributos do `ACS_Client` pelo `ACMovement`; não precisa integrar.

**Arrasto (`Evt.Drag`):**

```luau
ACGrants.dragged(player2, player)
local ok, err = pcall(function()
	while ... do
		player2.Character.Torso.Anchored = true
		player2.Character.Torso.CFrame = ...
		task.wait()
	end
end)
player2.Character.Torso.Anchored = false
ACGrants.releaseHold(player2)
if not ok then
	warn("[ACS] arrasto falhou:", err)
end
```

- Hoje o arrasto é inócuo (`Collapsed` nunca é setado), mas o loop deixa o `Torso` ancorado se quebrar.

**Detector de fly do cliente:** o `ACS_Framework` dispara `Eventos.Ok:FireServer()` ao ver `BodyGyro/BodyVelocity`; o `CDA Revision AC` tenta banir. Substituir por evidência de servidor: remover o ban e, se quiser manter o sinal, tratar como advisory N0 (`trust ≤ 0,2`), nunca como punição.

### 3.6 Assentos (127 `Seat`, 0 `VehicleSeat`)

- Automático: `Humanoid.Seated` → `ACGrants.seat/unseat`; o `ACMovement` ignora velocidade enquanto sentado e concede 2 s ao levantar.
- Não chamar nada nos scripts de móveis. Se um `VehicleSeat` for adicionado, o estado "Sentado" já cobre; validar o veículo é outro domínio.

### 3.7 Spawn / respawn

- Automático em `ACGrants.spawn` dentro de `bindCharacter` (3 s).
- `MainMenuService` usa `LoadCharacter`; o `CharacterAdded` dispara o grant - nada a fazer.

### 3.8 Impulso (explosões / fling)

```luau
for _, alvo in raioDaExplosao do
	if alvo:IsA("Player") then
		ACGrants.impulse(alvo)
	end
end
```

- O `ACMovement` também classifica automaticamente velocidade > 500 studs/s como `MOV_IMPULSE` (N1, 0 pontos), rebaseando por 1 s.
- Não usar o grant de impulso para "sumir" com o jogador: ele dura no máximo 1 s.

### 3.9 Heist / Torres / Parkour

- Nenhum teleporte foi encontrado no código atual (grep de `CFrame`, `PivotTo`, `TeleportAsync`).
- Se um teleporte for adicionado:

```lua
ACGrants.grant(player, "Heist", 2, { destination = destino, radius = 40 })
```

- O mesmo vale para torres/parkour com checkpoints que movam o personagem.

### 3.10 HD Admin

- O núcleo é externo (`Workspace.HD Admin.Core.MainModule` → `require(3239236979)`), então os comandos que movem jogadores são **desconhecidos**.
- Até existir catálogo: jogadores com rank de admin entram em `setTrusted(player, true)` (evidência sem mitigação) e o falso positivo de teleporte de admin fica registrado para calibração.
- Não integrar o `ACMovement` por dentro do HD Admin.

## 4. Ligação com `ACEvidence` / `ACEventBus` / decisão

O `ACMovement` já chama `ACEvidence.TryNew` internamente quando o módulo existe; o sink recebe o `Evidence` pronto.

```luau
-- Bootstrap (servidor)
local ACEventBus = require(AntiCheat:WaitForChild("ACEventBus"))
local ACDecisionEngine = require(AntiCheat:WaitForChild("ACDecisionEngine"))
local ACConfig = require(AntiCheat:WaitForChild("ACConfig"))

local bus = ACEventBus.New({ strictYields = true })
local engine = ACDecisionEngine.New({
	rules = ACConfig.rules,
	scoring = ACConfig.scoring,
	tiers = ACConfig.tiers,
})

ACMovement.configure({
	evidenceSink = function(event)
		bus:Publish(event)              -- 1) distribui o Evidence
		engine:Observe(event)           -- 2) atualiza a decisão (não pune)
	end,
})

-- Persistência/bundle é da Paula, fora do ACMovement:
local ids = ACMovement.getEvidenceIds(player) -- hashes dos eventos
-- local bundleId = ACEvidenceStore.bundle(player, ids)
```

- O `ACMovement` nunca grava em DataStore e nunca conhece o `ACEvidenceStore`.
- `ACEvidence` devolve tabela congelada: consumidores não devem tentar alterá-la.
- Webhooks e tokens ficam no secret store do servidor - nunca em evidência.
- O `ACMovement` **não** aplica a decisão do `ACDecisionEngine`: a escada interna de mitigação (rubber-band/restrição) é local e reversível; kick/ban pertencem ao `ACActionExecutor`.

## 5. Configuração (defaults do staging)

| Chave | Default | Efeito |
|---|---|---|
| `mode` | `"shadow"` | `"enforce"` liga mitigação |
| `sampleHz` | 10 | frequência de amostragem |
| `windowSeconds` | 0.5 | janela de velocidade |
| `windowsToFlag` | 2 | janelas consecutivas para evento |
| `baseMargin` | 3 | margem em studs/s |
| `pingFactor` / `pingFactorMax` | 0.5 / 0.25 | tolerância de ping |
| `highPing` | 0.4 | acima disso: só evidência |
| `runCap` | 24 | teto base (correr) |
| `teleportMin` / `teleportStudsPerSecond` | 60 / 600 | teleporte |
| `flyUpStuds` / `flyAirSeconds` | 15 / 1.0 | fly |
| `noclipHz` | 2 | raycast de noclip |
| `impulseVelocity` | 500 | classificação de impulso |
| `scoreRubber` / `scoreRestrict` | 6 / 10 | escada de mitigação |
| `restrictSeconds` | 10 | duração da restrição |
| `autoRespawnOnNaN` | true | HRP com posição inválida |

## 6. O que não fazer

1. Não colocar `ACMovement`/`ACGrants` em `ReplicatedStorage` - são de servidor.
2. Não usar `Humanoid.WalkSpeed` como autorização: é valor do cliente.
3. Não conceder grant sem motivo/destino para "resolver" um falso positivo.
4. Não chamar `ACGrants.reset` fora do `bindCharacter`: apaga estados legítimos em uso.
5. Não conectar o anti-cheat a ban automático: o `ACMovement` não tem e não deve ter essa função.
6. Não usar `Eventos.Ok` (CDA) como evidência de servidor.

## 7. Referências de código

- `src/ACMovement.lua` - validador e emissor de evidência.
- `src/ACGrants.lua` - registro de grants/estados.
- `docs/Testes-manuais.md` - cenários de verificação.
- [[Movimento e Autoridade]] - desenho no vault.
- [[Arquitetura do Anti-Cheat]] - contrato de `SecurityEvent` e catálogo de módulos.
- [[Política de Punição]] - níveis N0-N5; o `ACMovement` para em N4 de evidência, sem punir.
- [[Validação de Remotes]] - validação dos remotes que disparam teleportes (viagem, prisão, admin).
