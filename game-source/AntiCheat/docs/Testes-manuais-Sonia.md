# Testes manuais - ACConfig / ACEvidence / ACEventBus / ACDecisionEngine

Roteiro de verificação dos módulos puros de Sônia Barreira em `game-source/AntiCheat/src/`.
Cada cenário tem entrada e saída esperada. Enquanto não houver runtime Luau na máquina de
desenvolvimento, a execução é manual (Lune, Roblox Studio `execute_luau` em place de teste, ou CI).

> **Nota de workspace:** o arquivo compartilhado `docs/Testes-manuais.md` está sendo usado por
> outro agente desta rodada (autoridade de movimento). Este documento tem nome próprio para não
> sobrescrever o trabalho dele.

Convenções:
- `≈` = valor aproximado, tolerância indicada no cenário.
- Todos os horários (`now`) são passados explicitamente para tornar os cenários determinísticos.
- Nenhum módulo acessa serviço do Roblox: os testes podem rodar em Luau puro.

---

## Resultado da execução (16/12/2026)

Runtime: **Lune 0.11.2** (`C:\Users\Dell\.local\bin\lune.exe`), executado em staging a partir de `game-source/AntiCheat`, sem tocar no jogo.

```powershell
& "C:\Users\Dell\.local\bin\lune.exe" run tests\acconfig_test.luau
& "C:\Users\Dell\.local\bin\lune.exe" run tests\acevidence_test.luau
& "C:\Users\Dell\.local\bin\lune.exe" run tests\aceventbus_test.luau
& "C:\Users\Dell\.local\bin\lune.exe" run tests\acdecisionengine_test.luau
& "C:\Users\Dell\.local\bin\lune.exe" run tests\integration_test.luau
```

| Suíte | Arquivo | Cenários | Pass | Fail |
|-------|---------|----------|------|------|
| ACConfig | `tests/acconfig_test.luau` | 12 + 1 extra | 13 | 0 |
| ACEvidence | `tests/acevidence_test.luau` | 30 | 30 | 0 |
| ACEventBus | `tests/aceventbus_test.luau` | 17 | 17 | 0 |
| ACDecisionEngine | `tests/acdecisionengine_test.luau` | 20 + DEC-03b | 21 | 0 |
| Integração | `tests/integration_test.luau` | 4 | 4 | 0 |
| **Total (meus módulos)** | | **85** | **85** | **0** |

Correções feitas durante a rodada (módulos da equipe):
- `ACDecisionEngine`: o tipo `EngineConfig` tinha `limits?:` (inválido em tipo de tabela) - erro de sintaxe que impedia o módulo de carregar. Corrigido para `limits: ...?`.
- `ACDecisionEngine`: `self._TierFor(rounded)` (ponto) passava o score como `self` - corrigido para `self:_TierFor(rounded)`.
- Nenhum módulo dos colegas precisou de correção. `math.isfinite` (usado por `ACValidate`, `ACRemoteGuard` e `ACRateLimiter`) é uma adição recente do Luau ausente no Lune 0.11.2; o sandbox de teste (`tests/sandbox.luau`) supre a função. Não é bug do código.

Nenhum cenário é declarado aprovado sem execução real. Os anexos A e B no fim do documento registram cada ID e a cobertura dos módulos dos colegas.

---

## 1. ACConfig

| ID | Cenário | Entrada | Saída esperada |
|----|---------|---------|----------------|
| CFG-01 | Config padrão é válida | `ACConfig.Validate()` | `true`, lista de erros vazia |
| CFG-02 | Modo sombra é o padrão | `ACConfig.enforce` | `false` |
| CFG-03 | Regra conhecida | `ACConfig.GetRule("COMBAT_DMG_NO_LOS")` | tabela com `category = "Combat"`, `weight > 0`, `advisory == false` |
| CFG-04 | Regra desconhecida | `ACConfig.GetRule("NAO_EXISTE")` | `nil` |
| CFG-05 | Regra advisory | `ACConfig.GetRule("CLIENT_EXECUTOR").advisory` | `true` |
| CFG-06 | Override não muta a base | `local c = ACConfig.WithOverrides({ enforce = true, scoring = { saturation = 50 } })` e depois `ACConfig.enforce` | `c.enforce == true`, `c.scoring.saturation == 50`, `ACConfig.enforce == false`, `ACConfig.scoring.saturation == 100` |
| CFG-07 | Override profundo preserva irmãos | `ACConfig.WithOverrides({ scoring = { saturation = 50 } }).scoring.decayHalfLifeSeconds` | igual ao original (`60`) |
| CFG-08 | Config inválida é detectada | `ACConfig.WithOverrides({ tiers = {} }):Validate()` | `false` e erro mencionando `tiers` |
| CFG-09 | Imutabilidade | `ACConfig.scoring.saturation = 1` | erro de tabela congelada |
| CFG-10 | Evidência limitada a 2 KB | `ACConfig.evidence.maxBytes` | `2048` |
| CFG-11 | Retenção definida | `ACConfig.retention.evidenceDays` | `30` |
| CFG-12 | Tier base começa em zero | `ACConfig.tiers[1].min` | `0` |

