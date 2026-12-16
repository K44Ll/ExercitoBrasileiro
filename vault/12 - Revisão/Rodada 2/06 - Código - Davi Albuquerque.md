---
tags: [revisao, rodada-2, codigo]
status: concluido
---

# Código - Davi Albuquerque (Rodada 2 - Correção)

## Resumo

Correções aplicadas apenas nos scripts exclusivamente meus: `Thread` e `Shared.Hello` (tombstones), `Webhook` (helper morto, proxy documentado, URL inválida com erro claro), `TextSafety` (limite em caracteres UTF-8), `Hitmarker` (número mágico), `Ragdoll` (constraint duplicada) e `CombatLog` (API `Push`/`Clear`). Cada alteração foi relida no Studio depois do `multi_edit` (evidência abaixo). `K-03` (Signal/Trove) ficou só documentado com plano, e os findings cujos donos nesta rodada são outros agentes ficaram adiados.

## Correções

| Finding | Mudança aplicada | Verificação (releitura pós-edit) | Status |
|---|---|---|---|
| **K-15** `Thread` morto | Fonte substituída por tombstone: comentário + `error("ACS_Engine.Modules.Thread está obsoleto; use task.wait/task.spawn/task.delay.", 0)`. Não há ferramenta de exclusão de instância no MCP, então o tombstone é o mais próximo de "apagar": falha alto se alguém requerer. | `script_read` → 4 linhas, começa com `-- OBSOLETO (K-15)` e termina em `error(...)`. Nenhuma referência a `Thread` no DataModel (grep da Rodada 1). | **Resolvido (tombstone)** |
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

## Erros novos encontrados ao reler

Nenhum. As releituras pós-edit mostram sintaxe íntegra nos 7 scripts; os tombstones não têm código após o `error`; o `CombatLog` mantém a tabela retornada (o `table.insert` do `ACS_Server` continua funcionando no array, as funções ficam em chaves de hash). O único ponto de atenção é comportamento, não sintaxe: se algum script requerer `Thread`/`Hello` por caminho dinâmico não detectado no grep, o tombstone agora lança erro explícito em vez de funcionar silenciosamente - o que é o objetivo.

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
