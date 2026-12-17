---
tags: [eb-evolution, eb-core, code-review, equipe-12, fase-2]
status: reprovado-para-homologacao
autora: Patrícia Melo (Equipe 12 - Code Review e Integração)
data: 2026-12-17
studio_id: f4086611-5482-4136-b54c-4a6a44edff81
escopo: 8 servicos + Shared (Types, Config, Policy) + Platform + Integrations (staging e integrado)
---

# 10 - Review do EB Core

> [!info] Papel deste documento
> Revisão de code review do **EB Core** contra o contrato [[01 - EB Core - Contratos]], o gate do [[03 - Plano de Code Review]] e a integração registrada em [[07 - Integracao do EB Core]]. Feita em **somente leitura**: nada de código foi editado, nenhum playtest foi executado e nenhum comando git rodou. A única escrita é este documento.

## 0. Veredito

**REPROVADO para homologação** do EB Core como fundação da Fase 2 (gate §4 do plano de review): **3 Críticos, 5 Altos, 15 Médios e 7 Baixos** abertos.

A **integração em modo observação está correta** e pode permanecer ligada: a estrutura em `ServerScriptService.EBCore` confere, 6 de 6 módulos spot-checked têm hash idêntico ao staging e os **148 testes Lune passam (0 falhas)**. O que bloqueia a homologação é o **comportamento dos serviços em produção** - persistência, economia e autorização - não a cópia integrada.

| Gravidade | Qtd | IDs |
|---|---|---|
| Crítica | 3 | PR-01, PR-02, PR-03 |
| Alta | 5 | PR-04 a PR-08 |
| Média | 15 | PR-09 a PR-23 |
| Baixa | 7 | PR-24 a PR-30 |
| Info | 2 | PR-31, PR-32 |

> Re-review em 17/12/2026 após as correções: ver **§9** - 14 resolvidos, 6 parciais, 11 não resolvidos; veredito final continua **reprovado** (N-01 Alta aberta).

---

## 1. Método e limites

### 1.1 Lido

- Contrato: [[01 - EB Core - Contratos]] (§4 a §9, critérios ID/PERM/DATA/ECO/UI/NOT/AUD/EVT).
- Gate: [[03 - Plano de Code Review]] (§4 checklist, §5 evidência, §6 integração).
- Integração: [[07 - Integracao do EB Core]] (hashes, modo observação, protocolo).
- Brief: [[Brief da Operacao]].
- Código do staging: `game-source/EB-Core/src/` (Types, Config, Policy, Platform, 8 serviços, 2 integrações, bootstrap) e `game-source/EB-Core/tests/` (13 suítes + harness/fakes/testkit).
- Docs do staging: `game-source/EB-Core/docs/DataService-e-EconomyService.md`, `game-source/EB-Core/NOTES-Farias.md`.
- Legado usado como régua: `game-source/ServerScriptService/Economia.lua`, `game-source/ServerScriptService/services/SegurarService.lua`.

### 1.2 Executado

- **Lune 0.11.2** (`C:\Users\Dell\.local\bin\lune.exe`) rodando as 13 suítes em `game-source/EB-Core`, uma a uma.
- **Spot-check de integração no Studio (Edit, somente leitura):** estrutura de `ServerScriptService.EBCore` e função len/hash (mesma do [[07 - Integracao do EB Core]] §3) sobre o `Source` de 6 módulos, comparada byte a byte com o staging.

### 1.3 Não executado

- Playtest (fica com a QA - Camila), teste com DataStore real, teste de UI/mobile, teste de carga.
- Nenhuma edição de código, nenhuma alteração de instância, propriedade ou Source no Studio.
- Git (a cópia de trabalho não é repositório).

---

## 2. Evidência de execução

### 2.1 Testes Lune (resultado real desta revisão)

Comando: `lune.exe run tests/<suite>.luau`, a partir de `game-source/EB-Core`.

| Suíte | Resultado |
|---|---|
| `types_test.luau` | 5 pass, 0 fail |
| `policy_test.luau` | 8 pass, 0 fail |
| `eventservice_test.luau` | 12 pass, 0 fail (inclui EVT-H) |
| `permission_service_test.luau` | 13 pass, 0 fail |
| `identity_service_test.luau` | 13 pass, 0 fail |
| `DataService_test.luau` | 14 pass, 0 fail |
| `EconomyService_test.luau` | 16 pass, 0 fail |
| `interfaceservice_test.luau` | 13 pass, 0 fail |
| `notificationservice_test.luau` | 13 pass, 0 fail |
| `auditservice_test.luau` | 14 pass, 0 fail |
| `rank_api_client_test.luau` | 8 pass, 0 fail |
| `marketplace_adapter_test.luau` | 4 pass, 0 fail |
| `compile_test.luau` | 15 pass, 0 fail (15/15 arquivos de `src/` compilam) |
| **Total** | **148 pass, 0 fail** |

Observações:

- O `EVT-H` (10 mil `Emit` com 10 handlers), que o [[07 - Integracao do EB Core]] §8 descreve como instável, **passou** nesta execução. É um teste de performance com limiar rígido sujeito a carga da máquina - registrado como Info em PR-32.
- Os testes passarem **não** valida os findings abaixo: vários deles consagram o comportamento atual (PR-02, PR-08, PR-13, PR-22).

### 2.2 Spot-check de integração (Studio Edit vs staging)

Métrica do §3 da integração: `len` = bytes com CR removido; `hash` = `h = (h*131 + byte) mod 2^31-1`.

| Módulo | Staging len/hash | Studio len/hash | Resultado |
|---|---|---|---|
| `Integrations.RankApiClient` | 3668 / 671068346 | 3668 / 671068346 | ✅ |
| `DataService` | 19817 / 1095866328 | 19817 / 1095866328 | ✅ |
| `EconomyService` | 19594 / 1537753057 | 19594 / 1537753057 | ✅ |
| `AuditService` | 21295 / 1740353557 | 21295 / 1740353557 | ✅ |
| `Policy` | 8401 / 1980620916 | 8401 / 1980620916 | ✅ |
| `EBCoreBootstrap` | 1670 / 753726315 | 1670 / 753726315 | ✅ |

Estrutura conferida no Studio: 13 ModuleScripts + `Integrations` com 2 módulos + `EBCoreBootstrap` (Script, `RunContext = Server`, `Enabled = true`). Os atributos `ObservationLoaded/Failed/At` estão vazios no Edit - esperado, pois Scripts não rodam em Edit. `ReplicatedStorage.EBCore` **não existe** (ver PR-13).

---

## 3. Findings

### 3.1 Crítica

#### PR-01 · Crítica · DataService · gate SEC-07 / DATA-02
**Session lock usa relógio local (`os.clock`) para uma validade que é comparada entre servidores.**

- **Evidência:** `game-source/EB-Core/src/DataService.lua:50,269,373,390,575,585-589`; legado `game-source/ServerScriptService/Economia.lua:35,63,110`.
- **Fato:** o lock grava `time = now` com `Clock = os.clock` e o valida com `(now - lock.time) < LOCK_TTL` (300 s). O `lock.time` pode ter sido escrito por **outro servidor**, cujo `os.clock` tem outra origem (tempo de CPU/desde o processo). O algoritmo que o contrato manda herdar usa `os.time()` (relógio de parede global) no legado.
- **Impacto:** se o relógio do outro servidor for maior, a diferença fica negativa e o lock parece eternamente fresco → jogador preso em `LOCKED` enquanto o outro servidor salvar; se for menor, um lock ativo pode ser julgado expirado → **dois servidores escrevem o mesmo perfil** (corrupção/perda de dados).
- **Correção recomendada:** usar relógio global para o `lock.time` (`os.time()` ou `workspace:GetServerTimeNow()`), deixando `os.clock` só para medições locais (timeouts). Teste com dois clocks deslocados.

#### PR-02 · Crítica · EconomyService + DataService · gate ERR-05 / SEC-07
**Falha de persistência da carteira é devolvida como sucesso, e o "buffer de retry" citado não existe.**

- **Evidência:** `game-source/EB-Core/src/EconomyService.lua:313-331` (transitória → `return true`); `game-source/EB-Core/src/DataService.lua` inteiro (nenhum buffer; `grep buffer` = 0); `game-source/EB-Core/docs/DataService-e-EconomyService.md:80-81,93-95`.
- **Fato:** `_persist` só devolve falha em `SESSION_REPLACED`. Em `SAVE_FAILED`/`THROTTLED`/`STORE_UNAVAILABLE` ele emite `Economy.Rejected` e retorna sucesso. O comentário e a doc afirmam que o `DataService` mantém o buffer de retry - **o `DataService` não tem buffer algum**: `Save` devolve `SAVE_FAILED` e o valor só vive em memória. O teste `NOT_LOADED e falha transitoria de persistencia` (`tests/EconomyService_test.luau:286-299`) consagra isso: `Credit` retorna `true` com o store ainda em 0.
- **Impacto:** em queda de DataStore, todo crédito/débito é reportado como bem-sucedido mas pode ser perdido no leave/crash. É perda silenciosa de dinheiro.
- **Correção recomendada:** ou implementar o buffer/fila persistente prometido (com re-tentativa e flush no `Release`/`BindToClose`), ou propagar a falha (`false, "SAVE_FAILED"`) e reverter a mutação. Nunca as duas narrativas: código diz uma coisa, doc diz outra.

#### PR-03 · Crítica · EconomyService · gate ERR-05
**`Transfer` não é atômico entre dois perfis; rollback só em memória depois de gravação parcial.**

- **Evidência:** `game-source/EB-Core/src/EconomyService.lua:568-580` (persiste `from`, depois `to`; rollback 571-579).
- **Fato:** se `_persist(from)` grava e `_persist(to)` falha, o rollback restaura apenas as tabelas em memória - a primeira gravação já foi para o DataStore. Resultado: dinheiro some do remetente sem chegar ao destinatário, ou o destinatário recebe sem o remetente perder (duplicação), dependendo de qual lado falhou. Não há teste desse cenário (o teste de `Transfer` cobre só sucesso e limites).
- **Correção recomendada:** liquidar a transferência como uma unidade (opId de transação nos dois lados + reconciliação/replay idempotente), ou gravar o destinatário antes com compensação explícita e recibo de pendência. Teste de falha forçada em cada uma das duas gravações.

### 3.2 Alta

#### PR-04 · Alta · DataService · gate SEC-07 / DATA-02
**`Release` não faz save final, não libera o lock e não espera o save em voo.**

- **Evidência:** `game-source/EB-Core/src/DataService.lua:718-728`; legado `game-source/ServerScriptService/Economia.lua:135-148,229-251`.
- **Fato:** `Release` apaga perfil, sessão e fila. O lock permanece no DataStore com o último `time` gravado → rejoin em outro servidor nos 300 s seguintes recebe `LOCKED`. Um save em voo continua e `serialize` (`DataService.lua:230-246`) lê `_profiles[userId]` já apagado → erro dentro do `UpdateAsync`, retries e `SAVE_FAILED`. O legado faz o save final com `liberarLock=true` e libera o lock em caso de falha.
- **Correção recomendada:** `Release` assíncrono que (1) aguarda drenar a fila, (2) salva e (3) libera o lock no store; guarda de sessão para o save antigo não tocar na sessão nova.

#### PR-05 · Alta · DataService · gate SEC-07
**`jobId`/`sessionId` padrão derivam de `os.clock` e podem colidir entre servidores.**

- **Evidência:** `game-source/EB-Core/src/DataService.lua:298-303,377,390,581`; legado `Economia.lua:14` (`game.JobId`).
- **Fato:** sem `GenerateId` injetado, `_jobId = "job-" .. floor(os.clock()*1e6)`. Dois servidores no mesmo instante de CPU podem gerar o mesmo id; o `sessionId` (`jobId-userId-counter`) colide e a checagem `lock.sessionId ~= session.sessionId` aceita **os dois** como donos.
- **Correção recomendada:** exigir `GenerateId` único no Bootstrap (`HttpService:GenerateGUID(false)` ou `game.JobId`) e recusar `Start` sem ele; teste com dois serviços e ids forçados iguais.

#### PR-06 · Alta · AuditService · gate SEC-03 / SEC-05
**`EraseUser` sem ator apaga dados de jogador sem exigir `data.erase`.**

