---
tags: [eb-evolution, eb-core, arquitetura, contratos, fase-2]
status: contrato-proposto
autor: Gabriel Nunes (Equipe 1 - Arquitetura e EB Core)
data: 2026-12-16
studio_id: f4086611-5482-4136-b54c-4a6a44edff81
---

# 01 - EB Core - Contratos

> [!info] Papel deste documento
> Contrato de arquitetura do **EB Core** para a Fase 2 da OPERAÇÃO EB EVOLUTION. Nada foi implementado e nada foi editado no jogo: o Studio foi inspecionado em **somente leitura** e este é o único artefato produzido. A implementação só começa depois da aprovação do coordenador.
>
> Regra que vale para todo o documento: **nenhum serviço do EB Core é criado sem um dono legado a aposentar**. Se um serviço não consegue nomear o que substitui, ele não entra.

## 0. Resumo executivo

| # | Serviço | Problema real que resolve | Substitui/absorve | Depende de | Camada |
|---|---|---|---|---|---|
| 1 | `IdentityService` | Identidade do jogador espalhada em `LS`, `leaderstats`, flags de gamepass e `EnviarDevice`; loading pode travar para sempre | `LS` (identidade), flags do `GamepassesService`, handler de `EnviarDevice` | `DataService`, `EventService` | 1 (crítica) |
| 2 | `PermissionService` | Listas de admin duplicadas, `GetRankInGroup(0)` inválido e checagens de patente divergentes em 5+ sistemas | `ADMIN_IDS` (×2), checagens ad hoc de patente/time | `IdentityService`, `EventService` | 1 |
| 3 | `DataService` | 4 DataStores com múltiplos escritores, lock assimétrico, falha de leitura virando "vazio" | `Economia` (persistência), `CodigosUsados_v1`, `AutoEquip_v2`, `PrisaoEB_v1` | `EventService` | 1 |
| 4 | `EconomyService` | Saldo alterado direto por 5+ scripts (`CodigosModule`, Heist, Kali, Economia), sem recibo ou idempotência | `MoneyService` e toda escrita direta em `Dinheiro` | `DataService`, `IdentityService`, `PermissionService`, `EventService` | 1 |
| 5 | `InterfaceService` | Cada GUI abre por um canal próprio; `AbreUIs` é órfão; sem autorização de tela no servidor | `AbreUIs`, `PrisaoRemotes.AbrirGUI`, `Heist_HUD`, aberturas ad hoc | `PermissionService`, `EventService` | 2 (degradável) |
| 6 | `NotificationService` | Toasts ad hoc, sem dedupe, sem inbox e sem limite | `Heist_Notification` e `:FireClient` de mensagens soltas | `InterfaceService`, `DataService`, `EventService` | 2 |
| 7 | `AuditService` | Nenhuma trilha persistente de quem baniu, deu dinheiro ou mudou permissão | `print`/`warn` do `AdminService`; é a instância única do `ACAuditLog` | `EventService`, `DataService`, `PermissionService` | 2 |
| 8 | `EventService` | Acoplamento por `BindableEvent` de runtime e múltiplos listeners do mesmo remote | `TriggerAutoEquip` e fan-out duplicado de `LoadingFinished` | nenhuma | 1 |

**Total:** 8 serviços, 2 infraestruturas reutilizadas do anti-cheat (`ACEvidence`/`ACAuditLog`), 0 barramentos novos de segurança, 0 sistemas novos de UI, 0 frameworks novos de config.

---

## 1. Escopo, método e limites

### 1.1 Objetivo

Definir o EB Core como o conjunto **mínimo** de serviços compartilhados que resolvem problemas medidos no Exército Brasileiro [EB], com:

- responsabilidade única por serviço;
- API pública explícita (parâmetros, retorno, erros);
- dependências unidirecionais verificáveis;
- local de instalação definido;
- o que cada serviço substitui do legado;
- plano de migração que não quebra consumidores;
- critérios de aceite testáveis.

### 1.2 Fontes consultadas

| Fonte | Uso |
|---|---|
| [[Brief da Operacao]] | fases, contratos entre equipes, roster |
| `vault/01 - Arquitetura/*` | visão geral, inicialização, dependências, fluxo de dados |
| [[Estado Final da Revisão]] | estado verificado do projeto após as rodadas |
| [[Arquitetura do Anti-Cheat]] | camadas AC, contrato de `SecurityEvent`, módulos |
| [[DataStores]] · [[Economia]] · [[Administração]] | donos legados de dados, moeda e permissão |
| [[03 - Arquitetura do Sistema de UI]] | `UITheme`, `UIComponents`, `UIRegistry`, camadas |
| [[Logs e Auditoria]] · [[Validação de Remotes]] | contratos já desenhados para auditoria e remotes |
| `game-source/` | código real: `Economia`, `MoneyService`, `PatenteService`, `GamepassesService`, `AdminService`, `LS`, `TextSafety`, `ServerSecrets`, `UITheme`, `UIComponents`, `AntiCheat/src/*` |
| Studio (Edit, somente leitura) | confirmação da árvore: `ServerScriptService.AntiCheat.src` com 15 módulos, `ReplicatedStorage.UITheme`/`UIComponents`, `Eventos` com 21 remotes, ausência de qualquer `EBCore` |

### 1.3 Não-objetivos

- Não redesenhar gameplay, mapas, armas ou GUIs.
- Não substituir o ACS, o anti-cheat, o `TextChatService`, o HD Admin ou o design system de UI.
- Não implementar nada nesta rodada.
- Não definir preço, balanceamento ou regra de negócio de monetização (Equipe 4).
- Não escrever política de punição (Equipe 2).

### 1.4 Verificação no Studio (somente leitura)

| Verificado | Resultado |
|---|---|
| `EBCore` no DataModel | **não existe** (busca na árvore inteira) |
| `ServerScriptService.AntiCheat` | existe: `ACBootstrap` + `src` com `ACConfig`, `ACEvidence`, `ACEventBus`, `ACValidate`, `ACRateLimiter`, `ACRemoteGuard`, `ACGrants`, `ACMovement`, `ACDecisionEngine`, `ACAuditLog`, `ACReviewQueue`, `ACMetrics`, `ACSignalReceiver`, `ACRemoteRegistry`, `ACRuntime` |
| `ReplicatedStorage.UITheme` / `UIComponents` | existem (v2.0.0 / v1.0.0 segundo a doc de UI) |
| `ServerScriptService.ServerSecrets` | existe (ModuleScript server-only) |
| `ServerScriptService.TextSafety` | existe |
| `ReplicatedStorage.Eventos` | 21 remotes no Edit (inclui `AbreUIs` e `Ok`) |
| `Eventos.AbreUIs` com consumidor | **órfão**: nenhum script do `game-source` usa |

---

## 2. Inventário do que já existe (para não duplicar)

| Já existe | Onde | O que cobre hoje | Decisão do EB Core |
|---|---|---|---|
| Knit + `MoneyService`/`PatenteService`/`GamepassesService` | `ServerScriptService.services` | container de 3 serviços e remotes Knit | **Não criar mais serviços Knit.** Economia/Identidade absorvem os 3; Knit é aposentado ao fim da migração. |
| `AdminService` | `ServerScriptService` | comandos, `ADMIN_IDS`, `BanAsync` | Comandos ficam; **permissão** migra para `PermissionService`; **auditoria** é adicionada. |
| `AdminBarClient` | `StarterPlayerScripts` | UI da barra + **cópia** de `ADMIN_IDS` | Passa a ler o snapshot do servidor; a lista local é removida. |
| `ServerSecrets` | `ServerScriptService` | webhook server-only | Permanece como cofre de segredos do servidor. A senha da API de patentes continua no `LS` por decisão do dono (Q5). |
| `TextSafety` | `ServerScriptService` | validação de texto/identificador + rate limit de negócio | Permanece para **texto**; o EB Core não reimplementa rate limit de remote. |
| `ACConfig` / `ACDecisionEngine` / `ACMovement` / `ACSignalReceiver` | `AntiCheat.src` | config, score, movimento, sinais advisory | Permanecem do anti-cheat; o EB Core **não** lê config de segurança. |
| `ACEventBus` | `AntiCheat.src` | barramento de `SecurityEvent` | **Continua sendo o único barramento de segurança.** O `EventService` não o substitui (ver §3). |
| `ACEvidence` | `AntiCheat.src` | codec/sanitização/hash de evidência | **Reutilizado** pelo `AuditService` como codec. |
| `ACAuditLog` | `AntiCheat.src` | log append-only com store injetado, retenção e RTBF | **Uma única instância**, criada pelo `AuditService`. O anti-cheat não instancia outra. |
| `ACReviewQueue` | `AntiCheat.src` | fila de casos, claim, decisão, reversão | Permanece do anti-cheat. O `AuditService` **não** cria fila de casos paralela. |
| `ACMetrics` | `AntiCheat.src` | métricas do AC | Permanece. O EB Core **não** cria serviço de métricas. |
| `ACRemoteGuard` / `ACValidate` / `ACRateLimiter` / `ACRemoteRegistry` / `ACRuntime` | `AntiCheat.src` | portão único de remotes, schemas, rate limit, bind | **Único portão de remotes.** `InterfaceService` se conecta via `ACRuntime`, sem validação própria de tipos básicos. |
| `ACGrants` | `AntiCheat.src` | allowances de movimento/teleporte | Registro único. `PermissionService` notifica via ponte; ninguém duplica a tabela. |
| `UITheme` / `UIComponents` | `ReplicatedStorage` | tokens e componentes visuais | Permanecem. `InterfaceService` **não** constrói GUI. |
| `UIRegistry` (proposto) | `ReplicatedStorage` (futuro) | metadados visuais das GUIs | Dona: Equipe 6. `InterfaceService` usa o mesmo `screenId`, sem duplicar o registry. |
| HD Admin | `Workspace.HD Admin` | autoridade administrativa paralela (caixa-preta) | **Não integrar nesta fase.** Documentado como autoridade paralela; recomendação de restringir/mover para `ServerScriptService`. |
| Roblox `ConfigService` | plataforma | valores vivos e experimentos | Usar para tunáveis em produção em vez de criar um framework de config. |
| `TextChatService` | plataforma | chat e mensagens de sistema | Não criar camada de chat. |
| `MarketplaceService` | plataforma | compras | `EconomyService` só liquida o saldo; processamento de recibo é da Equipe 4. |
| `DataStoreService` | plataforma | persistência | Só `DataService` acessa (regra de escritor único). |

---

## 3. Decisões de consolidação (o que **não** será criado)

