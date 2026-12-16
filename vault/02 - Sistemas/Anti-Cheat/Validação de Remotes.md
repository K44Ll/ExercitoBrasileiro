---
tags: [sistema, anti-cheat, remotes, validação]
status: projeto
---

# Validação de Remotes

Camada central de validação no servidor para todos os remotes do **Exército Brasileiro [EB]**. Este documento é de **projeto** (Rodada 1): nada foi implementado no jogo; o código do anti-cheat só entra no Studio quando o coordenador autorizar.

## Identificação

- **Objetivo:** especificar uma camada única, declarativa e reutilizável que valide todo argumento vindo do cliente antes de qualquer handler, aplique rate limit por jogador e por remote, verifique contexto (distância, estado, permissão) e garanta idempotência nas operações de economia.
- **Localização (instâncias):**
  - Remotes no Edit: `ReplicatedStorage.LoadingFinished`, `ReplicatedStorage.TorreEvent`, `ReplicatedStorage.Eventos` (21 `RemoteEvent` + 1 `RemoteFunction`), `ReplicatedStorage.PrisaoRemotes` (6 `RemoteEvent`), `ReplicatedStorage.ACS_Engine.Events` (18 `RemoteEvent` + 3 `RemoteFunction`; `NVG` é `BindableEvent`).
  - Handlers: `ServerScriptService` (scripts avulsos) e `ServerScriptService.services` (serviços Knit).
- **Arquivos/scripts envolvidos (lidos nesta rodada):** `ServerScriptService.ACS_Server`, `AdminService`, `PrisaoServer`, `TorreServer`, `ViagemRapidaServer`, `HeistJoalheriaV2`, `PrivateServerService`, `CodigosService`, `MainMenuService`, `KaliShopService`, `ArmarioService`, `CDA Revision AC`, `LS` (trecho do handler `EnviarDevice`), `services.MoneyService`, `services.PatenteService`, `services.GamepassesService`, `services.SegurarService`, `services.KillLogService`, `Gamepasses.radioconfig`, `ReplicatedStorage.PrivateServer.Config`, `ReplicatedStorage.Armas.FN FAL.ACS_Settings`, `ServerStorage.Prisão.ToolClient`, `StarterGui.Prancheta.PranchetaManager`, `StarterPlayer.StarterPlayerScripts.PrivateServerClient` (estrutura e pontos de `InvokeServer`).
- **Método:** `search_game_tree` (`datamodel_type: "Edit"`) por classe `RemoteEvent`/`RemoteFunction`/`UnreliableRemoteEvent`; `script_grep` para `OnServerEvent`, `OnServerInvoke`, `FireServer`, `InvokeServer`, `FireAllClients`; leitura integral dos handlers listados. Nenhum playtest, nenhuma alteração no DataModel.

### Contagem confirmada no DataModel (Edit)

| Categoria | Quantidade | Evidência |
|---|---|---|
| Remotes totais | **51** | 47 `RemoteEvent` + 4 `RemoteFunction` (varredura por classe) |
| Handlers de entrada (cliente → servidor) | **38** | 35 `RemoteEvent` com `OnServerEvent` + 3 `RemoteFunction` com `OnServerInvoke` |
| Remotes só de saída / sem handler de entrada | **13** | 12 canais de saída + `Eventos.Check` (RF órfã) |
| Criados em runtime | 7+ | `ResgataCode`, `CodeResult`, `CompraArmaKali`, `CompraArmaKaliResult`, `PrivateServer.Events.CreateServer`, `JoinServer`, `RecrutamentoChatGate`; mais os remotes do Knit (`MoneyService`) e do HD Admin |
| `UnreliableRemoteEvent` | **0** | nenhum no DataModel |

A classificação de gravidade dos 38 handlers de entrada (julgamento desta análise, com base na evidência da tabela adiante): **1 crítica, 4 altas, 26 médias, 7 baixas**.

> Convenção: "cliente" é qualquer jogador, inclusive explorador. O primeiro parâmetro de todo handler (`player`) é preenchido pela engine e não pode ser forjado; **todos os demais são `unknown` até prova em contrário**.

---

## Funcionamento

### 1. Princípios do desenho

1. **O servidor decide.** O cliente envia *intenção* ("cliquei na porta", "soltei o gatilho"), nunca *resultado* ("abri a porta", "dei 50 de dano", "me dê 100 de dinheiro").
2. **Schema antes de lógica.** Nenhum handler roda antes de o schema do remote aprovar tipo, faixa, finitude e instâncias permitidas.
3. **Validar o contexto, não só o argumento.** Tipo certo com porta errada, alvo longe ou jogador morto continua sendo cheat.
4. **Rate limit em tudo.** Token bucket por jogador+remote e um orçamento global por jogador.
5. **Mitigação silenciosa.** A rejeição descarta a chamada; punição só com evidência acumulada e política do time (ver [[Manual da Equipe]]).
6. **Idempotência na economia.** Operação repetida não paga duas vezes; o servidor deriva a operação do próprio estado.
7. **Falhar fechado no sensível.** Economia, estado e permissão: sem schema válido, não executa. Efeitos cosméticos: no pior caso, descarta.
8. **Compatibilidade primeiro.** Nomes de remotes, formatos de resposta e fluxos legítimos (incluindo NPCs e mobile) permanecem iguais.

### 2. Arquitetura da camada

