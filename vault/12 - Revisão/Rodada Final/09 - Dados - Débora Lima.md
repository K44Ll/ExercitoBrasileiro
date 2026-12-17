---
tags: [revisao, rodada-final, dados]
status: concluido
---

# Dados - Débora Lima (Rodada final - verificação)

## Resumo

Varredura da persistência no estado atual: **F-01/E-01 corrigido nesta rodada** (com autorização explícita de edição) e, no adendo, **6 regressões de persistência apontadas pela Helena (F-01..F-06) também corrigidas**. Restam 2 riscos residuais Baixos justificados e 2 itens informativos - **zero findings abertos de gravidade Média+**. Minhas correções da Rodada 2 continuam intactas e nenhum outro agente criou escritores novos de DataStore: cada store tem um único dono. Os 5 scripts compilam no estado atual (`loadstring`).

**Veredito: ZERO findings abertos de gravidade Média+** - `Economia.createValue` agora só grava `.Value` em `ValueBase`, então a falha em criar a pasta `AutoEquip` não mata mais a thread antes de carregar/salvar o saldo.

## Estado verificado (hashes FNV-1a do Source normalizado)

| Script | Hash atual | Igual ao snapshot da Rodada 2? |
|---|---|---|
| `Economia` | `8237` / `922717842` | Sim (snapshot atualizado após F-01 e o adendo) |
| `CodigosService` | `7512` / `4229296931` | Sim (snapshot atualizado após o adendo) |
| `ArmarioService` | `12844` / `4003994200` | **Não** - alterado por outros agentes (kind por tokens, buffs base, contagem de acessórios) |
| `PrisaoServer` | `20609` / `343994618` | **Não** - alterado por outros agentes (lista positiva de oficiais, caminho das celas, tweens, posse da cela) |
| `PrivateServerService` | `13387` / `2942076072` | Sim |

Snapshots: `Economia`, `CodigosService` e `CodigosModule` foram atualizados após as correções desta rodada (checksum conferido). Os diffs de `ArmarioService`/`PrisaoServer` são de outros donos e não foram reescritos por mim; meus blocos de persistência nesses dois arquivos estão idênticos aos da Rodada 2 (verificado por leitura).

## Findings remanescentes

### F-01 - Crítica - E-01 (CORRIGIDO nesta rodada): `createValue` gravava `.Value` em `Folder` (podia zerar o saldo)

**Local:** `ServerScriptService.Economia` → `createValue` (linhas 170-178) e a chamada `createValue("Folder", "AutoEquip", plr)` (linha 183).

**Evidência:**
- Código (antes da correção):
  ```lua
  local function createValue(className, name, parent, defaultValue)
      local val = parent:FindFirstChild(name) or Instance.new(className)
      val.Name = name
      if not parent:FindFirstChild(name) then
          val.Value = defaultValue   -- linha 174
      end
      ...
  createValue("Folder", "AutoEquip", plr)  -- linha 183
  dinheiro.Value = dados.Dinheiro or 0     -- linha 185
  ```
- Teste puro no Studio (leitura, sem alterar nada): `ServerScriptService.services` é `Folder` e `pcall(function() return pasta.Value end)` retorna `false | Value is not a valid member of Folder`.
- O erro não é capturado: a thread de `onPlayerAdded` morre na linha 183, **antes** da linha 185 e antes das conexões de autosave (linhas 187+).

**Impacto:** o `Dinheiro` fica em `0` na sessão e, no leave, `onPlayerRemoving` grava `{Dinheiro = 0}` por cima do saldo real → **perda de todo o saldo do jogador**. Só não dispara quando a pasta `AutoEquip` já existe nesse instante - e ela é criada pela `ArmarioService` no próprio `PlayerAdded`, que também cede no `GetAsync`. Logo o disparo é intermitente/dependente de ordem (inferido; não testado em runtime).

**Correção aplicada (antes/depois):**
```
antes:    if not parent:FindFirstChild(name) then
              val.Value = defaultValue
          end
depois:   if not parent:FindFirstChild(name) and val:IsA("ValueBase") then
              val.Value = defaultValue
          end
```
`ValueBase` cobre `IntValue`, `BoolValue`, `StringValue` etc.; `Folder` não é `ValueBase` e passa a ser ignorado com segurança.

**Status:** **CORRIGIDO** - aplicado via `multi_edit` em `ServerScriptService.Economia` após autorização explícita; `loadstring` OK; snapshot `game-source/ServerScriptService/Economia.lua` conferido por checksum (`7432` / `3317306553`).

### F-02 - Baixa (residual, justificado) - Lock órfão por até 300 s

