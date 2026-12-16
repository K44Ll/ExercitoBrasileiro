---
tags: [revisao, rodada-2, codigo]
status: concluido
---

# Código - Davi Albuquerque (Rodada 2 - Correção)

## Resumo

Correções aplicadas apenas nos scripts exclusivamente meus: `Thread` (shim de compatibilidade sobre `task.*`, após a regressão do tombstone), `Shared.Hello` (tombstone), `Webhook` (helper morto, proxy documentado, URL inválida com erro claro), `TextSafety` (limite em caracteres UTF-8), `Hitmarker` (número mágico), `Ragdoll` (constraint duplicada) e `CombatLog` (API `Push`/`Clear`). Cada alteração foi relida no Studio depois do `multi_edit` (evidência abaixo). `K-03` (Signal/Trove) ficou só documentado com plano, e os findings cujos donos nesta rodada são outros agentes ficaram adiados.

## Correções

| Finding | Mudança aplicada | Verificação (releitura pós-edit) | Status |
|---|---|---|---|
| **K-15** `Thread` morto | Primeira tentativa: tombstone com `error(...)`. **Regressão no playtest** (consumidor real: `ACS_Framework`). Correção final: shim de compatibilidade sobre `task.*` — ver "Regressão pós-playtest". | `script_grep('WaitForChild%("Thread"%)')` → único consumidor `ACS_Framework` l. 26; `loadstring(Thread.Source)` → sintaxe ok; execução → `Wait`/`Spawn`/`Delay` funcionam. | **Resolvido (shim)** |
| **K-16** `Shared.Hello` morto | Mesmo padrão: tombstone com `error("Shared.Hello está obsoleto e sem referências; remova o require.", 0)`. | `script_read` → 3 linhas + newline; sem referências (`Shared%.Hello` sem matches). | **Resolvido (tombstone)** |
| **K-18** `Webhook` | `_match` removida; `formatUrl` agora devolve `nil` quando a URL não é reconhecida; `module.new` erra com mensagem explícita; proxy `hooks.hyra.io` mantido de propósito e documentado em comentário. | `script_read` → arquivo de 45 linhas; `_match` não existe mais; `if not id or not token then return nil end`; `error("[Webhook] URL inválida...", 2)` em `new`. | **Resolvido** |
| **K-19** `TextSafety` | `ValidateIdentifier` passou a usar `pcall(utf8.len, normalized)` como `ValidateFreeText` já fazia: conta caracteres, não bytes, e rejeita UTF-8 inválido. | `script_read` → l. 37-43: `local ok, length = pcall(utf8.len, normalized)` / `if not ok or not length then return nil, "invalid_utf8"` / `if length == 0 or length > maxCharacters then return nil, "invalid_length"`. | **Resolvido** |
| **K-06** `Ragdoll` | Removido o segundo bloco `HA` (BallSocketConstraint da cabeça) que sobrescrevia a variável e deixava dois constraints no `Head`. | `script_read` 95-130 → existe um único `HA` (l. 102-106), seguido de `LAT`, `RAT` e depois `TLL` (l. 120). | **Resolvido** |
| **K-05** `Hitmarker` | Única mudança garantidamente equivalente: `Explosion[math.random(1, 7)]` → `Explosion[math.random(1, #Explosion)]` (a tabela tem exatamente 7 itens). A deduplicação dos branches **não** foi feita: sem playtest não é possível garantir equivalência visual das 15 branches. | `script_read` 825-833 → l. 829 `Explosion[math.random(1, #Explosion)]`. | **Parcial** (número mágico corrigido; refatoração de branches adiada) |
| **K-07** `CombatLog` | Módulo ganhou `MaxEntries`, `Push(entry)` (insere e descarta o mais antigo acima de 50) e `Clear()` (`table.clear`), com comentário avisando para não rebindar a tabela. O defeito principal está no `ACS_Server` (`CombatLog = {}` rebinda a variável local e `warn(CombatLog)` imprime a tabela) e o `ACS_Server` não é meu nesta rodada. | `script_read` → módulo com `Push`/`Clear`; `table.insert`/`table.remove`/`table.clear`. O `ACS_Server` continua usando `table.insert` + rebind (não editado). | **Parcial** (metade no módulo; metade adiada para o dono do `ACS_Server`) |
| **K-03** `Signal`/`Trove` | **Nada consolidado** (proibido nesta rodada: quebraria requires). Plano abaixo. | Mapa de redirects confirmado na Rodada 1 (`Signal@2.0.1` para comm/component/input/Packages; `@1.5.0` para timer/streamable; `Trove@1.1.0` para component/input/Packages; `@0.4.2` para streamable). | **Documentado (sem mudança)** |

