# Registros de exemplo - ACRemoteGuard

Registros declarativos para os principais remotes reais do **Exército Brasileiro [EB]**, usando os módulos de staging `game-source/AntiCheat/src/`. Todos começam em **modo sombra** (`enforce = false`): a chamada inválida é registrada como evidência N1, mas o handler continua recebendo os argumentos originais. Só depois da calibração (falsos positivos analisados) o remote passa a `enforce = true`.

> Nada aqui está no jogo. Estes registros são o contrato para a fase de migração descrita em [[Validação de Remotes]].

## Contrato de API (staging)

`game-source/AntiCheat/docs/API-Contratos.md` ainda não existe no staging. As interfaces abaixo são as dos módulos implementados nesta rodada e são compatíveis com o catálogo da [[Arquitetura do Anti-Cheat]] (`ACValidate`, `ACRateLimiter`, `ACRemoteGuard` em L1).

### ACValidate (`src/ACValidate.lua`)

Todo validador tem a assinatura `Validator(value, ctx?) -> (ok, valorOuMotivo)`:

- `ok = true` → segundo retorno é o **valor saneado**;
- `ok = false` → segundo retorno é a **string de motivo** (curta, sem dado bruto).

`ctx` é opcional: `{ player = Player?, depth = number? }`.

| Função | Aceita | Rejeita |
|---|---|---|
| `number(min, max)` | `number` finito na faixa | `NaN`, `±inf`, string numérica, fora da faixa |
| `integer(min, max)` | inteiro finito na faixa | `1.5`, `NaN` |
| `string(maxLen, pattern?)` | string UTF-8 válida ≤ `maxLen` bytes | não-string, longa demais, UTF-8 inválido, fora do padrão |
| `boolean()` | `boolean` | `0/1`, `"true"` |
| `enumOf(set)` | valor presente em `set` | qualquer outro |
| `enumItem(enum?)` | `EnumItem` real, opcionalmente do Enum esperado | tabela disfarçada, Enum errado |
| `vector3(maxMag)` | `Vector3` finito com magnitude ≤ `maxMag` | `NaN`, `inf`, magnitude absurda |
| `unitVector(tol?)` | `Vector3` finito com magnitude ≈ 1 | direção não normalizada |
| `cframe(maxTranslation)` | `CFrame` com 12 componentes finitos e posição limitada | `NaN`, `inf` |
| `color3()` | `Color3` finito em 0..1 | tabela disfarçada |
| `instanceOf(class, container?)` | `Instance` real, classe e ancestralidade | tabela que imita instância, fora do contêiner |
| `instanceIn(container)` | `Instance` real descendente do contêiner | instância de fora |
| `player()` | `Player` presente em `Players` | nome, `Model`, jogador de outro servidor |
| `humanoid()` | `Humanoid` real | instância arbitrária |
| `toolOwned()` | `Tool` no personagem/Backpack do `ctx.player` | Tool de outro jogador, sem contexto |
| `boundedTable(maxKeys, maxDepth?)` | tabela sem metatable, tamanho/profundidade limitados | tabela gigante, aninhada demais, com função |
| `tableOf(schema, maxKeys, maxDepth?)` | tabela só com chaves da whitelist | chave desconhecida, valor inválido |
| `arrayOf(validator, maxItems)` | array com itens validados | índice não numérico, itens demais |
| `optional(validator)` | `nil` ou o validador | - |
| `none()` | ausência de argumento | qualquer valor |
| `oneOf(...)` | primeira opção que aceitar | nenhuma |
| `check(value, validator, ctx?)` | atalho para chamar um validador | - |

### ACRateLimiter (`src/ACRateLimiter.lua`)