```mermaid
flowchart TD
    subgraph Cliente["Cliente (não confiável)"]
        LC["LocalScripts · Tools · ACS_Framework"]
    end

    subgraph RS["ReplicatedStorage (replicado)"]
        RE["RemoteEvents (47)"]
        RF["RemoteFunctions (4)"]
    end

    subgraph SSS["ServerScriptService (servidor)"]
        REG["Registro de schemas<br/>RemoteGuard"]
        RL["Rate limiter<br/>bucket por jogador+remote"]
        CX["Checagens de contexto<br/>distância · estado · permissão"]
        EC["Economia idempotente<br/>recibos + mutação atômica"]
        EV["Evidência<br/>fila em memória → logs"]
        H1["ACS_Server"]
        H2["PrisaoServer"]
        H3["HeistJoalheriaV2"]
        H4["AdminService · TorreServer · ViagemRapidaServer · ..."]
    end

    LC -->|FireServer / InvokeServer| RE
    LC --> RF
    RE --> REG
    RF --> REG
    REG --> RL
    REG --> CX
    REG -->|"args saneados"| H1
    REG --> H2
    REG --> H3
    REG --> H4
    H3 --> EC
    REG --> EV
```

Regra de ouro da arquitetura: **o guard é o único dono de `OnServerEvent`/`OnServerInvoke` desses remotes**. Os handlers atuais deixam de se conectar diretamente; o corpo deles vira callback registrado no guard (ver §7).

### 3. Schema por remote

```luau
type Spec = {
	key: string,                       -- id estável: "acs.damage", "prisao.solicitarAlvo"
	remote: RemoteEvent | RemoteFunction,
	kind: "Event" | "Function",
	direction: "in" | "out" | "inert",  -- só "in" ganha handler; "out"/"inert" ganham honeypot
	maxArgs: number,                   -- aridade estrita: argumento a mais = rejeição
	args: { Validator },               -- um validador por posição
	rate: { burst: number, perSecond: number },          -- por jogador+remote
	globalRate: { burst: number, perSecond: number }?,   -- orçamento do jogador em todos
	maxConcurrent: number?,            -- RemoteFunction: invocações simultâneas
	context: ((player: Player, args: { any }) -> (boolean, string?))?,
	enforce: boolean,                  -- false = modo sombra (só registra)
}
```

Campos de schema que **não** existem e não devem existir: `trustedClient`, `secretCode`, `skipValidation`. O "código de acesso" do ACS (`ACS_0.."-"..UserId`) não é segredo (ver [[Vulnerabilidades Potenciais]] C-02) e não substitui nenhuma validação.

### 4. Validadores

| Validador | Aceita | Rejeita |
|---|---|---|
| `T.number(min, max)` | `number` finito dentro da faixa | `NaN`, `+inf`, `-inf`, string numérica, fora da faixa |
| `T.integer(min, max)` | inteiro finito na faixa | `1.5`, `NaN` |
| `T.string(maxLen, pattern?)` | string UTF-8 válida até `maxLen` | não-string, longa demais, fora do padrão, UTF-8 inválido |
| `T.boolean()` | `boolean` | `0/1`, `"true"` |
| `T.enumOf(set)` | chave exata do conjunto | qualquer outro valor |
| `T.vector3(maxMag)` | `Vector3` com componentes finitos e magnitude ≤ máx | `NaN`, `inf`, magnitude absurda |
| `T.cframe(maxTranslation)` | `CFrame` com translação finita e limitada | `NaN`, `inf` |
| `T.color3()` | `Color3` | tabela disfarçada |
| `T.instanceOf(class, container?)` | `Instance` real (`typeof == "Instance"`), classe e ancestralidade | tabela que imita instância, instância fora do contêiner |
| `T.instanceIn(container)` | `Instance` real descendente de um contêiner confiável | instância de fora |
| `T.player()` | `Player` presente em `Players` | nome string, `Model`, jogador de outro servidor |
| `T.humanoidOfPlayer()` | `Humanoid` de um personagem de jogador válido | `Humanoid` de NPC, instância arbitrária |
| `T.toolOwned()` | `Tool` no `Backpack`/personagem do jogador |
| `T.tableOf(schema, maxKeys)` | tabela só com chaves da whitelist, tamanho limitado | chave extra, tabela enorme, aninhamento profundo |
| `T.optional(v)` | `nil` ou `v` |
| `T.none()` | ausência de argumento | qualquer argumento |

Notas: `typeof` (não `type`) é obrigatório para separar `Instance` de tabela; `math.isfinite` é obrigatório antes de qualquer comparação de faixa (`NaN` falha em toda comparação); `utf8.len` cobre strings que o DataStore recusaria.

### 5. Rate limit

- **Token bucket** por `(UserId, remoteKey)` com `capacity = burst` e recarga `perSecond`; um balde global `(UserId, "*")` limita o total do jogador.
- Limpeza dos baldes no `PlayerRemoving` (evita vazar chaves de `Player`).
- **Violação não pune sozinha:** a chamada é descartada e um `score` com decaimento é somado; punição só entra no funil de evidência do time (ver [[Manual da Equipe]]).
- **Budgets propostos (calibrar em modo sombra):**

| Classe | Exemplos | Burst | Recarga |
|---|---|---|---|
| Global do jogador | todos os remotes | 60 | 30/s |
| Visual quente (relay) | `HitEffect`, `GunStance`, `SVLaser`, `ServerBullet` | 40 | 20/s |
| Tiro | `Atirar`, `Damage` | 12 | 12/s (cadência da arma) |
| Interação | `DoorEvent`, `Equip`, `SolicitarAlvo`, `SegurarEvent` | 4 | 2/s |
| Estado raro | `TorreEvent`, `LoadingFinished`, `MainMenuEvent` | 1 | 0,2/s (1 a cada 5 s) |
| Economia/compra | `Heist_BuyJammer`, `Heist_BuyFAL`, `Heist_SellJewels`, `CompraArmaKali` | 1 | 0,2/s |
| Texto/permissão | `AdminEvent`, `ConfirmarPrisao`, `ResgataCode`, `SendPix` | 1 | 30 s (mantém o existente) |