Se o servidor crashar ou o `UpdateAsync` do load commitar e a resposta se perder, o `PlayerData` fica com `__sessionLock` de um `jobId` morto até `SESSION_LOCK_TIMEOUT` (300 s). O jogador que reentrar nesse intervalo é expulso após as 5 tentativas. É o custo explícito do lock leve; o timeout garante a recuperação. **Status: justificado.**

### F-03 - Baixa (residual) - `carregarPendencia` sem retry

`ServerScriptService.PrisaoServer` → `carregarPendencia` (linhas 206-214) usa `GetAsync` em `pcall` único. Em falha, a pena pendente não é aplicada (direção segura) e não há log. As escritas já têm fila + retry. **Status: justificado** (baixa prioridade, sem risco de perda).

### F-04 - Info - `local versao` não utilizada em `Economia.migrate` (linha 40)

É o gancho de migração (`tonumber(dados.version) or 1`); a variável só será usada quando existir a primeira migração. Sem ação agora (lint apenas).

### F-05 - Info - Rollout do lock

Enquanto houver servidor antigo rodando o código anterior, ele pode gravar `PlayerData` sem respeitar `__sessionLock`. A proteção só vale quando todos os servidores usam a versão nova.

## Adendo - regressões apontadas pela Helena (corrigidas)

> Numeração: F-01..F-06 aqui são os IDs do relatório da Helena (adendo). Não têm relação com os residuais F-02..F-05 da seção anterior.

| ID | Gravidade | Problema | Correção aplicada | Status |
|----|-----------|----------|-------------------|--------|
| F-01 | Alta | `finalizado`/`encerrado`/`saving`/`claimed` eram globais por `UserId`: rejoin no mesmo servidor não salvava e o lock ficava preso | Estado virou `sessions[userId] = { claimed, saving, finalizado, encerrado }`, criado no `onPlayerAdded`; threads antigas guardam a própria sessão e não afetam a nova | **Corrigido** |
| F-02 | Média | `marcarCodigo` gravava sem checar o DataStore: dois servidores podiam premiar o mesmo código | `UpdateAsync` com check-and-set: se `old[codigo]` já existe, cancela (`nil`) e retorna `"jaUsado"` (não premia) | **Corrigido** |
| F-03 | Baixa | o rate limit era consumido antes de saber se o código era válido/carregado | `CheckRateLimit` movido para depois de cache carregado, código existente e não usado | **Corrigido** |
| F-04 | Baixa | guarda de `#codigo > 64` divergia de `MAX_CODE_LENGTH = 32` | normaliza primeiro e limita por `MAX_CODE_LENGTH` | **Corrigido** |
| F-05 | Baixa | `CodigosModule.item` fazia `clone.Parent = player.Backpack` sem nil-check | verifica `Backpack`; devolve `false` sem clonar se ausente | **Corrigido** |
| F-06 | Baixa | `salvarDados` capturava o saldo antes do retry | o transform do `UpdateAsync` lê `dinheiro.Value` no momento da escrita (fallback para o valor capturado se o jogador saiu) | **Corrigido** |

### F-01 - antes/depois
```lua
-- antes
local claimed = {}
local saving = {}
local finalizado = {}
local encerrado = {}
-- depois
local sessions = {} -- [userId] = { claimed, saving, finalizado, encerrado }
```
`onPlayerAdded` cria a sessão (`sessions[plr.UserId] = session`) e todo save/autosave compara `sessions[uid] == session` dentro do transform do `UpdateAsync`. Rejoin no mesmo servidor passa a criar uma sessão nova (autosave e save final voltam a funcionar) e um save atrasado da sessão antiga é cancelado em vez de sobrescrever a nova ou re-bloquear o lock. A sessão também é amarrada à instância do `Player` (`session.player = plr`): um `PlayerRemoving` atrasado de um join antigo não consegue mais marcar `encerrado`/`finalizado` na sessão do join novo.

### F-02 - antes/depois
Antes: `old[codigo] = true; return old` (a marcação nunca era checada). Depois: `if old[codigo] then return nil end`; o chamador trata `"jaUsado"` devolvendo "Voce ja usou esse codigo!" sem recompensa.

**Nota:** se a escrita commitou mas a resposta se perdeu, o retry vê o código já marcado e não premia - escolha conservadora (evita duplicação; pode consumir o código sem recompensa nesse caso raro).

### F-03/F-04 - ordem nova do handler
tipo → normalização → `MAX_CODE_LENGTH` → `ValidateIdentifier` → cache carregado → código existente → não usado → `CheckRateLimit` → pré-checagem → marcação idempotente → recompensa.

### F-05 - detalhe
`ReplicatedStorage.CodigosModule` → `CodigosModule.item` valida `Backpack` antes de clonar o item.

