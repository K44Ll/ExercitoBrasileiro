# Testes manuais - camada de validação de remotes

Roteiro de verificação para `ACValidate`, `ACRateLimiter` e `ACRemoteGuard` (staging `game-source/AntiCheat/src/`). **Nada foi executado nesta rodada**: a Rodada 1 é somente leitura e não houve playtest. Estes cenários rodam quando o coordenador autorizar a instalação dos módulos num lugar de teste.

Convenção: cada caso é escrito como **entrada → saída esperada**. Onde a saída inclui mensagem, ela é a string retornada pelo validador (segundo retorno).

## Preparação

1. Instalar os três módulos como irmãos (`ACValidate`, `ACRateLimiter`, `ACRemoteGuard`) num `Folder` de teste em `ServerScriptService`.
2. Criar um `Script` temporário de teste com um jogador em playtest (os casos que usam `Player` precisam de personagem carregado).
3. Rodar cada bloco no Output do servidor (Studio → Output, filtro do servidor).
4. Para os testes de mitigação, lembrar: **modo sombra nunca bloqueia**. Só `guard:setEnforce(nome, true)` bloqueia.

---

## 1. ACValidate

### 1.1 Runner

```lua
--!strict
local ServerScriptService = game:GetService("ServerScriptService")
local V = require(ServerScriptService.TesteAnticheat:WaitForChild("ACValidate"))

local casos = {
    { nome = "number valido",        val = 5,                 validador = V.number(0, 10) },
    { nome = "number NaN",           val = 0 / 0,             validador = V.number(0, 10) },
    { nome = "number +inf",          val = math.huge,         validador = V.number(0, 10) },
    { nome = "number -inf",          val = -math.huge,        validador = V.number(0, 10) },
    { nome = "number string",        val = "5",               validador = V.number(0, 10) },
    { nome = "number fora",          val = 11,                validador = V.number(0, 10) },
    { nome = "integer fracionario",  val = 5.5,               validador = V.integer(0, 10) },
    { nome = "string valida",        val = "abc",             validador = V.string(5) },
    { nome = "string longa",         val = "abcdef",          validador = V.string(5) },
    { nome = "string utf8 invalido", val = string.char(0xC3), validador = V.string(5) },
    { nome = "string padrao",        val = "12a",             validador = V.string(5, "^%d+$") },
    { nome = "boolean valido",       val = true,              validador = V.boolean() },
    { nome = "boolean numero",       val = 1,                 validador = V.boolean() },
    { nome = "enum valido",          val = "A",               validador = V.enumOf({ A = true }) },
    { nome = "enum invalido",        val = "B",               validador = V.enumOf({ A = true }) },
    { nome = "vector NaN",           val = Vector3.new(0 / 0, 0, 0), validador = V.vector3(10) },
    { nome = "vector grande",        val = Vector3.new(20, 0, 0),    validador = V.vector3(10) },
    { nome = "cframe NaN",           val = CFrame.new(0 / 0, 0, 0),   validador = V.cframe(10) },
    { nome = "instance falsa",       val = { ClassName = "Tool", IsA = function() return true end }, validador = V.instanceOf("Tool") },
    { nome = "tabela gigante",       val = (function() local t = {}; for i = 1, 100000 do t[i] = i end; return t end)(), validador = V.boundedTable(4, 2) },
    { nome = "tabela profunda",      val = { a = { b = { c = { d = 1 } } } }, validador = V.boundedTable(8, 2) },
    { nome = "tabela com metatable",  val = setmetatable({}, {}),      validador = V.boundedTable(8, 2) },
    { nome = "tableOf valido",       val = { x = 0.5 },                validador = V.tableOf({ x = V.number(0, 1) }, 4) },
    { nome = "tableOf chave extra",  val = { x = 0.5, y = 1 },         validador = V.tableOf({ x = V.number(0, 1) }, 4) },
    { nome = "optional nil",        val = nil,                         validador = V.optional(V.number(0, 1)) },
    { nome = "none com valor",      val = 1,                           validador = V.none() },
}

for _, caso in ipairs(casos) do
    local ok, result = caso.validador(caso.val)
    print(("%-24s ok=%-5s result=%s"):format(caso.nome, tostring(ok), tostring(result)))
end
```