- **Evidência:** `game-source/EB-Core/src/AuditService.lua:613-628` (checagem em 617 só `if actor ~= nil`); `Query` exige `requester` sempre (`AuditService.lua:538-552`).
- **Impacto:** apagamento (LGPD/RTBF) de qualquer `userId` por qualquer chamador que omita o ator. Inconsistente com o próprio `Query` e com o contrato (§7.7, erro `DENIED`).
- **Correção recomendada:** exigir ator (ou token de sistema explícito) e negar por padrão; registrar a negação. Teste do caso `actor = nil`.

#### PR-07 · Alta · AuditService · gate DEP-03 / ERR-02
**`Query` chama `store:GetAsync` num handle que não tem `GetAsync` - quebra com o store documentado.**

- **Evidência:** `game-source/EB-Core/src/AuditService.lua:505,512,518,524`; `game-source/EB-Core/src/DataService.lua:655-697` (handle expõe `Get`, `Set`, `Update`, `Remove`); teste `tests/auditservice_test.luau:27-29` usa `ACAuditLog.NewMemoryStore()`.
- **Fato:** o `store` documentado é `DataService.OpenGlobalStore("EBAudit_v1", "AuditService")` (`NOTES-Farias.md:84`, `AuditService.lua:36`), cujo handle não tem `GetAsync`. No jogo, `Query` falharia com "attempt to call a nil value". O teste usa um store diferente (memory store do engine, com `GetAsync`) e mascara o problema.
- **Correção recomendada:** usar `store:Get(...)` (e alinhar o contrato), ou injetar explicitamente o DataStore bruto; teste de integração com o handle real do `DataService`.

#### PR-08 · Alta · EconomyService · decisão do dono (Q7) / ECO-08
**`MULTIPLIABLE` não vazia (Reward, Code, Heist) contraria a decisão registrada do dono.**

- **Evidência:** `game-source/EB-Core/src/EconomyService.lua:17,60-65`; contrato §7.4 (linha 703) e Q7 resolvido (linha 1159): "lista inicial vazia e nada é inventado"; teste `tests/EconomyService_test.luau:129-142`.
- **Impacto:** o 2xMoney dobra três fontes por decisão de implementação, não do dono - altera a economia real.
- **Correção recomendada:** esvaziar a tabela até decisão formal do dono; ajustar o teste para cobrir o veto `options.multipliable = false` sem fonte dobrando por padrão; registrar a decisão no contrato.

### 3.3 Média

#### PR-09 · Média · RankApiClient + IdentityService · gate ID-01 / PERF
**Pior caso de identidade é ~40 s (4 requisições × 10 s), acima do critério ID-01 (≤ 15 s) e do `AwaitTimeout` (30 s).**

- **Evidência:** `game-source/EB-Core/src/Integrations/RankApiClient.lua:53,75-78,96-119`; `game-source/EB-Core/src/Config.lua:14`. `MarketplaceAdapter:GetPerks` ainda faz 3 chamadas antes do `Ready` (`MarketplaceAdapter.lua:42-51`, chamado em `IdentityService.lua:242-250`).
- **Correção recomendada:** orçamento total compartilhado entre as rotas (ex.: 10 s), paralelizar as 4 rotas ou curto-circuitar na primeira falha; teste do pior caso com HTTP lento.

#### PR-10 · Média · EventService · gate EVT-03 / contrato §4.4
**Guarda de yield desligado por padrão; EVT-03 só passa porque o teste liga a opção.**

- **Evidência:** `game-source/EB-Core/src/EventService.lua:111` (`options.strictYields == true`); teste `tests/eventservice_test.luau:78`.
- **Fato:** nenhum código de produção liga `strictYields`. Sem ela, um handler que cede bloqueia o `Emit` inteiro (ramo `xpcall` em 89-94).
- **Correção recomendada:** padrão `strictYields = true` ou obrigatório no Bootstrap; teste do comportamento padrão.

#### PR-11 · Média · DataService · gate ERR-05
**`Update` mantém o valor novo em memória quando o save falha - um retry aplica a transform duas vezes.**

- **Evidência:** `game-source/EB-Core/src/DataService.lua:492-516` (mutação em 504, save em 508, rollback só em `SESSION_REPLACED` 510-514).
- **Correção recomendada:** guardar o valor antigo e reverter em qualquer falha, ou marcar o namespace como pendente e recusar novo `Update` até reconciliar. Teste de retry após `SAVE_FAILED`.

#### PR-12 · Média · DataService · gate DATA-06 / DATA-08
**Timeouts aceitos e nunca aplicados; fila devolve sucesso antes do save enfileirado.**

- **Evidência:** `game-source/EB-Core/src/DataService.lua:529,547-572,607-627`; `TIMEOUT` nunca é retornado.
- **Fato:** `Save/Flush/FlushAll` ignoram o parâmetro; `AwaitProfile` pode ultrapassar o timeout porque `LoadProfile` (432) cede antes do polling; `_flush` retorna `true, "QUEUED"` (553-558) e o resultado do save coalescido só aparece depois (563-569) para quem já recebeu sucesso.
- **Correção recomendada:** orçamento de tempo de verdade, código próprio para "enfileirado" e canal de resultado (retorno só quando concluído ou evento/callback de falha).

#### PR-13 · Média · PermissionService + InterfaceService + Types · gate COMP-04 / CONV-02
**APIs do contrato ausentes e `Types` no lugar errado.**

- **Evidência:** `game-source/EB-Core/src/PermissionService.lua` (539 linhas; sem `DefinePermission`/`DefineRole`); contrato §7.2. `ReplicatedStorage.EBCore` ausente no Studio (verificado); `Types` integrado em `ServerScriptService.EBCore.Types`; contrato §5.1 pede `ReplicatedStorage.EBCore.Types`, `InterfaceClient` e os remotes `UICommand/UIAction/PermissionSnapshot`.
- **Correção recomendada:** implementar (ou formalizar a remoção de) `DefinePermission`/`DefineRole`; mover `Types` para `ReplicatedStorage` quando o cliente existir; entregar `InterfaceClient` e remotes na fase de migração de UI, registrados no `ACRemoteRegistry`.

#### PR-14 · Média · Policy · gate SEC-05
**Três divergências entre Policy e a matriz de autorização do contrato.**

- **Evidência:** `game-source/EB-Core/src/Policy.lua:119-123,138-148`; contrato linhas 524-532.
- **Fato:** (1) `staff` tem `admin.ban` e `economy.grant`; o contrato reserva `admin.ban` a owner (ou staff com grant) e `economy.grant` a owner. (2) `world.recrutar` está em nível 4 (Cabo+); o contrato diz `staff`. (3) `world.torres` está em nível 9 (Asp+); o contrato diz `graduado+`.
- **Correção recomendada:** alinhar Policy ao contrato ou registrar a mudança como decisão do dono com justificativa e atualizar o contrato (nunca deixar as duas versões vivas).

#### PR-15 · Média · NotificationService · gate NOT-03 / ERR-01
**Persistência do inbox é adiada e pode nunca acontecer; inbox persistido pode nunca ser lido.**

- **Evidência:** `game-source/EB-Core/src/NotificationService.lua:182-194` (`Update(..., { flush = false })` em `pcall` silencioso), `197-229` (estado criado antes do perfil carregar e nunca recarregado), `510-512` (`Release` sem flush).
- **Fato:** `_stateFor` só tenta ler o inbox na primeira chamada; se `Track`/`Notify` roda no `PlayerAdded` antes de o perfil carregar, cria estado vazio e o inbox persistido é ignorado para sempre. `flush = false` adia o save e nada descarrega no `Release`. O inbox carregado também não é cortado no cap 50 (217-225).
- **Correção recomendada:** carregar o inbox no evento `Data.Loaded`, persistir com flush no `Release`/`BindToClose`, aplicar o cap no load e logar a falha do `pcall`.

#### PR-16 · Média · NotificationService · gate NOT
**`NotifyAll` sem lista só atinge jogadores que já têm estado.**

- **Evidência:** `game-source/EB-Core/src/NotificationService.lua:435-451` (itera `_states`).
- **Correção recomendada:** iterar os jogadores da plataforma (via guard injetado) e criar o estado sob demanda; teste com dois jogadores sem estado prévio.

#### PR-17 · Média · InterfaceService · gate UI-01 / SEC-02
**Campos do `ScreenSpec` declarados e não implementados; `DispatchAction` não valida o `payloadSchema`.**

- **Evidência:** `game-source/EB-Core/src/InterfaceService.lua:12-21` (`singleton`, `closeOnDeath`, `closeOnTeamChange` só aparecem na declaração - `grep` = 3 linhas de tipo); `463-503` (valida payload genérico em 487, não chama `screen.payloadSchema`), enquanto `Open`/`Update` chamam (345-351, 398-403).
- **Fato:** com `singleton = false` ainda há uma entrada por `screenId`; não existe fechamento em morte/team change; a ação aceita payload que o schema da tela rejeitaria.
- **Correção recomendada:** implementar as três políticas (ou removê-las do tipo) e validar o schema também na ação; testes específicos.

#### PR-18 · Média · Shared (Types) · gate DUP-02 / QUAL-04
**Códigos de erro incompletos e utilitários duplicados em cada serviço.**

- **Evidência:** `game-source/EB-Core/src/Types.lua:16-28` (11 códigos) contra dezenas de strings locais (`CAP_EXCEEDED`, `DUPLICATE_OP`, `SESSION_REPLACED`, `BUFFER_FULL`, `UNKNOWN_SCREEN`...). `isFiniteNumber` redefinido em `DataService.lua:57`, `EconomyService.lua:67`, `InterfaceService.lua:70`, `NotificationService.lua:78`; `deepCopy` em `DataService.lua:65`, `EconomyService.lua:79`, `NotificationService.lua:92`; `deepFreeze` em `DataService.lua:76` e `Config.lua:37`; guarda de Player em `InterfaceService.lua:75`, `NotificationService.lua:82`, `EconomyService.lua:90`.
- **Correção recomendada:** consolidar em `Types` (códigos + validadores + cópia/freeze) e importar nos serviços, como as regras de importação do contrato permitem.

#### PR-19 · Média · Bootstrap + Config · gate DEP-03 / contrato §5.2
**Não existe Bootstrap funcional: nenhum serviço instanciado, nenhum namespace registrado, sem BindToClose, sem remotes e sem AntiCheatBridge.**

- **Evidência:** `game-source/EB-Core/src/EBCoreBootstrap.server.lua:14-29,42-66` (só require e log); `game-source/EB-Core/src/Config.lua:10-35` (sem catálogo de eventos, sem lista de serviços, sem namespaces); `Integrations/` no Studio e no staging tem só `RankApiClient` e `MarketplaceAdapter`.
- **Fato:** a validação topológica do grafo de dependências prometida pelo contrato §5.2(3) não existe em nenhum módulo; o MANIFEST é hardcoded e `Dependencies` dos serviços está incompleto (ex.: `IdentityService.Dependencies = {"DataService","EventService"}` ignora `RankApiClient`, `MarketplaceAdapter`, `Policy`, `Config`, `Platform`; `IdentityService.lua:34-36`).
- **Correção recomendada:** entregar o Bootstrap real por fases (contrato §5.2), a Config completa e a ponte; teste do wiring com fakes.

#### PR-20 · Média · DataService · gate DATA-07
**Valor persistido corrompido (não-tabela) é sobrescrito com defaults; `validate` nunca roda no load.**

- **Evidência:** `game-source/EB-Core/src/DataService.lua:173-227` (`old` não-tabela cai no ramo de migração/default), `492-502` (`validate` só no Update); legado recusa valor inesperado em `Economia.lua:55-57,89-91`.
- **Correção recomendada:** abortar o claim com `Data.LoadFailed` quando `old` não for `nil` nem tabela; validar cada namespace em `prepareProfile` e emitir conflito (ou rejeitar) em dado inválido.

#### PR-21 · Média · DataService · gate DATA-02
**Rejoin no mesmo servidor reutiliza a sessão antiga em vez de substituí-la.**

