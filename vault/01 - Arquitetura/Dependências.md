---
tags: [arquitetura, dependencias]
status: analisado
---

# Dependências

## Identificação
- **Objetivo:** mapear o grafo de dependências do EB — entre subsistemas internos, de cada subsistema com a estrutura do mundo, e do jogo com serviços/pacotes externos.
- **Localização (instâncias):** `ReplicatedStorage.Packages`, `ReplicatedStorage.ACS_Engine`, `Workspace` (estrutura do mundo), `Teams`, `ServerScriptService`.
- **Arquivos/scripts envolvidos:** todos; ver [[Catálogo de Arquivos]].

## Funcionamento

### 1. Dependências entre subsistemas internos

| Consumidor | Consome | Tipo |
|---|---|---|
| `LoadingUI` | `leaderstats.Patente` (LS), `MainMenuEvent`, `LoadingFinished` | Rígida |
| `PatenteService` | `Teams`, `leaderstats` (indireto), `Character.Fardas`, `Armas.FN FAL`, `Eventos.TriggerAutoEquip` | Rígida |
| `GamepassesService` | `MarketplaceService`, `Armas.golden AK-47`, `Character.Radio`, `LoadingFinished` | Rígida |
| `Economia` / `MoneyService` / `KaliShopService` / `CodigosService` / `EconomiaGUI` | `plr.Economia.Dinheiro` | Rígida |
| `ArmarioService` | `Eventos.ArmarioEvent`, `Character.Accessories`/`Acessories*`, `AutoEquip` | Rígida |
| `SegurarService` | `Eventos.SegurarEvent`, `Gd.Segurar` (cliente) | Rígida |
| `KillLogService` | `Humanoid.Died`, `KillFeedEvent`, `KillFeedGUI` | Rígida |
| `ACS_Server` ↔ `ACS_Framework`/`ACS_EventHandler`/HUD | `ACS_Engine.Events`, `Modules`, `GameRules`, `GunModels`, `AttModels` | Rígida |
| `PrisaoServer` ↔ `PrisaoClient` | `PrisaoRemotes`, celas do mundo, `PrisaoEB_v1` | Rígida |
| `HeistJoalheriaV2` ↔ `HeistClientSystem` | remotes `Heist_*`, modelos da Joalheria | Rígida |
| `TorreServer` ↔ `TorreClient` | `TorreEvent`, partes nomeadas no Workspace | Rígida |
| `ViagemRapidaServer` ↔ `ViagemRapidaClient` | `ViagemRapidaEvent`, `Workspace["Viagem Rapida"]` | Rígida |
| `PrivateServerService` ↔ `PrivateServerClient` | `PrivateServer.Config`, `PrivateServer.Events` (runtime) | Rígida |
| `MainMenuService` | `Eventos.MainMenuEvent` | Rígida |
| `RecrutamentoChatService` ↔ `Gd.Recrutamento` | `RecrutamentoChatGate` (runtime) | Rígida |
| `CDA Revision AC` | `Eventos.Ok`, `plr.Banned` (inexistente) | Quebrada |

Acoplamentos ao **mundo** (dependências por nome de instância, não por API): `portaconfig` procura todo `Model` com uma `Part` chamada `Porta`; `ViagemRapidaServer` depende de `Workspace["Viagem Rapida"].<destino>` (com `ExclusiveTeam` opcional); `TorreServer` busca partes por nome (`findPart`); `PrisaoServer` depende das celas; `HeistJoalheriaV2` dos modelos da Joalheria; scripts das bases dependem de `PORTAO-BAC`/`PORTAO-CIE` etc.

### 2. Grafo de dependências (visão macro)

```mermaid
flowchart TB
    LS["LS (patente/time)"] --> TEAMS["Teams"]
    LS --> LEAD["leaderstats"]
    LEAD --> LOAD["LoadingUI"]
    LEAD --> PATS["PatenteService"]
    TEAMS --> PATS
    PATS --> FARDAS["Character.Fardas"]
    PATS --> ARMAS["Armas (FN FAL)"]
    PATS --> TRIG["Eventos.TriggerAutoEquip"]
    TRIG --> ARM["ArmarioService"]
    ARM --> DSARM[("AutoEquip_v2")]
    GP["GamepassesService"] --> MKP["MarketplaceService"]
    GP --> ARMAS
    GP --> RADIO["Character.Radio"]
    ECO["Economia"] --> DS[("PlayerData")]
    ECO --> DIN["Economia.Dinheiro"]
    DIN --> MS["MoneyService"]
    DIN --> KALI["KaliShopService"]
    DIN --> COD["CodigosModule/CodigosService"]
    COD --> DS
    ACS_S["ACS_Server"] <--> ACSE["ACS_Engine.Events/Modules"]
    ACSC["ACS_Framework/ACS_EventHandler"] <--> ACSE
    PRIS["PrisaoServer"] <--> PR["PrisaoRemotes"] <--> PRISC["PrisaoClient"]
    HEIST["HeistJoalheriaV2"] <--> HEV["Eventos.Heist_*"] <--> HEIC["HeistClientSystem"]
    PS["PrivateServerService"] <--> PSV["PrivateServer.Events (runtime)"] <--> PSC["PrivateServerClient"]
    LOAD --> MM["MainMenuService"]
    MM --> CHAR["player:LoadCharacter()"]
    CHAR --> ACS_S
```