| Função | Contrato |
|---|---|
| `ACRateLimiter.new(config?)` | `config = { default, global, channels, clock }`; `clock` injetável para teste |
| `limiter.consume(player, remote, custo?) -> (ok, retryAfter)` | desconta dos dois baldes (remote e global) só quando ambos permitem; `retryAfter` em segundos |
| `limiter.setChannel(remote, burst, perSecond)` | registra/ajusta a taxa de um remote |
| `limiter.cleanup(player)` | remove os baldes do jogador (chamar no `PlayerRemoving`) |
| `limiter.reset()` | limpa tudo (teste) |
| `limiter.snapshot()` | tokens por chave (debug/teste) |

Sem yield, sem conexões, sem serviço externo. `custo` deve ser ≤ `burst` do canal.

### ACRemoteGuard (`src/ACRemoteGuard.lua`)

| Função | Contrato |
|---|---|
| `ACRemoteGuard.new(options?) -> guard` | `options = { enforce, configVersion, sessionId, eventBus, evidence, limiter, discover, logger, defaultRate, globalRate }` |
| `guard:register(remoteName, schema) -> reg` | declara o schema; nome único; `schema.args` é a lista de validadores |
| `reg:wrap(handler) -> safeHandler` | envolve o handler (também `guard:wrap(remoteName, handler)`) |
| `reg:attach() -> RBXScriptConnection?` | conecta no `RemoteEvent` ou atribui `OnServerInvoke` (também `guard:attach(remoteName)`) |
| `guard:attachAll()` / `guard:start()` | conecta todos os registrados; `start()` também liga a limpeza de jogadores |
| `guard:stop()` | desconecta os `RemoteEvent`; `RemoteFunction` fica atribuída ao guard |
| `guard:setEnforce(remoteName, bool)` | liga/desliga a mitigação daquele remote |
| `guard:setEnabled(bool)` | kill switch: desligado, o wrapper chama o handler original sem validar |
| `guard:drainEvents()` | devolve e limpa os eventos locais (ring buffer) |
| `ACRemoteGuard.Context.alive/near/hasTool/patente/teamName/teamIn/attribute` | checagens de contexto reutilizáveis |

Campos do `schema`:

```lua
{
    remote = RemoteEvent | RemoteFunction?,  -- obrigatório para attach
    kind = "Event" | "Function"?,             -- inferido do remote quando existe
    maxArgs = number?,                       -- padrão: #args; argumento a mais = rejeição
    args = { Validator }?,                   -- um validador por posição
    rate = { burst: number, perSecond: number }?,
    context = ((player, args) -> (boolean, string?))?,
    enforce = boolean?,                      -- sobrescreve o default do guard
    ruleId = string?,
    category = "Remote" | "Combat" | "World" | "Economy" | string?,
}
```

Equivalência com o desenho da Sônia: `ACRemoteGuard.guard(remote, schema, options)` da [[Arquitetura do Anti-Cheat]] corresponde a `guard:register(nome, schema)` + `reg:wrap(handler)` + `reg:attach()`.

### Ordem de load

```
1. ACValidate
2. ACRateLimiter
3. ACEventBus / ACEvidence   (opcionais; o guard descobre no new())
4. ACRemoteGuard
5. Bootstrap dos registros (este documento)
```

Integração real disponível no staging:
- `ACEventBus.New()` devolve um bus com `:Publish(event)`; o guard publica o `SecurityEvent` se receber a **instância** do bus em `options.eventBus` (descobrir o módulo sozinho não basta, porque o módulo expõe `New`, não `Publish`).
- `ACEvidence.Sanitize(valor, limites)` é usado pelo guard para limitar o detalhe da evidência quando o módulo `ACEvidence` está presente.
- O guard publica `SecurityEvent` (`level = "N1"`, `trust = 0,5`, `redacted = true`, `source = "ACRemoteGuard"`) e nunca persiste. Sem bus/evidência, usa um emissor local com ring buffer + `logger`.

## Setup comum