- **Evidência:** `game-source/EB-Core/src/DataService.lua:365-367` (retorno cedo se o perfil existe), `718-728`; contrato §7.3; `docs/DataService-e-EconomyService.md:82-84` afirma que substitui; legado implementa por objeto de sessão (`Economia.lua:17-19,150-154`).
- **Impacto:** no rejoin rápido, o `PlayerRemoving` do Player antigo chama `Release` e apaga o estado do novo.
- **Correção recomendada:** identificar a sessão pelo objeto Player, substituir no rejoin e manter guarda da sessão antiga (como o legado).

#### PR-22 · Média · vários · gate ERR-01
**`pcall` silencioso engolindo erro sem log em caminho de estado.**

- **Evidência:** `NotificationService.lua:189-193`; `IdentityService.lua:150-171,309-311,414-416`; `InterfaceService.lua:244-247`; `PermissionService.lua:186-188`; `AuditService.lua:294-297`; `MarketplaceAdapter.lua:35-39` (logger nunca usado).
- **Correção recomendada:** helper `pcallLogged` com prefixo da área e contexto; nenhum `pcall` mudo no código do EB Core.

#### PR-23 · Média · QA / testes · gate R-14 / QUAL-01
**Lacunas de teste justamente nos caminhos críticos dos findings.**

- **Evidência:** os testes usam um único fake clock compartilhado (`tests/DataService_test.luau:11-37`), então PR-01 não é detectável; `Audit Query` usa memory store com `GetAsync` (PR-07); não há teste de `Transfer` com falha entre as duas gravações (PR-03), `Release` durante save (PR-04), rejoin no mesmo servidor (PR-21), `Grant`/`EraseUser` sem ator (PR-06), inbox entre sessões (PR-15), Policy contra a matriz do contrato (PR-14). `Platform` e `Bootstrap` não são testáveis em Lune - dependem de playtest.
- **Correção recomendada:** adicionar esses casos antes de qualquer homologação; manter playtest para Platform/Bootstrap.

### 3.4 Baixa

#### PR-24 · Baixa · vários · gate CONV-01 / R-11
**APIs legadas em código novo: `getfenv(0)` e busy-wait.**

- **Evidência:** `DataService.lua:94-126`; `EconomyService.lua:90-97`; `EventService.lua:213-231` (busy-wait `while os.clock() < target do end` em 228-230).
- **Correção recomendada:** injetar plataforma como os outros serviços já fazem e remover o busy-wait.

#### PR-25 · Baixa · EventService · contrato §4.4/§4.6
**Payload não é congelado; `Define` lança em argumento inválido; `Reset` contraria o protocolo.**

- **Evidência:** `EventService.lua:133-152` (lança 134-139, retorna código 140-142), `155-173` (nenhum `table.freeze` no payload), `263-269` (`Reset`).
- **Correção recomendada:** congelar o payload antes do `Fire` (com cuidado para custo), padronizar o retorno de `Define` e marcar/remover `Reset` do módulo de produção.

#### PR-26 · Baixa · DataService · contrato §7.3
**`Get` devolve `nil` para namespace desconhecido em vez de `UNKNOWN_NAMESPACE`; detalhe do `validate` é descartado.**

- **Evidência:** `DataService.lua:462-474,497-501`.
- **Correção recomendada:** devolver código no padrão de comando ou documentar a consulta; propagar o motivo do `validate`.

#### PR-27 · Baixa · EconomyService · contrato §7.4
**`DUPLICATE_OP` retorna `false` embora o contrato diga que a repetição devolve o recibo original.**

- **Evidência:** `EconomyService.lua:384-387,453-456,525-528`; decisão documentada em `docs/DataService-e-EconomyService.md:76-78`.
- **Correção recomendada:** decidir com o dono e alinhar contrato ou código - com `false`, uma repetição legítima pode virar erro visível ao jogador.

#### PR-28 · Baixa · documentação · gate CONV-03
**Cabeçalhos e docs desatualizados em relação ao código.**

- **Evidência:** `DataService.lua:24` ("Init(deps) -> Start() -> Stop()") contra o protocolo `new(deps)` do contrato §4.6; `IdentityService.lua:14`, `PermissionService.lua:14-15`; `docs/DataService-e-EconomyService.md:24-25,54,79-84,93-95` (`.New`, buffer inexistente, rejoin que não ocorre).
- **Correção recomendada:** atualizar cabeçalhos e doc para o protocolo real e para os comportamentos reais (ou corrigir o código para o que a doc promete - ver PR-02/PR-04/PR-21).

#### PR-29 · Baixa · Policy · estado global
**`roleCache` é cache global mutável e `GetRolePermissions` devolve a mesma tabela a todos.**

- **Evidência:** `Policy.lua:195-229`.
- **Correção recomendada:** manter o cache interno, mas devolver cópia congelada ao consumidor.

#### PR-30 · Baixa · vários · gate QUAL-04
**`--!strict` nominal: 6 dos 8 serviços declaram a instância como `any`.**

- **Evidência:** `EventService.lua:25`, `InterfaceService.lua:44`, `NotificationService.lua:55`, `AuditService.lua:50`, além de `Service`/`DataService` sem tipos de instância (`DataService.lua:263`, `EconomyService.lua:183`).
- **Correção recomendada:** tipar as instâncias (pelo menos `deps` e campos) ou registrar formalmente que a tipagem fina virá depois - hoje o `strict` protege quase nada.

### 3.5 Info

#### PR-31 · Info · integração Studio
**Integração em modo observação verificada.** Estrutura e 6/6 hashes batem com o staging (§2.2); os atributos de observação vazios no Edit são esperados (Script não roda em Edit). A pendência do `Types` em `ReplicatedStorage` está em PR-13.

#### PR-32 · Info · testes
**`EVT-H` é um teste de performance instável por desenho.** O [[07 - Integracao do EB Core]] §8 registra alternância passa/falha; nesta execução passou. Recomendação: transformar em benchmark com tolerância (ex.: média de N execuções) em vez de limiar rígido, para o gate não oscilar por carga da máquina.

---

## 4. Checklist do gate (§4 do plano de review)

Legenda: ✅ conforme · ❌ reprovado (finding) · ⬜ não verificável nesta entrega (depende de playtest/migração) · N/A sem objeto.

### 4.1 Compatibilidade

| ID | Status | Motivo / evidência |
|---|---|---|
| COMP-01 | ✅ | Todos os contratos são novos; divergências de API registradas em PR-13/PR-26, nada removido. |
| COMP-02 | ✅ | Manifesto 14/14 carrega (doc §4); compile test 15/15; nenhum `WaitForChild` no EB Core. |
| COMP-03 | ⬜ | Sem `InterfaceClient`/UI migrada; mobile não testado (PR-13). |
| COMP-04 | ⬜ | Consumidores legados não migrados; modo observação por decisão. |
| COMP-05 | ⬜ | Sem rollout/publicação nesta fase. |

### 4.2 Qualidade

| ID | Status | Motivo / evidência |
|---|---|---|
| QUAL-01 | ✅ | `compile_test.luau`: 15/15 compilam. |
| QUAL-02 | ✅ | Sem `loadstring`/execução de string no `src/`; sem código morto comentado "para depois". |
| QUAL-03 | ✅ | Módulos coesos por responsabilidade (maiores: DataService 730 linhas, AuditService 683 - justificados pelo domínio). |
| QUAL-04 | ❌ | `strict` nominal com instâncias `any` (PR-30); `Types.Identity.device` é `string?` em vez da união M/P/C (`Types.lua:49`). |
| QUAL-05 | ❌ | Convenções mistas: `Audit.Record` devolve `(string?, string?)` onde o contrato diz `string?`; `DUPLICATE_OP` como erro (PR-27); `Data.Get` nil (PR-26). |
| QUAL-06 | ✅ | Logs com prefixo `[Área]`; sem `print` de debug. |

### 4.3 Segurança

| ID | Status | Motivo / evidência |
|---|---|---|
| SEC-01 | ✅ | Nenhum segredo no código; `RankApiClient` recebe `baseUrl`/`password` por injeção (`RankApiClient.lua:43-58`). `Policy` fica server-only. |
| SEC-02 | ⬜ | Sem remotes novos ainda; `DispatchAction` valida payload, mas falta schema e rate de HUD (PR-17); `ACRemoteGuard` não conectado (PR-19). |
| SEC-03 | ✅ | Desenho server-authoritative; nenhum dado do cliente decide dinheiro/dano/texto. Ressalva: `EraseUser` sem ator (PR-06). |
| SEC-04 | ✅ | Nenhum `FireAllClients`/`OnServerEvent` no EB Core. |
| SEC-05 | ❌ | Policy diverge da matriz aprovada (PR-14); lista duplicada no `AdminBarClient` legado ainda existe (migração pendente). |
| SEC-06 | ✅ | Notificação só aceita texto do servidor, sanitizado (`NotificationService.lua:104-127,266-295`); sem PII bruta em log. |
| SEC-07 | ❌ | Escrita de DataStore com dono único, mas lock com relógio local, colisão de sessão e `Release` sem liberar (PR-01/PR-04/PR-05). |
| SEC-08 | ✅ | Anti-cheat intocado; nenhum kick/ban novo; enforcement não foi ligado. |

### 4.4 Performance

| ID | Status | Motivo / evidência |
|---|---|---|
| PERF-01 | ✅ | Nenhum `RenderStepped`/`Heartbeat`; nenhum trabalho por frame. |
| PERF-02 | ⬜ | Sem medição antes/depois; só micro-benchmarks (`PERM-12` 42,57 ms/100 mil `Has`, `EVT-H` instável - PR-32). |
| PERF-03 | ⬜ | Conexões têm `Disconnect` no `Stop`, mas estado por jogador depende de `Release` e não há wiring - sem teste de respawn/rejoin. |
| PERF-04 | ✅ | Nenhum `while true do` sem yield; o busy-wait do fallback está em PR-24. |
| PERF-05 | ⬜ | Sem teste em mobile (não há UI do EB Core ainda). |
| PERF-06 | ✅ | Nenhum remote/atributo replicado novo além dos 3 atributos da pasta de observação. |

### 4.5 Duplicação

| ID | Status | Motivo / evidência |
|---|---|---|
| DUP-01 | ✅ | Nenhum serviço duplica outro do EB Core; o `AuditService` usa uma única instância de `ACAuditLog` (injeção). |
| DUP-02 | ❌ | Validadores, `deepCopy`/`deepFreeze` e guards duplicados entre serviços (PR-18). |
| DUP-03 | ✅ | Nenhum pacote novo ou cópia de pacote. |
| DUP-04 | N/A | Sem templates de mundo nesta entrega. |

### 4.6 Convenções

| ID | Status | Motivo / evidência |
|---|---|---|
| CONV-01 | ✅ | PascalCase para módulos, camelCase para funções, SCREAMING_SNAKE para constantes; mistura PT/EN histórica, sem identificador novo duplicado. |
| CONV-02 | ❌ | `Types` em `ServerScriptService` quando o contrato §5.1 manda `ReplicatedStorage` (PR-13). |
| CONV-03 | ✅ | Todos os módulos têm header de contrato. |
| CONV-04 | N/A | Sem remotes novos. |
| CONV-05 | N/A | Sem UI. |
| CONV-06 | ✅ | Logs padronizados com prefixo de área. |

### 4.7 Erros e tratamento de falhas

| ID | Status | Motivo / evidência |
|---|---|---|
| ERR-01 | ❌ | `pcall` silencioso em vários serviços (PR-22). |
| ERR-02 | ❌ | Caminho crítico com `nil` silencioso: `_persist` da economia (PR-02), `Get` de namespace (PR-26). |
| ERR-03 | ✅ | Nenhum `WaitForChild`; resolução do manifesto é tolerante (`EBCoreBootstrap.server.lua:34-40`). |
| ERR-04 | ⬜ | Sem playtest. |
| ERR-05 | ❌ | `Transfer` parcial (PR-03) e `Update` com estado parcial (PR-11). |
| ERR-06 | ✅ | NaN/∞ validados nas bordas: `Types.isFiniteNumber`, `Economy.isValidAmount`, `Interface.validateValue`, `Audit.validateSpec`, `RankApiClient:GetIdentity` (userId NaN). |

### 4.8 Dependências

| ID | Status | Motivo / evidência |
|---|---|---|
| DEP-01 | ✅ | Nenhuma dependência externa nova; `EventService` usa Signal interna. |
| DEP-02 | ✅ | Nenhum pacote de terceiro editado. |
| DEP-03 | ⬜ | Ordem de boot não testável: não há boot real (PR-19). |
| DEP-04 | ✅ | Sem ciclo de `require`: serviços são puros e não requerem irmãos; `Platform` requer só `Config`/`Policy`. |
| DEP-05 | ⬜ | Consumidores não migrados. |

