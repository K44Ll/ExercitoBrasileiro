---
tags: [arquitetura, fluxo-de-dados]
status: analisado
---

# Fluxo de Dados

## Identificação
- **Objetivo:** mapear de onde vêm, por onde passam e onde são guardados os dados do EB (perfil, dinheiro, itens, combate, logs).
- **Localização (instâncias):** `ReplicatedStorage` (remotes/valores), objetos do jogador (`leaderstats`, `Economia`, `VIP`, `2xMoney`, `Radio`, `AutoEquip`), DataStores e MemoryStore referenciados no código.
- **Arquivos/scripts envolvidos:** `LS`, `Economia`, `services.MoneyService`, `services.GamepassesService`, `Gamepasses.*`, `CodigosService`, `KaliShopService`, `ArmarioService`, `PrisaoServer`, `PrivateServerService`, `ACS_Server`, `services.KillLogService`, `services.SegurarService`.

## Funcionamento

### Fontes de dados

| Fonte | Chave / endereço | Quem lê | Quem escreve |
|---|---|---|---|
| API externa de patente/divisão | `http://node62.lunes.host:3233/patente/<SENHA>/<UserId>`, `/div/divisao/<SENHA>/<UserId>`, `/subdiv/...`, `/curso/...` | `LS` | sistema externo (fora do jogo) |
| DataStore `PlayerData` | chave `UserId` → `{ Dinheiro = n }` | `Economia`, `services.MoneyService` (declara, não usa) | `Economia`, `CodigosService` |
| DataStore `AutoEquip_v2` | chave do jogador → itens salvos do armário | `ArmarioService` | `ArmarioService` |
| DataStore `CodigosUsados_v1` | chave `tostring(UserId)` → `{ CODIGO = true }` | `CodigosService` | `CodigosService` |
| DataStore `PrisaoEB_v1` | pendências de prisão por `UserId` | `PrisaoServer` | `PrisaoServer` |
| MemoryStore `PrivateServerCodes_v1` | shortCode → accessCode (expira em 48 h) | `PrivateServerService` | `PrivateServerService` |
| MarketplaceService | gamepasses `VIP` 1836212393, `DINHEIRO2X` 1836554340, `RÁDIO` 1840927349 | `GamepassesService`, GUIs da Loja | Roblox |
| Webhooks do Discord | URLs embutidas em `ACS_Server`, `services.KillLogService`, `services.SegurarService`, `PrivateServer.Config` | Discord (externo) | os scripts acima |
| Configuração estática | `ReplicatedStorage.CodigosModule`, `PrivateServer.Config`, `ACS_Engine.GameRules.Config` | serviços | ninguém (constantes) |

### Modelo de estado do jogador (objetos replicados)

| Objeto | Criado por | Consumido por |
|---|---|---|
| `leaderstats.Patente` (string) | `LS` | `LoadingUI`, `PatenteService`, `SegurarService`, `KillLogService`, GUIs |
| `leaderstats.Divisão`, `Subdivisão`, `Curso` | `LS` | GUIs (inferido), documentação do perfil |
| `leaderstats.Dispositivo` | `LS` (via `EnviarDevice`) | UI |
| `Economia.Dinheiro` | `Economia` | `MoneyService`, `EconomiaGUI`, `KaliShopService`, `CodigosService` |
| `VIP`, `2xMoney`, `Radio` | `Economia` | `GamepassesService`, `Loja`, `RadioGUI`, `Billboard`, `radioconfig` |
| `AutoEquip` (Folder) | `Economia` | `ArmarioService` |
| `Banned` (BoolValue) | **ninguém** | `CDA Revision AC` |

### Fluxo 1 — Entrada, patente e time

```mermaid
flowchart LR
    API["API node62.lunes.host:3233"] -->|HttpGetAsync JSON| LS["LS"]
    LS -->|cria/atualiza| P["leaderstats: Patente, Divisão, Subdivisão, Curso"]
    LS -->|datime/dadivisao| T["plr.Team"]
    T --> PS["PatenteService: farda do time"]
    LS -->|DaItem| TOOLS["Backpack/StarterGear: Prancheta, Recrutamento, Segurar"]
    LS -->|EnviarDevice| DEV["leaderstats.Dispositivo"]
```