```lua
--!strict
-- Script de bootstrap (staging; nao inserido no jogo nesta rodada)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")

local AntiCheat = ServerScriptService:WaitForChild("AntiCheat")
local ACRemoteGuard = require(AntiCheat.server.validation.ACRemoteGuard)
local ACValidate = require(AntiCheat.server.validation.ACValidate)
local ACEventBus = require(AntiCheat.server.detection.ACEventBus)

local V = ACValidate
local Ctx = ACRemoteGuard.Context
local bus = ACEventBus.New() -- instância viva; o guard só publica se receber a instância

local Eventos = ReplicatedStorage:WaitForChild("Eventos")
local ACS_Events = ReplicatedStorage:WaitForChild("ACS_Engine"):WaitForChild("Events")
local PrisaoRemotes = ReplicatedStorage:WaitForChild("PrisaoRemotes")
local ACS_Workspace = Workspace:WaitForChild("ACS_WorkSpace")

-- Fase de calibracao: nada e bloqueado, tudo vira evidencia N1.
local guard = ACRemoteGuard.new({
    enforce = false,
    configVersion = "ac-1",
    sessionId = "staging",
    eventBus = bus,
})
```

> Migração: o guard só protege se for o **único** dono de `OnServerEvent`/`OnServerInvoke` do remote. Ao registrar um remote, a conexão antiga (`Remote.OnServerEvent:Connect(...)`) precisa sair do handler e virar o callback do `reg:wrap(...)`.

---

## 1. `Damage` (RemoteFunction)

```lua
local damageReg = guard:register("acs.damage", {
    remote = ACS_Events:WaitForChild("Damage"),
    kind = "Function",
    args = {
        V.optional(V.instanceOf("Tool")),   -- 1 arma (nil no auto-dano)
        V.optional(V.humanoid()),           -- 2 Humanoid da vitima
        V.optional(V.number(0, 5000)),      -- 3 distancia declarada
        V.optional(V.integer(1, 3)),        -- 4 zona (cabeca/torso/membro)
        V.optional(V.boundedTable(64, 2)),  -- 5 WeaponData (so forma)
        V.optional(V.boundedTable(16, 2)),  -- 6 ModTable (so forma; dominio ignora)
        V.optional(V.boolean()),           -- 7 flag de auto-dano
        V.optional(V.number(0, 100)),       -- 8 dano de auto-dano
        V.string(64),                      -- 9 codigo de acesso ACS
    },
    rate = { burst = 12, perSecond = 12 },  -- ShootRate da FAL ~525 rpm
    context = function(player, args)
        local alive, reason = Ctx.alive(player)
        if not alive then return false, reason end
        return true
    end,
    category = "Combat",
    ruleId = "REMOTE_DAMAGE_SCHEMA",
})

ACS_Events.Damage.OnServerInvoke = damageReg:wrap(function(player, ...)
    -- Chama o corpo atual de Damage (ACS_Server), sem mudar o retorno (nil).
    return ACSDamageHandler(player, ...)
end)
```

Observações:
- Este registro fecha **DoS e argumento malformado**, não a brecha C-01. A autoridade de dano (raycast, LOS, alcance, zona pelo `HitPart`, dano recalculado só com `ACS_Settings` do servidor) é do `ACCombatGuard` (L2).
- `WeaponData`/`ModTable` são validadas apenas na forma; o domínio **não pode** confiar nelas.
- `V.boundedTable(64, 2)` é um palpite de calibração: no modo sombra, ajuste o limite com os valores reais da FAL antes de `enforce = true`.

## 2. `DoorEvent`