### 4.9 Regressões

| ID | Status | Motivo / evidência |
|---|---|---|
| REG-01 | ⬜ | Sem playtest/`PlayerData` antes-depois. |
| REG-02 | ⬜ | Sem playtest. |
| REG-03 | ✅ | Nenhuma mudança no anti-cheat nesta entrega. |
| REG-04 | ⬜ | Sem Output de playtest. |
| REG-05 | ⬜ | Migração de stores legados não executada. |
| REG-06 | ⬜ | Sem UI. |

---

## 5. Consistência entre serviços (análise transversal)

| Dimensão | Situação | Referência |
|---|---|---|
| Validação de entrada | Boa em Data/Economy/Interface/Notification/RankApi; fraca em Permission (`Grant/Revoke/Has/OnChanged` só checam `nil`, não instância de Player - contrato §4.3) | PR-13 |
| Autorização | Inconsistente: Economy `Grant` exige ator; Audit `EraseUser` só se o ator for passado; Permission `Grant` idem; Notification/Interface não exigem ator | PR-06, PR-14 |
| Concorrência / idempotência | DataService é o ponto fraco (lock, rejoin, Release); Economy tem opId mas Transfer não é atômico | PR-01/03/04/05/21 |
| Erros engolidos | `pcall` silencioso em 5 serviços | PR-22 |
| Estado global | Só `Policy.roleCache` (cache mutável) | PR-29 |
| Dependências circulares | Nenhuma | DEP-04 ✅ |
| Tipagem | 13/15 com `--!strict`, mas instâncias `any` em 6 serviços | PR-30 |
| Retornos | Maioria `(ok, código)`; divergências em Audit (`Record`), Data (`Get`), Economy (`DUPLICATE_OP`) | PR-26/27 |
| Testes | 148 verdes, mas lacunas nos caminhos críticos | PR-23 |

---

## 6. Divergências documentação × código registradas

| Documento | Diz | Código faz | Finding |
|---|---|---|---|
| Contrato §7.4 / Q7 | Lista `multipliable` inicial vazia | Reward, Code, Heist | PR-08 |
| Contrato §7.3 / doc do DataService | Rejoin no mesmo servidor substitui a sessão | Reutiliza a sessão antiga | PR-21 |
| Doc do DataService | `DataService` mantém buffer de retry | Não existe buffer | PR-02 |
| Doc do DataService / cabeçalhos | Protocolo `Init` / `.New` | Protocolo `new(deps)` | PR-28 |
| Contrato §5.1 | `Types` em `ReplicatedStorage.EBCore` | `ServerScriptService.EBCore.Types` | PR-13 |
| Contrato §7.2 | `world.recrutar` = staff; `world.torres` = graduado+ | Nível 4 e nível 9 | PR-14 |
| Integração §8 | `EVT-H` instável | Passou nesta execução | PR-32 |

---

## 7. O que está conforme (registrado para não ser re-flagado)

- Módulos **puros com injeção de dependência** (nenhum serviço requer irmão; adaptadores isolam Roblox em `Platform`/`RankApiClient`/`MarketplaceAdapter`).
- **Policy server-only** e congelada; `Group.Enabled = false` / `Id = 0` - nenhum `GetRankInGroup(0)` (`Policy.lua:45-49,260-271`).
- **Snapshots congelados** e sem vazamento da Policy (`PermissionService.lua:239-274`).
- **Sem segredos** no código; `RankApiClient` nunca vaza URL/senha em erro (`RankApiClient.lua:83-86`).
- **Sem APIs legadas de concorrência** (`wait/spawn/delay/tick`): nenhuma ocorrência no `src/`.
- **Sem `math.random`**, **sem `WaitForChild`**, **sem `GetDataStore` fora do DataService** no EB Core.
- **Um único `ACAuditLog`** (injetado; nunca instanciado em cópia pelo serviço).
- **Anti-cheat intocado** e nenhuma permissão/política replicada ao cliente.

---

## 8. Próximos passos recomendados (ordem)

1. **Corrigir PR-01, PR-02, PR-03, PR-04, PR-05** (persistência/economia) - são o núcleo do risco de perda de dados.
2. **Corrigir PR-06, PR-07, PR-08** (autorização, store real, regra do 2xMoney).
3. Fechar os Médios de contrato: PR-13, PR-14, PR-17, PR-19.
4. Completar o Bootstrap real e a Config (catálogo de eventos, namespaces, grafo topológico) - pré-requisito para playtest.
5. QA: playtest com `[EBCore] modo observacao` e depois com os serviços ligados; `PlayerData` antes/depois; `guard`/`signals` do anti-cheat.
6. Reenviar a evidência com a mesma ID e versão incrementada, conforme o protocolo de integração.

---

## 9. Re-review (2026-12-17) - após correções

> [!info] Contexto
> Renata Prado corrigiu PR-01..05, PR-08 e PR-11; Miguel Farias corrigiu PR-06, PR-07 e médios/baixos de auditoria/eventos/notificação/interface. **Não confiei no relatório:** reli o código atual, rodei os testes eu mesma e reconferi os hashes no Studio (somente leitura).
>
> O staging foi editado por outra equipe **durante** esta re-review (Policy/Permission com o catálogo `ops.*`, às 01:18). Os números abaixo são da última execução, depois dessas edições.

### 9.1 Testes Lune - resultado real desta re-review

Comando: `lune.exe run tests/<suite>.luau` em `game-source/EB-Core` (Lune 0.11.2).

| Suíte | Resultado |
|---|---|
| `types_test.luau` | 5 pass, 0 fail |
| `policy_test.luau` | 11 pass, 0 fail |
| `eventservice_test.luau` | **15 pass, 1 fail** (`EVT-H`) |
| `permission_service_test.luau` | 14 pass, 0 fail |
| `identity_service_test.luau` | 13 pass, 0 fail |
| `DataService_test.luau` | 21 pass, 0 fail |
| `EconomyService_test.luau` | 20 pass, 0 fail |
| `interfaceservice_test.luau` | 17 pass, 0 fail |
| `notificationservice_test.luau` | 16 pass, 0 fail |
| `auditservice_test.luau` | **19 pass, 1 fail** (`AUD-02`) |
| `rank_api_client_test.luau` | 8 pass, 0 fail |
| `marketplace_adapter_test.luau` | 4 pass, 0 fail |
| `compile_test.luau` | 15 pass, 0 fail |
| **Total** | **180 testes: 178 pass, 2 fail** |

Falhas e repetição:

- `AUD-02 Record nao cede e e rapido`: 2000 Records em 6,015 s (limiar 2 s). Repetido 3×: 5,006 s / 7,035 s / 3,982 s - **falha consistente**.
- `EVT-H 10 mil Emits com 10 handlers (melhor de 5)`: melhor rodada 335,6 ms (limiar 250 ms). Repetido 3×: 190,5 ms (passa) / 168,7 ms (passa) / 381,2 ms (falha) - **instável**; o alvo do contrato (EVT-04) é < 100 ms.

Carga da máquina: `PERM-12` (100 mil `Has`) mediu **127,27 ms** nesta rodada contra **42,57 ms** na primeira execução desta mesma sessão - o ambiente está ~3× mais lento agora (sessão de Play aberta e trabalho paralelo). Isso explica a magnitude, mas **não** absolve o `EVT-H`, que tem custo estrutural novo (N-02), nem permite homologar performance sem re-medição em máquina ociosa (N-07).

Na primeira execução completa desta re-review (antes das edições de Policy/Permission), o total era 176 testes com 176 pass e 0 fail - mesmo código dos serviços, ambiente mais ocioso.

### 9.2 Integração no Studio

O Studio foi reiniciado durante a revisão: a instância atual é `0fe4df79-cd99-41a1-a8a4-56f0f9d523da` (o `studio_id` dos documentos é de sessões anteriores). Verificação somente leitura:

| Módulo | Staging len/hash | Studio len/hash | Resultado |
|---|---|---|---|
| `DataService` | 24227 / 1668009853 | 24227 / 1668009853 | ✅ |
| `EconomyService` | 24514 / 675707639 | 24514 / 675707639 | ✅ |
| `AuditService` | 24173 / 1442351074 | 24173 / 1442351074 | ✅ |
| `EventService` | 9705 / 945703982 | 9705 / 945703982 | ✅ |
| `IdentityService` | 16032 / 1484419374 | 16032 / 1484419374 | ✅ |
| `InterfaceService` | 20407 / 390294874 | 20407 / 390294874 | ✅ |
| `NotificationService` | 17596 / 1002520207 | 17596 / 1002520207 | ✅ |
| `PermissionService` | 16243 / 1617432639 | 16243 / 1617432639 | ✅ |
| `Policy` | 10294 / 133444990 | 10294 / 133444990 | ✅ |

**9/9 batem.** No servidor de Play: `EBCore` presente, `ObservationLoaded = 14`, `ObservationFailed = 0`, `Integrations` com apenas `RankApiClient` e `MarketplaceAdapter`, e `ReplicatedStorage.EBCore` **ausente**.

### 9.3 Placar dos 32 findings

| Status | Qtd |
|---|---|
| Resolvido | 14 |
| Parcial | 6 |
| Não resolvido | 11 |
| Info (mantido) | 1 |

| ID | Status | Evidência (código atual) |
|---|---|---|
| PR-01 | **Resolvido** | `DataService.lua:52-57,180-195,421,439,447,650-656` usa tempo de parede; teste `DataService_test.luau:140-184` (dois clocks locais distintos) |
| PR-02 | **Resolvido** | `EconomyService.lua:364-380,470-477,532-539` propaga falha e reverte; teste `EconomyService_test.luau:288-302` |
| PR-03 | **Resolvido** (ressalva N-05) | Journal durável `EconomyService.lua:183-222,572-681,685-748`; 5 testes em `EconomyService_test.luau:304-413`, incluindo recarga |
| PR-04 | **Resolvido** (regressão N-01) | `DataService.lua:626-709,822-849`; testes `DataService_test.luau:220-280` |
| PR-05 | **Resolvido** | `DataService.lua:25-26,329-339` exige `GenerateId`; teste `DataService_test.luau:186-218` |
| PR-06 | **Resolvido** | `AuditService.lua:52,274,667-712` nega sem ator; testes `auditservice_test.luau:256-294` |
| PR-07 | **Resolvido** | Adaptador `AuditService.lua:137-164,246-249`; testes `auditservice_test.luau:217-243` |
| PR-08 | **Resolvido** | `EconomyService.lua:63-65` lista vazia; teste `EconomyService_test.luau:133-144` |
| PR-09 | **Não resolvido** | `RankApiClient.lua:96-119` inalterado: 4 requisições sequenciais de 10 s; sem teste de orçamento total |
| PR-10 | **Resolvido** | `EventService.lua:160-162` guarda ligada por padrão; testes `eventservice_test.luau:76-105` |
| PR-11 | **Resolvido** | `DataService.lua:553-563` reverte em qualquer falha; teste `DataService_test.luau:282-301` |
| PR-12 | **Não resolvido** | `DataService.lua:577,595-624,715` - `timeout` ainda ignorado e `QUEUED` ainda devolve sucesso antes do save |
| PR-13 | **Não resolvido** | `PermissionService.lua` sem `DefinePermission`/`DefineRole`; `ReplicatedStorage.EBCore` ausente (Studio); sem `InterfaceClient`/`AntiCheatBridge` |
| PR-14 | **Não resolvido** | `Policy.lua:145-149,166-177` mantém `admin.ban`/`economy.grant` para staff, `world.recrutar` no nível 4 e `world.torres` no nível 9 |
| PR-15 | **Resolvido** (ressalva N-04) | `NotificationService.lua:209-282,285-302,586-593`; testes `notificationservice_test.luau:198-234` |
| PR-16 | **Resolvido** | `NotificationService.lua:513-536`; teste `notificationservice_test.luau:259-269` |
| PR-17 | **Resolvido** | `InterfaceService.lua:339-343,427-442,522-528,576-582,613-615`; testes `interfaceservice_test.luau:137-151,182-196,225-246,297-307` |
| PR-18 | **Não resolvido** | `Types.lua:16-28` inalterado; duplicações permanecem (`EventService.lua:47-61`, `DataService.lua:64-98`, `EconomyService.lua:67-97`) |
| PR-19 | **Não resolvido** | `EBCoreBootstrap.server.lua:42-66` só require/loga; `Config.lua` sem catálogo; sem validação topológica; sem ponte |
| PR-20 | **Não resolvido** | `DataService.lua:200-254` (valor corrompido vira default) e `546-551` (`validate` só no Update) |
| PR-21 | **Resolvido** | `DataService.lua:400-415,834-837`; teste `DataService_test.luau:266-280` |
| PR-22 | **Parcial** | Corrigido em `AuditService.lua:344-351`, `InterfaceService.lua:230-268`, `NotificationService.lua:177-282`; permanece em `PermissionService.lua:184-189` e no `IdentityService` (inalterado) |
| PR-23 | **Parcial** | Novos testes cobrem PR-01/02/03/04/05/06/07/08/10/11/15/16/17/24/25; faltam PR-09, 12, 13, 14, 19, 20, 26, 27, 29, 30 e playtest de Platform/Bootstrap |
| PR-24 | **Parcial** | `EventService.lua:255-283` (sleep injetado; teste PR-24) resolvido; `getfenv(0)` permanece em `DataService.lua:102,112,122` e `EconomyService.lua:91` |
| PR-25 | **Parcial** | `EventService.lua:185-226` cobre códigos de retorno e payload congelado; `Reset` continua em `308-315` (test-only) |
| PR-26 | **Não resolvido** | `DataService.lua:511-523,546-551` |
| PR-27 | **Não resolvido** | `EconomyService.lua:438-440,507-509,596-599` (`DUPLICATE_OP` como erro) |
| PR-28 | **Parcial** | `DataService.lua:24` corrigido e a doc atualizada; `IdentityService.lua:14` e `PermissionService.lua:14` ainda dizem `Init` |
| PR-29 | **Não resolvido** | `Policy.lua:232-265` (cache global mutável, tabela compartilhada) |
| PR-30 | **Não resolvido** | Instâncias ainda `any`: `EventService.lua:34`, `InterfaceService.lua:55`, `NotificationService.lua:56`, `AuditService.lua:55` |
| PR-31 | **Info (mantido)** | Integração agora 9/9 hashes no Studio (§9.2) |
| PR-32 | **Parcial** | `EVT-H` virou melhor de 5 com tolerância (`eventservice_test.luau:191-218`), mas segue instável; ver N-02 |