1. **Não criar um segundo barramento de eventos de segurança.** O `ACEventBus` continua dono de `SecurityEvent`. O `EventService` é para **eventos de domínio do servidor**, com catálogo tipado, e não tem transporte para cliente. Ponte unidirecional `AntiCheatBridge` quando o evento for relevante para segurança.
2. **Não criar `ValidationService`.** A validação de remote já é do `ACRemoteGuard` + `ACValidate`; a validação de texto é do `TextSafety`; cada serviço valida a semântica do próprio domínio.
3. **Não criar `RateLimitService`.** Rate limit de remote é do `ACRemoteGuard`/`ACRateLimiter`; cooldown de negócio (ex.: 30 s do PIX/admin) fica no handler que o declara.
4. **Não criar `ConfigService` próprio.** Estáticos ficam em `EBCore.Config` (server-only); valores vivos usam o `ConfigService` da Roblox.
5. **Não criar `MetricsService`.** `ACMetrics` e o `AnalyticsService` da plataforma cobrem a necessidade; o EB Core só expõe contadores via `AuditService`.
6. **Não criar `UIRegistry` paralelo.** A Equipe 6 é dona do registry visual. O `InterfaceService` tem um catálogo **de autorização** (permissão, schema de payload, rate), que é outro dado.
7. **Não criar camada de chat.** `TextChatService`.
8. **Não criar `BanService`.** Ban é `Players:BanAsync` executado pelo comando autorizado, com registro no `AuditService`; casos e evidência são do `ACReviewQueue`.
9. **Não criar `SessionService`.** Sessão, lock e ciclo de vida do perfil são do `DataService`.
10. **Não criar `CharacterService`/`LoadoutService`.** `ACS_Server` e `PatenteService` continuam donos de personagem, farda e arma; o EB Core só fornece permissão e identidade.
11. **Não criar `PurchaseService`.** Recibos de monetização são da Equipe 4; o `EconomyService` expõe `Credit`/`Debit`/`Purchase` para liquidar.
12. **Não criar um segundo `EconomyLedger` no anti-cheat.** O ledger de valor é do `EconomyService`; o anti-cheat valida e pontua a partir dos eventos publicados.
13. **Não criar um segundo `DataIntegrity`.** O `DataService` é o dono da integridade de escrita; o anti-cheat consome os eventos de conflito.
14. **Não criar um segundo `AuditLog`.** O `AuditService` instancia o `ACAuditLog` uma única vez; o anti-cheat publica no bus e a ponte encaminha.

> Regra derivada: se um serviço do EB Core precisar de uma capacidade que já existe acima, ele **consome** a existente ou **não** a implementa. Nunca "uma versão própria só do core".

---

## 4. Regras transversais

### 4.1 Autoridade e estado

- O servidor é a única autoridade sobre dinheiro, permissão, identidade, dados e telas abertas.
- **Um escritor por estado.** Espelhos legados (ex.: `Economia.Dinheiro`) são somente leitura para o resto do jogo.
- Nenhum serviço do EB Core escreve diretamente em `player.Team`, `leaderstats`, `Economia.Dinheiro` ou DataStore fora do dono definido na §4.2.

### 4.2 Matriz de propriedade de estado

| Estado | Dono único | Espelho legado | Consumidores |
|---|---|---|---|
| Saldo (`Dinheiro`) | `EconomyService` | `Player.Economia.Dinheiro` (IntValue) | GUIs, shims Knit |
| Perfil persistido | `DataService` | stores antigos somente durante migração | `EconomyService`, `IdentityService`, `NotificationService` |
| Time do jogador | `IdentityService` | `Player.Team` (é o próprio) | todo o jogo |
| `leaderstats` | `IdentityService` | é o próprio | `LoadingUI`, `Billboard`, `ACRemoteGuard.Context` |
| Permissões | `PermissionService` | snapshot no cliente (read-only) | `AdminService`, GUIs, anti-cheat via ponte |
| Telas abertas | `InterfaceService` | remotes antigos durante migração | cliente |
| Fila/inbox de notificação | `NotificationService` | - | `InterfaceService` |
| Trilha de auditoria | `AuditService` | - | revisão/admin |
| Eventos de segurança | `AntiCheat` (`ACEventBus`) | - | anti-cheat, ponte |
| Casos e evidência | `ACReviewQueue`/`ACEvidence` | - | revisão |
| Grants de movimento | `ACGrants` | - | `ACMovement` |

### 4.3 Convenções de API

- Métodos públicos: `Service:Metodo(...)` (dois-pontos).
- **Retorno de comando:** `(ok: boolean, valueOrCode: any, detail: any?)`.
  - sucesso: `true, <valor>` (ex.: `true, receipt`)
  - falha esperada: `false, "INSUFFICIENT_FUNDS", { balance = 10, requested = 50 }`
- **Retorno de consulta:** o valor ou `nil` (nunca erro por ausência).
- **Nunca lançar erro por falha esperada.** `error()` só para erro de programação (dependência não injetada, argumento de tipo errado em chamada interna).
- Todo `Player` recebido é validado (`typeof == "Instance"`, `:IsA("Player")`, `Parent == Players`).
- Números devem ser finitos (`math.isfinite`); strings limitadas em tamanho; nada de `nil` onde o contrato exige valor.
- Códigos de erro são strings curtas, estáveis e documentadas por serviço (ficam em `ReplicatedStorage.EBCore.Types.ErrorCodes`).
- Métodos que podem ceder thread (yield) são marcados **⏳** nas tabelas de API.

### 4.4 Eventos

- `EventService` é servidor→servidor. Handlers **não podem ceder** thread; yield é descartado com aviso (mesmo contrato do `ACEventBus`).
- Erro de um handler é isolado e logado; os demais continuam.
- Nome do evento: `Dominio.Acao` (`Data.Loaded`, `Permission.Changed`, `Economy.IllegalWrite`).
- Payload é tabela congelada em profundidade (`table.freeze`) e nunca contém segredo, chat ou PII fora do necessário.
- O catálogo é fixo no boot; `Define` depois de `Start` é erro de programação.

### 4.5 Segredos, texto e privacidade

- Nada de segredo em `ReplicatedStorage`: webhooks e credenciais ficam em `ServerSecrets` ou no local server-only já existente. A senha da API de patentes permanece no `LS` por decisão do dono (Q5, 2026-12-16).
- Texto de jogador só é exibido após `TextSafety` (validação + filtro da Roblox).
- Logs/auditoria usam redação e, para índice por jogador, `ACAuditLog.Hmac` (pseudonimização).

### 4.6 Testabilidade

- Cada módulo é puro quando possível (sem serviços do Roblox) e testável em Lune, como o anti-cheat já faz.
- Convenção única (2026-12-17): cada serviço é uma **fábrica** `Service.new(deps)` → instância; a instância expõe `:Start()` e `:Stop()`. Não há estado global nem `Reset()` no protocolo - testes criam uma instância nova.
- Integração real só em playtest no Studio, com checklist por serviço.

---

## 5. Estrutura, bootstrap e ciclo de vida

### 5.1 Layout de instâncias

```
ServerScriptService/
  EBCore/                              -- Folder (novo)
    Bootstrap                          -- Script (ponto de entrada único)
    Config                             -- ModuleScript (estático, server-only)
    Policy                             -- ModuleScript (roles, permissões, admin IDs) - NUNCA replicado
    IdentityService                    -- ModuleScript
    PermissionService                  -- ModuleScript
    DataService                        -- ModuleScript
    EconomyService                     -- ModuleScript
    InterfaceService                   -- ModuleScript
    NotificationService                -- ModuleScript
    AuditService                       -- ModuleScript
    EventService                       -- ModuleScript
    Integrations/
      AntiCheatBridge                  -- ModuleScript (única ponte EB Core <-> AntiCheat)
      RankApiClient                    -- ModuleScript (HTTP da API de patentes)
      MarketplaceAdapter               -- ModuleScript (posse de gamepass)
ReplicatedStorage/
  EBCore/                              -- Folder (novo)
    Types                              -- ModuleScript (tipos e códigos de erro compartilhados, sem lógica)
    InterfaceClient                    -- ModuleScript (roteador de telas no cliente)
    Remotes/                           -- Folder criado em runtime pelo servidor
      UICommand                        -- RemoteEvent (servidor -> cliente)
      UIAction                         -- RemoteEvent (cliente -> servidor)
      PermissionSnapshot               -- RemoteFunction (cliente -> servidor)
```

Regras:

- **Nada de política em `ReplicatedStorage`.** `Policy` é server-only; `Types` não contém IDs, permissões ou limiares.
- Os remotes do EB Core são criados em runtime e conectados via `ACRuntime` (mesmo padrão dos sistemas atuais), com schemas registrados pelo `ACRemoteRegistry` (Equipe 2).
- O `Bootstrap` é o único script novo no `ServerScriptService`; os serviços são módulos.

### 5.2 Protocolo de serviço

Convenção única adotada em 2026-12-17 (substitui `Init`/`Reset`):

```lua
export type ServiceClass = {
    Name: string,
    Dependencies: { string },
    new: (deps: { [string]: any }) -> ServiceInstance, -- sem yield; valida e monta o estado
}

export type ServiceInstance = {
    Start: (self: ServiceInstance) -> (), -- pode ceder; abre stores e remotes
    Stop: (self: ServiceInstance) -> (),  -- libera recursos; chamado no BindToClose
}
```

Justificativa da escolha (fábrica por instância):

- é o estilo já usado pelo anti-cheat (`ACAuditLog.New`, `ACRemoteGuard.new`, `ACEventBus.New`), infraestrutura que o EB Core reutiliza;
- não há estado global mutável: cada instância é isolada e os testes não precisam de `Reset`;
- o `Bootstrap` é o único ponto de wiring e pode injetar fakes nos testes Lune;
- 6 dos 8 serviços já eram fábricas; converter 2 para singleton espalharia estado global, enquanto converter 4 para fábrica reduz a dívida.

O `Bootstrap`:

1. carrega `Config` e `Policy`;
2. exige todos os módulos listados em `Config.Services`;
3. valida o grafo declarado (`Dependencies`) por ordenação topológica: **falha rápido** em ciclo, dependência inexistente ou ordem inválida;
4. chama `Service.new(deps)` em ordem topológica, injetando as dependências já instanciadas;
5. chama `instance:Start()` na mesma ordem;
6. só então conecta `Players.PlayerAdded` (jogadores que entrarem durante o boot entram numa fila);
7. no `BindToClose`, chama `instance:Stop()` em ordem reversa, com orçamento total de 25 s.

Política de falha (migração aditiva):