- `RemoteFunction`: além do rate, limitar **invocações concorrentes** por jogador (cada `InvokeServer` abre uma thread no servidor); estourou, retorna `nil` sem trabalho.

### 6. Checagens de contexto

| Checagem | Onde se aplica | Implementação |
|---|---|---|
| **Vivo** | combate, prisão, equipar, segurar | `Character` + `Humanoid.Health > 0` |
| **Distância** | porta, prisão, segurar, heist, loja, viagem | `HRP`↔alvo ≤ `máx + ping×35×2` (tolerância de latência; `player:GetNetworkPing()` é público só para o próprio) |
| **Permissão** | admin, oficial, ladrão, ferramenta | `leaderstats.Patente`/time/IDs, estado do heist, `Tool` equipada — sempre no servidor |
| **Estado** | menu, viagem, heist, prisão | não preso, não algemado, não `Collapsed`, não em combate, não em assalto |
| **Alvo do servidor** | prisão, heist, economia | o alvo final vem de tabela pendente do servidor, nunca do cliente |
| **Posse** | arma ACS, chave de porta | `Tool` no personagem; chave resolvida por `Door.RequiresKey.Value`, não pelo cliente |

### 7. Idempotência de economia

Regras:
1. O remote **nunca** recebe valor monetário do cliente; recebe intenção (`"vender joias"`, `"comprar jammer"`).
2. A `opKey` é derivada do estado do servidor (ex.: `("heist.sell:%d:%d"):format(userId, joiasAtuais)`) ou de um token de uso único criado quando o `ProximityPrompt` dispara no servidor. `opKey` vinda do cliente não serve (replay).
3. Recibo em memória com TTL: repetiu a `opKey`, retorna o resultado anterior sem reaplicar.
4. Leitura → cálculo → débito/crédito **no mesmo frame, sem yield**.
5. Persistência com `UpdateAsync` + versão; proibido `SetAsync` concorrente entre `Economia` e `CodigosService` (ver [[Vulnerabilidades Potenciais]] A-04).
6. Compra: verificar saldo e existência do item **antes** de cobrar; cobrar e entregar juntos.

### 8. Wrapper reutilizável (pseudocódigo Luau)

> Esboço de projeto. Não é o código final e não foi inserido no jogo.

```luau
--!strict
-- ServerScriptService/AntiCheat/RemoteGuard.luau (projeto)
-- Registro central: schema → rate limit → contexto → handler saneado → evidência.

local Players = game:GetService("Players")
local Evidence = require(script.Parent.Evidence) -- projeto: integra com [[Logs e Auditoria]]

type Ctx = { player: Player }
type Validator = (value: unknown, ctx: Ctx) -> (boolean, any?)
type Predicate = (player: Player, args: { any }) -> (boolean, string?)

type Bucket = { tokens: number, last: number, capacity: number, rate: number }

type Spec = {
	key: string,
	remote: Instance, -- RemoteEvent | RemoteFunction
	kind: "Event" | "Function",
	maxArgs: number,
	args: { Validator },
	rate: { burst: number, perSecond: number },
	globalRate: { burst: number, perSecond: number }?,
	context: Predicate?,
	enforce: boolean,
	inner: ((Player, ...any) -> any)?,
}

local Guard = {}
local specs: { [string]: Spec } = {}
local buckets: { [string]: Bucket } = {}
local violations: { [string]: { score: number, last: number } } = {}

-- ── Rate limit ────────────────────────────────────────────────
function Guard.allow(player: Player, key: string, cfg: { burst: number, perSecond: number }): boolean
	local bucketKey = player.UserId .. ":" .. key
	local now = os.clock()
	local b = buckets[bucketKey]
	if not b then
		buckets[bucketKey] = { tokens = cfg.burst, last = now, capacity = cfg.burst, rate = cfg.perSecond }
	else
		b.tokens = math.min(b.capacity, b.tokens + (now - b.last) * b.rate)
		b.last = now
	end
	local b2 = buckets[bucketKey]
	if b2.tokens < 1 then return false end
	b2.tokens -= 1
	return true
end

-- ── Evidência: nunca chuta em uma única falha ────────────────
local function recordReject(spec: Spec, player: Player, reason: string)
	local key = player.UserId .. ":" .. spec.key
	local v = violations[key] or { score = 0, last = 0 }
	local now = os.clock()
	v.score = math.max(0, v.score - (now - v.last) * 0.1) + 1
	v.last = now
	violations[key] = v
	Evidence.record(player, spec.key, reason, v.score) -- fila em memória; flush periódico
end

-- ── Registro ─────────────────────────────────────────────────
function Guard.register(spec: Spec, inner: (Player, ...any) -> any)
	assert(specs[spec.key] == nil, "schema duplicado: " .. spec.key)
	spec.inner = inner
	specs[spec.key] = spec
end

-- ── Triagem ──────────────────────────────────────────────────
local function validateArgs(spec: Spec, player: Player, raw: { any }): (boolean, { any }?, string?)
	if raw.n > spec.maxArgs then return false, nil, "arity" end
	local clean = table.pack()
	local ctx = { player = player }
	for i, validator in spec.args do
		local ok, value = validator(raw[i], ctx)
		if not ok then return false, nil, "arg-" .. i end
		clean[i] = value
	end
	clean.n = #spec.args
	return true, clean, nil
end

function Guard.screen(spec: Spec, player: Player, raw: { any }): (boolean, { any }?, string?)
	-- O primeiro parâmetro é sempre o Player real, preenchido pela engine.
	if typeof(player) ~= "Instance" or not player:IsA("Player") then return false, nil, "not-player" end
	if not Guard.allow(player, spec.key, spec.rate) then return false, nil, "rate" end
	if spec.globalRate and not Guard.allow(player, "*", spec.globalRate) then return false, nil, "global-rate" end
	local ok, clean, reason = validateArgs(spec, player, raw)
	if not ok then return false, nil, reason end
	if spec.context then
		local pass, ctxReason = spec.context(player, clean :: any)
		if not pass then return false, nil, ctxReason or "context" end
	end
	return true, clean, nil
end

-- ── Despacho ────────────────────────────────────────────────
local function dispatch(spec: Spec, player: Player, raw: { any }): any
	local ok, clean, reason = Guard.screen(spec, player, raw)
	if not ok then
		recordReject(spec, player, reason :: string)
		if spec.enforce then return nil end -- mitiga só depois de calibrar
	else
		raw = clean :: any -- handler recebe a cópia validada
	end
	if not spec.inner then return nil end
	return spec.inner(player, table.unpack(raw, 1, raw.n))
end

function Guard.start()
	for _, spec in specs do
		if spec.kind == "Event" then
			(spec.remote :: RemoteEvent).OnServerEvent:Connect(function(player, ...)
				dispatch(spec, player, table.pack(...))
			end)
		else
			(spec.remote :: RemoteFunction).OnServerInvoke = function(player, ...)
				return dispatch(spec, player, table.pack(...))
			end
		end
	end
end

Players.PlayerRemoving:Connect(function(player)
	local prefix = player.UserId .. ":"
	for key in buckets do
		if string.sub(key, 1, #prefix) == prefix then buckets[key] = nil end
	end
end)

return Guard
```

