---
tags: [arquitetura, inicializacao]
status: analisado
---

# Inicialização

## Identificação
- **Objetivo:** documentar como o servidor e o cliente do EB sobem, em que ordem, e quais são os pontos de entrada e portas de sincronização.
- **Localização (instâncias):** `ServerScriptService` (26 scripts), `StarterPlayer.StarterPlayerScripts` (18), `StarterPlayer.StarterCharacterScripts` (2), `StarterGui` (19), `ReplicatedStorage`.
- **Arquivos/scripts envolvidos:** `ServerScriptService.KnitServer`, `ServerScriptService.LS`, `ServerScriptService.Economia`, `ServerScriptService.ACS_Server`, `ServerScriptService.MainMenuService`, `StarterPlayer.StarterPlayerScripts.LoadingUI`, `StarterPlayer.StarterPlayerScripts.EnviaDevice`, `StarterPlayer.StarterPlayerScripts.Data.LocalScript`, `ServerScriptService.services.*`.

## Funcionamento

### Servidor

No servidor não existe um "main" único: o Roblox executa **todos os `Script` irmãos em paralelo**, cada um em sua própria thread, sem ordem garantida entre eles. O que dá alguma ordem é o uso de `WaitForChild`/eventos dentro de cada script, não uma orquestração central.

Pontos de entrada confirmados:

| Script | O que faz ao iniciar |
|---|---|
| `KnitServer` | `require(Packages.Knit)` → `Knit.AddServices(ServerScriptService.services)` → `Knit.Start():catch(warn)`. O `AddServices` do Knit ignora qualquer filho que não seja `ModuleScript` (verificado no próprio pacote), então só entram `MoneyService`, `PatenteService` e `GamepassesService`. |
| `services.SegurarService` | Script avulso (não é serviço Knit, apesar da pasta): conecta `Eventos.SegurarEvent`, cria `holding`/`heldBy`, envia webhook. |
| `services.KillLogService` | Script avulso: conecta `Humanoid.Died` de cada personagem, envia embed ao Discord e alimenta o `KillFeedEvent`. |
| `Economia` | `PlayerAdded` → carrega DataStore `PlayerData` e cria `Economia` (`Dinheiro`), `VIP`, `2xMoney`, `Radio`, `AutoEquip`. `PlayerRemoving`/`BindToClose` salvam. |
| `LS` | `PlayerAdded` → cria `leaderstats` (`Patente`, `Divisão`, `Subdivisão`, `Curso`, `Dispositivo`), consulta a API externa de patente/divisão, define `plr.Team`, entrega ferramentas. Também trata `Eventos.EnviarDevice`. |
| `ACS_Server` | Define `StarterPlayer.CharacterWalkSpeed`, conecta todos os remotes do `ACS_Engine.Events` (dano, equipar, granada, porta, etc.), aplica blacklist/idade e `SetupCharacter` em cada `CharacterAdded`. |
| `PrivateServerService` | Cria `ReplicatedStorage.PrivateServer.Events.CreateServer/JoinServer` se não existirem; conecta `MemoryStore` (fora do Studio), teleporte e webhook de treinamento. |
| `CodigosService` | Cria `Eventos.ResgataCode` e `Eventos.CodeResult`; carrega DataStore `CodigosUsados_v1` por jogador. |
| `KaliShopService` | Cria `Eventos.CompraArmaKali` e `Eventos.CompraArmaKaliResult`; processa compras de armas do NPC Kali. |
| `RecrutamentoChatService` | Cria `ReplicatedStorage.RecrutamentoChatGate` (`RemoteFunction`) e valida quem pode usar o chat de recrutamento. |
| `ArmarioService` | Conecta `Eventos.ArmarioEvent`; cria/usa `Eventos.TriggerAutoEquip` (`BindableEvent`); DataStore `AutoEquip_v2`. |
| `PrisaoServer`, `HeistJoalheriaV2`, `TorreServer`, `ViagemRapidaServer`, `Billboard`, `BankSystemServer`, `portaconfig`, `RopeDamper`, `AdminService`, `CDA Revision AC`, `SoftShutdown`, `RecrutamentoChatService`, `Gamepasses.Launch`, `Gamepasses.radioconfig`, `MainMenuService`, `Script` | Cada um inicializa independentemente; `Script` é apenas `print("Hello world!")`. |
| `CDA Revision AC` | Conecta `Eventos.Ok` (banimento manual) e, em `PlayerAdded`, após 5 s, lê `plr.Banned` — valor que **nenhum script do jogo cria** (ver [[Fluxo de Dados]]). |