```lua
local DoorsFolder = ACS_Workspace:WaitForChild("Doors")

local doorReg = guard:register("acs.doorEvent", {
    remote = ACS_Events:WaitForChild("DoorEvent"),
    args = {
        V.instanceIn(DoorsFolder),      -- 1 so portas do servidor
        V.integer(1, 4),                -- 2 Mode
        V.optional(V.string(64)),       -- 3 Key (nao confiar; o servidor resolve)
    },
    rate = { burst = 4, perSecond = 2 },
    context = function(player, args)
        local alive, reason = Ctx.alive(player)
        if not alive then return false, reason end
        local near, nearReason = Ctx.near(player, args[1], 12)
        if not near then return false, nearReason end
        if args[2] == 4 and not hasBreachTool(player) then
            return false, "no-breach-tool"
        end
        return true
    end,
    category = "World",
    ruleId = "REMOTE_DOOR_SCHEMA",
})
doorReg:attach()
```

Observações:
- `hasBreachTool(player)` deve ler a configuração real da arma no servidor (`ACS_Settings.CanBreachDoor`), nunca o nome mandado pelo cliente.
- A checagem de chave continua no handler: ele resolve `Door.RequiresKey.Value` e verifica se o jogador possui **essa** Tool. O `Key` do cliente é ignorado.
- `Mode 4` (lockpick) só pode valer com ferramenta e proximidade; sem isso, qualquer porta `Locked` abre.

## 3. `SegurarEvent`

```lua
local grabReg = guard:register("world.segurar", {
    remote = Eventos:WaitForChild("SegurarEvent"),
    args = {
        V.enumOf({ Toggle = true }),
        V.oneOf(V.player(), V.instanceOf("Model", Workspace)),
    },
    rate = { burst = 2, perSecond = 0.5 },
    context = function(player, args)
        local alive, reason = Ctx.alive(player)
        if not alive then return false, reason end

        local hasTool, toolReason = Ctx.hasTool(player, "Segurar")
        if not hasTool then return false, toolReason end

        local target = args[2]
        local targetCharacter = nil
        if typeof(target) == "Instance" and (target :: Instance):IsA("Player") then
            targetCharacter = (target :: Player).Character
        elseif typeof(target) == "Instance" and (target :: Instance):IsA("Model") then
            targetCharacter = target
        end
        if not targetCharacter then return false, "target" end
        if targetCharacter == player.Character then return false, "self" end
        if not targetCharacter:FindFirstChildOfClass("Humanoid") then return false, "no-humanoid" end

        local near, nearReason = Ctx.near(player, targetCharacter, 8)
        if not near then return false, nearReason end
        return true
    end,
    category = "World",
    ruleId = "REMOTE_GRAB_SCHEMA",
})
grabReg:attach()
```

Observações:
- `heldBy` (alvo já apreendido) e o tempo máximo de apreensão continuam no `SegurarService`; o guard fecha tipo, Tool, distância e rate.
- A ferramenta de RP continua funcionando para quem a possui e está perto.

## 4. `Heist_HackSubmit`

Estado atual (transição): o cliente legítimo envia um booleano.

```lua
local hackReg = guard:register("heist.hackSubmit", {
    remote = Eventos:WaitForChild("Heist_HackSubmit"),
    args = { V.boolean() },
    rate = { burst = 2, perSecond = 0.5 },
    context = function(player, args)
        if not HeistState.isRobber(player) then return false, "not-robber" end
        if not HeistState.isRobberyActive() then return false, "no-robbery" end
        return true
    end,
    category = "World",
    ruleId = "REMOTE_HEIST_HACK_SCHEMA",
})
hackReg:attach()
```

Alvo após a correção de autoridade (A-03): o servidor gera o anagrama, guarda a resposta e o prazo, e o cliente envia a **resposta**, não o veredito:

```lua
args = { V.string(1, 32) }, -- resposta do anagrama; validada contra o desafio do servidor
```

Enquanto o cliente legítimo mandar booleano, o schema não pode exigir string (quebraria o fluxo). O booleano fica só até o `ACWorldGuard` assumir o desafio.

## 5. `SolicitarAlvo`