#### Validadores (mesmo módulo ou `RemoteGuard/Validators.luau`)

```luau
local T = {}

function T.number(min: number, max: number, integer: boolean?): Validator
	return function(v)
		if typeof(v) ~= "number" or not math.isfinite(v) then return false end
		if v < min or v > max then return false end
		if integer and v ~= math.floor(v) then return false end
		return true, v
	end
end

function T.string(maxLen: number, pattern: string?): Validator
	return function(v)
		if typeof(v) ~= "string" or #v > maxLen then return false end
		if utf8.len(v) == nil then return false end -- UTF-8 inválido
		if pattern and not string.match(v, pattern) then return false end
		return true, v
	end
end

function T.enumOf(set: { [any]: any }): Validator
	return function(v)
		if set[v] == nil then return false end
		return true, v
	end
end

function T.vector3(maxMag: number): Validator
	return function(v)
		if typeof(v) ~= "Vector3" then return false end
		if not (math.isfinite(v.X) and math.isfinite(v.Y) and math.isfinite(v.Z)) then return false end
		if v.Magnitude > maxMag then return false end
		return true, v
	end
end

function T.cframe(maxTranslation: number): Validator
	return function(v)
		if typeof(v) ~= "CFrame" then return false end
		local p = v.Position
		if not (math.isfinite(p.X) and math.isfinite(p.Y) and math.isfinite(p.Z)) then return false end
		if p.Magnitude > maxTranslation then return false end
		return true, v
	end
end

function T.instanceOf(className: string, container: Instance?): Validator
	return function(v)
		if typeof(v) ~= "Instance" or not v:IsA(className) then return false end
		if container and not v:IsDescendantOf(container) then return false end
		return true, v
	end
end

function T.player(): Validator
	return function(v)
		if typeof(v) ~= "Instance" or not v:IsA("Player") then return false end
		if v.Parent ~= Players then return false end
		return true, v
	end
end

function T.toolOwned(): Validator
	return function(v, ctx)
		if typeof(v) ~= "Instance" or not v:IsA("Tool") then return false end
		local char = ctx.player.Character
		local backpack = ctx.player:FindFirstChildOfClass("Backpack")
		if not (char and v:IsDescendantOf(char)) and not (backpack and v:IsDescendantOf(backpack)) then
			return false
		end
		return true, v
	end
end

function T.tableOf(schema: { [string]: Validator }, maxKeys: number): Validator
	return function(v, ctx)
		if typeof(v) ~= "table" then return false end
		local count, clean = 0, {}
		for k, val in v do
			count += 1
			if count > maxKeys then return false end
			local validator = schema[k]
			if not validator then return false end -- chave fora da whitelist
			local ok, cleaned = validator(val, ctx)
			if not ok then return false end
			clean[k] = cleaned
		end
		return true, clean
	end
end

return T
```

#### Registro de exemplo: porta

```luau
Guard.register({
	key = "acs.doorEvent",
	remote = Evt.DoorEvent,
	kind = "Event",
	maxArgs = 3,
	args = {
		T.instanceIn(ACS_Workspace.Doors), -- só portas do servidor
		T.integer(1, 4),                   -- Mode
		T.optional(T.string(64)),          -- Key (ignorada; o servidor resolve RequiresKey)
	},
	rate = { burst = 4, perSecond = 2 },
	globalRate = { burst = 60, perSecond = 30 },
	context = function(player, args)
		if not Perm.alive(player) then return false, "dead" end
		if not Near.playerToInstance(player, args[1], 12) then return false, "distance" end
		return Perm.doorAllowed(player, args[1], args[2])
	end,
	enforce = false, -- começa em modo sombra
}, function(player, door, mode, key)
	-- corpo atual do handler, inalterado em regra de negócio
end)
```

#### Registro de exemplo: economia idempotente