### F-06 - detalhe
`old.Dinheiro = (plr.Parent == players) and dinheiro.Value or valor` - durante o retry o valor gravado é o atual, não o capturado antes.

### Evidência do adendo
- `loadstring(Source)`: `Economia: OK`, `CodigosService: OK`, `CodigosModule: OK`.
- Snapshots conferidos por checksum: `Economia` `8237`/`922717842`; `CodigosService` `7512`/`4229296931`; `CodigosModule` `2265`/`1707602801`.
- Trechos relidos no Studio após as edições: `sessions` (Economia 17-19), transform com checagem de sessão (93-105), `onPlayerAdded`/autosave (150-224), `onPlayerRemoving` (229-250); `marcarCodigo` (CodigosService 60-88) e ordem do handler (160-218); `CodigosModule.item` (72-80).

## Concorrência entre escritores (estado atual)

Grep global por `GetDataStore`:

| Store | Chave | Escritor(es) | Leitor(es) |
|---|---|---|---|
| `PlayerData` | `UserId` (número; coercionado a string) | **`Economia` (único)** | `Economia` |
| `CodigosUsados_v1` | `tostring(UserId)` | `CodigosService` | `CodigosService` |
| `AutoEquip_v2` | `tostring(UserId)` | `ArmarioService` | `ArmarioService` |
| `PrisaoEB_v1` | `tostring(UserId)` | `PrisaoServer` | `PrisaoServer` |
| MemoryStore `PrivateServerCodes_v1` | `shortCode` | `PrivateServerService` | `PrivateServerService` |

Nenhum outro script do jogo usa `DataStoreService` (a declaração morta em `MoneyService` não existe mais). Dentro de `PlayerData` a concorrência restante é: (a) autosave × save final no mesmo servidor - serializada por `saving`/`encerrado`; (b) duas sessões/servidores - serializadas pelo session lock.

## Session lock: liberação em todos os caminhos?

| Caminho | Libera? | Evidência |
|---|---|---|
| Saída normal com save final OK | Sim | `salvarDados(plr, true)` → `claimed[uid] = nil` |
| Saída com save final falhando | Sim | `onPlayerRemoving` → `liberarLock(plr)` |
| Jogador saiu durante o load | Sim | guard `plr.Parent ~= players` → `liberarLock(plr)` |
| Shutdown (`BindToClose`) | Sim | passa por `onPlayerRemoving` (espera real de até 25 s) |
| Outra sessão é dona do lock | N/A | este servidor não marca `claimed` |
| Crash / commit sem resposta | **Não** | expira pelo timeout de 300 s (F-02) |

## O que foi corrigido nesta rodada

F-01/E-01 aplicado em `Economia` (guarda `val:IsA("ValueBase")` antes de `val.Value = defaultValue`), com compilação e snapshot verificados. Nova passada em `Economia`: as 4 chamadas de `createValue` são 3 `BoolValue` + 1 `Folder` - todas cobertas pela guarda; nenhum outro uso do padrão no arquivo. Confirmado intacto o que a Rodada 2 corrigiu: `PlayerData` com escritor único e lock, `CodigosUsados_v1` sem regravação de `{}` e marcação antes da recompensa, `AutoEquip_v2` bloqueando gravação em falha de leitura, fila de escrita e `BindToClose` da prisão, e o fallback honesto do MemoryStore.

## Verificações executadas

- Releitura integral dos 5 scripts no estado atual via `script_read`.
- Compilação: `loadstring(Source)` → `Economia: OK`, `CodigosService: OK`, `ArmarioService: OK`, `PrisaoServer: OK`, `PrivateServerService: OK`.
- `script_grep` global por `GetDataStore`, `UpdateAsync`, `SetAsync`, `MemoryStoreService`, `BindToClose`.
- Teste puro de `Folder.Value` via `execute_luau` (sem escrita no DataModel): erro confirmado.
- Hashes FNV-1a dos 5 scripts para comparar com os snapshots da Rodada 2.
- Após o patch: `loadstring` de `Economia` → OK; leitura do trecho alterado (linha 173) para confirmar a guarda; snapshot conferido por checksum (`7432` / `3317306553`).

Nenhum playtest foi executado; comportamento em runtime (lock, fila, autosave) permanece **inferido do código**, agora com o caminho de erro do `createValue` eliminado estaticamente.

## EB Evolution - QA-48: `__sessionLock` preso no Stop do Studio (corrigido)

> Origem: QA-48 em `vault/13 - Redesign de UI/07 - Relatório de QA.md` (S3, reproduzido em duas rodadas). Playtest autorizado no Studio `0fe4df79-cd99-41a1-a8a4-56f0f9d523da`.

### Reprodução e causa