---

## 2. ACEvidence

| ID | Cenário | Entrada | Saída esperada |
|----|---------|---------|----------------|
| EVD-01 | Evento válido mínimo | `New({ userId = 1, category = "Combat", source = "ACS_Server.Damage", ruleId = "COMBAT_DMG_NO_LOS", severity = "high" })` | tabela congelada com `schemaVersion = 1`, `confidence = 1`, `data = {}`, `hash` de 8 hex, `ruleVersion` preenchido |
| EVD-02 | Campos obrigatórios | `New({ category = "Combat" })` | erro contendo `[ACEvidence] campo invalido: userId` |
| EVD-03 | Categoria desconhecida | `category = "Banana"` | erro contendo `[ACEvidence] campo invalido: category` |
| EVD-04 | UserId não inteiro | `userId = 1.5` | erro contendo `[ACEvidence] campo invalido: userId` |
| EVD-05 | Confiança fora da faixa | `confidence = 1.5` | erro contendo `[ACEvidence] campo invalido: confidence` |
| EVD-06 | Confiança NaN | `confidence = 0/0` | erro contendo `[ACEvidence] campo invalido: confidence` |
| EVD-07 | `TryNew` não lança | `TryNew({})` | `nil` e mensagem contendo `[ACEvidence] campo invalido: userId` |
| EVD-08 | Hash determinístico | `New(specA)` duas vezes, com `timestamp` fixo | `hash` igual nas duas |
| EVD-09 | Ordem de chaves não altera hash | `data = { a = 1, b = 2 }` vs `data = { b = 2, a = 1 }` | mesmo `hash` |
| EVD-10 | Conteúdo diferente muda hash | `data = { a = 1 }` vs `data = { a = 2 }` | `hash` diferente |
| EVD-11 | Chave sensível é redigida | `data = { webhook = "https://x", ok = 1 }` | `data.webhook == "<redigido>"`, `data.ok == 1`, `redacted == true` |
| EVD-12 | Chave sensível por composição | `data = { DiscordWebhookUrl = "https://x" }` | valor `"<redigido>"` |
| EVD-13 | Token exato | `data = { token = "abc" }` | `"<redigido>"` |
| EVD-14 | NaN em dado | `data = { n = 0/0 }` | `data.n == "<numero-invalido>"` |
| EVD-15 | Infinito em dado | `data = { n = math.huge }` | `"<numero-invalido>"` |
| EVD-16 | Função em dado | `data = { f = print }` | `"<function>"` |
| EVD-17 | Limite de profundidade | tabela aninhada 10 níveis | no 5º nível em diante `"<profundidade>"`; sem erro |
| EVD-18 | Limite de chaves | tabela com 100 chaves | no máximo 32 chaves + marcador `"<truncado>"`; total ≤ 2048 bytes |
| EVD-19 | Limite de string | string de 10 000 caracteres | valor truncado (≤ 259 caracteres com `...`) |
| EVD-20 | Limite total de 2 KB | 100 chaves × strings de 500 caracteres | `SizeOf(event.data) <= 2048`; `IsValid(event) == true` |
| EVD-21 | Tabela vazia | `data = {}` | `"{}"` serializado; `SizeOf == 2` |
| EVD-22 | Array preservado | `data = { "a", "b" }` | serialização `["a","b"]` |
| EVD-23 | UTF-8 inválido | `data = { s = string.char(255) }` | `"<utf8-invalido>"` |
| EVD-24 | Controle removido | `data = { s = "a\0b" }` | sem byte nulo (`"a?b"`) |
| EVD-25 | `IsValid` em lixo | `IsValid(nil)`, `IsValid(42)`, `IsValid({})` | `false` (sem erro) |
| EVD-26 | `IsValid` detecta adulteração | clone raso do evento válido com `ruleId = "OUTRA"` | `false` (hash recomputado difere) |
| EVD-27 | Imutabilidade | `event.ruleId = "x"` | erro de tabela congelada |
| EVD-28 | `data` também é congelado | `event.data.a = 1` | erro de tabela congelada |
| EVD-29 | Chave numérica | `data = { [1] = "x" }` | serializa igual a array `["x"]` |
| EVD-30 | Sem dependência de Roblox | rodar em Lune puro | carrega e executa sem `game`/`Instance` |