- `puxapat` consulta a patente; `datime` mapeia a patente para um time (`[C]`, `[PR] Praças`, `[GD] Graduados`, `[OF] Oficiais`).
- `dadivisao` consulta a divisão e pode sobrescrever o time (`[CIE]`, `[BAC]`, `[FE]`, `[PE]`, `[OF]` para `[Dev]`/`[Co-Dev]`).
- `DaItem` espera `Patente ~= "CARREGANDO..."` e decide ferramentas: `isCaboOrHigher = pat not in {[Rcr],[Sd],[C]}`; `notPracaOrCivil = team not in {[PR] Praças, [C] Civil}`; `hasPrancheta = isCaboOrHigher or notPracaOrCivil`; `hasSegurar = notPracaOrCivil`.

### Fluxo 2 — Economia

```mermaid
flowchart TB
    DS[("DataStore PlayerData")] -->|GetAsync no join| ECO["Economia: plr.Economia.Dinheiro"]
    ECO --> GUI["EconomiaGUI (exibe)"]
    ECO --> KALI["KaliShopService: compra de arma"]
    ECO --> PIX["MoneyService.Client:SendPix (taxa 10-30%)"]
    ECO --> COD["CodigosService: recompensa money"]
    M2X["plr.2xMoney"] --> MS["MoneyService:AddMoney (x2)"]
    ECO -->|SetAsync no leave/BindToClose| DS
    COD -->|SetAsync imediato| DS
```

- `MoneyService:AddMoney` multiplica por 2 quando `plr.Money2x.Value == true` — mas o valor criado é `2xMoney` (`MoneyService` espera `"Money2x"`; ver inconsistências).
- `MoneyService:Pix` desconta do emissor e credita `q - taxa` no remetente.
- O `Economia` salva no `PlayerRemoving`/`BindToClose`; o `CodigosService` também escreve no mesmo DataStore ao resgatar código.

### Fluxo 3 — Gamepasses

`MarketplaceService:UserOwnsGamePassAsync` → `GamepassesService:VIP/Money2x/Radio` escreve `VIP`/`2xMoney`/`Radio` e entrega itens (arma golden AK-47 no VIP, acessório `Radio`). `Gamepasses.Launch` chama esses métodos em `PlayerAdded`; `Gamepasses.radioconfig` trata o rádio (ações do `RadioAction`).

### Fluxo 4 — Ferramentas e armário
- `DaItem` (LS), `PatenteService` (FN FAL), `GamepassesService` (golden AK-47), `KaliShopService` (compra), `ArmarioService` (acessórios do armário) entregam `Tool`s no `Backpack`/`StarterGear`.
- `ArmarioService` recebe `Eventos.ArmarioEvent`, lê/escreve `AutoEquip_v2` e dispara `Eventos.TriggerAutoEquip` (`BindableEvent`) quando a patente muda, para reaplicar o que está salvo.

### Fluxo 5 — Prisão e servidor privado
- Prisão: `PrisaoClient` → `PrisaoRemotes.*` → `PrisaoServer` (cela, countdown, `PrisaoEB_v1`) → `UpdateCountdown`/`LiberarPreso` de volta ao cliente.
- Servidor privado: `PrivateServerClient` → `CreateServer`/`JoinServer` → `PrivateServerService` → `MemoryStore` + `TeleportService:TeleportAsync` (com `TeleportOptions.ReservedServerAccessCode` e `TeleportData` para webhook).

### Fluxo 6 — Combate (ACS)
```mermaid
sequenceDiagram
    participant C as ACS_Framework (cliente)
    participant S as ACS_Server
    participant O as Outros clientes
    C->>S: Evt.Damage:InvokeServer(..., código ACS_0-UserId)
    S->>S: valida código, arma, settings (secureSettings) e dono
    S->>S: CalculateDMG (head/torso/limb, proteção, time)
    S->>S: Humanoid:TakeDamage
    C->>S: Evt.Equip / Grenade / Atirar / ServerBullet
    S->>O: FireAllClients (HitEffect, Atirar, HeadRot, SVLaser, SVFlash...)
```

- Dano é autoritativo no servidor (`Evt.Damage.OnServerInvoke = Damage`), com código de permissão gerado no boot (`ACS_0 = HttpService:GenerateGUID(true)`).
- Efeitos sonoros/visuais são retransmitidos pelo servidor aos demais clientes.