### 1.2 Saídas esperadas

| Caso | `ok` | Segundo retorno |
|---|---|---|
| number valido | `true` | `5` |
| number NaN | `false` | `number nao finito` |
| number +inf | `false` | `number nao finito` |
| number -inf | `false` | `number nao finito` |
| number string | `false` | `esperado number` |
| number fora | `false` | `fora da faixa 0..10` |
| integer fracionario | `false` | `esperado inteiro` |
| string valida | `true` | `abc` |
| string longa | `false` | `string maior que 5 bytes` |
| string utf8 invalido | `false` | `utf8 invalido` |
| string padrao | `false` | `padrao invalido` |
| boolean valido | `true` | `true` |
| boolean numero | `false` | `esperado boolean` |
| enum valido | `true` | `A` |
| enum invalido | `false` | `valor fora do enum` |
| vector NaN | `false` | `Vector3 nao finito` |
| vector grande | `false` | `Vector3 grande demais` |
| cframe NaN | `false` | `CFrame nao finito` |
| instance falsa | `false` | `esperado Instance` |
| tabela gigante | `false` | `chaves demais` (para no 5º item, não percorre 100k) |
| tabela profunda | `false` | `profundidade maxima` |
| tabela com metatable | `false` | `table com metatable` |
| tableOf valido | `true` | `{ x = 0.5 }` |
| tableOf chave extra | `false` | `chave nao permitida: y` |
| optional nil | `true` | `nil` |
| none com valor | `false` | `esperado nenhum argumento` |

### 1.2.1 Casos que dependem de jogador (em playtest)

| Entrada | Saída esperada |
|---|---|
| `V.player()(jogador)` com um `Player` real | `true`, o próprio `Player` |
| `V.player()(workspace)` | `false`, `esperado Player` |
| `V.player()(modeloChamadoPlayer)` | `false`, `esperado Player` |
| `V.toolOwned()(toolNoBackpackDoJogador, { player = jogador })` | `true`, a `Tool` |
| `V.toolOwned()(toolNoServerStorage, { player = jogador })` | `false`, `Tool nao pertence ao jogador` |
| `V.toolOwned()(tool, nil)` | `false`, `contexto sem player` |
| `V.humanoid()(jogador.Character.Humanoid)` | `true`, o `Humanoid` |
| `V.humanoid()(jogador)` | `false`, `esperado Humanoid` |

---

## 2. ACRateLimiter

### 2.1 Runner com relógio falso

```lua
--!strict
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local ACRateLimiter = require(ServerScriptService.TesteAnticheat:WaitForChild("ACRateLimiter"))

local jogador = Players:GetPlayers()[1]
assert(jogador, "entrar em playtest antes")

local agora = 0
local limiter = ACRateLimiter.new({
    clock = function() return agora end,
    default = { burst = 3, perSecond = 1 },
    global = { burst = 5, perSecond = 2 },
})

print(limiter.consume(jogador, "teste")) -- true  0
print(limiter.consume(jogador, "teste")) -- true  0
print(limiter.consume(jogador, "teste")) -- true  0
print(limiter.consume(jogador, "teste")) -- false ~1.0
agora += 1
print(limiter.consume(jogador, "teste")) -- true  0
```

### 2.2 Saídas esperadas