## Plano de consolidação de pacotes (K-03)

Estado atual confirmado:

```text
Packages.Signal            -> sleitnick_signal@2.0.1
  comm.Signal              -> sleitnick_signal@2.0.1
  component.Signal         -> sleitnick_signal@2.0.1
  input.Signal             -> sleitnick_signal@2.0.1
  timer.Signal             -> sleitnick_signal@1.5.0   <- versão antiga
  streamable.Signal        -> sleitnick_signal@1.5.0   <- versão antiga
Packages.Trove             -> sleitnick_trove@1.1.0
  component.Trove          -> sleitnick_trove@1.1.0
  input.Trove              -> sleitnick_trove@1.1.0
  streamable.Trove         -> sleitnick_trove@0.4.2   <- versão antiga
```

Passos propostos (em rodada futura, com teste):
1. Confirmar que `streamable` e `timer` funcionam com `Signal@2.0.1`/`Trove@1.1.0` (as APIs mudaram entre versões; `Signal@2.0.1` mudou a assinatura de conexões/`Fire`).
2. Editar os redirects `_Index.sleitnick_streamable@1.2.4.Signal`, `_Index.sleitnick_timer@1.1.2.Signal` e `_Index.sleitnick_streamable@1.2.4.Trove` para as versões novas.
3. Rodar um smoke test de boot (sem playtest manual: teste unitário via `rbx-unit-test` ou playtest autorizado) cobrindo `Streamable` e `Timer`.
4. Só então remover as pastas `sleitnick_signal@1.5.0` e `sleitnick_trove@0.4.2`.
5. Alternativa mais barata: se `streamable`/`timer` não forem usados pelo jogo, apagar os pacotes inteiros em vez de atualizar.

## Adiados (não são meus nesta rodada ou dependem de decisão)

| Finding | Motivo |
|---|---|
| K-01 `WaitForChild` sem timeout | Arquivos principais são `ACS_Framework`, `StatusUI.Main`, `UIController`, `PrivateServerClient` - todos fora da minha lista desta rodada. |
| K-02 HD Admin (`require` remoto) | Envolve mover o HD Admin e decisão do dono do jogo; não está na minha lista. |
| K-04 wrappers de animação no `ACS_Framework` | `ACS_Framework` é de outro agente. |
| K-08 `Money2x` × `2xMoney` | Depende de `Economia` e `MoneyService` (não listados como meus) e de decisão de nome. |
| K-09 `DEVTEST` | Depende de `CodigosModule`/economia - fora da lista desta rodada. |
| K-10 `RopeDamper` duplicado | Não está na minha lista desta rodada. |
| K-11 APIs legadas | Transversal; maioria nos arquivos de outros agentes. |
| K-12 `AttModules` duplicados | Fora da lista desta rodada. |
| K-13 IDs de gamepass | Fora da lista desta rodada. |
| K-14 orquestração de loading/gamepasses | `Gamepasses.Launch`/`PatenteService` - fora da lista. |
| K-17 tipagem `--!strict` | Projeto inteiro; decidir convenção antes. |
| K-20/K-21/K-22 | UI e configs de terceiros; fora da lista. |
| Refatoração das branches do `Hitmarker` (K-05) | Não há como garantir equivalência visual sem playtest. |

## Regressão pós-playtest