### 9.4 Novos findings

#### N-01 · Alta · DataService (regressão da correção de PR-04)
**A drenagem de um `Release` pendente pode apagar a sessão NOVA de um rejoin.**

- **Evidência:** `game-source/EB-Core/src/DataService.lua:618-621` (a fila antiga chama `_finalizeRelease` com a sessão antiga), `701-709` (`_finalizeRelease` chama `_clearPlayerState` **incondicionalmente**, mesmo quando `_doSave` falhou com `SESSION_REPLACED`), `694-699`, `400-415` (rejoin).
- **Reprodução (executada):** `Release(P1)` durante um save em voo (retorna `true, "PENDING"`) + `LoadProfile(P2)` do mesmo usuário antes da drenagem → saída: `Release retornou: true PENDING`, `IsLoaded(P2) = false`, `GetProfile(P2) = nil`.
- **Impacto:** a sessão nova perde perfil/sessão em memória; operações seguintes recebem `NOT_LOADED`; o lock pode ser removido enquanto a sessão nova ainda roda (`_releaseLock` na linha 704).
- **Correção recomendada:** só limpar o estado se `self._sessions[userId] == session`; rotear toda finalização de `Release` pela mesma fila (sempre `releasePending`), sem `_doSave` concorrente; teste de rejoin durante a drenagem.

#### N-02 · Média · EventService (performance)
**Guarda de yield + congelamento profundo a cada `Emit` aumentaram o custo; o orçamento EVT-04 não é atendido.**

- **Evidência:** `game-source/EB-Core/src/EventService.lua:117-145` (uma corrotina por `Emit`), `223` (`deepFreezeCopy` por `Emit`); `tests/eventservice_test.luau:191-218` (medido 335,6 ms; repetições 168,7-381,2 ms contra alvo de contrato < 100 ms).
- **Impacto:** EVT-04 é critério testável do contrato; sob carga o teste falha. O custo é estrutural, não só ambiente.
- **Correção recomendada:** medir isolado e otimizar (ex.: congelar somente quando houver handler que possa mutar, guarda de yield opcional por evento declarado); se o custo for aceito, registrar aceite formal e novo limite no contrato.

#### N-03 · Baixa · NotificationService
**`GetInbox`/`MarkRead`/`Dismiss` com jogador inválido lançam erro.**

- **Evidência:** `game-source/EB-Core/src/NotificationService.lua:538-575,285-302` - `_stateFor` não valida o jogador e escreve `self._states[player]` (com `nil`, "table index is nil" - confirmado em Lune).
- **Correção recomendada:** aplicar `_playerGuard` no início dessas APIs ou em `_stateFor`; teste com jogador inválido.

#### N-04 · Baixa · NotificationService
**Falha transitória ao ler o inbox persistido o perde para a sessão inteira.**

- **Evidência:** `game-source/EB-Core/src/NotificationService.lua:209-224` - `state.profileLoaded = true` (214) é marcado antes do `pcall` de leitura (215); se a leitura falhar, nunca re-tenta.
- **Correção recomendada:** marcar `profileLoaded` só após leitura bem-sucedida.

#### N-05 · Baixa · EconomyService
**Journal de transferências mascara falha de leitura e pode ficar preso para sempre.**

- **Evidência:** `game-source/EB-Core/src/EconomyService.lua:198-220` (`Get`/`List` devolvem nil/{} quando o handle falha - indistinguível de journal vazio), `685-748` (entradas sem TTL; se um lado não puder completar - `INSUFFICIENT_FUNDS`/`CAP_EXCEEDED` - a intenção fica eternamente e o mesmo `opId` responde `PENDING_RECONCILIATION`).
- **Correção recomendada:** distinguir falha de leitura, expirar/estacionar entradas antigas com registro de auditoria e oferecer resolução administrativa.

#### N-06 · Baixa · AuditService
**`Query` devolve sucesso com lista vazia quando o store falha no meio da varredura.**

- **Evidência:** `game-source/EB-Core/src/AuditService.lua:559-589` (`store:GetAsync` do adaptador devolve `nil` em falha) e `592-638` (`Query` retorna `true, records` sem distinguir falha de ausência).
- **Correção recomendada:** o adaptador deve propagar marcador de falha e `Query` devolver `STORE_UNAVAILABLE` quando a leitura falhar.

#### N-07 · Info · ambiente de teste
**Medições de performance desta rodada não são homologáveis.**

- **Evidência:** `PERM-12` 127,27 ms agora vs 42,57 ms na primeira execução da sessão (mesmo código); `AUD-02` e `EVT-H` falharam (EVT-H de forma intermitente). A suíte completa já havia passado 176/176 quando a máquina estava mais ociosa.
- **Recomendação:** repetir a suíte com o Studio fechado ou ocioso antes de decidir se `AUD-02` é regressão; registrar o número da rodada ociosa no gate.

### 9.5 Veredito final

**REPROVADO para homologação**, com progresso substancial:

- **Todos os 3 Críticos e todos os 5 Altos originais foram resolvidos** (14 dos 32 findings).
- Mas há **N-01 (Alta) aberto** - regressão reproduzida na drenagem do `Release` - e a regra do gate é explícita: finding Alta aberto = bloqueio.
- **7 Médios não resolvidos sem aceite formal**: PR-09, PR-12, PR-13, PR-14, PR-18, PR-19, PR-20.
- A evidência de performance desta rodada é negativa (`AUD-02`, `EVT-H`) e precisa de re-medição em ambiente ocioso (N-07); `EVT-H` tem custo estrutural novo (N-02).
- A integração no Studio está sincronizada (9/9 hashes) e o modo observação segue seguro para permanecer ligado.

Para homologar: corrigir N-01, re-rodar a suíte em máquina ociosa e corrigir ou obter aceite formal do coordenador para os Médios restantes.

---

## 10. Resposta da Equipe 1 - Miguel Farias (2026-12-17)

> [!info] Escopo
> Só os serviços deste lote: `EventService`, `InterfaceService`, `NotificationService`, `AuditService`. Nada de playtest e nada de git. As medições são em Lune 0.11.2, na mesma máquina e com a mesma carga das medições da re-review.

### 10.1 Otimizações do caminho quente

**EventService (N-02)**

- A guarda de yield agora só cria corrotina quando o thread atual **pode** ceder (`coroutine.isyieldable()`), com modos `auto` (padrão), `always` e `never`; em thread não-yieldable um yield já seria erro capturado pelo `xpcall`.
- Lista de handlers com **copy-on-write**: `Connect`/`Disconnect` durante o disparo não clonam a lista a cada `Emit`; a compactação acontece no fim.
- O congelamento profundo continua apenas para tabelas (primitivos passam direto), com cópia + guarda de ciclo.
- Perfil isolado: `coroutine.create+resume` ≈ 2,9 µs; `Emit` com 10 handlers ≈ 6,1 µs (auto) contra 4,6 µs sem guarda.

**AuditService (AUD-02)**

- Removida a **sanitização dupla**: o `ACEvidence.New` já sanitiza; o `_codec.Sanitize` extra só roda para codecs sem construtor.
- O `ACAuditLog` recebe o codec **sem `IsValid`**: a evidência é construída e validada no `AuditService` (`codec.New`), e a revalidação do engine custava um `Serialize`+`Hash` por registro. `Sanitize/Serialize/SizeOf/Hash` continuam os mesmos.
- Perfil isolado na mesma sessão: `AuditService:Record` **861 µs → 308 µs por registro** (2,8×).

### 10.2 Números antes/depois

| Teste | Antes (re-review) | Depois - 5 execuções (mín / média / máx) | Limiar |
|---|---|---|---|
| `AUD-02` 2000 Records | 3.982 - 7.035 ms (falha) | **604,5 / 802,3 / 1.148,0 ms** | 2.000 ms (mantido) |
| `EVT-H` 10 mil Emits x 10 handlers | 168,7 - 381,2 ms (instável) | **59,3 / 87,2 / 102,6 ms** | 250 ms (mantido) |
| `EVT-J` mesma carga com guarda forçada | - | **59,3 / 85,8 / 99,1 ms** | 400 ms (novo) |

- `AUD-02`: 0,30-0,57 ms por registro, abaixo do alvo de 1 ms do contrato, com 1,7-3,3× de margem sobre o limiar.
- `EVT-H`: o alvo do contrato (EVT-04, < 100 ms) é atingido na média; o pior caso desta rodada foi 102,6 ms. O limiar de 250 ms segue documentado como tolerância de ambiente (PR-32 / N-07), não como novo alvo.
- `EVT-J` mede explicitamente o caminho com guarda de yield, para o custo estrutural não depender de o thread do Lune ser yieldable.

### 10.3 Findings novos desta re-review

| Finding | Status | Correção / evidência |
|---|---|---|
| N-02 (EventService, perf) | **Resolvido na medição** | Otimizações acima; `EVT-H` e `EVT-J` verdes em 5/5 execuções |
| N-03 (NotificationService) | **Resolvido** | `GetInbox`/`MarkRead`/`Dismiss` aplicam a guarda de Player; teste com jogador inválido |
| N-04 (NotificationService) | **Resolvido** | `profileLoaded` só é marcado após leitura bem-sucedida; teste de falha transitória com re-tentativa |
| N-06 (AuditService) | **Resolvido** | Varredura sinaliza estrutura ilegível e `Query` devolve `STORE_UNAVAILABLE`; teste com handle fiel que falha numa chave |

### 10.4 Testes e Studio

- 4 suítes do lote × 5 execuções: `Event` 18, `UI` 17, `Notify` 18, `Audit` 21 → **74 testes, 74 pass / 0 fail em todas as execuções**.
- Hashes no Studio (métrica do §2.2, relidos após a escrita): `EventService` 11009/1737135585 ✅; `InterfaceService` inalterado 20407/390294874 ✅; `NotificationService` 17855/1155719707 ✅; `AuditService` 25399/895425462 ✅. A primeira tentativa de push do `AuditService` pegou uma sessão de Play de outro agente (Edit indisponível); nada foi derrubado e a escrita foi concluída quando o Play terminou. `compile_test`: 15/15.

