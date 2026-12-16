---
tags: [arquitetura, diagrama, comunicação]
status: analisado
---

# Comunicação Cliente-Servidor

Diagramas Mermaid do fluxo de comunicação do "Exército Brasileiro [EB]". Baseado em código lido (confirmado) e em contratos observados (inferido quando anotado).

## Identificação
- **Objetivo:** visualizar quem fala com quem, por qual canal, e onde ficam os limites de confiança.
- **Localização (instâncias):** `ReplicatedStorage.Eventos`, `ReplicatedStorage.PrisaoRemotes`, `ReplicatedStorage.ACS_Engine.Events`, `ReplicatedStorage.PrivateServer`, `ReplicatedStorage.Packages.Knit`.
- **Arquivos/scripts envolvidos:** `ServerScriptService.ACS_Server`, `ACS_Framework`, `ACS_EventHandler`, `PrisaoServer`, `PrisaoClient`, `HeistJoalheriaV2`, `HeistClientSystem`, `PrivateServerService`, `PrivateServerClient`, `MoneyService`, `PixClientSystem`, `ArmarioService`, `AdminService`.

## Funcionamento

### 1. Mapa de canais

```mermaid
flowchart LR
    subgraph CLIENTE["Cliente (jogador/explorador)"]
        AF["ACS_Framework"]
        AEH["ACS_EventHandler"]
        HUD["StatusUI.Main"]
        UI_PRIS["PrisaoClient / Tool Prisao"]
        UI_HEIST["HeistClientSystem"]
        UI_PS["PrivateServerClient"]
        UI_PIX["PixClientSystem"]
        UI_ARM["Armario UI"]
        UI_ADM["AdminBarClient"]
        UI_RAD["GUI_RADIO"]
        UI_LOAD["LoadingUI"]
    end

    subgraph RS["ReplicatedStorage"]
        EVT["Eventos (21 RE + Check RF)"]
        PRIS["PrisaoRemotes (6 RE)"]
        ACS["ACS_Engine.Events (18 RE + 3 RF + NVG)"]
        PS["PrivateServer.Events (RF runtime)"]
        KNIT["Packages.Knit.Services (RF/RE runtime)"]
    end

    subgraph SERVIDOR["Servidor"]
        ACS_S["ACS_Server"]
        PRIS_S["PrisaoServer"]
        HEIST_S["HeistJoalheriaV2"]
        PS_S["PrivateServerService"]
        MONEY_S["MoneyService"]
        ARM_S["ArmarioService"]
        ADM_S["AdminService"]
        RAD_S["radioconfig"]
        COD_S["CodigosService"]
        KALI_S["KaliShopService"]
        SEG_S["SegurarService"]
        TORRE_S["TorreServer"]
        VIA_S["ViagemRapidaServer"]
        PAT_S["PatenteService"]
        GP_S["GamepassesService"]
        LS_S["LS"]
    end

    AF -- "AcessId / Damage (RF)" --> ACS
    AF -- "FireServer" --> ACS
    AEH -- "FireServer DoorEvent" --> ACS
    HUD -- "FireServer" --> ACS
    ACS --> ACS_S
    ACS_S -- "FireAllClients / FireClient" --> AEH

    UI_PRIS -- "SolicitarAlvo / Confirmar / Cancelar" --> PRIS
    PRIS --> PRIS_S
    PRIS_S -- "AbrirGUI / UpdateCountdown / LiberarPreso" --> UI_PRIS

    UI_HEIST -- "HackSubmit / SellJewels / Buy" --> EVT
    EVT --> HEIST_S
    HEIST_S -- "HUD / Alarm / Notification / HackStart" --> UI_HEIST

    UI_PS -- "CreateServer / JoinServer (RF)" --> PS
    PS --> PS_S
    UI_PIX -- "SendPix (RF Knit)" --> KNIT
    KNIT --> MONEY_S

    UI_ARM -- "ArmarioEvent" --> EVT
    EVT --> ARM_S
    ARM_S -- "Result" --> UI_ARM

    UI_ADM -- "AdminEvent" --> EVT
    EVT --> ADM_S
    UI_RAD -- "RadioAction" --> EVT
    EVT --> RAD_S
    UI_LOAD -- "LoadingFinished / MainMenuEvent" --> EVT
    EVT --> PAT_S
    EVT --> GP_S

    EVT --> COD_S
    EVT --> KALI_S
    EVT --> SEG_S
    EVT --> TORRE_S
    EVT --> VIA_S
```

### 2. Sequência: tiro e dano (ACS)