---

## 3. ACEventBus

| ID | Cenário | Entrada | Saída esperada |
|----|---------|---------|----------------|
| BUS-01 | Assinatura e disparo por categoria | `Subscribe("Combat", h)`; `Publish({ category = "Combat", n = 1 })` | `h` recebeu o evento uma vez |
| BUS-02 | Isolamento entre categorias | `Subscribe("Combat", h1)`, `Subscribe("Economy", h2)`; publish `Combat` | só `h1` chamado |
| BUS-03 | Múltiplos handlers | 3 assinaturas em `Combat`; 1 publish | 3 chamadas, na ordem de inscrição |
| BUS-04 | Wildcard | `SubscribeAll(h)`; publish `Combat` e `Economy` | 2 chamadas |
| BUS-05 | Erro em handler não derruba o barramento | handler `error("boom")` + handler sadio | sadio executa; `boom` vira mensagem de erro no log (via `SetErrorHandler` ou `print`), sem erro propagado |
| BUS-06 | Handler que yield é contrariado em modo estrito | `New({ strictYields = true })`; handler com `coroutine.yield()` | handler não completa; aviso de yield; próximo handler executa |
| BUS-07 | Modo normal não cria corrotina | `New()`; handler que lê `coroutine.running()` | igual ao thread do teste (sem corrotina extra) |
| BUS-08 | Desconectar durante o disparo | handler A desconecta B; A e B inscritos | A executa; B **não** executa (snapshot + flag `Connected`) |
| BUS-09 | Inscrever durante o disparo | handler A inscreve C; publish | C só executa no próximo publish |
| BUS-10 | Evento inválido | `Publish(nil)`, `Publish({})`, `Publish({ category = 1 })` | retorna `false`; nenhum handler chamado |
| BUS-11 | Categoria vazia | `Publish({ category = "" })` | `false` |
| BUS-12 | Categoria longa | string de 100 caracteres | `false` |
| BUS-13 | Conexão idempotente | `conn:Disconnect(); conn:Disconnect()` | sem erro; handler não mais chamado |
| BUS-14 | Contagem | 2 em `Combat`, 1 wildcard | `HandlerCount("Combat") == 2`, `HandlerCount("X") == 0`, `HandlerCount() == 3` |
| BUS-15 | `Clear` | `bus:Clear(); Publish(...)` | nenhum handler chamado |
| BUS-16 | Sem yield no `Publish` normal | handler `function() return 1 end` | `Publish` retorna `true` imediatamente |
| BUS-17 | Sem dependência de Roblox | rodar em Lune puro | carrega e executa sem `game` |

---

## 4. ACDecisionEngine

Config de teste: `ACConfig` padrão. `now` explícito. Pesos citados conforme `ACConfig.rules`.