```luau
local sellReceipts: { [string]: number } = {} -- opKey → expiração

Guard.register({
	key = "heist.sellJewels",
	remote = r_SellJewels,
	kind = "Event",
	maxArgs = 0,
	args = {},
	rate = { burst = 1, perSecond = 0.2 }, -- ~1 a cada 5 s
	globalRate = { burst = 60, perSecond = 30 },
	context = function(player)
		if not Near.playerToPart(player, Workspace.Joalheria.Venda, 12) then return false, "distance" end
		if (player:GetAttribute("Joias") or 0) <= 0 then return false, "no-jewels" end
		return true
	end,
	enforce = false,
}, function(player)
	local joias = player:GetAttribute("Joias") or 0
	local opKey = ("heist.sell:%d:%d"):format(player.UserId, joias) -- derivada do servidor
	local now = os.clock()
	if sellReceipts[opKey] and sellReceipts[opKey] > now then return end -- replay
	sellReceipts[opKey] = now + 10

	local total = 0
	for _ = 1, joias do total += math.random(1000, 3000) end

	-- leitura + mutação no mesmo frame, sem yield
	player:SetAttribute("Joias", 0)
	local dinheiro = player:FindFirstChild("Economia"):FindFirstChild("Dinheiro")
	dinheiro.Value += total
	-- persistir depois com UpdateAsync versionado (ver [[Autoridade do Servidor]])
end)
```

### 9. Migração dos handlers atuais (sem quebrar o fluxo legítimo)

```mermaid
sequenceDiagram
    participant C as Cliente (não confiável)
    participant R as Remote
    participant G as RemoteGuard
    participant H as Handler atual
    participant E as Evidência
    C->>R: FireServer(args)
    R->>G: OnServerEvent(player, args)
    G->>G: rate limit
    G->>G: schema (tipo · faixa · finito · instância)
    G->>G: contexto (distância · estado · permissão)
    alt inválido
        G->>E: rejeição (motivo, score)
        G-->>C: silêncio (sem resposta)
        Note over G: modo sombra: segue com args originais
    else válido
        G->>H: args saneados
        H->>H: regra de negócio (idempotente)
        H-->>C: resposta (só em RemoteFunction / canal de resposta)
    end
```

Fases:
1. **Fase 0 — Censo e sombra.** Registrar os 38 handlers com `enforce = false`; comparar rejeições com jogadas reais durante 1–2 semanas de dados. Nada muda para o jogador.
2. **Fase 1 — Relays cosméticos.** `HitEffect`, `GunStance`, `SVLaser`, `SVFlash`, `HeadRot`, `Atirar`, `ServerBullet`, `Whizz`, `Suppression`, `Stance`. Menor risco de quebrar gameplay.
3. **Fase 2 — Interação e permissão.** `DoorEvent`, `SegurarEvent`, `PrisaoRemotes`, `ViagemRapidaEvent`, `TorreEvent`, `MainMenuEvent`, `LoadingFinished`, `EnviarDevice`, `RadioAction`, `ArmarioEvent`.
4. **Fase 3 — Economia e heist.** `Heist_*`, `CompraArmaKali`, `SendPix` com recibos de idempotência.
5. **Fase 4 — Combate.** `Damage`, `Grenade`, `Equip` com reconstrução no servidor (depende do desenho de [[Autoridade do Servidor]]/movimento).
6. **Fase 5 — Armadilhas viram evidência.** `Refil`/`Breach`/`Ok`: parar de chutar por um evento; alimentar o score.

Regras de compatibilidade:
- Manter os nomes e a direção dos remotes; não renomear nem trocar `RemoteEvent` por `RemoteFunction`.
- Manter os formatos de resposta (`FireClient(player, "Result", payload)`, retornos `(bool, msg)` e `{ success, error, code }`).
- `AcessId` continua devolvendo `ACS_0` (o cliente depende disso) mesmo que o valor não seja segredo.
- `Damage` continua retornando `nil` (o cliente não usa o retorno).
- Preservar NPCs: `SolicitarAlvo` aceita `Model` de NPC por allowlist explícita, não qualquer `Model`.
- Preservar mobile: `PranchetaManager` é UI local sem remotes (confirmado); nada da camada toca nela.
- Rejeitar no `RemoteEvent` em silêncio; em `RemoteFunction`, devolver `nil` ou o formato de erro que o cliente já trata.
- Flag `enforce` por remote: rollback sem editar handler.
- Tolerância de latência nas checagens de distância; nunca medir contra a posição do cliente.

---

## Matriz remote por remote

Legenda de risco: **C** crítica · **A** alta · **M** média · **B** baixa · **I** inerte/sem handler de entrada.
"Direção" é a do fluxo legítimo: `C→S` entrada, `S→C` saída.

### ACS_Engine.Events (`ReplicatedStorage.ACS_Engine.Events`)

