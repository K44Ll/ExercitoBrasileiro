---
tags: [arquitetura, visao-geral]
status: analisado
---

# Visão Geral

## Identificação
- **Objetivo:** reconstruir a arquitetura do jogo Roblox **Exército Brasileiro [EB]** (placeId `121821352024962`), a partir do DataModel aberto no Roblox Studio (modo Edit), documentando inicialização, ciclo de vida do jogador, dependências entre sistemas e fluxo de dados.
- **Localização (instâncias):** `DataModel` do place `Place1` — serviços `ServerScriptService`, `ReplicatedStorage`, `ServerStorage`, `StarterPlayer`, `StarterGui`, `StarterPack`, `Teams`, `Workspace`, `Lighting`, `SoundService`.
- **Arquivos/scripts envolvidos:** 170 `Script`/`LocalScript` distribuídos em 7 serviços e 137 `ModuleScript` (bibliotecas, módulos do ACS, pacotes do Knit). Inventário completo em [[Catálogo de Arquivos]].

> Nota de contagem: a métrica "170 scripts" do projeto corresponde a `Script` + `LocalScript`. `ModuleScript` é uma classe separada (137 ocorrências) e não entra nessa conta.

## O que é o jogo

Experiência militar brasileira (inferido a partir dos times, bases, armário, prisão, heist e economia): o jogador entra como Civil e recebe uma patente e um time consultados em uma API externa; as bases do Exército (`Build-EB`, `Base-BAC`, `Base-CIE`, `Base-FE`, `Base-PE`) e a área externa (`LADO DE FORA`, com a cidade, o Palácio do Planalto/Casa Civil e a Joalheria) formam o mundo. Há economia com dinheiro persistente, gamepasses, loja, códigos, armário de auto-equipar, ferramentas de RP (Prancheta, Segurar/Algemar, Recrutamento), combate por armas (engine ACS), prisão e servidores privados.

## Números confirmados no DataModel

| Métrica | Valor | Como foi verificado |
|---|---|---|
| `Script` + `LocalScript` | 170 | varredura de descendentes do DataModel |
| `ModuleScript` | 137 | idem |
| Times (`Teams`) | 8 | `Teams:GetChildren()` |
| Remotes em `ReplicatedStorage.Eventos` | 22 | árvore do ReplicatedStorage |
| Remotes em `ReplicatedStorage.ACS_Engine.Events` | 21 (+ `NVG`, BindableEvent) | árvore do ReplicatedStorage |
| Remotes em `ReplicatedStorage.PrisaoRemotes` | 6 | idem |
| Remotes estáticos em `ReplicatedStorage` | `LoadingFinished`, `TorreEvent` | idem |
| Scripts por serviço | Workspace 89 · ServerScriptService 26 · StarterPlayer 20 (18 + 2) · StarterGui 19 · ReplicatedStorage 13 · StarterPack 2 · ServerStorage 1 | [[Catálogo de Arquivos]] |

Contagens globais de partes e descendentes foram levantadas em [[Mapa do Projeto]].

## Arquitetura em camadas

```mermaid
flowchart TB
    subgraph MUNDO["Mundo / Conteúdo"]
        W["Workspace: bases, cidade, Casa Civil, torres, parkour, Prisão, Refeitório"]
        M["Models e Tools de RP: Prancheta, Segurar, Recrutamento"]
    end
    subgraph COMPARTILHADO["Compartilhado (ReplicatedStorage)"]
        PK["Packages: Knit, Comm, Component, Input, Promise, Signal, Trove, Timer, Streamable, TableUtil, Option, EnumList"]
        ACSE["ACS_Engine: Events, Modules, GunModels, AttModels, HUD, GameRules"]
        EV["Eventos (21 remotes + NVG) · PrisaoRemotes (6) · LoadingFinished · TorreEvent"]
        CH["Character: Fardas e Acessórios por time"]
    end
    subgraph SERVIDOR["Servidor (ServerScriptService)"]
        KS["KnitServer → services: MoneyService, PatenteService, GamepassesService"]
        CORE["Scripts centrais: ACS_Server, LS, Economia, ArmarioService, AdminService, PrisaoServer, PrivateServerService"]
        SIST["Sistemas: HeistJoalheriaV2, TorreServer, ViagemRapidaServer, CodigosService, KaliShopService, Billboard, portaconfig, RopeDamper, BankSystemServer, SoftShutdown"]
        IND["Independentes: SegurarService, KillLogService, Gamepasses.Launch, Gamepasses.radioconfig, MainMenuService, RecrutamentoChatService, CDA Revision AC"]
    end
    subgraph CLIENTE["Cliente"]
        SPS["StarterPlayerScripts (18): LoadingUI, ACS_EventHandler, UIController, PrivateServerClient, PrisaoClient, HeistClientSystem, PixClientSystem, AdminBarClient, AntiCheatClient, MobileGuiAdapter, AudioConfigManager, DeathCameraTween, UniversalHoverEffect, AutoJJSHandler, EnviaDevice, AbreGUI, Client, Data"]
        SCS["StarterCharacterScripts: ACS_Client (ACS_Framework + FX)"]
        GUI["StarterGui (19 LocalScripts): Prancheta, Armário, Loja, Rádio, Torre, Viagem Rápida, Economia, Configurações, KillFeed, Cursor, MobileOptimizer"]
    end
    W --> SERVIDOR
    M --> SERVIDOR
    SERVIDOR <--> EV
    CLIENTE <--> EV
    SERVIDOR --> ACSE
    CLIENTE --> ACSE
    CLIENTE --> GUI
    PK --> SERVIDOR
    PK --> CLIENTE
    CH --> SERVIDOR
```