| ID | Cenário | Entrada | Saída esperada |
|----|---------|---------|----------------|
| DEC-01 | Estado inicial | `Decide(1, 0)` | `score == 0`, `tier == 0`, `referral == nil`, `contributions == {}` |
| DEC-02 | Um evento de combate | `Observe({ userId = 1, ruleId = "COMBAT_DMG_NO_LOS" }, 0)` | `score` entre 28 e 32 (saturação suave de 35), `tier == 1` |
| DEC-03 | Repetição no combo | 2× `COMBAT_DMG_NO_LOS` em `now = 0, 1` | `score` entre 50 e 56; 2ª contribuição tem `hits == 2` e score acumulado da regra > 2× o peso (combo 1.15 aplicado) |
| DEC-04 | Decaimento | 1 evento em `0`; `Decide(1, 60)` | `score` ≈ metade do DEC-02 (±2), sem remover a entrada ainda |
| DEC-05 | Decaimento longo | 1 evento em `0`; `Decide(1, 600)` | `score == 0` (entrada abaixo do mínimo/projetada) |
| DEC-06 | Saturação | 10 regras distintas, `now` 0..9 | `score` entre 90 e 100, nunca > 100 |
| DEC-07 | Combo entre regras | 3 regras distintas em `now` 0..2 | multiplicador `comboMultiplier == 1.2`, `score` maior que sem combo |
| DEC-08 | Regra desconhecida é ignorada | `Observe({ userId = 1, ruleId = "NAO_EXISTE" }, 0)` | `score == 0`; estado inalterado |
| DEC-09 | Evento inválido é ignorado | `Observe({ userId = "x", ruleId = 1 }, 0)` | `score == 0`; sem erro |
| DEC-10 | Confiança escala peso | `Observe(..., confidence = 0.5)` | contribuição = metade do DEC-02 (±1) |
| DEC-11 | Confiança é clampada | `confidence = 5` | igual a `confidence = 1` |
| DEC-12 | Advisory sozinho não encaminha | 10 eventos advisory (3 regras `CLIENT_*`) em `now` 0..9 | `tier >= 2`, `advisoryOnly == true`, `referral == nil` |
| DEC-03b | Advisory + invariantes | `CLIENT_EXECUTOR` + `COMBAT_MODTABLE_OVER` + `COMBAT_DMG_NO_LOS` + `WORLD_DOOR_NOT_OWNED` | `advisoryOnly == false`; `referral` conforme tier (esperado T4/`AdminReview`) |
| DEC-13 | Reset | após eventos, `Reset(1)`; `Decide(1, 0)` | `score == 0` |
| DEC-14 | Isolamento por jogador | eventos em userId 1; `Decide(2, 0)` | `score == 0` |
| DEC-15 | `Decide` não muta | `Decide(1, 0)` duas vezes seguidas | mesmo resultado nas duas |
| DEC-16 | Config sem seções | `New({})` | erro contendo `[ACDecisionEngine] config invalida: rules` |
| DEC-17 | Tiers fora de ordem | config com tiers invertidos | `New` ordena internamente e o tier é o correto |
| DEC-18 | Teto por regra | 100 eventos da mesma regra | contribuição da regra ≤ `maxScore` (100); score total ≤ 100 |
| DEC-19 | Sem punição | qualquer decisão | decisão **não** contém campo `action`, `kick` ou `ban`; só `tier`, `verdict`, `referral` |
| DEC-20 | Relógio injetado | `New(ACConfig, function() return 42 end)`; `Observe(event)` | `now = 42` usado no decaimento |

---

## 5. Integração entre módulos (fumaça)

| ID | Cenário | Entrada | Saída esperada |
|----|---------|---------|----------------|
| INT-01 | Evidência → bus → decisão | `local e = ACEvidence.New(spec)`; `bus:Subscribe(e.category, function(ev) engine:Observe(ev, 0) end)`; `bus:Publish(e)` | decisão com `score > 0` |
| INT-02 | Advisory não encaminha | evidência `CLIENT_EXECUTOR` publicada | `advisoryOnly == true`, `referral == nil` |
| INT-03 | Evento malformado no bus | `bus:Publish({})` | `false`; decisão permanece `0` |
| INT-04 | Bundle de campos | `ACEvidence.IsValid(ACEvidence.New(spec))` | `true` |

---

## Como executar

1. Com Lune instalado: `lune run <arquivo-de-teste>` carregando os módulos de `src/` por caminho.
2. No Roblox Studio (place de teste, **não** o jogo): colar cada módulo em um ModuleScript e rodar os cenários pelo command bar / `execute_luau` puro.
3. Em CI: Luau CLI + runner (a definir em `roblox-tooling`).

Estado atual: **executado em 16/12/2026** com Lune 0.11.2 - 85/85 dos cenários deste documento passaram (ver "Resultado da execução" no início). Os anexos abaixo registram cada ID.

---

## Anexo A - Resultado por cenário

Todos os IDs abaixo foram executados (o harness não tem skip: cada caso é PASS ou FAIL).