### 3. Dependências externas (serviços da plataforma e HTTP)

| Dependência | Usada por | Observação |
|---|---|---|
| `HttpService` (API própria) | `LS` | `http://node62.lunes.host:3233` com senha embutida `ThG@_98340428` |
| Webhooks Discord | `ACS_Server`, `KillLogService`, `SegurarService`, `PrivateServer.Config` | URLs completas embutidas no código |
| `DataStoreService` | `Economia`, `MoneyService`, `CodigosService`, `ArmarioService`, `PrisaoServer` | ver [[DataStores]] |
| `MemoryStoreService` | `PrivateServerService` | `PrivateServerCodes_v1`, com fallback local |
| `MarketplaceService` | `GamepassesService`, GUIs da Loja | 3 gamepasses |
| `TeleportService` | `PrivateServerService`, `SoftShutdown` | servidor reservado / shutdown |
| `TextChatService` | `ACS_Server` (`/acslog`), `AutoJJSHandler`, `RecrutamentoChat` | comandos e mensagens |
| `InsertService` | `Workspace.Refeitório.Edvaldo.Head.Script` | carrega asset para o NPC (detalhe do mundo) |
| `Players:BanAsync` | `AdminService` | banimento moderno |
| Plugin/administração de terceiros | `Workspace.HD Admin` | pacote completo embarcado no Workspace |
| Biblioteca de UI | `Workspace.TopbarPlus` | ícone de topo |

### 4. Pacotes de terceiros (ReplicatedStorage.Packages)

Bibliotecas expostas: `Knit`, `Comm`, `Component`, `Input`, `Promise`, `Signal`, `Streamable`, `TableUtil`, `Timer`, `Trove`, `Option`, `EnumList`. Versões instaladas (visíveis na pasta `_Index`):

- `evaera_promise@4.0.0`
- `sleitnick_comm@1.0.1`
- `sleitnick_component@2.4.8`
- `sleitnick_enum-list@2.1.0`
- `sleitnick_input@2.3.0`
- `sleitnick_option@1.0.5`
- `sleitnick_signal@1.5.0` e `sleitnick_signal@2.0.1` (duas versões convivendo)
- `sleitnick_streamable@1.2.4`
- `sleitnick_symbol@2.0.1`
- `sleitnick_table-util@1.2.1`
- `sleitnick_timer@1.1.2`
- `sleitnick_trove@0.4.2` e `sleitnick_trove@1.1.0` (duas versões convivendo)

Nenhum gerenciador de pacotes (Wally/pesde) foi identificado no place; os módulos estão embutidos.

## Integrações
- **Como se comunicam:** por caminhos fixos na hierarquia (`WaitForChild("Eventos")`, `Workspace["Viagem Rapida"]`, `Teams["[OF] Oficiais"]`), por remotes e por valores replicados.
- **O que acontece se a dependência falhar:**
  - Renomear um time, remote ou pasta → o script correspondente trava em `WaitForChild` ou falha silenciosamente.
  - API de patente fora → jogador vira Civil e perde ferramentas.
  - DataStore indisponível → kick no join (`Economia`).
  - MarketplaceService com erro → `pcall` esconde a falha; itens não entregues.

## Implementação
- **Acoplamentos notáveis:** o jogo não usa injeção de dependência (exceto o Knit nos 3 serviços); a maior parte das ligações é feita por nome de instância.
- **Limitações conhecidas:** duas versões de `Signal` e de `Trove` convivem; `HD Admin` e `TopbarPlus` vivem dentro do Workspace (e não em ReplicatedStorage), o que os mistura com o conteúdo do mundo.

## Estado
**Completo** para o grafo macro. Dependências internas de cada sistema são detalhadas nos respectivos documentos de sistema.

## Rastreabilidade
- `ServerScriptService.KnitServer` → `Knit.AddServices(ServerScriptService.services)`.
- `ServerScriptService.services.PatenteService` → `rs:WaitForChild("Armas"):WaitForChild("FN FAL")`, `fardas:FindFirstChild(team.Name)`, `trigger:Fire(plr)`.
- `ServerScriptService.ViagemRapidaServer` → `Workspace:FindFirstChild("Viagem Rapida")` / `destinoPart:FindFirstChild("ExclusiveTeam")`.
- `ServerScriptService.portaconfig` → procura `Model`s com `Part` "Porta".
- `ReplicatedStorage.Packages._Index` → pastas com as versões listadas.

## Links
[[Visão Geral]] · [[Inicialização]] · [[Cliente e Servidor]] · [[Fluxo de Dados]] · [[Arquitetura Geral]] · [[Catálogo de Arquivos]] · [[Glossário]]