| Serviço | Tier | Se falhar no `new` | Se falhar no `Start` |
|---|---|---|---|
| `EventService`, `DataService`, `IdentityService`, `PermissionService`, `EconomyService` | 1 (crítico) | Bootstrap aborta e o legado continua rodando; erro alto no console | Serviço marcado `degraded`; pipeline do jogador não marca `Ready` e o legado assume |
| `InterfaceService`, `NotificationService`, `AuditService` | 2 (degradável) | Bootstrap aborta apenas o serviço | Serviço `degraded`; jogo segue |

> Durante a migração o EB Core é **aditivo**: falhar nele nunca pode ser pior que o legado atual. O kill switch é `Config.Enabled = false` por serviço.

### 5.3 Ciclo de vida do jogador

```mermaid
sequenceDiagram
    participant R as Roblox
    participant B as EBCore.Bootstrap
    participant D as DataService
    participant I as IdentityService
    participant P as PermissionService
    participant E as EconomyService
    participant U as InterfaceService
    participant N as NotificationService

    R->>B: PlayerAdded
    B->>D: AwaitProfile(player) (lock + retry)
    par em paralelo
        D->>D: UpdateAsync (claim do lock)
    and
        I->>I: RankApiClient.GetIdentity (timeout 10 s)
    end
    I->>I: fallback Civil se a API falhar (nunca pendura)
    D-->>I: perfil carregado
    I->>I: leaderstats + Team + device + perks (espelhos)
    I-->>P: Identity.Ready
    P->>P: resolve role, permissões e snapshot
    P-->>E: Permission.Changed
    E->>E: espelha carteira no Player.Economia.Dinheiro
    E-->>U: Economy.Ready
    U->>U: estado inicial de HUD/telas
    N->>N: badge do inbox
    B->>B: leaderstats.Ready = true + atributo EB_Ready
    Note over R,B: LoadingUI completa; nunca fica em loop infinito
    R->>B: PlayerRemoving
    B->>U: CloseAll(player)
    B->>P: Release(player)
    B->>E: Flush(player)
    B->>I: Release(player)
    B->>D: Save + Release(player)
```

---

## 6. Visão de dependências

### 6.1 Grafo macro

```mermaid
flowchart TB
    subgraph CORE["EB Core - ServerScriptService.EBCore"]
        EV["EventService"]
        DT["DataService"]
        ID["IdentityService"]
        PM["PermissionService"]
        EC["EconomyService"]
        IF["InterfaceService"]
        NT["NotificationService"]
        AU["AuditService"]
        POL["Policy (server-only)"]
        BR["Integrations.AntiCheatBridge"]
    end
    subgraph AC["AntiCheat (existente)"]
        BUS["ACEventBus"]
        GRD["ACRemoteGuard / ACRuntime"]
        GRT["ACGrants"]
        AUD["ACEvidence / ACAuditLog (engine)"]
        RQ["ACReviewQueue"]
    end
    subgraph UI["UI (existente)"]
        TH["UITheme / UIComponents"]
        REG["UIRegistry (futuro, Equipe 6)"]
    end
    subgraph EXT["Externo / plataforma"]
        API["API de patentes (eb-bot)"]
        HD["HD Admin (caixa-preta)"]
        RBX["DataStore / Marketplace / TextChat / Players"]
    end

    DT --> EV
    ID --> DT
    ID --> EV
    PM --> ID
    PM --> EV
    PM --> POL
    EC --> DT
    EC --> ID
    EC --> PM
    EC --> EV
    IF --> PM
    IF --> EV
    NT --> IF
    NT --> DT
    NT --> EV
    AU --> EV
    AU --> DT
    AU --> PM

    BUS -. "eventos de segurança" .-> BR
    BR --> AU
    BR -. "trusted / allowances" .-> GRT
    BR -. "SecurityEvent de domínio" .-> BUS

    IF -. "UICommand / UIAction" .-> TH
    IF -. "screenId" .-> REG
    ID -. "HTTP" .-> API
    DT --> RBX
    HD -. "autoridade paralela (fora do core)" .-> PM
```

Leitura:

- Seta sólida = `require`/dependência declarada. Seta pontilhada = integração por contrato/instância, sem `require`.
- O **único** ponto do EB Core que toca o anti-cheat é `Integrations.AntiCheatBridge`.
- Nenhum módulo do anti-cheat importa o EB Core. A direção é sempre `EB Core -> AntiCheat` (ponte) ou `AntiCheat -> bus` (evento).
- O HD Admin é autoridade paralela; a ponte pontilhada é apenas documental (não há integração nesta fase).

### 6.2 Regras de importação (verificáveis por grep/CI)

| Origem | Pode importar | Proibido |
|---|---|---|
| `EventService` | `Packages.Signal` | qualquer outro serviço do EB Core |
| `DataService` | `EventService`, `Types` | `EconomyService`, `IdentityService`, `AntiCheat.*` |
| `IdentityService` | `DataService`, `EventService`, `RankApiClient`, `MarketplaceAdapter` | `PermissionService`, `EconomyService` |
| `PermissionService` | `IdentityService`, `EventService`, `Policy` | `EconomyService`, `InterfaceService` |
| `EconomyService` | `DataService`, `IdentityService`, `PermissionService`, `EventService` | `InterfaceService`, `NotificationService` |
| `InterfaceService` | `PermissionService`, `EventService` | `EconomyService`, `DataService`, `NotificationService` |
| `NotificationService` | `InterfaceService`, `DataService`, `EventService` | `EconomyService`, `PermissionService` |
| `AuditService` | `EventService`, `DataService`, `PermissionService`, `ACEvidence`, `ACAuditLog` | `EconomyService`, `IdentityService` |
| `Integrations.AntiCheatBridge` | `EventService`, `AuditService`, `ACGrants`, `ACEventBus` | qualquer serviço que pudesse criar ciclo |
| Fora da ponte | - | `require` de `AntiCheat.*` por qualquer serviço do EB Core |

---

## 7. Contratos por serviço

### 7.1 IdentityService

**Responsabilidade única:** manter o retrato autoritativo de quem é o jogador na sessão (patente, divisão, time, dispositivo, perks), buscando a API externa, com fallback garantido, e projetar os espelhos legados (`leaderstats`, `Team`, flags).

**Não faz:** decidir permissão, persistir carteira, montar personagem, dar ferramentas, gerenciar rank do HD Admin.

**Dependências:** `DataService`, `EventService`, `Integrations.RankApiClient`, `Integrations.MarketplaceAdapter`.

| API pública | Parâmetros | Retorno | Cede? | Erros |
|---|---|---|---|---|
| `Await(player, timeout?)` | `Player`, `number?` (padrão 30) | `Identity?` | ⏳ | `INVALID_ARG` |
| `Get(player)` | `Player` | `Identity?` | não | - |
| `IsReady(player)` | `Player` | `boolean` | não | - |
| `Refresh(player, reason?)` | `Player`, `string?` | `(boolean, string?)` | ⏳ | `API_TIMEOUT`, `API_INVALID`, `NOT_LOADED` |
| `SetDevice(player, code)` | `Player`, `"M"\|"P"\|"C"` | `(boolean, string?)` | não | `INVALID_DEVICE`, `NOT_LOADED` |
| `SetTeam(player, teamName, actor?)` | `Player`, `string`, `Player?` | `(boolean, string?)` | não | `UNKNOWN_TEAM`, `NOT_LOADED` |
| `GetPerk(player, perk)` | `Player`, `"vip"\|"doubleMoney"\|"radio"` | `boolean` | não | - |
| `MarkLoadingFinished(player)` | `Player` | `()` | não | - |
| `ForEachReady(callback)` | `(Player, Identity) -> ()` | `()` | não | - |
| `Release(player)` | `Player` | `()` | não | - |

```lua
export type Identity = {
    userId: number,
    name: string,
    displayName: string,
    loadedAt: number,
    source: "api" | "cache" | "fallback",
    patente: string,          -- "[C]", "[Sd]", "[1° Sgt]", ...
    division: string,         -- "[CIE]" | "N/A"
    subdivision: string,
    course: string,
    teamName: string,
    device: "M" | "P" | "C" | nil,
    groupRank: number,
    perks: { vip: boolean, doubleMoney: boolean, radio: boolean },
    degraded: boolean,        -- true quando a API falhou
}
```

**Eventos emitidos:** `Identity.Loaded`, `Identity.LoadFailed`, `Identity.TeamChanged`, `Identity.DeviceChanged`, `Identity.Ready`, `Identity.Released`.

**Regras de negócio:**

- Uma consulta à API por sessão; `Refresh` é explícito (admin/correção).
- Timeout duro de 10 s na API → `[C] Civil`, `degraded = true`, `Ready` mesmo assim.
- `leaderstats` e `Team` são espelhos: o valor autoritativo é o `Identity`; todo write passa por este serviço.
- `SetTeam` é uma API interna confiável: a autorização é do chamador (comando de admin via `PermissionService`); o `actor` existe só para auditoria.
- `leaderstats.Ready` (BoolValue) e o atributo `leaderstats.Ready` são mantidos até o `LoadingUI` migrar para `Player:GetAttribute("EB_Ready")`.

**Absorve do legado:**

| Legado | O que migra | Fase |
|---|---|---|
| `LS.onPlayerAdded` (fetch + leaderstats + Team + device) | toda a identidade | B |
| `LS.DaItem` (ferramentas por patente) | vai para `PatenteService` + `PermissionService` | C |
| `GamepassesService` (flags `VIP`, `2xMoney`, `Radio`) | perks do `Identity`; `MarketplaceAdapter` faz `UserOwnsGamePassAsync` | B |
| `Eventos.EnviarDevice` | `IdentityService:SetDevice` (mesmo remote) | B |
| `PatenteService` (leitura de `Team`/`leaderstats`) | passa a ler `IdentityService` | B |

**Plano de migração (sem quebrar):**

1. **A (sombra):** `IdentityService` roda em paralelo ao `LS`, sem escrever; compara patente/time/device e registra divergência no `AuditService` (memória).
2. **B (escritor único):** `IdentityService` passa a criar/atualizar `leaderstats`, `Team` e flags; o `LS` vira um shim que só conecta `EnviarDevice` ao novo serviço e não escreve mais. `LoadingUI` não muda.
3. **C (aposentar):** `DaItem` move para `PatenteService`; `LS` é desligado; `GamepassesService` vira só leitura de posse via adapter.

**Critérios de aceite:**