| Cenário | Entrada | Saída esperada |
|---|---|---|
| Burst cheio | 3 chamadas seguidas no mesmo canal | `true,0` três vezes |
| Esgotou | 4ª chamada sem avançar o relógio | `false` e `retryAfter ≈ 1.0` (1 token / 1 por s) |
| Recarga | `agora += 1` e nova chamada | `true,0` |
| Orçamento global | 5 chamadas em canais diferentes (cada canal novo tem burst 3) | as 5 primeiras `true`; a 6ª `false` com `retryAfter` do global (0.5 s) |
| Negação atômica | estourar o global e conferir `limiter.snapshot()` | o balde do canal **não** foi descontado na chamada negada |
| Custo | `consume(jogador, "teste", 2)` com 1 token | `false`; após recarga de 1 s, `false` (precisa de 2); após 2 s, `true` |
| Custo inválido | `consume(jogador, "teste", 0/0)` / `"1"` / `-1` | `false,0` |
| Remote inválido | `consume(jogador, "", 1)` / `nil` / string de 121 bytes | `false,0` |
| Jogador inválido | `consume(workspace, "teste", 1)` | `false,0` |
| Limpeza | `limiter.cleanup(jogador)` e depois `snapshot()` | tabela vazia para aquele UserId |
| Reset | `limiter.reset()` | `snapshot()` vazio |

---

## 3. ACRemoteGuard

### 3.1 Runner (sem remote real)

```lua
--!strict
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")
local guardModule = require(ServerScriptService.TesteAnticheat:WaitForChild("ACRemoteGuard"))
local V = require(ServerScriptService.TesteAnticheat:WaitForChild("ACValidate"))

local jogador = Players:GetPlayers()[1]
assert(jogador, "entrar em playtest antes")

local recebidos = {}
local guard = guardModule.new({ enforce = false, discover = false, logger = print })
local reg = guard:register("teste.schema", {
    args = { V.number(0, 10), V.string(4) },
    rate = { burst = 3, perSecond = 1 },
    context = function(_player, args)
        if args[1] > 5 then return false, "maior-que-5" end
        return true
    end,
})
local safe = reg.wrap(function(_player, n, s)
    table.insert(recebidos, { n = n, s = s })
    return "ok"
end)
```

### 3.2 Casos e saídas esperadas

| # | Entrada | Saída esperada | Estado esperado |
|---|---|---|---|
| 1 | `safe(jogador, 5, "abcd")` | `"ok"` | `#recebidos == 1`; nenhum evento |
| 2 | `safe(jogador, 0/0, "abcd")` (sombra) | `"ok"` | `#recebidos == 2`; 1 evento N1 |
| 3 | `guard:drainEvents()` | lista com 1 evento | `level == "N1"`, `trust == 0.5`, `evidence.remote == "teste.schema"`, `evidence.arg1 == "number:nao-finito"` |
| 4 | `guard:setEnforce("teste.schema", true)`; `safe(jogador, 0/0, "abcd")` | `nil` | `#recebidos` não muda; evento novo (fora da janela de dedup, se já passou 5 s) |
| 5 | `safe(jogador, 1, "abcde")` | `nil` | motivo `arg2` |
| 6 | `safe(jogador, 1, "ab", "extra")` | `nil` | motivo `arity` |
| 7 | `safe(jogador, 9, "abcd")` | `nil` | motivo `maior-que-5` (contexto) |
| 8 | (guard novo) 3 chamadas válidas seguidas e a 4ª | 4ª `nil` | motivo `rate:` (burst 3) |
| 9 | `guard:setEnabled(false)`; `safe(jogador, 0/0, "abcd")` | `"ok"` | handler roda; nenhum evento novo (kill switch) |
| 10 | `guard:drainEvents()` | devolve e limpa | segunda chamada devolve `{}` |

### 3.3 Dedup

| Passo | Saída esperada |
|---|---|
| `drainEvents()`; 10 chamadas inválidas seguidas | `#guard:drainEvents() == 1` |
| Esperar 5 s; mais 1 inválida | 1 evento novo |
| 30 inválidas com motivos diferentes em 1 min | no máximo 20 eventos (orçamento `BUDGET_MAX`) |

### 3.4 Sink ACEventBus (fake)

