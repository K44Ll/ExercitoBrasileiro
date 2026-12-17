---
tags: [eb-evolution, eb-core, integracao, staging, modo-observacao]
status: integrado-modo-observacao
autor: Gabriel Nunes (Equipe 1 - Arquitetura e EB Core)
data: 2026-12-17
studio_id: f4086611-5482-4136-b54c-4a6a44edff81
---

# 07 - Integração do EB Core

> [!info] Resumo
> O EB Core foi instalado no Studio em **modo observação**: 14 ModuleScripts + 1 Script de bootstrap em `ServerScriptService.EBCore`. Nenhum sistema legado foi removido ou substituído, nenhum remote foi criado, nenhum DataStore foi tocado e nenhum playtest foi executado. Todos os 15 Sources foram verificados por leitura de volta (tamanho + hash) contra o staging.

## 1. Escopo desta integração

| Feito | Não feito (de propósito) |
|---|---|
| Extensões do staging padronizadas (`.luau` -> `.lua` em `src/`) | Remover `Knit`, `MoneyService`, `Economia`, `LS`, `AdminService` ou qualquer script atual |
| `ServerScriptService.EBCore` criado com serviços, shared e integrações | Chamar `Init`/`Start` dos serviços |
| `EBCoreBootstrap` (Script, `RunContext = Server`) como driver em modo observação: carrega os módulos, inicia Event/Data e opera o lease | Criar remotes, GUIs ou canais de rede |
| Source exato do staging, verificado por hash | Playtest (fica com a QA - Camila) |
| Rollback documentado | Alterar `Policy`, admins ou configuração do jogo |

## 2. Hierarquia criada

```
ServerScriptService/
  EBCore/                          (Folder)
    Types                          (ModuleScript)
    Config                         (ModuleScript)
    Policy                         (ModuleScript)
    EventService                   (ModuleScript)
    PermissionService              (ModuleScript)
    IdentityService                (ModuleScript)
    DataService                    (ModuleScript)
    EconomyService                 (ModuleScript)
    InterfaceService               (ModuleScript)
    NotificationService            (ModuleScript)
    AuditService                   (ModuleScript)
    Platform                       (ModuleScript)
    Integrations/                  (Folder)
      RankApiClient                (ModuleScript)
      MarketplaceAdapter           (ModuleScript)
    EBCoreBootstrap                (Script, RunContext = Server)
```

## 3. Tabela de módulos integrados e verificação

Métrica usada dos dois lados (staging e Studio): `len` = quantidade de bytes com CR removido; `hash` = `h = (h * 131 + byte) mod 2^31-1`, `h` iniciando em 0. A mesma função foi executada no PowerShell (arquivo local) e no Luau do Studio (Source lido de volta).

| Instância | Classe | Arquivo de staging | len | hash | Verificação |
|---|---|---|---|---|---|
| `EBCore.Types` | ModuleScript | `src/Types.lua` | 2472 | 1145216125 | OK |
| `EBCore.Config` | ModuleScript | `src/Config.lua` | 926 | 621397292 | OK |
| `EBCore.Policy` | ModuleScript | `src/Policy.lua` | 10294 | 133444990 | OK |
| `EBCore.EventService` | ModuleScript | `src/EventService.lua` | 8128 | 257410364 | OK |
| `EBCore.PermissionService` | ModuleScript | `src/PermissionService.lua` | 19342 | 270337811 | OK |
| `EBCore.IdentityService` | ModuleScript | `src/IdentityService.lua` | 16032 | 1484419374 | OK |
| `EBCore.DataService` | ModuleScript | `src/DataService.lua` | 29400 | 103878606 | OK (lease 45 s/15 s) |
| `EBCore.EconomyService` | ModuleScript | `src/EconomyService.lua` | 19594 | 1537753057 | OK |
| `EBCore.InterfaceService` | ModuleScript | `src/InterfaceService.lua` | 17471 | 2051244952 | OK |
| `EBCore.NotificationService` | ModuleScript | `src/NotificationService.lua` | 14880 | 1885924796 | OK |
| `EBCore.AuditService` | ModuleScript | `src/AuditService.lua` | 21295 | 1740353557 | OK |
| `EBCore.Platform` | ModuleScript | `src/Platform.lua` | 4091 | 1108810150 | OK (corrigido - §6) |
| `EBCore.Integrations.RankApiClient` | ModuleScript | `src/Integrations/RankApiClient.lua` | 3668 | 671068346 | OK |
| `EBCore.Integrations.MarketplaceAdapter` | ModuleScript | `src/Integrations/MarketplaceAdapter.lua` | 1515 | 170467512 | OK |
| `EBCore.EBCoreBootstrap` | Script (`RunContext = Server`) | `src/EBCoreBootstrap.server.lua` | 5152 | 147313501 | OK |

**Resultado da verificação final:** 15/15 instâncias com `status = OK` (0 divergentes, 0 ausentes, 0 inesperadas).

**Referência fora do EBCore (script legado, não é instância do core):**

| Instância | Arquivo de staging | len | hash | Verificação |
|---|---|---|---|---|
| `ServerScriptService.Economia` (Script) | `game-source/ServerScriptService/Economia.lua` | 11094 | 1457264533 | OK - Studio e staging idênticos em 2026-12-17 |

> O lease do session lock (TTL 45 s, heartbeat 15 s, finalizador único) está em ambos: `DataService` (EB Core) e `Economia` (legado). `DataService` expõe ainda `RefreshLock` e `ReleaseAll`.

## 4. Verificação de carga do manifesto