| ID | Critério | Tipo |
|---|---|---|
| ID-01 | API fora do ar: em ≤ 15 s o jogador tem `[C]`, `Ready = true` e `Identity.LoadFailed`; `LoadingUI` nunca fica presa em `CARREGANDO...` | integração |
| ID-02 | `player.Team` e `leaderstats` só são escritos por `IdentityService` (grep no `game-source` fora dele e de testes = 0) | estático |
| ID-03 | `leaderstats.Patente/Divisão/Subdivisão/Curso/Dispositivo` batem com o `Identity` em 100 amostras | integração |
| ID-04 | Rejoin e respawn não refazem a chamada HTTP (1 por sessão); `Refresh` refaz | unitário |
| ID-05 | Falha de HTTP não vaza senha/URL no log (teste de redação) | unitário |
| ID-06 | `SetTeam` com time inexistente retorna `UNKNOWN_TEAM` e não altera nada | unitário |
| ID-07 | Nenhum jogador fica sem `Ready` após 30 s, com 60 joins simultâneos | integração |

---

### 7.2 PermissionService

**Responsabilidade única:** responder "este jogador pode fazer X?" a partir de uma política server-only, com grants temporários e snapshot read-only para o cliente. É a **única** fonte de autorização.

**Não faz:** validar argumentos de remote (ACRemoteGuard), julgar eventos de segurança (AC), gerenciar ranks do HD Admin, dar itens.

**Dependências:** `IdentityService`, `EventService`, `Policy`.

| API pública | Parâmetros | Retorno | Cede? | Erros |
|---|---|---|---|---|
| `DefinePermission(name, description?)` | `string`, `string?` | `()` (boot) | não | erro se após `Start` |
| `DefineRole(name, spec)` | `string`, `{ inherits?: {string}, permissions?: {string} }` | `()` (boot) | não | `UNKNOWN_PERMISSION` |
| `Has(player, permission)` | `Player`, `string` | `boolean` | não | - |
| `Check(player, permission)` | `Player`, `string` | `(boolean, string?, table?)` | não | `UNKNOWN_PERMISSION`, `NOT_LOADED` |
| `Require(player, permission)` | `Player`, `string` | `boolean` (nunca lança; emite negação) | não | - |
| `GetLevel(player)` | `Player` | `number` (1 = civil ... 20 = Cmdt, mesma escala do `SegurarService`; 0 = sem identidade) | não | - |
| `Outranks(actor, target)` | `Player`, `Player` | `boolean` | não | - |
| `GetRole(player)` | `Player` | `string?` | não | - |
| `GetSnapshot(player)` | `Player` | `Snapshot` | não | - |
| `Grant(player, permission, duration?, source, actor?)` | ... | `(boolean, string?)` | não | `UNKNOWN_PERMISSION`, `DENIED`, `GRANT_FAILED` |
| `Revoke(player, permission, source, actor?)` | ... | `(boolean, string?)` | não | `UNKNOWN_PERMISSION`, `DENIED` |
| `IsAdmin(player)` / `IsReviewer(player)` | `Player` | `boolean` | não | - |
| `OnChanged(player, handler)` | `Player`, `(Snapshot) -> ()` | `Connection?` | não | - |
| `Release(player)` | `Player` | `()` | não | - |

```lua
export type Snapshot = {
    version: number,
    role: string?,
    level: number,
    permissions: { [string]: boolean }, -- congelado
    grants: { { permission: string, expiresAt: number?, source: string } },
}
```

**Catálogo inicial de permissões** (Policy):

| Permissão | Quem tem (role) | Consumidor legado |
|---|---|---|
| `admin.commands` | `staff`, `owner` | `AdminService`, `AdminBarClient` |
| `admin.ban` | `staff`, `owner` | `AdminService` (`ban`) - ver nota PR-14 |
| `audit.read` / `audit.decide` | `reviewer` (+ `staff` para leitura) | futura UI de revisão |
| `economy.grant` / `economy.debit` | `staff`, `owner` | comandos/admin - ver nota PR-14 |
| `economy.transfer` | todos (PIX é do jogador) | `PixClientSystem` |
| `world.prisonar` | `prisonOfficer` (patente da lista positiva, Asp+) | `PrisaoServer` |
| `world.segurar` | `graduado+` | `SegurarService` |
| `world.recrutar` | `Cabo+` (nível 4) | `LS.DaItem` (tool) - contrato corrigido, ver nota PR-14 |
| `world.torres` | `Asp+` (nível 9) | `TorreServer.forbiddenRanks` - contrato corrigido, ver nota PR-14 |
| `world.heist` | `civil+` | `HeistJoalheriaV2` |
| `tools.prancheta` / `tools.recrutamento` | `cabo+` | `LS.DaItem` |
| `tools.segurar` | `graduado+` | `LS.DaItem` |
| `ui.admin_bar` | `admin.commands` | `AdminBarClient` |
| `data.erase` | `owner` | RTBF |

> [!note] PR-14 - matriz revisada (2026-12-17)
> - `admin.ban`/`economy.grant` para `staff`: **aceite formal**. Os 3 UserIds canônicos são a autoridade administrativa desta fase (Q2) e `owner` está vazio; restringir quebraria o `AdminService` atual. Reavaliar quando houver owner/grants.
> - `world.recrutar` = nível 4 (Cabo+): o `LS.DaItem` entrega a ferramenta a Cabo+ e o `RecrutamentoChatService` não checa patente. A matriz anterior dizia `staff` e estava errada.
> - `world.torres` = nível 9 (Asp+): `TorreServer.forbiddenRanks` bloqueia `[C]`..`[ST]`; só Asp+ opera. A matriz anterior dizia `graduado+` e estava errada.

**Catálogo `ops.*` (Centro de Operações, Equipe 8 - [[09 - Centro de Operacoes]] §6):**

| Permissão | Nível mínimo | Observação |
|---|---|---|
| `ops.access`, `ops.board` | 2 (Praça) | abrir o Centro / ler comunicados e agenda |
| `ops.map`, `ops.roster`, `ops.trainings` | 5 (Graduado) | mapa, efetivo nominal, treinamentos |
| `ops.divisions`, `ops.stats`, `ops.trainings.manage` | 9 (Oficial) | situação das divisões, estatísticas, abrir/encerrar treino |
| `ops.map.restricted`, `ops.roster.detail`, `ops.stats.full`, `ops.agenda.manage`, `ops.broadcast` | 16 (Comando) | detalhe restrito, detalhe do efetivo, economia, agenda, publicar |
| `ops.admin` | `staff`/`owner` | painel administrativo (não é dado a comando por patente) |

Sobreposições de divisão (`Policy.DivisionPermissions`) **somam** permissões sem trocar o papel: `[CIE]` → `ops.map.restricted`; `[PE]` → `ops.roster.detail`; `[BAC]` e `[FE]` → `ops.trainings.manage`. Civil (nível 1) não recebe nenhuma permissão `ops.*`.

**Resolução de role (precedência):** `owner` (allowlist explícita) > `staff` (allowlist explícita) > `reviewer` (grant) > `prisonOfficer`/`graduado`/`oficial`/`comando` (patente) > `civil`. O rank de grupo Roblox entra como fator da política, com o grupo real configurado em `Policy` (nunca `GetRankInGroup(0)`). Sobreposições de divisão são somadas às permissões, nunca trocam o papel.

**HD Admin:** não é importado. Fica documentado como autoridade paralela; se um dia for integrado, será um adapter em `Policy` que lê uma API pública confirmada, nunca uma segunda fonte de verdade.

**Eventos emitidos:** `Permission.Changed`, `Permission.Granted`, `Permission.Revoked`, `Permission.Denied`.

**Absorve do legado:**

| Legado | O que migra |
|---|---|
| `AdminService.ADMIN_IDS` + `isAdmin` | Policy (lista única) |
| `AdminBarClient.ADMIN_IDS` + `isAdmin` | snapshot do servidor (lista local deletada) |
| `AdminService` `GetRankInGroup(0)` | removido; rank de grupo real via Policy |
| `SegurarService.PATENTE_ORDEM` | `GetLevel`/`Outranks` |
| `PrisaoServer` lista positiva de patentes | `world.prisonar` |
| `TorreServer`, `RecrutamentoChatService`, `HeistJoalheriaV2` | permissões de domínio |
| `LS.DaItem` | `tools.*` |
| `ACGrants.setTrusted` (admin) | ponte `Permission.Changed` -> `ACGrants` |

**Plano de migração:**

1. **A:** `PermissionService` calcula em paralelo e compara com as decisões dos legados; divergências viram relatório.
2. **B:** `AdminService` usa `Require("admin.commands")`; `AdminBarClient` usa o snapshot; `SegurarService`/`Prisao`/`Torre`/`Recrutamento` trocam suas tabelas por `Has`.
3. **C:** listas e tabelas locais removidas; grep gate.

**Critérios de aceite:**

| ID | Critério | Tipo |
|---|---|---|
| PERM-01 | Nenhum `ADMIN_IDS` ou `GetRankInGroup(0)` fora de `EBCore.Policy` | estático |
| PERM-02 | Civil que dispara `AdminEvent` é negado, gera `Permission.Denied` e não produz efeito | integração |
| PERM-03 | Snapshot do cliente não contém a tabela de política, IDs de admin de outros jogadores nem segredos | unitário |
| PERM-04 | Grant com `duration = 1` expira e `Has` volta a `false` | unitário |
| PERM-05 | `Outranks` reproduz exatamente `PATENTE_ORDEM` do `SegurarService` na matriz de 25 pares | unitário |
| PERM-06 | Revogação tem efeito no próximo `Has` (sem cache > 1 s) | unitário |
| PERM-07 | `Has` é O(1): 100 mil chamadas < 50 ms | performance |

---

### 7.3 DataService

**Responsabilidade única:** ser o único dono da persistência por jogador (perfil com namespaces versionados, session lock, autosave, flush no shutdown) e de stores globais de dono único, com retry/backoff e sem perda silenciosa.

**Não faz:** decidir regra de negócio, manter fila de casos, escrever evidência do anti-cheat, gerenciar MemoryStore de servidor privado, banir.

**Dependências:** `EventService`.