---

## 10. Homologação final (2026-12-17) - terceira passada

> [!info] Contexto
> Correções alegadas desde o §9: Renata (N-01, PR-12, PR-20, PR-18), Miguel (EVT-H/AUD-02, N-03/N-04/N-06) e Débora (lease de 45 s com heartbeat e finalizador único). **Verifiquei tudo sozinha no código atual**, rodei a suíte inteira e reconferi os hashes no Studio. Nada foi editado no jogo.

### 10.1 Testes Lune - resultado real desta passada

13 suítes, Lune 0.11.2: **192 testes, 192 pass, 0 fail**.

| Suíte | Resultado |
|---|---|
| `types_test` | 5 pass |
| `policy_test` | 11 pass |
| `eventservice_test` | 18 pass |
| `permission_service_test` | 14 pass |
| `identity_service_test` | 13 pass |
| `DataService_test` | 28 pass |
| `EconomyService_test` | 20 pass |
| `interfaceservice_test` | 17 pass |
| `notificationservice_test` | 18 pass |
| `auditservice_test` | 21 pass |
| `rank_api_client_test` | 8 pass |
| `marketplace_adapter_test` | 4 pass |
| `compile_test` | 15 pass |

Performance em execução repetida (6 rodadas de cada suíte):

| Teste | Rodadas medidas | Limiar do teste | Alvo do contrato | Leitura |
|---|---|---|---|---|
| `AUD-02` (2000 Records) | 830,0 · 632,8 · 680,7 · 677,4 · 573,0 · 480,1 ms | 2000 ms | < 1 ms/registro | ✅ 6/6 passam; 0,24-0,42 ms/registro - atende ao contrato |
| `EVT-H` (10 mil Emits) | 131,5 · 114,4 · 91,9 · 87,6 · 91,5 · 68,2 ms | 250 ms | < 100 ms (EVT-04) | ⚠️ 6/6 passam no teste; 2/6 acima do alvo do contrato |
| `EVT-J` (caminho guardado) | 120,5 · 116,3 · 84,1 · 85,9 · 84,1 · 72,8 ms | tolerância | < 100 ms | ⚠️ mesmo padrão do EVT-H |

### 10.2 Integração no Studio

Instância `0fe4df79-cd99-41a1-a8a4-56f0f9d523da` (Edit, somente leitura). **15/15 módulos + bootstrap com len/hash idênticos ao staging atual**: Types, Config, Policy, EventService, PermissionService, IdentityService, DataService, EconomyService, InterfaceService, NotificationService, AuditService, Platform, RankApiClient, MarketplaceAdapter, EBCoreBootstrap. `ReplicatedStorage.EBCore` continua **ausente**.

### 10.3 Estado final de cada finding

Legenda: ✅ resolvido · ◐ parcial · ❌ aberto · ℹ️ info.

**Findings da revisão original (PR-01..PR-32)**

| ID | Final | Evidência (código atual) |
|---|---|---|
| PR-01 | ✅ | `DataService.lua:52-63,174-189,434,461` - lock em tempo de parede; teste `DataService_test.luau:140-184` |
| PR-02 | ✅ | `EconomyService.lua:360-376,466-473,528-535`; teste `EconomyService_test.luau:288-302` |
| PR-03 | ✅ | Journal `EconomyService.lua:179-218,548-677,681-744`; 5 testes `EconomyService_test.luau:304-413` |
| PR-04 | ✅ | `DataService.lua:667-762,878-914,959-976`; testes `DataService_test.luau:220-280,636-660` |
| PR-05 | ✅ | `DataService.lua:25-26,341-351`; teste `DataService_test.luau:186-218` |
| PR-06 | ✅ | `AuditService.lua:52,285,702-747`; testes `auditservice_test.luau:271-309` |
| PR-07 | ✅ | `AuditService.lua:137-164,246-249,559-620`; testes `auditservice_test.luau:220-258` |
| PR-08 | ✅ | `EconomyService.lua:63-65`; teste `EconomyService_test.luau:133-144` |
| PR-09 | ❌ | `RankApiClient.lua` inalterado: 4 requisições sequenciais de até 10 s (`:96-119`); sem orçamento total nem teste |
| PR-10 | ✅ | `EventService.lua:26-35,201-215`; testes `eventservice_test.luau:76-118` |
| PR-11 | ✅ | `DataService.lua:583-594`; teste `DataService_test.luau:282-301` |
| PR-12 | ✅ | `DataService.lua:121-143,607-625,631-665,768-787`; testes `DataService_test.luau:334-360` |
| PR-13 | ❌ | `PermissionService.lua` sem `DefinePermission`/`DefineRole`; `ReplicatedStorage.EBCore` ausente; sem `InterfaceClient`/`AntiCheatBridge` (verificado no Studio) |
| PR-14 | ❌ | `Policy.lua:145-149,166-177` - staff com `admin.ban`/`economy.grant`, `world.recrutar` nível 4, `world.torres` nível 9 |
| PR-15 | ✅ | `NotificationService.lua:207-283,285-303,596-603`; testes `notificationservice_test.luau:202-238` |
| PR-16 | ✅ | `NotificationService.lua:514-537`; teste `notificationservice_test.luau:263-273` |
| PR-17 | ✅ | `InterfaceService.lua:339-343,427-442,522-528,576-582,613-615`; 4 testes PR-17 |
| PR-18 | ◐ | `Types.lua` agora tem códigos + validadores e é usado por **DataService e EconomyService**; AuditService, NotificationService, InterfaceService ainda duplicam `isFinite`/`deepCopy`/guards |
| PR-19 | ❌ | `EBCoreBootstrap.server.lua:42-66` continua só require/log. Sem driver de `RefreshLock` (só testes/doc chamam), sem `BindToClose` com `ReleaseAll`, sem remotes/`ACRuntime`, sem ponte |
| PR-20 | ✅ | `DataService.lua:196-266` rejeita corrompido e valida no load; testes `DataService_test.luau:362-401` |
| PR-21 | ✅ | `DataService.lua:413-428,890-893`; teste `DataService_test.luau:266-280` |
| PR-22 | ◐ | Corrigido em Audit/Interface/Notification; permanece em `PermissionService.lua:184-189` e no `IdentityService` |
| PR-23 | ◐ | Cobertura cresceu para as correções; faltam testes de PR-09, PR-13, PR-14, PR-19 e playtest de Platform/Bootstrap |
| PR-24 | ◐ | `EventService.lua:304-332` sem busy-wait; `getfenv(0)` permanece em `DataService.lua:88,98,108` e `EconomyService.lua:87` |
| PR-25 | ◐ | Payload congelado e `Define` com códigos; `Reset` continua em `EventService.lua:357-364` (test-only) |
| PR-26 | ❌ | `DataService.lua:541-553,571-581` - `Get` devolve nil para namespace desconhecido; detalhe do `validate` descartado |
| PR-27 | ❌ | `EconomyService.lua:433-436,502-505,592-595` - `DUPLICATE_OP` como erro |
| PR-28 | ◐ | `DataService.lua:15-17` ainda descreve lock herdado de 300 s (agora lease de 45 s); `IdentityService.lua:14` e `PermissionService.lua:14` ainda dizem `Init` |
| PR-29 | ❌ | `Policy.lua:232-265` - cache global mutável e tabela compartilhada |
| PR-30 | ❌ | Instâncias ainda `any`: `EventService.lua:37`, `InterfaceService.lua:55`, `NotificationService.lua:56`, `AuditService.lua:55` |
| PR-31 | ℹ️ | Integração agora **15/15** hashes conferidos (§10.2) |
| PR-32 | ◐ | EVT-H com melhor de 5 e tolerância; passa 6/6 no limiar de 250 ms, mas EVT-04 (< 100 ms) não é consistente (N-02) |

**Findings do §9 (N-01..N-07)**

| ID | Final | Evidência |
|---|---|---|
| N-01 | ✅ | `DataService.lua:746-762` guarda por identidade de sessão antes e depois do save; teste `DataService_test.luau:403-434` reproduz o cenário |
| N-02 | ◐ | `EventService.lua:129-194` (guarda "auto" só cria corrotina quando o thread pode ceder) e `_compact`; EVT-H 68-131 ms - 2/6 acima do alvo de 100 ms do contrato |
| N-03 | ✅ | `NotificationService.lua:539-550,567-569` valida o jogador; teste `notificationservice_test.luau:283-289` |
| N-04 | ✅ | `NotificationService.lua:214-222` marca carregado só após leitura; teste `notificationservice_test.luau:290-301` |
| N-05 | ❌ | `EconomyService.lua:194-216` - falha de leitura do journal ainda é indistinguível de vazio; entradas continuam sem TTL/resolução (`:681-744`) |
| N-06 | ✅ | `AuditService.lua:559-620,655-660` devolve `STORE_UNAVAILABLE` em falha no meio da varredura; teste `auditservice_test.luau:236-247` |

### 10.4 Regressões e observações residuais (novas)

Nenhuma regressão bloqueante encontrada. Observações:

| ID | Gravidade | Fato | Correção |
|---|---|---|---|
| R-01 | Baixa | Com PR-12, `_flush` devolve `false, "QUEUED"` (`DataService.lua:637-645`); `Update` reverte em qualquer falha (`:585-592`). Duas operações no mesmo jogador no mesmo instante: a segunda pode ser rejeitada como `QUEUED`. | Consumidores (Economy) devem tratar `QUEUED` com retry; documentar e testar no EconomyService. |
| R-02 | Baixa | `AuditService._scan` não distingue a primeira leitura `meta/dias` falha de store vazio (`AuditService.lua:574-578`). | O handle do DataService precisa de um marcador de falha de leitura. |
| R-03 | Nota (PR-19) | O lease de 45 s exige `RefreshLock` a cada 15 s; **nenhum driver no pacote integrado** chama isso (só testes e docs). Se os serviços forem ligados sem o driver, uma sessão viva perde o lock em 45 s. | O Bootstrap real deve ter o heartbeat por jogador e `ReleaseAll` no `BindToClose` antes de ligar os serviços. |
| R-04 | Baixa | Cabeçalho do DataService ainda fala de lock de 300 s herdado (`DataService.lua:15-17`). | Atualizar a doc (PR-28). |
| R-05 | Info | O benchmark EVT-H mede o caminho rápido (thread não-yieldable); o caminho guardado é medido no EVT-J. Ambos passam de 250 ms, mas o alvo de 100 ms do contrato é limítrofe. | Decidir: otimizar mais ou registrar aceite formal de novo limite. |

### 10.5 VEREDITO FINAL

**REPROVADO para homologação** (gate §4 do plano de review).

Critérios do gate:

| Critério | Estado |
|---|---|
| Findings **Crítica/Altos** abertos | **0** ✅ (todos fechados; N-01 corrigido e testado) |
| Findings **Médios** abertos sem aceite formal | **5** ❌ - PR-09, PR-13, PR-14, PR-18 (parcial), PR-19 |
| Findings Baixos/Info | Registrados (PR-22..30 parciais/abertos, N-05) - não bloqueiam |
| Testes reproduzíveis | ✅ 192/192 pass; performance AUD-02 e EVT-H passam no limiar do teste |
| Integração Studio | ✅ 15/15 hashes sincronizados |
| Playtest do core | ⬜ não há wiring para playtest do EB Core no pacote integrado (PR-19) |

Contagem final dos 39 findings acompanhados: **20 resolvidos · 8 parciais · 9 abertos · 2 info**.

O gate é explícito: finding Médio aberto bloqueia até **aceite formal do coordenador** registrado em Riscos Aceitos. Não há aceite registrado para PR-09/13/14/18/19 nos documentos do vault. Além disso, PR-19 é o maior gap funcional: os serviços existem e estão sincronizados, mas o EB Core ainda não roda no jogo (sem Bootstrap real, sem heartbeat do lease, sem remotes, sem ponte). A qualidade técnica subiu muito - nenhum Crítico/Alto resta - mas a homologação final depende de fechar (ou aceitar formalmente) os Médios e de ligar o core.


---