`Knit.Start()` só chama `KnitStart()` dos serviços depois que todos foram adicionados; é a única ordenação explícita do projeto.

### Cliente

1. `StarterPlayerScripts` é copiado para o PlayerScripts uma única vez por sessão; `StarterCharacterScripts` é copiado a cada personagem.
2. Os 18 `LocalScript`s de `StarterPlayerScripts` rodam em paralelo. Os centrais:
   - `LoadingUI` cria a `ScreenGui` "MainMenu", desabilita a mochila (`StarterGui:SetCoreGuiEnabled(Backpack, false)`), anima a barra até 90%, **espera `leaderstats.Patente` sair de `"CARREGANDO..."`** (com `WaitForChild` de 15 s para cada nível), completa 91–100%, dispara `LoadingFinished:FireServer()` (uma única vez) e mostra os botões PLAY/CRÉDITOS.
   - `Data.LocalScript` detecta mobile, cria o `BoolValue` `OnMobile` e **reparenta a si mesmo para dentro dele** (`script.Parent = OnMobile`) — depois disso a pasta `Data` do cliente contém apenas o `OnMobile`.
   - `EnviaDevice` espera 2 s e dispara `Eventos.EnviarDevice:FireServer("M"/"P"/"C")`, que o `LS` traduz em ícone no `leaderstats.Dispositivo` (📱 💻 🎮).
   - `Client` é apenas `print("Hello world, from client!")`.
   - Os demais montam UI/interfaces (ver [[Cliente e Servidor]] e [[Catálogo de Arquivos]]).
3. `StarterGui`: cada `ScreenGui` é clonado no spawn; os `LocalScript`s associados rodam então (Prancheta, Armário, Loja, Rádio, Torre, Viagem Rápida, Economia, Configurações, KillFeed, Cursor, MobileOptimizer).
4. `StarterCharacterScripts.ACS_Client.ACS_Framework` (2.846 linhas) roda a cada personagem e é o lado cliente da engine de armas; `FX` cuida de efeitos.

### Ordem de carregamento do jogador (linha do tempo)

```mermaid
sequenceDiagram
    participant R as Roblox
    participant S as Servidor (scripts)
    participant C as Cliente (LoadingUI)
    participant API as API externa
    R->>S: PlayerAdded
    S->>S: Economia: cria Economia/VIP/2xMoney/Radio e carrega DataStore
    S->>S: LS: cria leaderstats (Patente=CARREGANDO...)
    S->>API: GET /patente e /div/divisao (HttpService)
    API-->>S: patente e divisão
    S->>S: LS: plr.Team = time; DaItem entrega ferramentas
    S->>S: PatenteService/GamepassesService: preparados para LoadingFinished
    R->>C: StarterPlayerScripts e StarterGui executam
    C->>C: espera leaderstats.Patente ~= CARREGANDO...
    C->>S: LoadingFinished:FireServer()
    S->>S: PatenteService: farda + arma + TriggerAutoEquip
    S->>S: GamepassesService: revalida VIP
    C->>C: exibe PLAY
    C->>S: MainMenuEvent:FireServer("Play")
    S->>S: MainMenuService: LoadCharacter (debounce 4 s)
```

### Estados e eventos que mudam a inicialização
- **Personagem criado** (`CharacterAdded`) → `SetupCharacter` do `ACS_Server` (ragdoll, tag de time, listeners de Tool), `PatenteService` (farda/arma quando não-civil), `GamepassesService` (VIP).
- **`Team` alterado** → `PatenteService` reaplica farda/arma (cobre a patente que chega depois do avatar).
- **`LoadingFinished`** → patente/arma/VIP entregues.
- **`MainMenuEvent("Play")`** → novo `LoadCharacter` (o personagem inicial é substituído; *inferido*: o menu cobre o spawn inicial até o clique).