| API pública | Parâmetros | Retorno | Cede? | Erros |
|---|---|---|---|---|
| `RegisterNamespace(name, spec)` | `string`, `NamespaceSpec` | `()` (boot) | não | `INVALID_ARG`, `ALREADY_STARTED` |
| `AwaitProfile(player, timeout?)` | `Player`, `number?` | `Profile?` | ⏳ | `INVALID_ARG`, `TIMEOUT` |
| `GetProfile(player)` | `Player` | `Profile?` | não | - |
| `IsLoaded(player)` | `Player` | `boolean` | não | - |
| `Get(player, namespace)` | `Player`, `string` | `table?` (cópia congelada) | não | `UNKNOWN_NAMESPACE` |
| `Update(player, namespace, transform, options?)` | `Player`, `string`, `(old) -> new`, `{ flush?: boolean }?` | `(boolean, any?)` | ⏳ | `NOT_LOADED`, `UNKNOWN_NAMESPACE`, `SAVE_FAILED`, `SESSION_REPLACED` |
| `Set(player, namespace, value)` | ... | `(boolean, string?)` | ⏳ | idem |
| `Save(player, timeout?)` | `Player`, `number?` | `(boolean, string?)` | ⏳ | `NOT_LOADED`, `SAVE_FAILED` |
| `Flush(player, timeout?)` / `FlushAll(timeout?)` | ... | `(boolean, string?)` / `(number, number)` | ⏳ | `TIMEOUT` |
| `OpenGlobalStore(name, owner, options?)` | `string`, `string`, `{ retries?: number }?` | `Store?` | não | `INVALID_ARG` |
| `GetSession(player)` | `Player` | `{ sessionId, startedAt, key }?` | não | - |
| `Release(player)` | `Player` | `(boolean, string?)` (`true, "PENDING"` quando a fila drena) | ⏳ | - |
| `RefreshLock(player)` | `Player` | `boolean` | ⏳ | `INVALID_ARG` |
| `ReleaseAll()` | - | `(number, number)` (liberados, falhos) | ⏳ | - |

```lua
export type Profile = {
    schemaVersion: number,
    userId: number,
    sessionId: string,
    loadedAt: number,
    namespaces: { [string]: any }, -- wallet, codes, autoEquip, prison, notifications, identity
}

export type NamespaceSpec = {
    version: number,
    default: any,
    migrate: ((old: any, fromVersion: number) -> any)?,
    validate: ((value: any) -> (boolean, string?))?,
}
```

**Layout de chaves:**

| Chave | Valor | Escritor |
|---|---|---|
| `profile_v2/{userId}` | `Profile` (namespaces + `__meta = { version, sessionLock }`) | `DataService` (único) |
| `{storeGlobal}/{chave}` | definido pelo dono (ex.: auditoria) | dono declarado em `OpenGlobalStore` |
| stores antigos | `PlayerData`, `CodigosUsados_v1`, `AutoEquip_v2`, `PrisaoEB_v1` | somente leitura durante a migração |

**Session lock (lease de 45 s com heartbeat, finalizador único):**

- O lock é um **lease** gravado no próprio perfil em `__meta.sessionLock = { sessionId, jobId, time }`.
- **TTL = 45 s**, renovado a cada **15 s** (`LOCK_REFRESH`) pelo heartbeat enquanto a sessão vive; qualquer save também renova. Servidor vivo nunca expira; servidor morto sem `Release` perde o lock em 45 s.
- O tempo do lock é **tempo de parede** (`os.time`), nunca `os.clock`: é comparável entre servidores. `LOCK_SKEW = 60 s` tolera relógio levemente adiantado; timestamp absurdo (abaixo de um epoch plausível - formato antigo de `os.clock`) é tratado como **expirado**, nunca prende o jogador.
- **Rejoin no mesmo servidor:** a sessão antiga é finalizada (save final + libera lock) antes de a nova reivindicar o perfil.
- **Rejoin em outro servidor:** com lock ativo, o join retorna `LOCKED` e o jogador tenta de novo; a sessão que perdeu o lock recebe `SESSION_REPLACED` e não grava mais.
- **Takeover de lock órfão:** lock com idade ≥ 45 s (dono morto) é assumido pelo próximo claim; as tentativas de load cobrem TTL + folga, então o rejoin entra sozinho.
- **Finalizador único:** `Release` é single-flight por sessão. Se há save em voo - ou outra thread já está finalizando (ex.: `PlayerRemoving` e `BindToClose` ao mesmo tempo) - a liberação fica marcada e é drenada uma única vez; nunca há dois saves finais.
- `RefreshLock(player)` renova o lease sem gravar dados; `ReleaseAll()` finaliza todas as sessões no shutdown e conta `PENDING` como sucesso.
- Driver de integração (`Bootstrap`) **deve** chamar `RefreshLock` no intervalo de 15 s e `Release`/`ReleaseAll` no `PlayerRemoving` e no `BindToClose`.

**Erros:** `INVALID_ARG`, `NOT_LOADED`, `ALREADY_LOADED`, `LOCKED`, `STORE_UNAVAILABLE`, `THROTTLED`, `SAVE_FAILED`, `SCHEMA_UNSUPPORTED`, `TIMEOUT`, `UNKNOWN_NAMESPACE`, `SESSION_REPLACED`.

**Eventos emitidos:** `Data.Loading`, `Data.Loaded`, `Data.LoadFailed`, `Data.Saved`, `Data.SaveFailed`, `Data.Conflict`, `Data.Released`.

**Absorve do legado:**

| Legado | Namespace novo | Observação |
|---|---|---|
| `Economia` (`PlayerData`, lock, autosave, BindToClose) | `wallet` | o lease (TTL 45 s, refresh 15 s) e o finalizador único são herdados do `Economia`, não reescritos |
| `CodigosService` (`CodigosUsados_v1` + escrita em `PlayerData`) | `codes` | elimina o segundo escritor de `PlayerData` |
| `ArmarioService` (`AutoEquip_v2`) | `autoEquip` | importação única |
| `PrisaoServer` (`PrisaoEB_v1`) | `prison` | importação única |
| flags `VIP`/`2xMoney`/`Radio` | não persistem | recalculadas por `IdentityService`/`MarketplaceAdapter` |

**Plano de migração:**

1. **A - sombra:** `DataService` lê os stores antigos e compara com o que o `Economia` carregou; nenhuma escrita.
2. **B - escritor único:** `DataService` grava `profile_v2/{uid}`; o `Economia` é desligado como escritor; a carteira é espelhada no `PlayerData` antigo (`{Dinheiro}`) apenas para rollback; `Economia.Dinheiro` passa a ser espelho alimentado pelo `EconomyService`.
3. **B2 - importação:** `codes`, `autoEquip` e `prison` são importados uma vez por jogador (marcador `__imported`), com validação e relatório.
4. **C - corte:** para de espelhar o `PlayerData` antigo; após retenção, stores antigos são removidos; `Economia` e `MoneyService` são deletados.

**Critérios de aceite:**

| ID | Critério | Tipo |
|---|---|---|
| DATA-01 | Nenhum `GetDataStore`/`GetAsync`/`SetAsync` fora de `DataService` (grep) | estático |
| DATA-02 | Dois servidores com a mesma conta: o segundo recebe `LOCKED` com mensagem clara; nenhum dado perdido | integração |
| DATA-03 | Queda de DataStore no save: retry/backoff, depois `Data.SaveFailed` + buffer; nenhum descarte silencioso | unitário |
| DATA-04 | Migração de um fixture v0 (`{Dinheiro}`) para v1 produz `wallet.amount` correto e é idempotente | unitário |
| DATA-05 | Saldo antes e depois de 60 join/leave = igual (mesma verificação dos playtests de revisão) | integração |
| DATA-06 | `BindToClose` conclui os saves em ≤ 25 s ou reporta jogadores pendentes | integração |
| DATA-07 | Falha de leitura nunca vira perfil vazio gravado por cima | unitário |
| DATA-08 | Fila por jogador: no máximo 1 save em voo, profundidade máxima 5; excedente retorna `THROTTLED` | unitário |
| DATA-09 | Lock órfão (idade > 45 s) é assumido no próximo join; lock renovado por servidor vivo continua barrando | unitário |
| DATA-10 | Heartbeat: sem save por 10 min, o lock continua ativo (`RefreshLock` a cada 15 s) | unitário |
| DATA-11 | `Release` concorrente (`PlayerRemoving` + `BindToClose`) executa um único save final | unitário |
| DATA-12 | `ReleaseAll` finaliza todas as sessões e `PENDING` conta como sucesso | unitário |
| DATA-13 | Lock legado com `time` de `os.clock` (abaixo do epoch plausível) é tratado como expirado | unitário |

---

### 7.4 EconomyService

**Responsabilidade única:** ser a única autoridade sobre o saldo: toda mutação tem fonte, recibo, idempotência, limite e trilha; o saldo é derivado do ledger, não de escritas soltas.

**Não faz:** processar recibo de Developer Product (Equipe 4), desenhar loja, decidir preço, persistir diretamente (usa `DataService`), julgar exploit (publica eventos para o anti-cheat).

**Dependências:** `DataService`, `IdentityService`, `PermissionService`, `EventService`.

| API pública | Parâmetros | Retorno | Cede? | Erros |
|---|---|---|---|---|
| `AwaitWallet(player, timeout?)` | `Player`, `number?` | `Wallet?` | ⏳ | `INVALID_ARG` |
| `GetBalance(player)` | `Player` | `number?` | não | - |
| `Credit(player, amount, source, options?)` | `Player`, `number`, `Source`, `{ opId?: string, multipliable?: boolean }?` | `(boolean, string?, Receipt?)` | não | `INVALID_ARG`, `NOT_LOADED`, `CAP_EXCEEDED`, `DUPLICATE_OP`, `UNKNOWN_SOURCE` |
| `Debit(player, amount, source, options?)` | idem | `(boolean, string?, Receipt?)` | não | + `INSUFFICIENT_FUNDS` |
| `Transfer(from, to, amount, source, options?)` | `Player`, `Player`, `number`, `Source`, ... | `(boolean, string?, Receipt?)` | não | `INVALID_TARGET`, `INSUFFICIENT_FUNDS`, `RATE_LIMITED` |
| `Purchase(player, itemId, price, source, options?)` | ... | `(boolean, string?, Receipt?)` | não | `INSUFFICIENT_FUNDS`, `DUPLICATE_OP` |
| `Grant(player, amount, source, actor)` | `Player`, `number`, `Source`, `Player` | `(boolean, string?, Receipt?)` | não | `DENIED` (sem `economy.grant`) |
| `GetHistory(player, limit?)` | `Player`, `number?` | `{ Entry }` | não | - |
| `OnChanged(player, handler)` | `Player`, `(number, Receipt) -> ()` | `Connection?` | não | - |

```lua
export type Source = "Shop" | "Code" | "Heist" | "Pix" | "Admin" | "Reward" | "Refund" | "Migration"

export type Receipt = {
    opId: string,
    source: Source,
    amount: number,       -- positivo = crédito, negativo = débito
    balanceBefore: number,
    balanceAfter: number,
    at: number,
    actor: number?,       -- UserId do operador, quando privilegiado
}
```

**Invariantes:**

