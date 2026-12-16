---
tags: [arquitetura, diagramas]
status: analisado
---

# Arquitetura Geral

Diagramas Mermaid consolidados. Cada diagrama é acompanhado do documento que o explica em texto.

## 1. Mapa de containers

```mermaid
flowchart TB
    subgraph SH["Compartilhado - ReplicatedStorage"]
        PKG["Packages: Knit, Comm, Component, Input, Promise, Signal, Streamable, TableUtil, Timer, Trove, Option, EnumList"]
        ENG["ACS_Engine: Events, Modules, GameRules, GunModels, AttModels, HUD, FX, GrenadeModels, ArmModel, Assets"]
        REM["Eventos (22), PrisaoRemotes (6), LoadingFinished, TorreEvent"]
        CHAR["Character: Fardas e Acessórios por time"]
        ARM["Armas: FN FAL, golden AK-47"]
        GD["Gd: Prancheta, Segurar, Recrutamento"]
    end
    subgraph SS["Servidor"]
        SSS["ServerScriptService: 26 scripts"]
        SST["ServerStorage: Prisão, Jammer, RBX_ANIMSAVES"]
        TEAMS["Teams: 8 times"]
    end
    subgraph CL["Cliente"]
        SPS["StarterPlayerScripts: 18 LocalScripts"]
        SCS["StarterCharacterScripts: ACS_Client"]
        SG["StarterGui: 19 LocalScripts"]
        SP["StarterPack: Continência, Descansar"]
    end
    subgraph WD["Mundo - Workspace"]
        BASES["Build-EB, Base-BAC, Base-CIE, Base-FE, Base-PE"]
        CITY["LADO DE FORA + Casa Civil/Planalto"]
        MINI["Torres, Parkour, Obby, TAF-REC, REC-TAF"]
        EXT["HD Admin, TopbarPlus, ACS_WorkSpace, Viagem Rapida"]
        PRISAO["PRISAO, Refeitório, Scanner, Spawn_Presidente"]
    end
    PKG --> SS
    PKG --> CL
    ENG --> SS
    ENG --> CL
    REM --> SS
    REM --> CL
    CHAR --> SS
    ARM --> SS
    GD --> SS
    WD --> SS
    SSS --> REM
    SPS --> REM
    SG --> REM
```

## 2. Boot do servidor

```mermaid
flowchart TB
    START(["Servidor inicia"]) --> PAR["Todos os Scripts do ServerScriptService rodam em paralelo"]
    PAR --> KNIT["KnitServer: AddServices(services) + Knit.Start"]
    PAR --> ECO["Economia: PlayerAdded -> DataStore + objetos do jogador"]
    PAR --> LS["LS: PlayerAdded -> leaderstats + API + Team + ferramentas"]
    PAR --> ACS["ACS_Server: remotes do ACS + SetupCharacter"]
    PAR --> PS["PrivateServerService: cria remotes e MemoryStore"]
    PAR --> MISC["CodigosService, KaliShopService, RecrutamentoChat, Armario, Prisão, Heist, Torres, Viagem Rápida, Bank, portas, RopeDamper"]
    KNIT --> KS["KnitStart de MoneyService, PatenteService, GamepassesService"]
    LS --> APIEXT["API externa de patente/divisão"]
    APIEXT --> TEAM["plr.Team definido"]
    TEAM --> FARDAS["PatenteService reage a mudança de Team"]
```

Sem orquestrador: a ordem efetiva vem de `WaitForChild` e de eventos. Ver [[Inicialização]].

## 3. Boot do cliente e menu

```mermaid
flowchart LR
    JOIN["Jogador entra"] --> SPS["StarterPlayerScripts: 18 LocalScripts em paralelo"]
    SPS --> LOAD["LoadingUI: cria MainMenu, barra 0-90%"]
    LOAD --> WAIT["Espera leaderstats.Patente ~= CARREGANDO..."]
    WAIT --> LF["LoadingFinished:FireServer()"]
    LF --> SHOW["Exibe PLAY / CRÉDITOS"]
    SHOW --> PRESS["Clique em PLAY"]
    PRESS --> MM["MainMenuEvent:FireServer('Play')"]
    MM --> RESPAWN["MainMenuService: player:LoadCharacter()"]
    SPS --> OTHER["Outros: UIController, ACM, ACS_EventHandler, AdminBar, AntiCheat, Mobile, Áudio, Câmera de morte, Hover, AutoJJS, EnviaDevice, AbreGUI, Client, Data"]
```