```lua
local targetReg = guard:register("prisao.solicitarAlvo", {
    remote = PrisaoRemotes:WaitForChild("SolicitarAlvo"),
    args = {
        V.oneOf(V.player(), V.instanceOf("Model", Workspace)),
    },
    rate = { burst = 2, perSecond = 0.5 },
    context = function(player, args)
        local alive, reason = Ctx.alive(player)
        if not alive then return false, reason end

        local hasTool, toolReason = Ctx.hasTool(player, "Prisão")
        if not hasTool then return false, toolReason end

        local target = args[1]
        if target == player then return false, "self" end
        if typeof(target) == "Instance" and (target :: Instance):IsA("Model") then
            local model = target :: Model
            if not model:FindFirstChildOfClass("Humanoid") then return false, "no-humanoid" end
            if Players:GetPlayerFromCharacter(model) then return false, "use-player" end
        end

        local near, nearReason = Ctx.near(player, target, 15)
        if not near then return false, nearReason end
        return true
    end,
    category = "World",
    ruleId = "REMOTE_PRISON_TARGET_SCHEMA",
})
targetReg:attach()
```

Observações:
- A Tool de prisão legítima manda `Player` para personagens de jogador e `Model` para NPCs (`ServerStorage.Prisão.ToolClient`). O schema preserva os dois caminhos, mas o `Model` só é aceito se for um personagem de NPC com `Humanoid` no `Workspace`.
- `ConfirmarPrisao` continua usando a pendência do servidor (`aguardandoConfirmacao`); o cliente nunca escolhe a cela.
- O ramo `Model` de `prenderJogador` deve ser removido/estreitado no domínio: hoje ele teleporta qualquer `Model` com `PrimaryPart`.

## 6. `TorreEvent`

```lua
local torreReg = guard:register("world.torre", {
    remote = ReplicatedStorage:WaitForChild("TorreEvent"),
    args = {
        V.enumOf({ Start = true }),
        V.integer(5, 300), -- cliente legitimo usa 10..130
    },
    rate = { burst = 1, perSecond = 0.2 },
    context = function(player, args)
        local alive, reason = Ctx.alive(player)
        if not alive then return false, reason end
        -- courseEditing (posse do botao) e patente continuam no TorreServer
        return true
    end,
    category = "World",
    ruleId = "REMOTE_TORRE_SCHEMA",
})
torreReg:attach()
```

Observações:
- `TorreEvent` é bidirecional: o guard envolve só `OnServerEvent`; o `FireClient("OpenGui")` continua no `TorreServer`.
- O `TorreServer` deve limpar `courseEditing[player]` depois do `Start`; sem isso, o jogador inicia provas de qualquer lugar.
- A conexão antiga do `TorreServer` precisa ser substituída pelo guard (senão o handler roda duas vezes).

## 7. `ViagemRapidaEvent`

```lua
local destinations: { [string]: BasePart } = {}
for _, child in ipairs(Workspace:WaitForChild("Viagem Rapida"):GetChildren()) do
    if child:IsA("BasePart") then
        destinations[child.Name] = child
    end
end

local viagemReg = guard:register("world.viagemRapida", {
    remote = Eventos:WaitForChild("ViagemRapidaEvent"),
    args = { V.string(64) },
    rate = { burst = 2, perSecond = 0.5 },
    context = function(player, args)
        local alive, reason = Ctx.alive(player)
        if not alive then return false, reason end
        if not destinations[args[1]] then return false, "destination" end
        return true
    end,
    category = "World",
    ruleId = "REMOTE_TRAVEL_SCHEMA",
})
viagemReg:attach()
```

Observações:
- A allowlist é montada no servidor a partir da pasta real; o cliente só manda o nome.
- Restrição de time, `ExclusiveTeam` e bloqueio de 15 s após dano continuam no `ViagemRapidaServer`.
- O guard fecha o tipo (`B-10`: `destinoName` não string gerava erro no `FindFirstChild`) e adiciona cooldown.

## 8. `Equip`