- `amount` inteiro, finito, `> 0`; o sinal é decidido pela operação.
- Saldo nunca negativo e nunca acima de `2^31-1` (limite do `IntValue`).
- `opId` idempotente: repetir a mesma operação devolve o recibo original, sem aplicar de novo.
- `2xMoney` só multiplica fontes marcadas `multipliable`, e a lista inicial é **vazia**: hoje o multiplicador só existia dentro de `MoneyService:AddMoney`, que não tem chamador (Q7). Nenhuma fonte é inventada; o dono define a lista.
- Toda mutação atualiza o ledger, o espelho `Player.Economia.Dinheiro` e o namespace `wallet` (via `DataService`).
- Escrita externa no espelho (`Dinheiro.Value` mudando sem recibo correspondente) é detectada por invariante, revertida para o saldo do ledger e publicada como `Economy.IllegalWrite`.

**Eventos emitidos:** `Economy.Changed`, `Economy.Rejected`, `Economy.IllegalWrite`.

**Absorve do legado:**

| Legado | O que migra |
|---|---|
| `MoneyService:AddMoney/RemoveMoney/Pix` | viram shims que delegam ao `EconomyService` (mesma assinatura) |
| `MoneyService.Client:SendPix` | mantém a assinatura e as mensagens; usa `Transfer` |
| `CodigosModule` (`din.Value = din.Value + amount`) | `EconomyService.Credit(..., "Code")`; módulo vai para server-only (ou é removido) |
| `HeistJoalheriaV2` (`money.Value = ...`) | `Debit`/`Credit` com fonte `Heist` |
| `KaliShopService` (`din.Value = din.Value - price`) | `Purchase` |
| `Economia` (`dinheiro.Value = dados.Dinheiro`) | espelho lido de `DataService` |
| `AdminService` (futuro comando de dinheiro) | `Grant` auditado |

**Plano de migração:**

1. **A:** `EconomyService` observa o espelho e reconstrói o ledger a partir do saldo e das fontes conhecidas; sem bloquear nada.
2. **B:** `MoneyService` vira shim; `Codigos`, `Heist` e `Kali` passam a chamar `EconomyService`; `Economia.Dinheiro` continua existindo como espelho (para as GUIs).
3. **C:** nenhuma escrita direta em `Dinheiro` fora do `EconomyService`; `MoneyService` é removido junto com o Knit.

**Critérios de aceite:**

| ID | Critério | Tipo |
|---|---|---|
| ECO-01 | Nenhum `.Dinheiro.Value =` fora do `EconomyService` (grep; espelho interno é exceção documentada) | estático |
| ECO-02 | Invariante de ledger: `soma(créditos) - soma(débitos) == saldo` em teste de propriedade | unitário |
| ECO-03 | Mesmo `opId` aplicado 2× não dobra o saldo | unitário |
| ECO-04 | Débito acima do saldo retorna `INSUFFICIENT_FUNDS` e não muda nada | unitário |
| ECO-05 | Saldo no teto Int32: crédito excedente é rejeitado (`CAP_EXCEEDED`), sem wrap | unitário |
| ECO-06 | Escrita externa no espelho é revertida e gera `Economy.IllegalWrite` | integração |
| ECO-07 | PIX mantém cooldown de 30 s e taxa de 10–30% | integração |
| ECO-08 | `2xMoney` multiplica apenas fontes `multipliable`; lista inicial vazia (nenhuma fonte dobra até o dono definir) | unitário |

---

### 7.5 InterfaceService

**Responsabilidade única:** ser a autoridade do servidor sobre o que o cliente pode abrir, com catálogo de telas, permissão, schema de payload, rate e roteamento de ações do cliente.

**Não faz:** construir GUI, definir tema/tokens, gerenciar `DisplayOrder`, ser registry visual. Não substitui `UITheme`/`UIComponents`/`UIController`.

**Dependências:** `PermissionService`, `EventService`.

| API pública (servidor) | Parâmetros | Retorno | Cede? | Erros |
|---|---|---|---|---|
| `RegisterScreen(spec)` | `ScreenSpec` | `()` (boot) | não | `INVALID_ARG`, `DUPLICATE_SCREEN` |
| `Open(player, screenId, payload?)` | `Player`, `string`, `any?` | `(boolean, string?)` | não | `UNKNOWN_SCREEN`, `DENIED`, `INVALID_PAYLOAD`, `RATE_LIMITED` |
| `Update(player, screenId, patch)` | ... | `(boolean, string?)` | não | `NOT_OPEN`, `INVALID_PAYLOAD` |
| `Close(player, screenId)` | ... | `boolean` | não | - |
| `CloseAll(player)` | `Player` | `()` | não | - |
| `IsOpen(player, screenId)` | ... | `boolean` | não | - |
| `GetOpen(player)` | `Player` | `{ string }` | não | - |
| `OnAction(screenId, action, handler)` | `string`, `string`, `(Player, any) -> (boolean, string?)` | `()` | não | `DUPLICATE_ACTION` |
| `SetHudState(player, hudId, state)` | `Player`, `string`, `any` | `(boolean, string?)` | não | `UNKNOWN_HUD` |
| `Release(player)` | `Player` | `()` | não | - |

```lua
export type ScreenSpec = {
    id: string,
    permission: string?,     -- nil = liberado a todos os jogadores carregados
    payloadSchema: ((payload: any) -> (boolean, string?))?,
    maxPayloadBytes: number?, -- padrão 1024
    rate: { burst: number, perSecond: number }?,
    singleton: boolean?,     -- padrão true
    closeOnDeath: boolean?,  -- padrão true
    closeOnTeamChange: boolean?,
}
```

**Cliente (`ReplicatedStorage.EBCore.InterfaceClient`):**

| API | Parâmetros | Retorno |
|---|---|---|
| `Register(screenId, controller)` | `string`, `{ show?, hide?, update?, onAction? }` | `()` |
| `SendAction(screenId, action, payload?)` | ... | `()` |
| `GetPermissions()` | - | `Snapshot?` (cache do `PermissionSnapshot`) |
| `OnPermissionsChanged(handler)` | `(Snapshot) -> ()` | `Connection?` |

**Transporte:** `UICommand` (servidor→cliente: `open|update|close|hud`), `UIAction` (cliente→servidor: `screenId, action, payload`), `PermissionSnapshot` (RemoteFunction). Todos criados em runtime e conectados via `ACRuntime` (chaves `eb.ui.command`, `eb.ui.action`, `eb.permission.snapshot`) com schema no `ACRemoteRegistry`.

**Regras:**

- O cliente **nunca** abre tela por conta própria: não existe remote que diga "abra". Ele só reage a `UICommand`.
- A ação do cliente é uma **intenção**; o handler do servidor revalida permissão, estado e payload.
- Payload só aceita primitivos (string limitada, número finito, boolean); tabelas com profundidade ≤ 2 e ≤ 16 chaves.
- Telas do menu principal/loading ficam **fora** do `InterfaceService` (rodam antes de o jogador estar pronto).

**Absorve do legado:** `Eventos.AbreUIs` (órfão, deletado), `PrisaoRemotes.AbrirGUI`, `Heist_HUD`, `Heist_Notification` (esta via `NotificationService`), aberturas ad hoc por `:FireClient` nas GUIs.

**Plano de migração:** A) catálogo registrado sem uso; B) cada GUI migra uma por vez para `InterfaceClient`, mantendo o remote antigo como fallback; C) remotes antigos deletados; gate: nenhuma GUI nova abre por remote próprio.

**Critérios de aceite:**

| ID | Critério | Tipo |
|---|---|---|
| UI-01 | Não existe remote cliente→servidor cujo efeito seja abrir GUI (só `Open` do servidor) | estático |
| UI-02 | Tela com `permission = "audit.read"` não abre para Civil | integração |
| UI-03 | Payload inválido é rejeitado, o handler não roda e o cliente recebe erro | unitário |
| UI-04 | 100 ações/s de um jogador: excedente é descartado e registrado, sem erro no servidor | integração |
| UI-05 | `CloseAll` no `PlayerRemoving` não deixa tela órfã no `PlayerGui` | integração |
| UI-06 | 100% das telas em uso estão registradas; `screenId` desconhecido é rejeitado | integração |
| UI-07 | Nenhum `ScreenGui` é criado pelo `InterfaceService` (ele só envia comandos) | estático |

---

### 7.6 NotificationService

**Responsabilidade única:** entregar notificações autorais do servidor (toast + inbox persistente), com severidade, dedupe, limite e templates; nunca texto arbitrário do jogador.

**Não faz:** chat, kill feed, moderação de texto, UI (pede ao `InterfaceService`).

**Dependências:** `InterfaceService`, `DataService`, `EventService`.

| API pública | Parâmetros | Retorno | Cede? | Erros |
|---|---|---|---|---|
| `RegisterTemplate(key, template)` | `string`, `{ title, body, severity? }` | `()` (boot) | não | `INVALID_ARG` |
| `Notify(player, spec)` | `Player`, `NotifySpec` | `(boolean, string?)` | não | `INVALID_ARG`, `UNKNOWN_TEMPLATE`, `RATE_LIMITED`, `NOT_LOADED` |
| `NotifyAll(spec)` | `NotifySpec` | `number` (entregues) | não | - |
| `GetInbox(player)` | `Player` | `{ Entry }` | não | - |
| `MarkRead(player, id)` | `Player`, `string` | `boolean` | não | - |
| `Dismiss(player, id)` | `Player`, `string` | `boolean` | não | - |

```lua
export type NotifySpec = {
    template: string?,      -- OU title/body
    title: string?,
    body: string?,
    severity: "info" | "success" | "warning" | "danger"?,
    channel: "toast" | "inbox" | "both"?, -- padrão "toast"
    duration: number?,      -- segundos; nil = padrão do cliente
    tag: string?,           -- dedupe: mesma tag em 5 s substitui
    data: { [string]: string | number | boolean }?,
}
```

**Regras:**

- Texto vem de template do servidor ou chamada do servidor; **não existe remote** que aceite texto do jogador para notificação.
- Dedupe por `tag`: mesma tag em 5 s substitui a anterior em vez de empilhar.
- Limite: 20 notificações/min por jogador; excedente vira 1 resumo a cada 30 s (mesma filosofia do anti-cheat).
- Inbox persistido no namespace `notifications` (cap 50, mais antigo descartado), sobrevive a rejoin.
- Se `InterfaceService` estiver `degraded`, a notificação fica no inbox e é entregue no próximo join.

**Eventos emitidos:** `Notification.Delivered`, `Notification.Failed`, `Notification.Read`.