| Remote | Direção | Args legítimos | Risco hoje | Regra recomendada |
|---|---|---|---|---|
| `AcessId` (RF) | C→S | `userId: number` | **M** — devolve o GUID que não é segredo (C-02) | Inteiro igual a `player.UserId` (já faz); 1/5 s; parar de tratar o retorno como segredo |
| `Damage` (RF) | C→S | Tool, Humanoid, distância, membro, `WeaponData`, `ModTable`, flag e dano de auto-dano, código | **C** — vítima, membro, distância e multiplicadores vêm do cliente (C-01) | Reconstruir no servidor: raycast da arma, linha de visão, alcance da arma, membro pelo `HitPart`, **ignorar `WeaponData`/`ModTable` do cliente** (usar `ACS_Settings` do servidor); auto-dano só em si mesmo, 0..100 e finito; 12/s |
| `Breach` (RF) | C→S | qualquer | **M** — armadilha chuta o HUD legítimo (M-15) | Só evidência; corrigir/remover o botão do HUD antes; `maxArgs` e registro do motivo |
| `Surrender` | C→S | `Victim: Player?` | **B** — limpa rendição alheia (B-01) | `Victim` `nil` ou `Player`; só alterna a própria rendição; limpar terceiro exige vítima rendida e ≤10 studs; 1/s |
| `SVFlash` | C→S relay | `Arma: Tool`, `bool` | **M** — relay sem validação | `Tool` do personagem; booleano; 2/s; efeito só na própria arma |
| `Atirar` | C→S relay | `Tool`, `bool`, `bool` | **M** — qualquer um toca som de tiro | `Tool` no personagem; booleanos; ≤ cadência (`ShootRate`) |
| `ServerBullet` | C→S relay | `Vector3`, `Vector3`, tabela, tabela | **A** — filtro textual de NaN; tabelas arbitrárias para todos | `Vector3` finitos com bounds; direção normalizada; tabelas com whitelist numérica; 20/s |
| `DoorEvent` | C→S | `Door: Instance`, `Mode: 1..4`, `Key: string?` | **A** — porta, modo e chave do cliente (A-01) | `Door` descendente de `ACS_WorkSpace.Doors`; `Mode` enum; distância ≤12; chave resolvida pelo servidor; `Mode 4` só com ferramenta de breach e hold; 2/s |
| `Equip` | C→S | `Tool`, `Mode 1/2`, `Settings: table`, `Anim: table` | **M** — tabelas do cliente aplicadas no servidor (M-02) | `Mode` enum; `Tool` do personagem; schema de `Settings`/`Anim` (nomes de `AttModels`, CFrames finitos e limitados); 1/s; limpar no death |
| `Refil` | C→S honeypot | `Value`, `number` | **M** — chuta em uma única tentativa | Não chutar de primeira; registrar evidência; sem args legítimos |
| `Grenade` | C→S | `Tool`, `WeaponData`, `CFrame`, `LookVector`, `Power`, código | **M** — posição/força sem limite (M-01) | CFrame finito a ≤25 studs do personagem; LookVector unitário; `Power` 0..150; `Tool` do personagem; 1/s |
| `HeadRot` | C→S relay | `CFrame` | **M** — sem emissor legítimo; relay para todos | Desligar a conexão (não há cliente legítimo) ou validar CFrame finito; 10/s |
| `HitEffect` | C→S relay | `Vector3`, `Instance`, `Vector3`, `EnumMaterial`, tabela | **M** — efeito arbitrário em todos | Posição finita com bounds; `HitPart` `BasePart` no Workspace; normal unitária; material enum; settings whitelist; 20/s |
| `Stance` | C→S | `Stance: number`, `Virar: number` | **B** | Inteiro 0..2; `Virar` ∈ {-1, 0, 1}; 4/s |
| `Suppression` | C→S → S→C | `Victim`, `Mode`, `Intensity`, `Time` | **M** — vítima e tempo arbitrários (M-03) | `Victim` `Player`; `Mode` enum; `Intensity` 0..1 finito; `Time` 0..5; 5/s |
| `GunStance` | C→S relay | `stance: number`, `Data: table` | **M** — tabela arbitrária para todos | `stance` whitelist; `Data` com schema (CFrames finitos); 10/s |
| `Whizz` | C→S → S→C | `Victim` | **M** — qualquer instância, sem rate (M-03) | `Victim` `Player`; 5/s |
| `Squad` | C→S | `string` | **B** (bem validado) | Manter whitelist e 30 s |
| `SVLaser` | C→S relay | `Vector3?`, `Modo`, `Color3?`, `bool`, `Tool` | **M** — cria partes no servidor para todos | Posição finita/bounds ou `nil`; `Modo` enum; `Cor` Color3 ou `nil`; `Tool` do personagem; 10/s; limitar partes por jogador |
| `Drag` | C→S | `Victim: Instance?` | **B** — código morto (`Collapsed` nunca é setado) | `Player` ou `nil`; ≤5 studs; só `Collapsed`; 1/s |
| `CombatLog` | S→C | — | **I** — saída | Honeypot se um cliente der `FireServer` |
| `NVG` (BindableEvent) | servidor | — | **I** | Não é remote; não entra no guard |

### Eventos (`ReplicatedStorage.Eventos`)