### Fluxo 7 — Logs (webhooks)
`Humanoid.Died` → `KillLogService` monta embed (patente + nome, time em cor) → Discord + `KillFeedEvent:FireAllClients`. `SegurarEvent` → `SegurarService` → webhook "Algemou". `ACS_Server` → webhooks de anti-cheat (dano suspeito, equip não confirmado, refil, breach).

## Dependências
- **Módulos utilizados:** `CodigosModule` (recompensas), `PrivateServer.Config`, `TextSafety` (validação de nomes/rate limit), `Packages.Knit`.
- **Eventos recebidos/enviados:** ver [[Cliente e Servidor]].
- **Dados consumidos:** DataStores, API HTTP, MarketplaceService, MemoryStore.
- **Dados produzidos:** mesmos repositórios + mensagens de webhook.

## Integrações
- **Sistemas relacionados:** economia, patente/times, gamepasses, armário, códigos, loja, prisão, servidor privado, combate, logs.
- **Como se comunicam:** objetos de estado replicados no jogador e remotes; persistência por DataStore/MemoryStore.
- **O que acontece se a dependência falhar:**
  - API fora → todos viram `[C] Civil` com patente `[C]` e sem ferramentas.
  - DataStore fora → `Economia` expulsa o jogador (`plr:Kick("Problema ao carregar seus dados...")`).
  - MarketplaceService falha → `pcall` engole o erro e o gamepass não é entregue.
  - MemoryStore indisponível → `PrivateServerService` avisa e usa tabela local (só no servidor atual).

## Implementação
- **Funções importantes:** `LS.puxapat`, `LS.datime`, `LS.dadivisao`, `LS.buscarDadoPerfil`, `LS.DaItem`; `MoneyService:Pix/SendPix/AddMoney`; `Economia.onPlayerAdded/onPlayerRemoving`; `CodigosService` (cache + save); `PrivateServerService.storeCode/retrieveCode`; `ACS_Server.CalculateDMG/Damage`.
- **Variáveis relevantes:** `CodeExpiry` (48 h), `PIX_COOLDOWN` (30 s), `CODE_COOLDOWN` (30 s), `ActionCooldown` (30 s), `COMBAT_TIMEOUT` (15 s, Viagem Rápida).
- **Regras de negócio:** 1 uso de código por conta; taxa de PIX de 10–30%; times restritos do servidor privado; patentes abaixo de Cabo não recebem Prancheta.
- **Limitações conhecidas / inconsistências (confirmadas no código):**
  1. `MoneyService:AddMoney` espera `plr.Money2x`, mas o valor criado é `2xMoney` → `WaitForChild("Money2x")` nunca resolve (travamento em `AddMoney`).
  2. `CDA Revision AC` acessa `plr.Banned`, que não é criado por nenhum script → erro no handler.
  3. Dois scripts escrevem no mesmo DataStore `PlayerData` (`Economia` no leave; `CodigosService` no resgate) com last-write-wins — risco de perda de dinheiro.
  4. `MoneyService` declara `store` e não o usa.
  5. A API de patente e as senhas/webhooks estão embutidos no código (risco de vazamento; ver [[Vulnerabilidades Potenciais]]).

## Estado
**Completo** para os fluxos principais; nomes de campos internos de cada sistema (heist, torre) são tratados nos documentos de sistema.

## Rastreabilidade
- `ServerScriptService.LS` → `puxapat` / `datime` / `dadivisao` / `DaItem`.
- `ServerScriptService.Economia` → `store:GetAsync(plr.UserId)` / `store:SetAsync(...)`.
- `ServerScriptService.services.MoneyService` → `plr:WaitForChild("Money2x")` / `self.Server:Pix(...)`.
- `ServerScriptService.CodigosService` → `codesStore:SetAsync(uid, cache[uid])` e `ecoStore:SetAsync(...)`.
- `ServerScriptService.PrivateServerService` → `codeStore:SetAsync(shortCode, accessCode, Config.CodeExpiry)`.
- `ServerScriptService.ACS_Server` → `Evt.Damage.OnServerInvoke = Damage`.

## Links
[[Visão Geral]] · [[Inicialização]] · [[Cliente e Servidor]] · [[Dependências]] · [[Arquitetura Geral]] · [[Economia]] · [[DataStores]] · [[Salvamento e Carregamento]] · [[Autoridade do Servidor]] · [[Catálogo de Arquivos]]