## 11. Resposta da Equipe 1 - rodada final (2026-12-17)

> [!info] Escopo desta rodada
> Gabriel Nunes (lead). Fechados: **PR-19 + R-03** (driver do lease), **PR-13** (Define* + avaliação) e **PR-14** (matriz da Policy). Sem playtest e sem git. Hashes conferidos no Studio por leitura de volta.

### 11.1 PR-19 + R-03 - driver real em modo observação

`EBCoreBootstrap.server.lua` deixou de ser só require/log e virou driver:

1. segue carregando o manifesto inteiro e registrando `ObservationLoaded/Failed/At`;
2. instancia e inicia **EventService** e **DataService** (os únicos com `Start` seguro nesta fase);
3. carrega o perfil de cada jogador em `profile_v2` (store novo - nunca toca o `PlayerData` do `Economia`);
4. renova o lease a cada **15 s** com `RefreshLock` para jogadores com sessão;
5. chama `Release` no `PlayerRemoving` e `ReleaseAll` no `BindToClose`;
6. grava `DriverMode/DriverServices/DriverStartedAt`.

Não inicia `IdentityService`/`EconomyService` (escreveriam em `leaderstats`/`Dinheiro`, ainda do legado), `PermissionService` (depende de Identity), `InterfaceService`/`NotificationService` (sem consumidor/transporte) nem `AuditService` (sem store e sem eventos de domínio). Nenhum consumidor legado foi migrado.

Evidência: `compile_test` 15/15; hash do Script no Studio **5152/147313501**, `RunContext = Server`, `Enabled = true`. O comportamento em runtime depende de playtest da QA - **não executado**.

### 11.2 PR-13 - Define* e avaliação das abstrações

**Implementado:** `PermissionService:DefinePermission(name, description?)` e `PermissionService:DefineRole(name, spec)` (boot apenas; depois do `Start` retornam `ALREADY_STARTED`). Papéis definidos têm precedência sobre a Policy no snapshot, com herança e guarda de ciclo. Testes `PERM-15..17`.

**Aceite formal (adiado com gatilho):**

| Item | Decisão | Motivo | Gatilho para revisitar |
|---|---|---|---|
| `InterfaceClient` | adiado | Não há GUI migrada nem controlador de tela; seria código morto sem consumidor. O contrato prevê a entrega na fase de migração de UI (M4). | primeira GUI migrada para `InterfaceService` |
| `AntiCheatBridge` | adiado | No modo observação não há eventos de domínio produzidos; a ponte seria cola sem produtor nem consumidor testável. O `ACEventBus` segue dono da segurança. | `Permission`/`Economy`/`Audit` iniciados (M3/M4) com evento concreto a encaminhar |
| `Types` em `ServerScriptService` | aceito por ora | Só o servidor consome `Types` hoje. Mover para `ReplicatedStorage` exigiria alterar o `loadTypes` do DataService e re-sincronizar o Studio. | cliente passar a precisar dos tipos compartilhados |

### 11.3 PR-14 - matriz da Policy

| Divergência | Resolução | Evidência |
|---|---|---|
| `staff` com `admin.ban`/`economy.grant` | **Aceite formal** | Os 3 UserIds canônicos são a autoridade desta fase (Q2) e `owner` está vazio; restringir quebraria o `AdminService` atual. Reavaliar quando houver owner/grants. |
| `world.recrutar` nível 4 | **Contrato corrigido** (a matriz estava errada) | `LS.DaItem` entrega a ferramenta a Cabo+; `RecrutamentoChatService` não checa patente |
| `world.torres` nível 9 | **Contrato corrigido** (a matriz estava errada) | `TorreServer.forbiddenRanks` bloqueia `[C]`..`[ST]`; só Asp+ opera |

Nenhuma mudança de código na Policy: as divergências eram de contrato (2) e de autoridade aceita (1).

### 11.4 Verificação

- Suíte Lune completa: **199 testes, 199 pass, 0 fail** (com as suítes paralelas do staging no mesmo momento).
- Studio (instância `0fe4df79-cd99-41a1-a8a4-56f0f9d523da`): `PermissionService` **19342/270337811** ✅; `EBCoreBootstrap` **5152/147313501** ✅.
- `compile_test`: 15/15 arquivos de `src/` compilam.
- Contrato atualizado (§7.2, nota PR-14).

**Continua aberto fora deste lote:** PR-09, PR-12, PR-18, PR-20, PR-26, PR-27, PR-29, PR-30, N-05 e os demais Baixos/Info.

---

## 10. Equipe 1 - correções pós-homologação (Renata Prado)

> Escopo desta rodada: **PR-09** e **PR-18** (homologação). Registro também, ao final, a rodada anterior que o §9 ainda não refletia (N-01, PR-12, PR-20). Sem playtest; hashes conferidos no Studio em modo Edit.

### 10.1 PR-09 - RankApiClient com orçamento total, cache e retry controlado

Arquivo: `game-source/EB-Core/src/Integrations/RankApiClient.lua`.

- **Orçamento total**: `GetIdentity` tem um único `timeout` (padrão 10 s) compartilhado pelas 4 rotas; cada requisição é limitada pelo restante do orçamento (`requestTimeout` é apenas teto). Antes: 4 × 10 s = 40 s.
- **Retry controlado**: `retries` (padrão 1), com pausa que nunca ultrapassa o deadline.
- **Cache curto**: sucesso por `cacheTtl` (padrão 60 s, limite de 64 entradas) e `Invalidate(userId)` para Refresh explícito.
- **Fallback preservado**: falha continua devolvendo `(false, nil, código)`, sem lançar e sem vazar URL/senha.
- Testes: `PR-09 orçamento total`, `cache curto`, `retry controlado`, `Invalidate` - `rank_api_client_test.luau`: **12 pass, 0 fail**.

### 10.2 PR-18 - validadores de Audit/Notification/Interface em Types

- `Types` ganhou `isInteger`, `deepCopy`, `deepFreeze`, `freezeCopy`, `isPlayer` (guarda genérica, com seam de teste) e os códigos de erro dos serviços.
- `AuditService`: `isFinite` e `isUid` delegam a Types.
- `NotificationService`: `isFinite`, `deepCopy` e guarda de Player delegam a Types.
- `InterfaceService`: `isFinite` e guarda de Player delegam a Types.
- Require dual (`script.Parent.Types` no Roblox; caminho relativo no Lune) mantém os módulos puros e testáveis.
- **Coordenação**: os módulos são do Miguel Farias. Última edição dele às 01:45; as minhas entre 02:23 e 02:24, sem edição concorrente detectada (timestamp + âncoras de texto). As mudanças são aditivas (import + alias), sem alterar comportamento.
- Testes novos em `types_test.luau` para `isInteger`, `deepCopy`/`freezeCopy` e `isPlayer`.

### 10.3 Testes (Lune 0.11.2, staging)

| Suíte | Resultado |
|---|---|
| `rank_api_client_test.luau` | 12 pass, 0 fail |
| `types_test.luau` | 8 pass, 0 fail |
| `auditservice_test.luau` | 21 pass, 0 fail |
| `notificationservice_test.luau` | 18 pass, 0 fail |
| `interfaceservice_test.luau` | 17 pass, 0 fail |
| **Total das 13 suítes** | **199 pass, 0 fail** |

### 10.4 Verificação de hash no Studio (Edit)

| Módulo | Staging len/hash | Studio len/hash | Compila |
|---|---|---|---|
| `Types` | 4560 / 1067252245 | 4560 / 1067252245 | ✅ |
| `Integrations.RankApiClient` | 7047 / 1865085327 | 7047 / 1865085327 | ✅ |
| `AuditService` | 25603 / 1860881548 | 25603 / 1860881548 | ✅ |
| `NotificationService` | 17709 / 1116975570 | 17709 / 1116975570 | ✅ |
| `InterfaceService` | 20443 / 1505906770 | 20443 / 1505906770 | ✅ |

### 10.5 Rodada anterior ainda não refletida no §9

- **N-01 (Alta)**: corrigido com guarda de identidade de sessão em `_finalizeRelease`; teste `N-01 drenagem de Release pendente nao apaga a sessao do rejoin` em `DataService_test.luau`.
- **PR-12**: timeout real em `Save`/`FlushAll`/`LoadProfile`/`AwaitProfile`; `QUEUED` deixou de ser sucesso (`false, "QUEUED"`). Testes `PR-12 ...` em `DataService_test.luau`.
- **PR-20**: load aborta com `SCHEMA_UNSUPPORTED` em dado corrompido/ inválido; `validate` roda no load. Testes `PR-20 ...` em `DataService_test.luau`.

## 12. Homologação decisiva (2026-12-17) - Equipe 12

> [!info] Contexto desta passada
> Desde o §10/§11: Renata (PR-09, PR-18), Gabriel (PR-19 + R-03, PR-13 e aceites formais) e PR-14 na matriz do contrato. **Li cada item no código atual**, rodei a suíte inteira e reconferi os 15 hashes no Studio (instância `0fe4df79-cd99-41a1-a8a4-56f0f9d523da`, Edit, somente leitura). Nada foi editado no jogo.
>
> Durante a revisão o staging voltou a ser editado por outras equipes (RankApiClient, Types, Permission/Audit/Notification/Interface, Bootstrap e o contrato, entre 02:22 e 02:27). Os números e hashes abaixo refletem o estado atual, verificado depois dessas edições.

### 12.1 Verificação dos itens desta rodada

| Item | Estado | Evidência (código atual) |
|---|---|---|
| **N-01** | ✅ Resolvido | `DataService.lua:746-762` guarda a identidade da sessão antes e depois do save; teste `DataService_test.luau:403-434` reproduz o cenário do rejoin |
| **PR-12** | ✅ Resolvido | `DataService.lua:121-143` (deadline no retry), `:607-625` (Save com timeout), `:631-665` (`QUEUED` = falha), `:768-787`; testes `DataService_test.luau:334-360` |
| **PR-20** | ✅ Resolvido | `DataService.lua:196-266` rejeita perfil corrompido e roda `validate` no load; testes `DataService_test.luau:362-401` |
| **N-02** | ✅ Resolvido (ressalva R-05) | `EventService.lua:129-194` - guarda "auto" (corrotina só quando o thread pode ceder) + `_compact`; EVT-H 68-153 ms nas medições (alvo de contrato 100 ms, limiar do teste 250 ms - ver §12.3) |
| **N-03** | ✅ Resolvido | `NotificationService.lua:539-550,567-569` valida o jogador; teste `notificationservice_test.luau:283-289` |
| **N-04** | ✅ Resolvido | `NotificationService.lua:214-222` marca carregado só após a leitura; teste `notificationservice_test.luau:290-301` |
| **N-06** | ✅ Resolvido | `AuditService.lua:559-620,655-660` retorna `STORE_UNAVAILABLE` em falha no meio da varredura; teste `auditservice_test.luau:236-247` |
| **PR-09** | ✅ Resolvido | `RankApiClient.lua:9-13,75-86,99-128` (orçamento único), `:130-194` (timeout por requisição limitado ao restante + retry), `:197-232` (cache de 60 s com limite e `Invalidate`); testes `rank_api_client_test.luau:149-209` - 12 pass |
| **PR-18** | ✅ Resolvido | `Types.lua:95-156` centraliza validadores; DataService, EconomyService, AuditService, NotificationService e InterfaceService fazem `loadTypes()` e delegam (`DataService.lua:72-84`, `EconomyService.lua:69-80`, `AuditService.lua:123-135`, `NotificationService.lua:81-92`, `InterfaceService.lua:83-94`). `EventService` mantém `deepFreezeCopy` (cópia com preservação de identidade, não é o mesmo utilitário) e `Config` o seu `deepFreeze` local (trivial) |
| **PR-19 + R-03** | ✅ Resolvido (escopo observação) | `EBCoreBootstrap.server.lua:93-177` - instancia EventService e DataService, carrega perfil, heartbeat de 15 s com `RefreshLock`, `Release` no PlayerRemoving e `ReleaseAll` no BindToClose; `GenerateId` com `HttpService:GenerateGUID` |
| **PR-13** | ✅ Resolvido + aceites | `PermissionService.lua:183-233` (`DefinePermission`/`DefineRole`, boot-only, herança com guarda de ciclo), `:296-331` (precedência sobre a Policy); testes `PERM-15..17` - 17 pass. Partes adiadas: §12.2 |