| Remote | Direção | Args legítimos | Risco hoje | Regra recomendada |
|---|---|---|---|---|
| `AbreUIs` | S→C | — | **I** — órfão | Não conectar; `FireServer` = sinal de honeypot |
| `Ok` | C→S | nenhum | **M** — handler quebrado (`plr.Banned` não existe) e spammável | `maxArgs 0`; 1/5 s; só evidência; nunca banir por um evento |
| `Check` (RF) | nenhuma | — | **I** — órfã; um invoke trava o cliente | Remover ou responder `nil` com rate limit |
| `ID` | C→S fallback | `id: string/number` | **B** — bom (dígitos ≤20, 30 s) | Manter; sem emissor legítimo → tratar como honeypot |
| `ArmarioEvent` | C→S e S→C | `action: string`, `data: string?` | **M** — `action` não é tipada; debounce 0,5 s | `action` enum {Equip, Add, Sync}; `data` string ≤64 ou `nil`; 4/s; exigir personagem |
| `AdminEvent` | C→S | `cmd`, `target`, `extra?` | **M** — `extra` numérico sem faixa em speed/jump | Manter whitelist/regex/cooldown; `speed` 0..500 e `jump` 0..500 finitos; admin só por ID/rank do servidor |
| `EnviarDevice` | C→S | `device` | **B** — whitelist M/P/C; sem rate | Enum; 1/5 s; idempotente por sessão |
| `MainMenuEvent` | C→S | `"Play"` | **M** — respawn forçado a cada 4 s (M-04) | `action` enum {"Play"}; 1/15 s; bloquear se preso, em heist ou algemado; só quando o menu é esperado |
| `SegurarEvent` | C→S | `"Toggle"`, Player ou Model | **A** — sem permissão, distância ou tool (A-02) | `Tool` equipada; alvo `Player` ou personagem no Workspace; ≤8 studs; patente/time permitidos; 1/2 s; hold máximo 30 s |
| `RadioAction` | C→S | `action`, `value?` | **M** — asset arbitrário; ações sem rate (M-11) | `action` enum; `Play` dígitos ≤20 + 30 s; `Volume`/`Speed` ∈ {1,2,3}; `Pause/Hide/Show` sem args; 2/s |
| `KillFeedEvent` | S→C | — | **I** — saída | Honeypot se `FireServer` |
| `ViagemRapidaEvent` | C→S | `destinoName` | **M** — sem tipo nem cooldown (B-10) | String ≤64; allowlist do servidor; vivo; 5 s; manter time/`ExclusiveTeam`/combate; bloquear se preso |
| `JoalheriaAlarme` | S→C | — | **I** — órfão | Honeypot |
| `Heist_HackStart` | S→C | — | **I** — saída | Honeypot |
| `Heist_HackSubmit` | C→S | `success: boolean` | **A** — cliente decide o hack (A-03) | Desafio gerado no servidor; cliente envia a resposta (string); validar resposta/tempo; só ladrões; 2/s |
| `Heist_BreakGlass` | S→C | — | **I** — órfão | Honeypot |
| `Heist_BuyJammer` | C→S | nenhum | **M** — sem proximidade; cobra antes de checar item (M-10) | Proximidade; 5 s; item existe antes de cobrar; máximo 1; atômico |
| `Heist_SellJewels` | C→S | nenhum | **M** — sem checagem de local; não atômico | Joias > 0; zona de venda; 5 s; payout atômico; `opKey` do servidor |
| `Heist_Alarm` | S→C | — | **I** — saída | Honeypot |
| `Heist_HUD` | S→C | — | **I** — saída | Honeypot |
| `Heist_Notification` | S→C | — | **I** — saída | Honeypot |
| `Heist_BuyFAL` | C→S | nenhum | **M** — duplica arma; sem proximidade (M-10) | Proximidade; 5 s; não possuir; atômico |

### Prisão (`ReplicatedStorage.PrisaoRemotes`)

| Remote | Direção | Args legítimos | Risco hoje | Regra recomendada |
|---|---|---|---|---|
| `AbrirGUI` | S→C | — | **I** | Honeypot |
| `ConfirmarPrisao` | C→S | `motivo: string`, `tempoMinutos: number/string` | **M** — alvo pode ser `Model`; sem distância | Pendência só de `Player`; motivo ≤100; tempo finito 1..60; 30 s; revalidar distância |
| `CancelarPrisao` | C→S | nenhum | **B** | `maxArgs 0`; `isOficial` |
| `UpdateCountdown` | S→C | — | **I** | Honeypot |
| `LiberarPreso` | S→C | — | **I** | Honeypot |
| `SolicitarAlvo` | C→S | `alvo: Player` ou `Model` de NPC | **A** — qualquer `Model`, sem distância (A-06) | `Player` do servidor; `Model` só NPC com `Humanoid` no Workspace e que não seja personagem de jogador; ≤15 studs; `Tool` equipada; 2/s; nunca o próprio |

### Topo do `ReplicatedStorage`

| Remote | Direção | Args legítimos | Risco hoje | Regra recomendada |
|---|---|---|---|---|
| `LoadingFinished` | C→S | nenhum | **M** — sem rate; reentrega farda/arma e 3 consultas de gamepass por chamada (M-05) | `maxArgs 0`; 1/5 s; 1 por spawn de personagem; exigir personagem |
| `TorreEvent` | C→S e S→C | `"Start", duração: number` | **M** — duração sem clamp; `courseEditing` nunca limpo (M-06) | Só tratar `"Start"`; duração inteira 5..300 (cliente legítimo usa 10..130); exigir e limpar `courseEditing`; 1/5 s |

### Criados em runtime (não existem no Edit)

| Remote | Direção | Args legítimos | Risco hoje | Regra recomendada |
|---|---|---|---|---|
| `Eventos.ResgataCode` | C→S | `codigo: string` | **B** (bem validado) | Manter: ≤64, regex `^[A-Z0-9_-]+$`, ≤32, 30 s |
| `Eventos.CodeResult` | S→C | — | **I** | Honeypot |
| `Eventos.CompraArmaKali` | C→S | `weaponName: string` | **M** — sem proximidade; duplicação | Allowlist `WeaponPrices`; proximidade do NPC; 2 s; uma por arma; atômico |
| `Eventos.CompraArmaKaliResult` | S→C | — | **I** | Honeypot |
| `PrivateServer.Events.CreateServer` (RF) | C→S | `trainingInfo: {type: string}?` | **B** (bem validado) | Só a chave `type`; string ≤16; enum `TrainingTypes`; 30 s; corrigir `RestrictedTeams` (`[Gd]` vs `[GD]`) |
| `PrivateServer.Events.JoinServer` (RF) | C→S | `rawCode: string` | **B** | String ≤20; charset após normalização; 30 s |
| `RecrutamentoChatGate` (RF) | C→S | `lineIndex: number` | **B** | Inteiro 1..70; `Tool` Recrutamento; 30 s |
| `Knit MoneyService.SendPix` (RF) | C→S | `targetName: string`, `amount: number` | **M** — `NaN`/`∞` passam e não há teto (M-09) | String ≤50; número finito inteiro 1..teto; saldo; 30 s; mutação atômica; recurso hoje inacessível ao cliente legítimo |
| HD Admin (remotes internos) | C→S | desconhecido | **Desconhecido** | Fora do escopo; não registrar no guard sem conhecer o contrato; migrar a biblioteca para `ServerScriptService` é decisão de outro documento |