## Dependências
- **Módulos utilizados:** `ReplicatedStorage.Packages.Knit` (servidor e cliente), `ServerScriptService.TextSafety` (módulo de validação), `ReplicatedStorage.CodigosModule` (códigos de recompensa), `ReplicatedStorage.PrivateServer.Config`.
- **Eventos recebidos:** `LoadingFinished` (servidor), `MainMenuEvent` (servidor), `EnviarDevice` (servidor), `ArmarioEvent`, `AdminEvent`, `SegurarEvent`, `RadioAction`, `KillFeedEvent`, `ViagemRapidaEvent`, `TorreEvent`, `PrisaoRemotes.*`.
- **Dados consumidos:** `leaderstats.Patente` (cliente), `Economia.Dinheiro`, `VIP`, `2xMoney`, `Radio`, `AutoEquip`, `Banned` (referenciado e inexistente).
- **Dados produzidos:** os mesmos objetos acima + remotes criados em runtime (`ResgataCode`, `CodeResult`, `CompraArmaKali`, `CompraArmaKaliResult`, `RecrutamentoChatGate`, `TriggerAutoEquip`, `PrivateServer.Events.*`).

## Integrações
- **Sistemas relacionados:** ACS (combate), economia, patente/times, gamepasses, armário, menu principal, servidor privado, prisão, heist, torres, viagem rápida.
- **Como se comunicam:** remotes em `ReplicatedStorage` + valores replicados por jogador + atributos (`ACS_Client`: `Surrender`, `DragPlayer`, `Dragging`, `Collapsed`; `Player`: `Config_AutoJJS`).
- **O que acontece se uma dependência falhar:**
  - API de patente fora do ar → `puxapat` retorna `"[C]"` e `dadivisao` retorna `"N/A"`; o jogador fica Civil e **não recebe** Prancheta/Segurar/Recrutamento (caminho confirmado no código do `LS`).
  - `leaderstats` não criado → `LoadingUI` segue após os timeouts de 15 s.
  - `Patente` presa em `"CARREGANDO..."` → `LoadingUI` fica em loop `while` sem timeout máximo; o menu nunca aparece.
  - `plr.Banned` inexistente → erro dentro do handler de `CDA Revision AC` (o `Eventos.Ok` continua conectado, pois a conexão acontece antes).

## Implementação
- **Funções importantes:** `KnitServer` (bootstrap), `LoadingUI.notifyLoadedOnce`/`showMenu`, `MainMenuService.menuEvent.OnServerEvent`, `PatenteService.KnitStart`, `GamepassesService.KnitStart`, `LS.PlayerAdded` / `DaItem`.
- **Variáveis relevantes:** `notifiedLoaded`, `playPressed` (LoadingUI); `playerLoaded` (PatenteService/GamepassesService); `resetDebounce` (MainMenuService).
- **Regras de negócio observadas:** só entra no mundo após o clique em PLAY; a barra de loading espera a patente da API; farda/arma são dadas após o loading.
- **Limitações conhecidas:** sem timeout no loop da patente; inicialização sem orquestração (ordem depende de `WaitForChild`); `CDA Revision AC` quebrado por `plr.Banned` ausente.

## Estado
**Completo** para o fluxo de inicialização principal (servidor, cliente, jogador). O comportamento interno de cada subsistema (ACS, prisão, heist) é coberto pelos documentos de sistema.

## Rastreabilidade
- `ServerScriptService.KnitServer` → `Knit.AddServices(...)` / `Knit.Start():catch(warn)`.
- `ReplicatedStorage.Packages.Knit.KnitServer` → `AddServices` → `if not v:IsA("ModuleScript") then continue end` (Scripts da pasta `services` são ignorados pelo Knit).
- `StarterPlayer.StarterPlayerScripts.LoadingUI` → `loadingFinished:FireServer()` / `menuEvent:FireServer("Play")` / `while patente.Value == "CARREGANDO..." do task.wait(0.1) end`.
- `ServerScriptService.MainMenuService` → `menuEvent.OnServerEvent` → `player:LoadCharacter()` com `resetDebounce` de 4 s.
- `ServerScriptService.LS` → `Players.PlayerAdded:Connect(...)` → `puxapat`, `datime`, `dadivisao`, `buscarDadoPerfil`, `DaItem`.
- `ServerScriptService.services.PatenteService` → `loadingFinished.OnServerEvent` → `BotaFarda` + `DaArma`.

## Links
[[Visão Geral]] · [[Cliente e Servidor]] · [[Fluxo de Dados]] · [[Dependências]] · [[Arquitetura Geral]] · [[Catálogo de Arquivos]] · [[Glossário]]