```mermaid
sequenceDiagram
    participant C as Cliente atacante
    participant S as ACS_Server
    participant V as Cliente vítima
    C->>S: AcessId:InvokeServer(UserId)
    S-->>C: ACS_0 (GUID)
    C->>S: Damage:InvokeServer(WeaponTool, VitimaHuman, dist, membro, WeaponData, ModTable, ..., ACS_0-UserId)
    Note over S: valida code, arma no personagem e ACS_Settings (10 campos)
    Note over S: NÃO valida a vítima, a distância, o membro nem ModTable
    S->>S: CalculateDMG (HeadDamage/TorsoDamage/LimbDamage * ModTable.DamageMod)
    S->>V: Humanoid:TakeDamage (com creator)
    S-->>C: nil
    C->>S: Atirar:FireServer(WeaponTool, Suppressor, FlashHider)
    S->>V: Atirar:FireAllClients (som/faísca)
```

### 3. Sequência: prisão

```mermaid
sequenceDiagram
    participant O as Oficial (cliente)
    participant T as Tool Prisão
    participant S as PrisaoServer
    participant P as Preso (cliente)
    O->>T: ativa no alvo (mouse.Target)
    T->>S: SolicitarAlvo(Player ou Model)
    Note over S: só checa patente (isOficial); sem distância
    S-->>O: AbrirGUI(nomeAlvo, userId)
    O->>S: ConfirmarPrisao(motivo, minutos)
    Note over S: valida texto, filtra, cooldown 30 s, clamp 1–60 min
    S->>P: teleporta para CelaN + fecha porta
    S->>P: UpdateCountdown(tempo, motivo, oficial, cela)
    loop a cada 1 s
        S->>P: UpdateCountdown(restante, ...)
        Note over S: SetAsync a cada 10 s
    end
    S->>P: LiberarPreso() + abre porta
```

### 4. Sequência: servidor privado

```mermaid
sequenceDiagram
    participant C as PrivateServerClient
    participant S as PrivateServerService
    participant MS as MemoryStore
    participant TS as TeleportService
    C->>S: CreateServer(trainingInfo?):InvokeServer
    Note over S: cooldown 30 s, RestrictedTeams, TrainingTypes
    S->>TS: ReserveServer(PlaceId)
    TS-->>S: accessCode
    S->>MS: SetAsync(shortCode, accessCode, 48h)
    S->>TS: TeleportAsync(PlaceId, {player}, ReservedServerAccessCode)
    S-->>C: { success = true, code = shortCode }
    C->>S: JoinServer(code):InvokeServer
    S->>MS: GetAsync(code)
    MS-->>S: accessCode
    S->>TS: TeleportAsync(PlaceId, {player}, ReservedServerAccessCode)
    S-->>C: { success = true }
```

### 5. Fronteira de confiança

```mermaid
flowchart TB
    subgraph CONFIAVEL["Decidido no servidor"]
        A1["Dinheiro / inventário / tools"]
        A2["Patente e time (API externa)"]
        A3["Gamepasses"]
        A4["Estado de prisão"]
        A5["Códigos de servidor privado"]
        A6["Permissões de admin"]
    end
    subgraph NAO_CONFIAVEL["Decidido ou influenciado pelo cliente"]
        B1["Dano e vítima (ACS Damage)"]
        B2["Resultado do hack (Heist)"]
        B3["Portas e cadeados (DoorEvent)"]
        B4["Alvo de apreensão (SegurarEvent)"]
        B5["Movimento / velocidade / fly"]
        B6["Efeitos, lasers, animações (relays)"]
        B7["Detecções de anti-cheat client-side"]
    end
    B1 -->|"pedido"| A1
    B2 --> A4
    B3 --> A4
    B4 --> A4
```

## Dependências
- **Dados consumidos:** remotes e scripts citados acima.
- **Dados produzidos:** nenhum (documento de diagrama).

## Integrações
- **Sistemas relacionados:** [[RemoteEvents]], [[RemoteFunctions]], [[Eventos Internos]], [[Protocolos]], [[Autoridade do Servidor]], [[Validações]], [[Vulnerabilidades Potenciais]].
- **O que acontece se a dependência falhar:** se um remote é órfão ou o handler não existe, a chamada do cliente falha silenciosamente ou fica pendurada (ex.: `Eventos.Check`).

## Implementação
- **Algoritmos:** nenhum; diagramas.
- **Limitações conhecidas:** os diagramas refletem o DataModel estático; remotes criados em runtime (`Knit`, `PrivateServer`, `CodigosService`, `KaliShopService`, `RecrutamentoChatGate`) aparecem como caixas agregadas.

## Estado
Completo para o conjunto de remotes documentado.

## Rastreabilidade
- Tabelas de remotes de [[RemoteEvents]] e [[RemoteFunctions]].
- `ServerScriptService.ACS_Server`, `ServerScriptService.PrisaoServer`, `ServerScriptService.PrivateServerService`, `ServerScriptService.services.MoneyService`.

## Links
[[RemoteEvents]] · [[RemoteFunctions]] · [[Eventos Internos]] · [[Protocolos]] · [[Autoridade do Servidor]] · [[Validações]] · [[Vulnerabilidades Potenciais]]