```lua
local publicados = {}
-- Método capitalizado = chamado com `:` (convenção do ACEventBus real).
local busFalso = {
    Publish = function(_self, event)
        table.insert(publicados, event)
    end,
}
local guard2 = guardModule.new({ discover = false, eventBus = busFalso, logger = print })
local reg2 = guard2:register("teste.sink", { args = { V.number(0, 1) } })
local safe2 = reg2:wrap(function() return "ok" end)

safe2(jogador, 0 / 0)

assert(#publicados == 1)
assert(publicados[1].level == "N1")
assert(publicados[1].trust == 0.5)
assert(publicados[1].redacted == true)
assert(publicados[1].source == "ACRemoteGuard")
print("sink ok")
```

| Cenário | Saída esperada |
|---|---|
| Sink é `{ Publish = fn }` (como `ACEventBus`) | método chamado com `:`; 1 evento por rejeição emitida |
| Sink é `{ publish = fn }` minúsculo | método chamado sem `self`: `sink.publish(event)` |
| Sink é função simples | também recebe o evento |
| Sink lança erro (`error("x")`) | `logger` registra; o handler continua (em sombra) ou segue bloqueado (enforce); o jogo não cai |
| Sem sink e `discover = false` | emissor local loga; evento continua no ring buffer |

### 3.5 `RemoteEvent` real e attach

Em playtest, criar um `RemoteEvent` temporário em `ReplicatedStorage` e registrar com `remote`:

| Passo | Saída esperada |
|---|---|
| `reg.attach()` com `kind = "Event"` | retorna `RBXScriptConnection` |
| `reg.attach()` de novo | erro `remote ja conectado` |
| Cliente dispara `remote:FireServer(5, "abcd")` | handler executa |
| Cliente dispara `remote:FireServer(0/0, "abcd")` em sombra | handler executa; 1 evento N1 |
| `guard:setEnforce(...) = true` e cliente dispara `remote:FireServer("x")` | handler **não** executa |
| `guard:stop()` | conexão desconectada (novo `FireServer` não chega) |

### 3.6 `RemoteFunction` real e attach

| Passo | Saída esperada |
|---|---|
| `reg.attach()` com `kind = "Function"` | `remote.OnServerInvoke` passa a ser o wrapper; retorno `nil` |
| Cliente `remote:InvokeServer(5, "abcd")` | retorna o valor do handler |
| Cliente `remote:InvokeServer(0/0, "abcd")` em enforce | retorna `nil`; handler não executa |
| `guard:setEnabled(false)` | volta a chamar o handler original |

---

## 4. Cenários de ataque (entrada → saída esperada)

| Ataque | Entrada | Resultado esperado |
|---|---|---|
| **NaN** | `0/0` onde se espera número | Rejeitado (`number nao finito`); nunca chega a `math.random`, comparação de saldo ou índice de tabela |
| **+infinito** | `math.huge` | Rejeitado (`number nao finito`) |
| **-infinito** | `-math.huge` | Rejeitado |
| **CFrame NaN** | `CFrame.new(0/0, 0, 0)` | Rejeitado (`CFrame nao finito`) |
| **Vector3 inf** | `Vector3.new(math.huge, 0, 0)` | Rejeitado (`Vector3 nao finito`) |
| **Tipo errado (string)** | `"5"` onde se espera número | Rejeitado; sem `tonumber` implícito |
| **Tipo errado (number)** | `1` onde se espera `boolean` | Rejeitado |
| **Tipo errado (nil)** | `nil` onde o argumento é obrigatório | Rejeitado |
| **Tabela gigante** | tabela com 10⁶ chaves | Rejeitada em O(limite) (`chaves demais`), sem percorrer tudo |
| **Tabela aninhada** | 10 níveis de tabelas | Rejeitada (`profundidade maxima`) |
| **Tabela com metatable** | `setmetatable({}, { __index = ... })` | Rejeitada (`table com metatable`) |
| **String de 1 MB** | `string.rep("A", 1000000)` | Rejeitada pelo limite de bytes antes de qualquer processamento |
| **UTF-8 inválido** | `string.char(0xC3)` | Rejeitado (`utf8 invalido`) |
| **Instância falsa** | tabela `{ ClassName = "Tool", IsA = function() return true end }` | Rejeitada (`esperado Instance`) |
| **Instância fora do contêiner** | um `Part` do `Workspace` onde se espera porta de `ACS_WorkSpace.Doors` | Rejeitada (`fora do container`) |
| **Tool de outro jogador** | Tool do `ServerStorage` com `ctx.player` de um jogador | Rejeitada (`Tool nao pertence ao jogador`) |
| **Player falso** | `Model` chamado "Player" | Rejeitado (`esperado Player`) |
| **Flooding** | 1000 `FireServer` no mesmo remote | Após o burst, `consume` nega; eventos deduplicados (≤ 1 por 5 s por motivo e ≤ 20/min); servidor não cai e o handler de sombra não roda mais que o número de chamadas aceitas |
| **Relay com tabela hostil** | `HitEffect` com `Settings` contendo funções/threads | Rejeitado (`valor nao serializavel`) ou `chaves demais` |
| **Arity** | 6 argumentos onde o schema espera 2 | Rejeitado (`arity`) |