```lua
local equipReg = guard:register("acs.equip", {
    remote = ACS_Events:WaitForChild("Equip"),
    args = {
        V.optional(V.instanceOf("Tool")),
        V.enumOf({ [1] = true, [2] = true }), -- 1 equipar, 2 desequipar
        V.optional(V.boundedTable(64, 2)),    -- Settings
        V.optional(V.tableOf({               -- Anim (calibrar no modo sombra)
            SV_RightArmPos = V.cframe(50),
            SV_LeftArmPos = V.cframe(50),
            SV_GunPos = V.cframe(50),
        }, 8)),
    },
    rate = { burst = 2, perSecond = 1 },
    context = function(player, args)
        local alive, reason = Ctx.alive(player)
        if not alive then return false, reason end

        local tool = args[1]
        if tool ~= nil then
            local owned, _ = V.toolOwned()(tool, { player = player })
            if not owned then return false, "tool" end
        end
        return true
    end,
    category = "Combat",
    ruleId = "REMOTE_EQUIP_SCHEMA",
})
equipReg:attach()
```

Observações:
- `Settings`/`Anim` do cliente são usados pelo servidor para criar juntas e anexos (`loadAttachment`). O schema limita a forma; a whitelist exata de `Anim` deve ser calibrada no modo sombra com o que o cliente legítimo envia.
- `Mode 2` (desequipar) manda só `(WeaponTool, 2)`: por isso os argumentos 3 e 4 são opcionais.
- A validação de que a arma existe no personagem continua no handler; o guard só garante que a `Tool` pertence ao jogador.

---

## Resumo dos registros

| Remote | Regra | Valida | Contexto | Rate | Fase de `enforce` |
|---|---|---|---|---|---|
| `Damage` | `REMOTE_DAMAGE_SCHEMA` | tipos, faixas, finitude, tabelas limitadas | vivo | 12/s | depois do ACCombatGuard |
| `DoorEvent` | `REMOTE_DOOR_SCHEMA` | porta do servidor, modo, chave string | vivo, ≤12 studs, breach | 2/s | Fase 2 |
| `SegurarEvent` | `REMOTE_GRAB_SCHEMA` | ação, alvo Player/Model, Tool | vivo, Tool, ≤8 studs, não eu | 0,5/s | Fase 2 |
| `Heist_HackSubmit` | `REMOTE_HEIST_HACK_SCHEMA` | booleano (transição) | ladrão, assalto ativo | 0,5/s | Fase 3 |
| `SolicitarAlvo` | `REMOTE_PRISON_TARGET_SCHEMA` | Player ou Model de NPC | oficial, Tool, ≤15 studs, não eu | 0,5/s | Fase 2 |
| `TorreEvent` | `REMOTE_TORRE_SCHEMA` | ação `Start`, duração 5..300 | vivo | 0,2/s | Fase 2 |
| `ViagemRapidaEvent` | `REMOTE_TRAVEL_SCHEMA` | destino string ≤64 | vivo, destino existe | 0,5/s | Fase 2 |
| `Equip` | `REMOTE_EQUIP_SCHEMA` | Tool, modo, tabelas limitadas | vivo, Tool do jogador | 1/s | Fase 4 |

## O que observar no modo sombra

1. Rejeições por aridade: clientes legítimos mandam argumentos a mais em algum fluxo? (Se sim, o schema está errado ou o cliente tem lixo legado.)
2. Rejeições de tabela (`arg5`/`arg6` do `Damage`, `Anim` do `Equip`): ajustar limites/whitelist até zero falso positivo por sessão legítima.
3. Rejeições de distância: mobiles e jogadores com ping alto devem aparecer raramente; se aparecerem demais, revisar a tolerância (35 studs/s × ping).
4. Rate: contar quantas chamadas legítimas chegam perto do burst antes de apertar o limite.
5. Nenhum evento deve conter string longa, tabela bruta ou segredo: a evidência já é resumida pelo guard.
