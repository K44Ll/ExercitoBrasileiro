---
tags: [revisao, rodada-final, codigo]
status: concluido
---

# Código - Davi Albuquerque (Rodada Final de Verificação)

## Resumo

Varredura final no estado atual do DataModel, somente leitura no Studio e sem playtest. **307 scripts/módulos compilam sem erro de sintaxe** (`loadstring` em cada `BaseScript`/`ModuleScript`), os 23 redirects de `Packages` resolvem, nenhum `require` de `Mods`/`Engine`/`Rules` aponta para módulo inexistente e o único tombstone restante (`Shared.Hello`) não tem consumidores. Não há regressão nova. Permanecem findings conhecidos de rodadas anteriores, sendo o único de gravidade Média o `CombatLog` do `ACS_Server` (dono: outro agente).

## Findings remanescentes

| ID | Gravidade | Finding | Local | Evidência | Status |
|----|-----------|---------|-------|-----------|--------|
| K-07 | Média | `ACS_Server` ainda rebinda `CombatLog = {}` e imprime a tabela com `warn`, em vez de usar `CombatLog.Push/Clear` do módulo | `ServerScriptService.ACS_Server` l. 1029 | `script_grep("CombatLog = {}")` → `ACS_Server` l. 1029; `CombatLog%.Push`/`CombatLog%.Clear` só casam dentro do próprio módulo (nenhum uso) | Aberto (não é meu arquivo nesta rodada) |
| K-05 | Baixa | `Hitmarker` mantém 15 branches quase idênticos (só o número mágico foi corrigido) | `ReplicatedStorage.ACS_Engine.Modules.Hitmarker` | Branch de ~30 linhas repetido (som + partículas + flash); refatoração adiada por não dar para garantir equivalência visual sem playtest | Parcial |
| K-16 | Baixa | Tombstone de `Shared.Hello` permanece (sem ferramenta de exclusão de instância no MCP) | `ReplicatedStorage.Shared.Hello` | `WaitForChild("Hello")` sem matches; `"Hello"` só aparece em strings de pacotes | Aceito até exclusão manual |
| Novo | Baixa | `scanTextures` definido duas vezes no módulo de configuração de textura (subsistema morto) | `ReplicatedStorage.ACS_Engine.GunModels.golden AK-47.Handle.Chamber.Shell.CoreTextureSystem.TextureConfiguration` | Varredura de `function <nome>(` no mesmo `Source` → `scanTextures` 2x | Lead (módulo morto, D-05; sem impacto atual) |
| K-03 | Baixa | `Signal`/`Trove` continuam em duas versões (`1.5.0`/`2.0.1`, `0.4.2`/`1.1.0`) | `ReplicatedStorage.Packages._Index` | Plano de consolidação na Rodada 2; nada consolidado (quebraria requires) | Documentado |
| Info | Info | Webhook do Discord hardcoded em `ACS_Server` l. 35 (segredo exposto) | `ServerScriptService.ACS_Server` | `WebhookModule.new('https://discord.com/api/webhooks/<segredo>/<segredo>')` | Fora da minha área (D-03 / segurança) |
| Info | Info | Adiados de rodadas anteriores: K-01 (`WaitForChild` sem timeout), K-02 (HD Admin), K-04, K-08, K-09, K-10, K-11, K-12, K-13, K-14, K-17, K-20, K-21, K-22 | Vários | Ver [[06 - Código - Davi Albuquerque]] (Rodada 1) e [[06 - Código - Davi Albuquerque]] (Rodada 2) | Adiado |

## Verificações executadas (evidência)

### 1. Compilação de sintaxe (`loadstring`, sem executar lógica)

| Área | Scripts/módulos | Compilam | Falhas |
|---|---|---|---|
| `ReplicatedStorage` | 117 | 117 | 0 |
| `ServerScriptService` + `StarterPlayer` | 53 | 53 | 0 |
| `StarterGui` + `StarterPack` + `ServerStorage` + `Workspace` | 137 | 137 | 0 |
| **Total** | **307** | **307** | **0** |

Todos os 170 `BaseScript` + 137 `ModuleScript` do DataModel compilam. Nenhuma lógica foi executada.

### 2. Tombstones e erros de topo de módulo

- Varredura da primeira linha de código de cada `ModuleScript` por `error(` → apenas `ReplicatedStorage.Shared.Hello`.
- `Shared.Hello` não tem consumidores: `WaitForChild("Hello")` sem matches; `"Hello"`/`%.Hello` só aparecem em strings/specs de pacotes e no próprio tombstone.
- `Thread` deixou de ser tombstone: é o shim de compatibilidade (`Wait/Spawn/Delay` sobre `task.*`), re-lido com 18 linhas e `return Thread`.

### 3. Consumidores e requires

- `Thread`: consumidor único `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework` l. 26 (`require(Mods:WaitForChild("Thread"))`), que usa `Thread:Wait(0.05)` (l. 1328), `Thread:Wait()` (l. 2512) e 11 `Thread:Spawn(...)`. A API do shim cobre todos.
- `Mods:WaitForChild`, `Engine:WaitForChild` e `Rules:WaitForChild` em `ACS_Framework`, `ACS_Server`, `ACS_EventHandler` e `StatusUI.Stances`: todos os nomes existem nas pastas correspondentes (zero require inexistente).
- `Packages`: 23 redirects (13 públicos + 10 internos do `_Index`) verificados; **zero** apontando para versão inexistente.

### 4. Funções duplicadas

- `ACS_Engine.Modules`: zero nomes de função duplicados.
- Heurística global nos 137 `ModuleScripts`: `scanTextures` 2x em `TextureConfiguration` (módulo morto). Ocorrências em `evaera_promise` e `comm.Server` estão em escopos internos distintos de bibliotecas de terceiros - não tratadas como defeito.

### 5. Releitura dos alterados

`Thread`, `Shared.Hello`, `GameRules.CombatLog`, `TextSafety` e `ACS_Server.Webhook` foram relidos no estado atual e estão idênticos ao último snapshot aprovado (nenhum outro agente os modificou). `Ragdoll` e `Hitmarker` foram verificados pelas regiões alteradas na Rodada 2 (um único `HA` no R6; `#Explosion`).

## Correções aplicadas nesta rodada

**Nenhuma.** A rodada é somente leitura no Studio e nenhum finding exige correção urgente: o único de gravidade Média (K-07) está no `ACS_Server`, que pertence a outro agente nesta rodada. Nada foi editado no jogo.

## Veredito

**Sem regressões.** O núcleo de código está sintaticamente íntegro (307/307 compilam), sem requiere quebrado, sem tombstone com consumidor e sem duplicata nova em módulos de jogo. Resta 1 finding Médio conhecido (K-07, metade no `ACS_Server`) e dívidas Baixas/Info já documentadas.

## Links

[[Home]] · [[Equipe de Revisão]] · [[Manual da Revisão]] · [[06 - Código - Davi Albuquerque]] · [[Dívidas Técnicas]]