## Sistemas principais e estado

| Sistema | Onde vive | Estado |
|---|---|---|
| ACS (armas, combate, HUD) | `ServerScriptService.ACS_Server`, `StarterCharacterScripts.ACS_Client`, `ReplicatedStorage.ACS_Engine` | Ativo (ver [[ACS Framework]]) |
| Knit (serviços do servidor) | `ServerScriptService.KnitServer` + `services/` | Ativo — 3 serviços Knit e 2 scripts avulsos na mesma pasta |
| Patente/times via API externa | `ServerScriptService.LS` | Ativo, depende de HTTP externo |
| Economia (dinheiro, salário, PIX, loja) | `Economia`, `MoneyService`, `GamepassesService`, GUIs | Parcial: persistência frágil (ver [[Economia]]) |
| Gamepasses / Loja | `GamepassesService`, `Gamepasses.Launch`, `Gamepasses.radioconfig`, `StarterGui.Loja` | Parcial (ver [[Loja e Gamepasses]]) |
| Códigos de recompensa | `CodigosService`, `ReplicatedStorage.CodigosModule`, `StarterGui.EconomiaGUI` | Ativo |
| Armário / AutoEquip | `ArmarioService`, `Workspace.*.Armario-armario`, `StarterGui.Armario-Armario` | Ativo |
| Prancheta | `Gd.Prancheta`, `StarterGui.Prancheta.PranchetaManager` | Ativo |
| Recrutamento | `Gd.Recrutamento`, `RecrutamentoChatService` | Ativo |
| Segurar / Algemar | `Gd.Segurar`, `services.SegurarService` | Ativo |
| Prisão | `PrisaoServer`, `PrisaoClient`, `ServerStorage.Prisão`, `PrisaoRemotes` | Parcial: colocação na cela quebrada (ver [[Prisão]]) |
| Heist Joalheria | `HeistJoalheriaV2`, `HeistClientSystem`, remotes `Heist_*` | Provavelmente inativo (ver [[Heist Joalheria]]) |
| Torres / Parkour / Obby | `TorreServer`, `TorreClient`, `TorreEvent`, modelos em Workspace | Parcial: botões físicos são placeholders `Hello world!` |
| Viagem Rápida | `ViagemRapidaServer`, `ViagemRapidaClient`, `Workspace.Viagem Rapida` | Ativo |
| Servidores privados | `PrivateServerService`, `PrivateServerClient`, `ReplicatedStorage.PrivateServer.Config` | Ativo |
| Administração | `AdminService`, `AdminBarClient`, `Workspace.HD Admin` | Ativo (duas camadas de admin) |
| Menu principal / loading | `LoadingUI`, `MainMenuService` | Ativo |
| Detecção de dispositivo | `EnviaDevice`, `LS`, `Data.LocalScript` | Ativo |
| Anti-cheat | validações do `ACS_Server`, `AntiCheatClient` | Inativo/quebrado (ver [[Vulnerabilidades Potenciais]]) |

## Estilo arquitetural (o que se observa no código)

- **Não há um único framework.** O jogo mistura: (a) scripts legados soltos no `ServerScriptService`; (b) três serviços Knit em `services/`; (c) a engine ACS de armas; (d) dezenas de `LocalScript`s de UI acoplados a `ScreenGui`s específicas; (e) pacotes de terceiros (`HD Admin`, `TopbarPlus`) dentro do `Workspace`.
- **Servidor como autoridade** para dinheiro, times, ferramentas, dano e compras: as GUIs pedem e o servidor aplica (EX.: `MoneyService.Client:SendPix`, `AdminService`, `KaliShopService`, `PrisaoServer`).
- **Cliente pesado para UI e para a predição de tiro**: `ACS_Framework` (2.846 linhas) roda no personagem e conversa com `ACS_Server` por `ACS_Engine.Events`.
- **Estado do jogador replicado por objetos** (`leaderstats.Patente`, `Economia.Dinheiro`, `VIP`, `2xMoney`, `Radio`, `AutoEquip`) em vez de um perfil único de dados.
- **Integrações externas por HTTP**: API de patente/divisão (`node62.lunes.host:3233`, com senha embutida no código) e webhooks do Discord para logs (kill, segurar, ACS, servidores privados).

## Estado
**Completo para a camada de arquitetura (visão de conjunto).** A arquitetura foi reconstruída a partir do código-fonte e da hierarquia do DataModel; comportamentos marcados como *inferido* estão sinalizados nos documentos filhos. A documentação profunda de cada sistema é feita pelos documentos de sistema (ver [[Home]]).

## Rastreabilidade
- `ServerScriptService.KnitServer` → `Knit.AddServices(ServerScriptService.services)` + `Knit.Start()` → ponto de entrada dos serviços Knit.
- `ServerScriptService.LS` → `Players.PlayerAdded` → cria `leaderstats` e consulta a API externa.
- `StarterPlayer.StarterPlayerScripts.LoadingUI` → `LoadingFinished:FireServer()` e `menuEvent:FireServer("Play")`.
- `ServerScriptService.MainMenuService` → `menuEvent.OnServerEvent` → `player:LoadCharacter()`.

## Links
[[Inicialização]] · [[Cliente e Servidor]] · [[Fluxo de Dados]] · [[Dependências]] · [[Arquitetura Geral]] · [[Catálogo de Arquivos]] · [[Glossário]] · [[Mapa do Projeto]] · [[Home]]