---

## 5. Fuzz dos validadores

```lua
--!strict
local ServerScriptService = game:GetService("ServerScriptService")
local V = require(ServerScriptService.TesteAnticheat:WaitForChild("ACValidate"))

local valores = {
    true, false, 0, -1, 1.5, 0 / 0, math.huge, -math.huge,
    "", "x", string.rep("A", 100000), string.char(0xC3),
    {}, { 1, 2, 3 }, { a = { b = { c = { d = 1 } } } },
    setmetatable({}, {}),
    Vector3.new(0, 0, 0), Vector3.new(0 / 0, 0, 0),
    CFrame.new(), CFrame.new(0 / 0, 0, 0),
    workspace, Instance.new("Folder"),
}

local validadores = {
    V.number(0, 10), V.integer(0, 10), V.string(10), V.boolean(),
    V.enumOf({ A = true }), V.vector3(100), V.unitVector(), V.cframe(1000),
    V.color3(), V.instanceOf("Folder"), V.player(), V.humanoid(),
    V.boundedTable(4, 2), V.tableOf({ x = V.number(0, 1) }, 4),
    V.arrayOf(V.number(0, 1), 4), V.optional(V.number(0, 1)), V.none(),
}

for _, validador in ipairs(validadores) do
    for _, valor in ipairs(valores) do
        local ok, resultado = pcall(validador, valor)
        assert(ok, "validador explodiu para " .. typeof(valor) .. ": " .. tostring(resultado))
        assert(type(resultado) == "boolean", "primeiro retorno nao e boolean")
    end
    -- nil tambem e entrada valida para validadores com optional/none
    local okNil = pcall(validador, nil)
    assert(okNil, "validador explodiu com nil")
end
print("fuzz ok")
```

Resultado esperado: `fuzz ok`, sem nenhum assert.

---

## 6. Critérios de aceite

- [ ] `ACValidate`: nenhum validador lança erro para nenhum valor do fuzz; `NaN`/`±inf` sempre rejeitados; primeiro retorno sempre `boolean`.
- [ ] `ACRateLimiter`: determinístico com relógio falso; negação não desconta de nenhum balde; `cleanup` não deixa chave do jogador.
- [ ] `ACRemoteGuard` em sombra: **nunca** bloqueia; todo inválido gera no máximo 1 evento por janela de 5 s.
- [ ] `ACRemoteGuard` em enforce: bloqueia só depois de inválido; válido chega ao handler com valores saneados.
- [ ] Evidência: sem string longa, tabela bruta, webhook ou segredo; `evidence.remote` presente.
- [ ] Sink com erro não derruba o handler nem o servidor.
- [ ] Kill switch (`setEnabled(false)`) devolve o pass-through exato.
- [ ] Nenhum módulo usa `wait`, `spawn` ou `:connect` minúsculo (checar com `grep`).
- [ ] `--!strict` sem erros de tipo quando os módulos forem instalados no Studio.