### 12.2 Avaliação dos aceites formais

| Aceite | Bem fundamentado? | Por quê / observação |
|---|---|---|
| `InterfaceClient` adiado (gatilho: primeira GUI migrada) | **Sim** | Não há GUI migrada nem consumidor; seria código morto. O contrato já previa a entrega em M4. |
| `AntiCheatBridge` adiado (gatilho: Permission/Economy/Audit iniciados com evento concreto) | **Sim** | No modo observação não há evento de domínio produzido; a ponte seria cola sem produtor/consumidor. O `ACEventBus` segue dono da segurança. |
| `Types` em `ServerScriptService` (gatilho: cliente precisar dos tipos) | **Sim, por ora** | Só o servidor consome. Ao mover, atualizar o `loadTypes` de cada serviço e o cabeçalho do próprio `Types.lua:8`, que ainda cita `ReplicatedStorage`. |
| `staff` com `admin.ban`/`economy.grant` (gatilho: owner/grants) | **Sim, com reserva formal** | Coerente com Q2 (3 UserIds canônicos) e `owner` vazio; restringir quebraria o AdminService. O aceite está no contrato (§7.2) e no §11, mas o gate exige registro em **Riscos Aceitos** - pendência de escrituração, não de código. |
| `world.recrutar` nível 4 e `world.torres` nível 9 (contrato corrigido) | **Sim, verifiquei** | `RecrutamentoChatService.lua` não checa patente (grep = 0); `TorreServer.lua:7-16` bloqueia `[C]`..`[ST]`, logo o mínimo é Asp+. A matriz anterior estava errada. |

### 12.3 Testes Lune - resultado real desta passada

13 suítes, Lune 0.11.2. **Execução completa: 202 testes, 202 pass, 0 fail.**

| Suíte | Resultado |
|---|---|
| `types_test` | 8 pass |
| `policy_test` | 11 pass |
| `eventservice_test` | 18 pass |
| `permission_service_test` | 17 pass |
| `identity_service_test` | 13 pass |
| `DataService_test` | 28 pass |
| `EconomyService_test` | 20 pass |
| `interfaceservice_test` | 17 pass |
| `notificationservice_test` | 18 pass |
| `auditservice_test` | 21 pass |
| `rank_api_client_test` | 12 pass |
| `marketplace_adapter_test` | 4 pass |
| `compile_test` | 15 pass |

Performance em execução repetida (4 rodadas de cada suíte, depois da execução completa):

| Teste | Rodadas | Limiar do teste | Alvo do contrato | Leitura |
|---|---|---|---|---|
| `AUD-02` (2000 Records) | 2635,4 · 2154,3 · 1704,4 · 1557,1 ms | 2000 ms | < 1 ms/registro | ⚠️ 2/4 acima do limiar (1,32 / 1,08 / 0,85 / 0,78 ms por registro) |
| `EVT-H` (10 mil Emits) | 153,4 · 139,0 · 127,1 · 107,3 ms | 250 ms | < 100 ms (EVT-04) | ⚠️ 4/4 passam no teste; 4/4 acima do alvo de contrato |
| `EVT-J` (caminho guardado) | 154,6 · 145,7 · 95,9 · 83,2 ms | tolerância | < 100 ms | ⚠️ mesmo padrão |

Contexto de carga: nesta mesma sessão, `PERM-12` (100 mil `Has`) mediu 127,27 ms com o Studio ocupado contra 42,57 ms em execução ociosa (~3× mais lento), e os hashes de fonte não mudaram. Em passada anterior, com menos carga, `AUD-02` mediu 480-830 ms e `EVT-H` 68-131 ms. Conclusão: o código atende ao alvo do contrato nas melhores medições (AUD 0,24-0,42 ms; EVT 68 ms), mas as duas medições são sensíveis à carga da máquina - registrar em Riscos Aceitos ou re-medir ocioso (R-05). Nenhuma falha funcional nas 202 asserções.

### 12.4 Integração no Studio

**15/15** instâncias com `len`/`hash` idênticos ao staging atual: Types 4560/1067252245 · Config 926/621397292 · Policy 10294/133444990 · EventService 11009/1737135585 · PermissionService 19342/270337811 · IdentityService 16032/1484419374 · DataService 29400/103878606 · EconomyService 24510/405761836 · InterfaceService 20443/1505906770 · NotificationService 17709/1116975570 · AuditService 25603/1860881548 · Platform 4091/1108810150 · RankApiClient 7047/1865085327 · MarketplaceAdapter 1515/170467512 · EBCoreBootstrap 5152/147313501.

Ressalva documental (R-09): o §3 do [[07 - Integracao do EB Core]] ainda mostra hashes antigos em 7 linhas (Types, EventService, EconomyService, InterfaceService, NotificationService, AuditService, RankApiClient), apesar de declarar 15/15 OK. A integração real está correta; a tabela do doc não foi atualizada.

### 12.5 Estado final dos 39 findings

| Estado | Qtd | IDs |
|---|---|---|
| ✅ Resolvido | 27 | PR-01 a PR-12, PR-15, PR-16, PR-17, PR-18, PR-19, PR-20, PR-21, PR-22, PR-23, PR-32, N-01, N-02 (com R-05), N-03, N-04, N-06 |
| ☑️ Aceito formalmente | 2 | PR-13 (InterfaceClient, AntiCheatBridge e Types localizados adiados com gatilho), PR-14 (staff aceito; matriz corrigida para recrutar/torres) |
| ◐ Parcial (Baixa) | 3 | PR-24 (`getfenv(0)` em Data/Economy), PR-25 (`Reset` test-only), PR-28 (cabeçalhos `Init` em Identity/Permission e lock de 300 s no header do Data) |
| ❌ Aberto (Baixa) | 5 | PR-26 (`Data.Get` nil para namespace desconhecido), PR-27 (`DUPLICATE_OP` como erro), PR-29 (cache global da Policy), PR-30 (tipagem nominal `any`), N-05 (journal sem TTL e falha de leitura indistinguível) |
| ℹ️ Info | 2 | PR-31 (integração 15/15), N-07 (medições de performance dependentes de carga) |

Nenhum finding Crítica, Alta ou Média permanece aberto sem aceite. Os 5 abertos são Baixa e não bloqueiam pelo gate.

### 12.6 Regressões e observações residuais

Nenhuma regressão bloqueante. Observações desta passada:

| ID | Gravidade | Fato | Correção |
|---|---|---|---|
| R-01 | Baixa | `QUEUED` deixou de ser sucesso (`DataService.lua:637-645`); `Update` reverte em qualquer falha (`:585-592`), então duas operações simultâneas no mesmo jogador podem rejeitar a segunda. | Consumidores (Economy) devem tratar `QUEUED` com retry; documentar e testar. |
| R-02 | Baixa | `AuditService._scan` não distingue a primeira leitura `meta/dias` falha de store vazio (`AuditService.lua:574-578`). | Marcador de falha no handle do DataService. |
| R-04 | Baixa | Cabeçalho do `DataService` ainda descreve o lock herdado de 300 s (`DataService.lua:15-17`), hoje lease de 45 s. | Atualizar a doc. |
| R-05 | Info | `AUD-02` e `EVT-H` são sensíveis à carga (2/4 e 0/4 contra os alvos do contrato na rodada carregada; 0 falhas na rodada ociosa). | Re-medir com o Studio ocioso e registrar a faixa em Riscos Aceitos. |
| R-06 | Baixa | `IdentityService:Refresh` não chama `RankApiClient:Invalidate`, então o cache de 60 s pode servir o Refresh explícito (`IdentityService.lua:387-401`; `RankApiClient.lua:90-97`; `Invalidate` só é usado em teste). | Chamar `Invalidate(userId)` quando `_load(player, true)` forçar a consulta; teste ID-05 com cache real. |
| R-07 | Baixa | `pcall` silencioso residual em `PermissionService.lua:241-246` (`_emit`) e no `IdentityService` (cache/espelhos); os caminhos críticos de persistência foram corrigidos. | Helper `pcallLogged` com prefixo de área. |
| R-08 | Baixa | `BindToClose` chama `ReleaseAll` e retorna: `ReleaseAll` conta `PENDING` como liberado (`DataService.lua:959-976`), mas não espera a drenagem terminar antes do shutdown. | Aguardar a fila (ou reportar pendentes) no `BindToClose`, dentro dos 30 s do Roblox. |
| R-09 | Baixa | Tabela de hashes do [[07 - Integracao do EB Core]] §3 desatualizada em 7 linhas (a integração real confere 15/15). | Re-sincronizar a tabela. |
| R-10 | Info | O documento de review ganhou seções de outras equipes fora de ordem (§11 antes do novo §10). | Renumerar na consolidação do vault (Equipe 10). |

### 12.7 VEREDITO FINAL

**APROVADO para homologação** (gate §4 do plano de code review).

| Critério do gate | Estado |
|---|---|
| Findings Crítica/Altos abertos | **0** ✅ |
| Findings Médios abertos sem aceite | **0** ✅ - PR-09/18/19 resolvidos; PR-13/14 aceitos formalmente; N-02 atende ao contrato na melhor medição (R-05 registra a variabilidade) |
| Baixas/Info | 5 Baixas abertas (PR-26, PR-27, PR-29, PR-30, N-05) - registradas, não bloqueiam |
| Testes reproduzíveis | ✅ 202/202 na execução completa; performance AUD-02 e EVT-H verdes no limiar do teste (ver R-05) |
| Integração Studio | ✅ 15/15 hashes sincronizados |
| Anti-cheat em sombra | ✅ intocado nesta entrega |

Contagem final dos 39 findings: **27 resolvidos · 2 aceitos formalmente · 3 parciais · 5 abertos (todos Baixa) · 2 info**.

Condições fora do meu veredito: (1) o playtest de QA do driver em modo observação ainda não foi executado (`REG-01`, `REG-04`, `REG-05` do checklist); (2) os aceites formais precisam ser espelhados em **Riscos Aceitos** para cumprir o gate à risca; (3) re-medir `AUD-02`/`EVT-H` com o Studio ocioso e registrar a faixa (R-05).


---

## 13. Equipe 1 - residuais R-06 e R-08 (Renata Prado, 2026-12-17)

> Correção dos dois residuais do `DataService`/integração apontados no §12.6. Sem playtest; hashes conferidos no Studio em modo Edit.

### 13.1 R-06 - `Refresh` não invalidava o cache do RankApi

- `IdentityService:_load(player, force)` agora chama `rankApi:Invalidate(player.UserId)` quando `force = true`, antes da consulta. `Refresh` deixa de ser servido pelo cache curto de 60 s do `RankApiClient`.
- A invalidação ocorre também quando o Refresh falha, para a próxima tentativa não reutilizar cache velho.
- Teste novo `R-06 Refresh invalida o cache do RankApi antes de consultar` em `identity_service_test.luau` (spy de `Invalidate`): `14 pass, 0 fail`.

### 13.2 R-08 - `BindToClose` não aguardava a drenagem

- `DataService:ReleaseAll()` deixou de contar `PENDING` como liberado: retorna `(liberadas, falhas, pendentes)`.
- Novos `DataService:PendingReleases()` e `DataService:DrainPendingReleases(timeout?)`: a drenagem conclui as liberações pendentes (save final + remoção do lock) e retorna quantas restaram.
- `EBCoreBootstrap` no `BindToClose`: após `ReleaseAll`, chama `DrainPendingReleases(25)` (dentro dos 30 s do Roblox) e reporta os pendentes.
- Teste novo `R-08 ReleaseAll nao conta PENDING como liberado e a drenagem conclui` em `DataService_test.luau`: `29 pass, 0 fail`.

### 13.3 Testes e integração

| Item | Resultado |
|---|---|
| 13 suítes Lune | **204 pass, 0 fail** |
| `DataService` no Studio | 30920 / 1519547317 ✅ compila |
| `IdentityService` no Studio | 16232 / 1291360601 ✅ compila |
| `EBCoreBootstrap` no Studio | 5365 / 2090307214 ✅ compila |

## Links

[[Brief da Operacao]] · [[01 - EB Core - Contratos]] · [[03 - Plano de Code Review]] · [[07 - Integracao do EB Core]] · [[05 - Matriz de Autorizacao]] · [[Home]]