- **ACConfig (13/13):** CFG-01 PASS, CFG-02 PASS, CFG-03 PASS, CFG-04 PASS, CFG-05 PASS, CFG-06 PASS, CFG-07 PASS, CFG-08 PASS, CFG-09 PASS, CFG-10 PASS, CFG-11 PASS, CFG-12 PASS, extra `GetRule` na derivada PASS.
- **ACEvidence (30/30):** EVD-01 PASS, EVD-02 PASS, EVD-03 PASS, EVD-04 PASS, EVD-05 PASS, EVD-06 PASS, EVD-07 PASS, EVD-08 PASS, EVD-09 PASS, EVD-10 PASS, EVD-11 PASS, EVD-12 PASS, EVD-13 PASS, EVD-14 PASS, EVD-15 PASS, EVD-16 PASS, EVD-17 PASS, EVD-18 PASS, EVD-19 PASS, EVD-20 PASS, EVD-21 PASS, EVD-22 PASS, EVD-23 PASS, EVD-24 PASS, EVD-25 PASS, EVD-26 PASS, EVD-27 PASS, EVD-28 PASS, EVD-29 PASS, EVD-30 PASS.
- **ACEventBus (17/17):** BUS-01 PASS, BUS-02 PASS, BUS-03 PASS, BUS-04 PASS, BUS-05 PASS, BUS-06 PASS, BUS-07 PASS, BUS-08 PASS, BUS-09 PASS, BUS-10 PASS, BUS-11 PASS, BUS-12 PASS, BUS-13 PASS, BUS-14 PASS, BUS-15 PASS, BUS-16 PASS, BUS-17 PASS.
- **ACDecisionEngine (21/21):** DEC-01 PASS, DEC-02 PASS, DEC-03 PASS, DEC-04 PASS, DEC-05 PASS, DEC-06 PASS, DEC-07 PASS, DEC-08 PASS, DEC-09 PASS, DEC-10 PASS, DEC-11 PASS, DEC-12 PASS, DEC-03b PASS, DEC-13 PASS, DEC-14 PASS, DEC-15 PASS, DEC-16 PASS, DEC-17 PASS, DEC-18 PASS, DEC-19 PASS, DEC-20 PASS.
- **Integração (4/4):** INT-01 PASS, INT-02 PASS, INT-03 PASS, INT-04 PASS.

## Anexo B - Cobertura dos módulos dos colegas nesta rodada

| Módulo | Roteiro | Executado em Lune | Resultado |
|--------|---------|-------------------|-----------|
| `ACRateLimiter` | `docs/Testes-manuais.md` §2 | Sim, `tests/acratelimiter_test.luau` (13 cenários) | 13/13 PASS |
| `ACValidate` | `docs/Testes-manuais.md` §1 | Parcial, `tests/acvalidate_test.luau` (22 cenários de tipos puros) | 22/22 PASS. Validadores de `Vector3`, `CFrame`, `Color3`, `Instance`, `Player`, `Humanoid` e `Tool` exigem runtime Roblox - **pendentes** |
| `ACRemoteGuard` | `docs/Testes-manuais.md` §3 | Parcial, `tests/acremoteguard_test.luau` (12 cenários) com mocks de `game`/`script`/`require` | 12/12 PASS. `attach` com `RemoteEvent` real e a janela de dedup de 5 s - **pendentes** |
| `ACMovement` / `ACGrants` | `docs/Testes-manuais-Movimento.md` | Não | Dependem de `workspace`, `Players`, personagem, `RunService`, `task` e física real; em Lune isso testaria os mocks, não o módulo. Roteiro permanece no documento do colega para playtest autorizado |

Divergências doc↔código observadas (não corrigidas para não editar módulo de colega):
- `docs/Testes-manuais.md` chama `reg:wrap(...)` e `reg:attach()` com dois-pontos, mas `ACRemoteGuard` expõe `reg.wrap(...)` e `reg.attach()` sem `self` (ponto).
- O caso de rate do mesmo roteiro espera a 4ª chamada bloqueada, mas em modo sombra o guard deixa passar por design; o teste só bloqueia com `setEnforce(..., true)`.
- O caso de dedup espera 1 evento em 10 chamadas inválidas, mas após 3 chamadas o rate limit gera um motivo diferente e, portanto, um segundo evento. O teste isola dedup com rate alto.