---

## Dependências

- **Módulos utilizados:** `TextSafety` (validação textual e rate limit existentes, reaproveitáveis), `Knit` (serviços), `RemoteGuard` (novo), `Evidence` (novo, integra com [[Logs e Auditoria]]).
- **Dados consumidos:** argumentos de remotes, `Character`/`Humanoid`/`HRP`, `leaderstats.Patente`, `Team`, atributos do servidor (`Joias`, `Surrender`, `Collapsed`), `ACS_Settings` de `ReplicatedStorage.Armas`, tabelas de estado do servidor (`aguardandoConfirmacao`, `celaState`, `state` do heist).
- **Dados produzidos:** rejeições com motivo, scores de violação, recibos de operações, nenhuma alteração de estado quando a validação falha.

## Integrações

- **Sistemas relacionados:** [[RemoteEvents]], [[RemoteFunctions]], [[Protocolos]], [[Vulnerabilidades Potenciais]], [[Validações]], [[Autoridade do Servidor]].
- **Como se comunicam:** o guard intercepta os mesmos remotes que os handlers já usam; não cria canal novo. `Damage`/`AcessId`/`Breach` continuam `RemoteFunction` com os mesmos retornos.
- **O que acontece se a dependência falhar:** se o registro de schema falhar no boot, o guard entra em modo seguro (não conecta handler não registrado) e o erro vai para o log; se `Evidence` falhar, a chamada é descartada mas o jogo continua (evidência nunca derruba gameplay).

## Implementação

- **Funções importantes (projeto):** `Guard.register`, `Guard.screen`, `Guard.allow`, `Guard.start`, `T.number`, `T.string`, `T.instanceOf`, `T.player`, `T.toolOwned`, `T.tableOf`.
- **Regras de negócio:** nenhum remote concede recurso por valor enviado pelo cliente; nenhuma operação de economia roda sem recibo; nenhuma punição nasce de uma única chamada; lugar nenhum confia em `Instance` sem checar `typeof`/classe/ancestralidade.
- **Limitações conhecidas:** rate limit em memória não persiste entre servidores; o guard não substitui autoridade de movimento nem reconstrução de tiro completa (dependências de outras entregas); os remotes de terceiros (HD Admin, Knit interno) ficam fora do escopo; números de rate são hipóteses a calibrar em modo sombra.
- **Testes futuros (fora da Rodada 1):** Studio com dois clientes, script de fuzzing que dispara cada remote com lixo (nil, NaN, tabela gigante, instância alheia), e regressão de fluxo legítimo por sistema.

## Estado

**Projeto concluído** (Rodada 1). O inventário de remotes está confirmado no DataModel; o desenho de schema, rate limit, contexto e idempotência está especificado. A implementação está pendente de autorização do coordenador e deverá seguir as fases de migração acima, com `enforce = false` na primeira integração.

## Rastreabilidade

- `ReplicatedStorage.ACS_Engine.Events` → 21 remotes (18 `RemoteEvent` + 3 `RemoteFunction`) → varredura `search_game_tree` por classe.
- `ReplicatedStorage.Eventos` → 22 remotes (21 `RemoteEvent` + `Check`) → mesma varredura.
- `ReplicatedStorage.PrisaoRemotes` → 6 `RemoteEvent`.
- `ServerScriptService.ACS_Server` → `Damage` (linha ~204), `DoorEvent` (~789), `Grenade` (~420), `Equip` (~541), relays `Atirar`/`Whizz`/`Suppression`/`SVLaser`/`SVFlash`/`HeadRot`/`HitEffect`/`GunStance` (~293–768), `Breach` (~867).
- `ServerScriptService.PrisaoServer` → `SolicitarAlvo` (~234), `ConfirmarPrisao` (~256), `CancelarPrisao` (~306).
- `ServerScriptService.HeistJoalheriaV2` → `r_HackSubmit` (~229), `r_BuyJammer` (~322), `r_BuyFAL` (~337), `r_SellJewels` (~362).
- `ServerScriptService.TorreServer` → `event.OnServerEvent` (~152).
- `ServerScriptService.ViagemRapidaServer` → `viagemEvent.OnServerEvent` (~37).
- `ServerScriptService.AdminService` → `AdminEvent.OnServerEvent` (~26).
- `ServerScriptService.CodigosService` → `resgataEvent.OnServerEvent` (~85).
- `ServerScriptService.PrivateServerService` → `CreateServerFunc.OnServerInvoke` (~244), `JoinServerFunc.OnServerInvoke` (~329).
- `ServerScriptService.services.SegurarService` → `SegurarEvent.OnServerEvent` (~136).
- `ServerScriptService.services.MoneyService` → `SendPix` (~42).
- `ServerScriptService.services.PatenteService` / `GamepassesService` → `loadingFinished.OnServerEvent` (~96 / ~90).
- `StarterGui.Prancheta.PranchetaManager` → UI local, nenhum `FireServer`/`InvokeServer` (confirmado por leitura integral).
- `StarterPlayer.StarterPlayerScripts.PrivateServerClient` → `CreateServerFunc:InvokeServer` (~699), `JoinServerFunc:InvokeServer` (~728).

## Links

[[RemoteEvents]] · [[RemoteFunctions]] · [[Protocolos]] · [[Vulnerabilidades Potenciais]] · [[Validações]] · [[Autoridade do Servidor]] · [[Manual da Equipe]] · [[Home]]