**Absorve do legado:** `Heist_Notification` (vira template `Heist.Notification`), mensagens `:FireClient` ad hoc. **Não** absorve `KillFeedEvent` (feed social de alta frequência) nem `TextChatService`.

**Critérios de aceite:**

| ID | Critério | Tipo |
|---|---|---|
| NOT-01 | 100 notificações/s: entregas ≤ 20/min e resumo correto; sem flood de remote | integração |
| NOT-02 | Mesma tag em 5 s = 1 entrada atualizada, não N | unitário |
| NOT-03 | Inbox persiste entre sessões e é cortado em 50 | integração |
| NOT-04 | Nenhum caminho aceita texto do cliente como título/corpo | estático |
| NOT-05 | Falha de entrega não gera erro para o chamador; `Notification.Failed` é emitido | unitário |

---

### 7.7 AuditService

**Responsabilidade única:** trilha append-only estruturada de ações privilegiadas e de domínio (quem, o quê, em quem, quando, resultado), com redação, retenção e consulta controlada; é a **única instância** de `ACAuditLog` do jogo.

**Não faz:** fila de casos do anti-cheat, evidência de exploit (é do `ACEvidence`/`ACReviewQueue`), métricas, webhook, punição.

**Dependências:** `EventService`, `DataService`, `PermissionService`, `ACEvidence` (codec), `ACAuditLog` (engine).

| API pública | Parâmetros | Retorno | Cede? | Erros |
|---|---|---|---|---|
| `Record(spec)` | `AuditSpec` | `string?` (id) | não | `INVALID_ARG`, `BUFFER_FULL` |
| `RecordAdmin(actor, command, target, outcome, detail?)` | ... | `string?` | não | idem |
| `RecordEconomy(actor, op, amount, source, receipt)` | ... | `string?` | não | idem |
| `RecordPermission(actor, target, permission, action)` | ... | `string?` | não | idem |
| `RecordData(player, op, outcome, detail?)` | ... | `string?` | não | idem |
| `Query(filter, limit?)` | `{ category?, type?, actorUid?, targetUid?, from?, to? }`, `number?` | `(boolean, any)` | ⏳ | `DENIED`, `STORE_UNAVAILABLE` |
| `Flush(timeout?)` | `number?` | `(number, string?)` | ⏳ | `TIMEOUT` |
| `PurgeExpired(now?)` | `number?` | `number` | ⏳ | - |
| `EraseUser(userId)` | `number` | `(boolean, string?)` | ⏳ | `DENIED`, `STORE_UNAVAILABLE` |

```lua
export type AuditSpec = {
    category: "Admin" | "Economy" | "Permission" | "Data" | "Interface" | "Security",
    type: string,            -- "command.executed", "grant.applied", "save.failed", ...
    actor: { kind: "player" | "system" | "admin", uid: number? },
    target: { kind: "player" | "instance" | "none", uid: number?, ref: string? },
    action: string,
    outcome: "allowed" | "denied" | "success" | "failed" | "reverted",
    detail: { [string]: string | number | boolean }?, -- allowlist, sanitizado
    severity: "info" | "low" | "medium" | "high" | "critical"?,
}
```

**Persistência:** `ACEvidence` como codec + `ACAuditLog` como engine, store global aberto por `DataService.OpenGlobalStore("EBAudit_v1", "AuditService")`. Retenção inicial: 30 dias para eventos, 180 dias para casos administrativos (alinha com [[Logs e Auditoria]]).

**Fluxo:** os serviços emitem eventos de domínio; `AuditService` assina e grava. `AntiCheatBridge` assina o `ACEventBus` e encaminha eventos `N2+` para o mesmo log (categoria `Security`), sem que o anti-cheat dependa do EB Core.

**Eventos emitidos:** `Audit.Recorded`, `Audit.FlushFailed`.

**Absorve do legado:** `print`/`warn` do `AdminService` (comandos autorizados e negados), trilha do anti-cheat (via ponte), operações econômicas privilegiadas e mudanças de permissão.

**Critérios de aceite:**

| ID | Critério | Tipo |
|---|---|---|
| AUD-01 | Todo comando de admin (autorizado ou negado) gera exatamente 1 registro com ator, alvo, comando e resultado | integração |
| AUD-02 | `Record` não cede thread e leva < 1 ms em 10 mil chamadas | performance |
| AUD-03 | Nenhum registro contém webhook, senha, chat ou argumento bruto (fuzz de entrada suja) | unitário |
| AUD-04 | Buffer cheio: contador de descartados exposto; nunca erro no jogo | unitário |
| AUD-05 | `Query` sem `audit.read` é negado e a própria consulta é registrada | integração |
| AUD-06 | `Flush` no `BindToClose` grava o pendente ou reporta `TIMEOUT` | integração |
| AUD-07 | `EraseUser` redige o índice do jogador preservando o veredito agregado | unitário |

---

### 7.8 EventService

**Responsabilidade única:** catálogo tipado de eventos de domínio do servidor, com dispatch isolado por erro e sem transporte para cliente. **Não é** um segundo `ACEventBus`.

**Não faz:** eventos de segurança (`SecurityEvent`), comunicação cliente-servidor (é do `InterfaceService`/remotes), persistência.

**Dependências:** nenhuma (usa `ReplicatedStorage.Packages.Signal`).

| API pública | Parâmetros | Retorno | Cede? | Erros |
|---|---|---|---|---|
| `Define(name, spec)` | `string`, `{ payload?: (any) -> (boolean, string?), description: string, owner: string }` | `()` (boot) | não | `DUPLICATE`, `ALREADY_STARTED` |
| `Emit(name, payload)` | `string`, `any` | `boolean` | não | - (retorna `false` para evento desconhecido/payload inválido) |
| `On(name, handler)` | `string`, `(any) -> ()` | `Connection?` | não | - |
| `Once(name, handler)` | ... | `Connection?` | não | - |
| `Wait(name, timeout?)` | `string`, `number?` | `any?` | ⏳ | - |
| `GetCatalog()` | - | `{ string }` | não | - |
| `SetErrorHandler(handler)` | `(message: string) -> ()` | `()` | não | - |

**Regras:**

- Handler roda em thread isolada; erro é reportado e os demais handlers continuam.
- Handler que tenta yield é descartado com aviso (mesmo contrato do `ACEventBus`).
- `Define` depois de `Start` é erro de programação.
- Nome no formato `Dominio.Acao`; catálogo documentado em `EBCore.Config.Events`.

**Absorve do legado:**

| Legado | Evento novo | Fase |
|---|---|---|
| `Eventos.TriggerAutoEquip` (BindableEvent de runtime) | `Character.AutoEquipRequested` | B |
| Fan-out de `LoadingFinished` para `PatenteService` + `GamepassesService` + `MainMenuService` | `Player.LoadingFinished` (emitido 1× pelo `IdentityService`) | B |
| `Eventos.Ok` (sinal de cliente) | fica como sinal do anti-cheat; não vira evento de domínio confiável | - |

**Critérios de aceite:**

| ID | Critério | Tipo |
|---|---|---|
| EVT-01 | Evento desconhecido: `Emit` retorna `false`, loga aviso e não derruba ninguém | unitário |
| EVT-02 | Handler com erro não impede os outros 9 de rodarem | unitário |
| EVT-03 | Handler que cede é descartado e avisado | unitário |
| EVT-04 | 10 mil `Emit` com 10 handlers < 100 ms | performance |
| EVT-05 | `Define` após `Start` retorna erro de programação | unitário |

---

## 8. Fluxos de referência

### 8.1 Transação econômica

```mermaid
sequenceDiagram
    participant C as Cliente (GUI)
    participant G as ACRemoteGuard
    participant H as Handler (Loja/PIX/Código)
    participant E as EconomyService
    participant D as DataService
    participant A as AuditService

    C->>G: remote (intenção)
    G->>H: args validados
    H->>H: valida domínio (item, preço, alvo, estado)
    H->>E: Debit(player, preço, "Shop", { opId = ... })
    alt inválido / saldo insuficiente
        E-->>H: (false, "INSUFFICIENT_FUNDS")
        H-->>C: resposta de erro
    else válido
        E->>E: ledger + recibo + espelho Dinheiro
        E->>D: Update(player, "wallet")
        D-->>E: ok (ou falha → fila/retry)
        E-->>H: (true, receipt)
        H->>A: RecordEconomy(...)
        H-->>C: resposta de sucesso
    end
```

### 8.2 Persistência e session lock

```mermaid
flowchart LR
    J[PlayerAdded] --> L{UpdateAsync: claim do lock}
    L -- lock livre --> OK[perfil carregado]
    L -- outra sessão ativa --> RJ[join rejeitado com mensagem]
    L -- erro --> RT[retry com backoff] --> L
    OK --> C[serviços consomem]
    C --> AS[autosave 180 s + debounce 15 s]
    C --> SV[save final no PlayerRemoving]
    AS --> UL[UpdateAsync: grava + lock]
    SV --> UL
    UL -- falha --> BUF[buffer + retry] --> UL
    UL -- ok --> FIM[perfil liberado]
    PC[BindToClose] --> SV
```

### 8.3 Resolução de permissão

```mermaid
flowchart TB
    F["Fatos (IdentityService): patente, divisão, team, groupRank, perks"] --> LAD["Escada de patente → nível"]
    F --> ALL["Allowlist (Policy)"]
    F --> GRP["Rank de grupo (Policy)"]
    LAD --> ROLE["Role resolvido (maior precedência)"]
    ALL --> ROLE
    GRP --> ROLE
    ROLE --> TAB["Tabela role → permissões (Policy)"]
    TAB --> SNAP["Snapshot + grants temporários"]
    GRANT["Grant temporário (admin/prisão/heist)"] --> SNAP
    SNAP --> SRV["Servidor: Has / Check / Require"]
    SNAP --> CLI["Cliente: PermissionSnapshot (read-only)"]
```

### 8.4 Abertura de tela e ação

```mermaid
sequenceDiagram
    participant S as Sistema do servidor
    participant I as InterfaceService
    participant C as InterfaceClient
    participant U as UIComponents (GUI)

    S->>I: Open(player, "Shop", payload)
    I->>I: tela registrada? permissão? payload?
    I->>C: UICommand (open, Shop, payload)
    C->>U: controller.show(payload)
    U-->>C: usuário aciona
    C->>I: UIAction (Shop, "buy", id) via ACRemoteGuard
    I->>I: handler registrado + permissão + rate
    I->>S: handler(player, payload)
    S-->>I: resultado
    I-->>C: UICommand (update/close)
```

---

## 9. Integração com anti-cheat e com a UI

### 9.1 Fronteiras