## 4. Ciclo de vida do jogador

```mermaid
stateDiagram-v2
    [*] --> Entrando: PlayerAdded
    Entrando --> SemTime: sem Team
    SemTime --> CarregandoPatente: LS cria leaderstats
    CarregandoPatente --> ComTime: API retorna patente/divisão
    ComTime --> CarregandoMenu: LoadingUI aguarda patente
    CarregandoMenu --> NoMenu: LoadingFinished
    NoMenu --> Jogando: PLAY -> LoadCharacter
    Jogando --> Morto: Humanoid.Died
    Morto --> Jogando: respawn (CharacterAdded)
    Jogando --> Preso: PrisaoServer
    Preso --> Jogando: countdown / LiberarPreso
    Jogando --> [*]: PlayerRemoving
```

## 5. Laço de combate ACS

```mermaid
sequenceDiagram
    participant CF as ACS_Framework (cliente)
    participant EH as ACS_EventHandler (cliente)
    participant EV as ACS_Engine.Events
    participant AS as ACS_Server
    participant HU as ACS_Engine.HUD
    CF->>EH: input de arma/mira
    CF->>EV: Damage:InvokeServer (com código)
    EV->>AS: OnServerInvoke = Damage
    AS->>AS: valida código, dono, settings
    AS->>AS: CalculateDMG + TakeDamage
    CF->>EV: Equip / Grenade / Atirar / ServerBullet
    AS->>EV: FireAllClients (HitEffect, Atirar, HeadRot, SVLaser, SVFlash, GunStance)
    EV->>HU: efeitos na HUD dos clientes
```

## 6. Economia e persistência

```mermaid
flowchart TB
    DS[("DataStore PlayerData")] -->|join| ECO["Economia.Dinheiro"]
    ECO -->|compra| KALI["KaliShopService -> Backpack/StarterGear"]
    ECO -->|PIX| PIX["MoneyService:Pix (taxa 10-30%)"]
    ECO -->|código| COD["CodigosService (CodigosModule)"]
    GP["GamepassesService"] --> VIP["VIP / 2xMoney / Radio"]
    VIP --> LOJA["Loja / Rádio / Billboard"]
    ECO -->|leave / BindToClose| DS
    COD -->|imediato| DS
    PS["PrivateServerService"] --> MS[("MemoryStore PrivateServerCodes_v1")]
```

## 7. Quem fala com quem (remotes estáticos)

```mermaid
flowchart LR
    subgraph Cliente
        CL_UI["GUIs e LocalScripts"]
        CL_ACS["ACS_Framework / ACS_EventHandler"]
        CL_LOAD["LoadingUI"]
        CL_PS["PrivateServerClient"]
        CL_PR["PrisaoClient"]
        CL_HE["HeistClientSystem"]
    end
    subgraph Servidor
        SV_SSS["ServerScriptService"]
    end
    CL_UI <-->|"Eventos: Armario, Admin, Segurar, Radio, KillFeed, ViagemRapida, Torre"| SV_SSS
    CL_ACS <-->|"ACS_Engine.Events (21)"| SV_SSS
    CL_LOAD <-->|"LoadingFinished, MainMenuEvent"| SV_SSS
    CL_PS <-->|"PrivateServer.Events (runtime)"| SV_SSS
    CL_PR <-->|"PrisaoRemotes (6)"| SV_SSS
    CL_HE <-->|"Eventos.Heist_* (10)"| SV_SSS
```

## Estado
**Completo** para os diagramas macro. Diagramas internos de cada sistema pertencem aos documentos de sistema.

## Links
[[Visão Geral]] · [[Inicialização]] · [[Cliente e Servidor]] · [[Fluxo de Dados]] · [[Dependências]] · [[Catálogo de Arquivos]]