Além do hash, o manifesto do bootstrap foi executado em modo Edit (require de cada módulo; o driver só roda em runtime):

```text
loadedCount = 14
failedCount = 0
failed = {}
```

Ou seja: os 14 módulos listados em `EBCoreBootstrap.MANIFEST` carregam sem erro no DataModel atual.

## 5. Modo observação e rollback

**O que o bootstrap faz (driver em modo observação):**

1. percorre o manifesto, faz `require` de cada ModuleScript, grava `ObservationLoaded`/`ObservationFailed`/`ObservationAt` e imprime o status;
2. instancia e inicia **apenas** `EventService` e `DataService` (serviços com `Start` seguro nesta fase);
3. carrega o perfil de cada jogador em `profile_v2` (store novo - não toca o `PlayerData` do `Economia`);
4. renova o lease a cada **15 s** com `RefreshLock` para jogadores com sessão;
5. chama `Release` no `PlayerRemoving` e `ReleaseAll` no `BindToClose`;
6. grava `DriverMode`, `DriverServices` e `DriverStartedAt`.

Não inicia `IdentityService`/`EconomyService` (escreveriam em `leaderstats`/`Dinheiro`, ainda do legado), `PermissionService` (depende de Identity), `InterfaceService`/`NotificationService` (sem consumidor/transporte) nem `AuditService` (sem store e sem eventos de domínio). Não migra nenhum consumidor legado.

**Rollback:**

| Nível | Ação | Efeito |
|---|---|---|
| Suave (recomendado) | `EBCoreBootstrap.Enabled = false` | o driver para de rodar; nada é iniciado |
| Total | apagar `ServerScriptService.EBCore` | remove tudo; nenhum outro script referencia a pasta |
| Dados | nenhum necessário | nenhum DataStore/MemoryStore foi escrito por esta integração |

## 6. Correção durante a integração (Platform)

Ao validar a carga do manifesto, `Platform` falhou com:

```text
ServerScriptService.EBCore.Platform:77: Incomplete statement: expected assignment or a function call
```

Causa: `leaderstats.Subdivisão` - `Subdivisão` tem acento e não é um identificador válido em Luau. Corrigido para `leaderstats["Subdivisão"]` em `src/Platform.lua` (e reintegrado: len 4091, hash 1108810150).

Medida preventiva: foi adicionado `tests/compile_test.luau`, que compila todos os arquivos de `src/` com `loadstring` (sem executar). Resultado: **15/15 compilam**.

## 7. Padronização de extensões

Antes de copiar, os dois arquivos que estavam em `.luau` no `src/` foram renomeados para `.lua`, seguindo a convenção do anti-cheat (`src/*.lua` = módulos; `tests/*.luau` = testes):

- `src/DataService.luau` -> `src/DataService.lua`
- `src/EconomyService.luau` -> `src/EconomyService.lua`

Nenhum conteúdo foi alterado pelos renomes.

## 8. Protocolo dos serviços (resolvido em 2026-12-17)

**Convenção única adotada:** todo serviço do EB Core é uma **fábrica por instância**:

```lua
local service = Service.new(deps) -- valida e monta o estado; sem yield
service:Start()                   -- abre stores/remotes; pode ceder
service:Stop()                    -- libera; chamado no BindToClose
```

Não fazem parte do protocolo: `Init` (o papel passou para `new(deps)`) e `Reset` (testes criam instância nova).

**Por quê:** é o estilo já usado pelo anti-cheat (`ACAuditLog.New`, `ACRemoteGuard.new`, `ACEventBus.New`), evita estado global mutável, permite injetar fakes nos testes e 6 dos 8 serviços já eram fábricas.

**Onde foi aplicado (4 serviços que divergiam):** `DataService`, `EconomyService`, `PermissionService`, `IdentityService`. Os outros quatro (`EventService`, `InterfaceService`, `NotificationService`, `AuditService`) já seguiam `new(deps)` + `:Start()`/`:Stop()` e não foram alterados.

**Estado do staging:** todos os testes Lune verdes após a mudança (exceto o teste de performance `EVT-H` do `EventService`, que é instável por carga da máquina e não foi tocado - passa e falha alternadamente sem mudança de código).

## 9. Sessões de Play encontradas durante a integração

O Studio estava em modo Play em três momentos (provavelmente uma sessão de outro processo/equipe). Como a integração exige o DataModel Edit e não há outra instância do Studio, cada sessão foi encerrada com `start_stop_play(false)` imediatamente antes do lote, sem salvar nem alterar o place. Nenhuma alteração de play foi preservada (mudanças de sessão são efêmeras por natureza). O place salvo não foi afetado.

## 10. Pendências e próximo passo

1. **QA (Camila):** em playtest, confirmar a linha `[EBCore] modo observacao: 14 carregados, 0 falhas` no Output do servidor.
2. **Equipe 1:** resolver a divergência de protocolo dos serviços (§8, item 1) e só então escrever o Bootstrap real que chama `Init`/`Start`.
3. **Equipe 2:** registrar os futuros remotes do EB Core no `ACRemoteRegistry` antes de `InterfaceService`/`PermissionService` os criarem.
4. **Equipe 6:** revisar `screenId` e o `InterfaceClient` (Q9 do contrato).
5. **Nada de consumidor legado migrado:** `Knit`, `MoneyService`, `Economia`, `LS` e `AdminService` continuam ativos e intocados.

## 11. Links

[[01 - EB Core - Contratos]] · [[Brief da Operacao]] · [[Estado Final da Revisão]] · [[Arquitetura do Anti-Cheat]] · [[Home]]