| Domínio | Dono | O outro lado |
|---|---|---|
| Valor (saldo/ledger) | `EconomyService` | AC valida e pontua (`ACEconomyLedger` vira consumidor) |
| Integridade de escrita | `DataService` | AC consome `Data.Conflict`/`Data.SaveFailed` (`ACDataIntegrity` vira consumidor) |
| Permissão/autoridade | `PermissionService` | AC usa `ACGrants` para movimento; revisão usa `audit.*` |
| Evidência/caso | `ACReviewQueue`/`ACEvidence` | EB Core não cria fila paralela |
| Auditoria | `AuditService` (instância única de `ACAuditLog`) | AC publica no bus; ponte encaminha |
| Eventos de segurança | `ACEventBus` | `EventService` não os substitui |
| UI visual | `UITheme`/`UIComponents`/`UIRegistry` (Equipe 6) | `InterfaceService` só autoriza e roteia |

### 9.2 Contrato da ponte

`Integrations.AntiCheatBridge`:

- Descobre os módulos do anti-cheat por nome sob `ServerScriptService.AntiCheat` (mesmo padrão tolerante do `ACRemoteGuard`), com `pcall`; se não existir, a ponte desliga e o EB Core continua.
- Assina `ACEventBus` (se presente) e encaminha `SecurityEvent` de nível `N2+` ao `AuditService` (categoria `Security`).
- Assina eventos do `EventService` (`Economy.IllegalWrite`, `Permission.Changed`, `Data.Conflict`) e publica `SecurityEvent` correspondente no `ACEventBus` quando o módulo existir.
- Em `Permission.Changed`, atualiza `ACGrants.setTrusted(player, isAdmin)` e `ACGrants.adminSpeed` só quando um grant explícito existir.
- **Nunca** importa o EB Core de dentro do anti-cheat; a ponte vive no EB Core.

### 9.3 O que a Equipe 6 (UI) precisa entregar para o `InterfaceService`

- `UIRegistry` (ou equivalente) com `screenId` estável para cada GUI.
- Um controller por tela registrado no `InterfaceClient` (`show/hide/update/onAction`).
- Telas de toast e inbox consumindo `UICommand` (`hud`/`notification`).
- Nenhum `LocalScript` abre GUI por conta própria fora do `InterfaceClient` (exceto loading/menu principal).

---

## 10. Plano de migração por fases

| Fase | Entregável | Quem | Critério de saída | Rollback |
|---|---|---|---|---|
| **M0 - Contrato** | Este documento aprovado | Equipe 1 + coordenador | aprovação explícita | - |
| **M1 - Fundação** | `EBCore` + `Bootstrap` + `EventService` + `DataService` (só leitura/bench) + `AuditService` (memória) | Equipe 1 | testes Lune verdes; nenhum comportamento do jogo mudou | desligar `Bootstrap` |
| **M2 - Identidade e permissão** | `IdentityService` e `PermissionService` em sombra + comparação com `LS`/`ADMIN_IDS` | Equipe 1 + 2 | divergência < 1% e revisada | flag por serviço |
| **M3 - Escritor único de dados** | `DataService` assume `wallet`; `Economia` espelho; `EconomyService` assume mutações; `MoneyService` shim | Equipes 1, 3, 4 | DATA-05 e ECO-01..08 | religa `Economia` como escritor (janela curta) |
| **M4 - Interface e notificação** | `InterfaceService` + `NotificationService`; 3 GUIs piloto | Equipes 1, 6 | UI-01..07; nenhuma regressão de GUI | remotes antigos mantidos |
| **M5 - Corte** | remove `LS`, `Economia`, `MoneyService`, listas duplicadas, remotes órfãos | Equipes 1, 3, 4 | grep gates zerados; playtest sem erros novos | stores antigos mantidos por 30 dias |

**Gates estáticos (rodar em CI/revisão):**

- `GetDataStore(` fora de `EBCore/DataService` = 0.
- `.Dinheiro.Value =` fora de `EBCore/EconomyService` = 0.
- `ADMIN_IDS` / `GetRankInGroup(0)` fora de `EBCore/Policy` = 0.
- `require(` de `AntiCheat` fora de `EBCore/Integrations` = 0.
- `Knit.CreateService` novo = 0.

---

## 11. Matriz de rastreabilidade (problema → serviço → evidência)

| Problema medido | Evidência | Serviço | Critério |
|---|---|---|---|
| Loading pode travar para sempre | `LoadingUI` com `while patente.Value == "CARREGANDO..."` sem timeout | `IdentityService` | ID-01 |
| Lista de admin duplicada | `AdminService.ADMIN_IDS` e `AdminBarClient.ADMIN_IDS` | `PermissionService` | PERM-01 |
| Rank de grupo inválido | `GetRankInGroup(0) >= 200` | `PermissionService` | PERM-01 |
| Hierarquia de patente divergente | `SegurarService.PATENTE_ORDEM` + lista positiva da prisão | `PermissionService` | PERM-05 |
| Stores com múltiplos escritores | `PlayerData` escrita por `Economia` e `CodigosService` | `DataService` | DATA-01 |
| Falha de leitura virando vazio | `CodigosService`/`ArmarioService` | `DataService` | DATA-07 |
| Saldo sem recibo | `Dinheiro.Value` escrito por 5+ scripts | `EconomyService` | ECO-01 |
| Duplicação de recompensa | janela código→dinheiro→marcar usado | `EconomyService` + `DataService` | ECO-03 |
| GUI sem autorização de servidor | aberturas ad hoc; `AbreUIs` órfão | `InterfaceService` | UI-01 |
| Notificações sem controle | `Heist_Notification` e toasts soltos | `NotificationService` | NOT-01 |
| Sem trilha de admin | só `print`/`warn` | `AuditService` | AUD-01 |
| Acoplamento por BindableEvent | `TriggerAutoEquip`; 3 listeners de `LoadingFinished` | `EventService` | EVT-01 |

---

## 12. Divergências documentação × código encontradas

| # | Documento diz | Código atual mostra | Ação no contrato |
|---|---|---|---|
| 1 | [[DataStores]]: `Economia` usa `SetAsync` sem lock/retry | `Economia.lua` já usa `UpdateAsync`, lease de session lock (TTL 45 s, refresh 15 s), retry/backoff, autosave 180 s e `BindToClose` | O `DataService` herda esse lease; o doc antigo precisa ser atualizado |
| 2 | [[Economia]]: `MoneyService` procura `Money2x` | Código atual procura `2xMoney` | O bug que resta é que `AddMoney` não tem chamador; `EconomyService` centraliza o multiplicador |
| 3 | [[Arquitetura do Anti-Cheat]]: subconjunto de módulos | Studio tem também `ACGrants`, `ACRuntime`, `ACRemoteRegistry`, `ACAuditLog`, `ACMetrics`, `ACReviewQueue` | O contrato trata esses módulos como existentes |
| 4 | Anti-cheat descrito como "em modo sombra" | `ACBootstrap` com `ENFORCE = false` confirmado no código | Mantido; o EB Core não altera enforcement |
| 5 | `AbreUIs` existe no DataModel como canal de UI | Nenhum consumidor no `game-source` | `InterfaceService` o substitui e ele é deletado |
| 6 | `CDA Revision AC` banindo | Já desativado: apenas log com rate limit | A auditoria não trata `Eventos.Ok` como prova |

---

## 13. Questões em aberto para o coordenador (histórico - resolvidas em 2026-12-16)

1. **Grupo Roblox oficial e rank mínimo de admin?** Hoje `GetRankInGroup(0)` é inválido; a Policy precisa do grupo real.
2. **Lista canônica de admins** permanece por UserId (`416122579`, `4315636604`, `8162835602`) ou passa a vir de grupo/patente?
3. **HD Admin** será aposentado, restringido ou integrado? Sem essa decisão, ele continua como autoridade paralela não auditada.
4. **Retenção da auditoria:** 30/180 dias é aceitável? Há orientação jurídica (LGPD)?
5. **API de patentes:** o dono autoriza mover a senha para `ServerSecrets` e usar HTTPS? A API pode devolver permissões explícitas em vez de patente?
6. **PIX:** a taxa de 10–30% é regra de produto definitiva? O cooldown de 30 s permanece?
7. **`2xMoney`:** quais fontes devem dobrar (Reward/Code/Heist) e quais não (Pix/Admin)?
8. **Anti-cheat:** a Equipe 2 concorda em consumir os eventos do EB Core (ledger, conflito de dados) e em usar a instância única do `ACAuditLog` criada pelo `AuditService`, em vez de manter cópias próprias de `ACEconomyLedger`/`ACDataIntegrity`/`ACAuditLog`?
9. **Interface:** a Equipe 6 concorda com `screenId` estável e com o `InterfaceClient` como único abridor de GUI (fora loading/menu)?

> [!success] Resolvidas pelo coordenador (2026-12-16)
> 1. **Grupo Roblox:** suporte mantido na Policy, configuração vazia até o dono informar o grupo; nenhum `GetRankInGroup(0)`.
> 2. **Admins canônicos:** os 3 UserIds continuam fonte de verdade desta fase.
> 3. **HD Admin:** mantido como está; autoridade paralela documentada, sem integração.
> 4. **Retenção:** 30 dias de evento bruto / 180 dias de caso, com minimização LGPD.
> 5. **API de patentes:** senha e HTTP permanecem como estão, por decisão do dono.
> 6. **PIX:** taxa de 10–30% e cooldown de 30 s mantidos como regra de produto vigente.
> 7. **2xMoney:** só onde o jogo já aplicava; como não há fonte efetiva, a lista inicial é vazia e nada é inventado.
> 8. **Anti-cheat:** o `AuditService` é a instância única de `ACAuditLog`; o `ACEventBus` de segurança permanece e o `EventService` é só domínio servidor.
> 9. **Interface:** `screenId` estável e `InterfaceClient` como único abridor de GUI (fora loading/menu), sujeito à revisão da Equipe 6.
>
> **Registro de correções factuais neste documento:** `GetLevel` usa a escala do `SegurarService` (1 = civil ... 20 = Cmdt; 0 = sem identidade); `ServerSecrets` não recebe a senha da API; `2xMoney` sem fontes inventadas.

---

## 14. Links

[[Brief da Operacao]] · [[Estado Final da Revisão]] · [[Arquitetura do Anti-Cheat]] · [[Logs e Auditoria]] · [[Validação de Remotes]] · [[Administração]] · [[Economia]] · [[DataStores]] · [[Salvamento e Carregamento]] · [[03 - Arquitetura do Sistema de UI]] · [[Dependências]] · [[Inicialização]] · [[Home]]