**Sintoma:** no playtest, `ACS_Framework` falhou com "Requested module experienced an error while loading" porque a l. 26 ainda requer o `Thread` (`local Thread = require(Mods:WaitForChild("Thread"))`) e o tombstone da primeira tentativa lançava `error(...)` no topo do módulo.

**Causa raiz da conclusão errada na Rodada 1:** `script_grep("Thread")` é limitado a 50 resultados e os comentários do `TopbarPlus` esgotaram o limite antes de chegar ao `ACS_Framework`. O padrão específico `Modules%.Thread` não casou porque o require é `Mods:WaitForChild("Thread")`, sem a palavra "Modules". Lição: ausência de consumidores nunca é concluída por um grep truncado; usar padrões específicos e confirmar por leitura.

**Consumidores reais (verificados):** `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework` é o único:
- l. 26: require do módulo.
- l. 1328: `Thread:Wait(0.05)`; l. 2512: `Thread:Wait()`.
- l. 1672, 1677, 1682: `Thread:Spawn(function() ... end)`.
- l. 2001, 2007, 2019, 2025, 2038, 2044, 2053, 2058: `Thread:Spawn(CreateBullet)` / `Thread:Spawn(Recoil)`.
- `Thread:Delay` não é usado hoje, mas foi mantido na API.

**Correção aplicada (shim):**

```lua
local Thread = {}

function Thread:Wait(t)
	task.wait(t)
end

function Thread:Spawn(callback)
	task.spawn(callback)
end

function Thread:Delay(t, callback)
	task.delay(t, callback)
end

return Thread
```

Semântica preservada: `Wait(t)` equivale ao antigo laço de `Heartbeat:Wait()` até `t`; `Wait()` espera um frame; `Spawn(fn)` roda `fn` sem argumentos em nova thread (o antigo `BindableEvent.Event:connect` + `:Fire()`); `Delay(t, fn)` agenda a execução.

**Verificação sem playtest:**
- `loadstring(Thread.Source)` → sintaxe ok.
- Execução do módulo → tabela com `Wait`, `Spawn`, `Delay` (funções).
- `Spawn` chamou o callback imediatamente; `Delay(0.01)` disparou após `Wait(0.05)`.
- Releitura do Source: 18 linhas, `return Thread` no final.

**Nova passada por tombstones:** `script_grep("OBSOLETO")` só encontra `ReplicatedStorage.Shared.Hello` (K-16) e um comentário do `Economia`. `Hello` não tem consumidores (`WaitForChild("Hello")` sem matches; `%.Hello`/`"Hello"` só aparecem em strings de pacotes) e permanece como tombstone.

## Erros novos encontrados ao reler

- **Regressão K-15 (corrigida):** o tombstone quebrou um consumidor real. Não é erro de sintaxe, é erro de contrato: módulo com consumidor não pode ser tombstonado sem migrar o consumidor. A correção está na seção "Regressão pós-playtest"; o `Thread` agora é shim.
- Nas releituras após as correções não há erro de sintaxe; os demais scripts alterados (`Hello`, `Webhook`, `TextSafety`, `Hitmarker`, `Ragdoll`, `CombatLog`) não têm consumidores que dependam da API removida (`_match` era local; `ValidateIdentifier` só ficou mais permissivo para UTF-8).

## Snapshot atualizado em `game-source/`

- `ReplicatedStorage/Shared/Hello.lua`
- `ReplicatedStorage/ACS_Engine/Modules/Thread.lua`
- `ReplicatedStorage/ACS_Engine/Modules/Ragdoll.lua`
- `ReplicatedStorage/ACS_Engine/Modules/Hitmarker.lua`
- `ReplicatedStorage/ACS_Engine/GameRules/CombatLog.lua`
- `ServerScriptService/TextSafety.lua`
- `ServerScriptService/ACS_Server/Webhook.lua`
- `kick_message` não foi alterado (constantes puras, sem defeito).

## Links

[[Home]] · [[Equipe de Revisão]] · [[Manual da Revisão]] · [[06 - Código - Davi Albuquerque]] · [[Dívidas Técnicas]]