Alterar `Dinheiro` e parar o play durante um autosave em voo deixou o registro com `__sessionLock` de `jobId=""` e `time` recente (em produção, `jobId` é único e o lock bloquearia o rejoin por até 300 s). Instrumentei o `Economia` no Studio e o Output mostrou `PlayerRemoving` e `BindToClose` finalizando a **mesma sessão em paralelo** (`save final ok? true` duas vezes). Causas:

1. **Finalização dupla**: não havia guarda entre `PlayerRemoving` e `BindToClose`; as duas threads alternavam `session.saving` e podiam ser mortas pelo shutdown no meio.
2. **TTL de 300 s sem heartbeat**: se a escrita de release não commitasse, o lock só expirava em 5 minutos.
3. **Falso sucesso**: `UpdateAsync` devolve o valor antigo quando o transform aborta; `carregarDados`/`salvarDados` aceitavam `result ~= nil` como sucesso (podia entrar sem ser dono do lock, ou declarar save que não aconteceu).
4. A janela de shutdown do Studio pode matar a escrita de release mesmo com `BindToClose` rodando (medido: a thread de `BindToClose` vive ~5 s; um `UpdateAsync` completa nessa janela, mas não há garantia).

### Correção

**`ServerScriptService.Economia`**:
- Lock virou **lease de 45 s renovado a cada 15 s** (heartbeat no loop de autosave, em tempo de parede, com guarda de skew). Servidor vivo nunca expira; servidor morto perde o lock em ≤45 s.
- **Finalizador único** `finalizarSessao` (flag `finalizando`) compartilhado por `PlayerRemoving` e `BindToClose`; `BindToClose` espera as threads com deadline de 25 s.
- `claimed`/`wrote` só aceitam gravação real; `liberarLock` tem retry e verifica o resultado.
- `LOAD_RETRIES = 7` (~54 s) cobre o TTL: rejoin espera o lock órfão expirar e assume, em vez de expulsar.

**`game-source/EB-Core/src/DataService.lua`** (mesmo modelo): `LOCK_TTL = 45`, `LOCK_REFRESH = 15`, `RefreshLock(player)`, `ReleaseAll()`, guarda `finalizing` no `Release`/drenagem. Testes novos: lease expira sem heartbeat / `RefreshLock` mantém vivo, e `ReleaseAll` permite rejoin imediato.

### Testes em playtest (Economia, 1 jogador)

| Cenário | Antes | Depois (lido após o shutdown terminar) |
|---|---|---|
| Stop durante autosave em voo | `{__sessionLock={jobId="",time=...}, Dinheiro=456}` | `{Dinheiro=112}`, sem lock |
| Stop imediato após mudança | (QA-48: lock preso) | `{Dinheiro=115}`, sem lock |
| Rejoin logo após Stop | - | carregou `115`; novo Stop gravou `{Dinheiro=116}`, sem lock |
| Lock de outro servidor a 40 s (TTL 45) | - | esperou 13,4 s, entrou com `118`, sem kick |
| Lock órfão de 51 s | - | takeover imediato, `112` |

Registro de teste restaurado ao estado original do QA: `{version=1, Dinheiro=0}`, sem `probe` e sem lock. Uma primeira leitura foi feita cedo demais (logo após "Game Stopped", com o `BindToClose` ainda rodando) e foi refeita após 10 s - os resultados acima são os refeitos.

### Verificações

- `loadstring`: `Economia` no próprio Studio (fonte exata) e `Economia`+`DataService` via Lune - OK.
- Snapshots (`game-source/`): `Economia` FNV-1a `1184676548` (11.094 bytes; cópia do Studio idêntica) e `DataService` FNV-1a `3627536291` (29.400 bytes).
- Lune: `DataService_test` **28 pass/0 fail** (inclui os 2 testes novos de lease), `EconomyService_test` 20/20, suíte completa 178/0 na medição (a equipe do EB Core segue adicionando testes ao staging em paralelo).

**Pendência de outro dono:** a linha do contrato `vault/14 - EB Evolution/01 - EB Core - Contratos.md` §7.3 ainda cita 300 s; o doc do EB Core já registra o lease de 45 s. QA-48 no relatório de QA ainda está como "Pendente de investigação".

## Perguntas

- ~~O timeout do lock (300 s) é aceitável para o caso de crash?~~ **Respondida nesta rodada:** não dependia só do timeout - virou lease de 45 s com heartbeat (ver seção QA-48 acima).

## Links

[[Home]] · [[Equipe de Revisão]] · [[DataStores]] · [[Salvamento e Carregamento]] · [[Economia]] · [[API de Patentes (eb-bot)]] · [[Prisão]] · [[Armário]] · [[Códigos e Recompensas]] · [[Private Server]]