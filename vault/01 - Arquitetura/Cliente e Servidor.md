---
tags: [arquitetura, cliente-servidor]
status: analisado
---

# Cliente e Servidor

## Identificação
- **Objetivo:** descrever a fronteira cliente/servidor do EB: o que roda em cada lado, como se comunicam e onde está a autoridade.
- **Localização (instâncias):** `ServerScriptService`, `ServerStorage` (servidor); `StarterPlayer`, `StarterGui`, `StarterPack` (cliente); `ReplicatedStorage` (compartilhado).
- **Arquivos/scripts envolvidos:** 26 scripts no `ServerScriptService`, 20 em `StarterPlayer`, 19 em `StarterGui`, 2 em `StarterPack`, 1 em `ServerStorage`, 13 em `ReplicatedStorage`, 89 em `Workspace`. Ver [[Catálogo de Arquivos]].

## Funcionamento

### O que roda no servidor
- Toda a lógica de mundo e economia: `Economia`, `LS`, `ArmarioService`, `AdminService`, `PrisaoServer`, `HeistJoalheriaV2`, `TorreServer`, `ViagemRapidaServer`, `CodigosService`, `KaliShopService`, `PrivateServerService`, `Billboard`, `portaconfig`, `RopeDamper`, `BankSystemServer`, `SoftShutdown`, `MainMenuService`, `RecrutamentoChatService`, `CDA Revision AC`.
- Os serviços Knit `MoneyService`, `PatenteService`, `GamepassesService` (via `KnitServer`).
- A engine de armas no lado servidor: `ACS_Server` (validação de dano, equipamentos, granadas, portas) e `services.KillLogService`/`services.SegurarService`.
- `ServerStorage` (não replicado): `Prisão` (Tool), `Jammer` (Tool), `RBX_ANIMSAVES` (animations de NPCs).

### O que roda no cliente
- 18 `LocalScript`s em `StarterPlayerScripts`: UI, loading, menu, entrada do ACS, clientes de prisão/heist/privado/PIX, admin bar, anti-cheat, mobile, áudio, câmera de morte, hover universal, AutoJJS, detecção de dispositivo.
- `StarterCharacterScripts.ACS_Client`: `ACS_Framework` (engine de tiro/aim/animação do lado cliente) e `FX`.
- 19 `LocalScript`s em `StarterGui`: cada `ScreenGui` (Prancheta, Armário, Loja, Rádio, Torre, Viagem Rápida, Economia, Configurações, KillFeed, Cursor, MobileOptimizer).
- 9 `LocalScript`s de HUD dentro de `ReplicatedStorage.ACS_Engine.HUD` (CombatLog, GPS, FomeSede, Main, InteractionMenu, AttachmentList, Stances, botões mobile).
- As ferramentas de RP carregam `LocalScript`s próprios: `Gd.Prancheta`, `Gd.Segurar`, `Gd.Recrutamento`, `StarterPack.Continência`, `StarterPack.Descansar`, `ServerStorage.Prisão.ToolClient`.

### O que é compartilhado
`ReplicatedStorage` replica para todos: pacotes (`Packages`), a engine ACS (`ACS_Engine`), os remotes (`Eventos`, `PrisaoRemotes`, `LoadingFinished`, `TorreEvent`), as ferramentas (`Gd`, `Armas`) e as fardas/acessórios (`Character`).

### Canais de comunicação

| Canal | Endereço | Uso |
|---|---|---|
| RemoteEvents de gameplay | `ReplicatedStorage.Eventos` (22, ex.: `ArmarioEvent`, `AdminEvent`, `SegurarEvent`, `RadioAction`, `KillFeedEvent`, `ViagemRapidaEvent`, `EnviarDevice`, `MainMenuEvent`, `Heist_*`) | comandos de cliente → servidor e feedback servidor → cliente |
| RemoteFunctions de sistema | `Eventos.Check`, `Eventos.ID`, `PrisaoRemotes.*`, `PrivateServer.Events.CreateServer/JoinServer` | pedidos com resposta |
| Remotes do ACS | `ReplicatedStorage.ACS_Engine.Events` (21: `Damage`, `Equip`, `Grenade`, `DoorEvent`, `Atirar`, `HitEffect`, `Stance`, `Suppression`, `Whizz`, `HeadRot`, `ServerBullet`, `SVLaser`, `SVFlash`, `Refil`, `Squad`, `Surrender`, `Drag`, `Breach`, `AcessId`, `CombatLog`, `GunStance`; + `NVG` BindableEvent) | combate e sincronização de armas |
| Remotes de prisão | `ReplicatedStorage.PrisaoRemotes`: `AbrirGUI`, `ConfirmarPrisao`, `CancelarPrisao`, `UpdateCountdown`, `LiberarPreso`, `SolicitarAlvo` | sistema de prisão |
| Remotes de servidor privado | `PrivateServer.Events` (criado em runtime pelo `PrivateServerService`) | criar/entrar em servidor reservado |
| Remotes criados em runtime | `Eventos.ResgataCode`, `Eventos.CodeResult`, `Eventos.CompraArmaKali`, `Eventos.CompraArmaKaliResult`, `ReplicatedStorage.RecrutamentoChatGate` | códigos, loja Kali, gate de chat |
| BindableEvent | `Eventos.TriggerAutoEquip` (criado pelo `ArmarioService`) | servidor → servidor (patente avisa armário) |
| Estado replicado por jogador | `leaderstats` (`Patente`, `Divisão`, `Subdivisão`, `Curso`, `Dispositivo`), `Economia.Dinheiro`, `VIP`, `2xMoney`, `Radio`, `AutoEquip` | UI e serviços leem direto |
| Atributos | `ACS_Client`: `Surrender`, `DragPlayer`, `Dragging`, `Collapsed`; `Player`: `Config_AutoJJS`; ferramentas: `owner`, `WasMassless`, `WasCanCollide` | estado leve sem remote |

### Autoridade (quem manda)
- **Servidor:** dinheiro (`Economia` salva, `MoneyService` altera, `KaliShopService`/`CodigosService` validam), times (`LS`/Admin), ferramentas, dano (`ACS_Server` valida `Damage` com código de permissão `ACS_0.."-"..UserId`), prisão, heist, viagem rápida, servidor privado.
- **Cliente (assumida pelo servidor):** posição do personagem, inputs de tiro (o servidor reenvia para os outros clientes), abertura de GUIs, seleção de alvo de `Segurar`.
- Observações de fronteira: vários eventos do ACS são *relays* (`HitEffect`, `Atirar`, `HeadRot`, `ServerBullet`, `SVLaser`, `SVFlash`, `GunStance` apenas reenviam o que o cliente mandou); o `SegurarEvent` aceita uma entidade-alvo vinda do cliente. Detalhamento de segurança em [[Autoridade do Servidor]] e [[Vulnerabilidades Potenciais]].

```mermaid
flowchart LR
    subgraph SRV["Servidor autoritativo"]
        LS["LS / Teams / leaderstats"]
        ECO["Economia + MoneyService"]
        ACS_S["ACS_Server"]
        PRIS["PrisaoServer"]
        HEIST["HeistJoalheriaV2"]
        PS["PrivateServerService"]
    end
    subgraph REP["ReplicatedStorage (compartilhado)"]
        EV["Eventos (22+)"]
        ACSE["ACS_Engine.Events (21)"]
        PSR["PrisaoRemotes (6)"]
        PSTATE["Valores por jogador: leaderstats, Economia, VIP..."]
    end
    subgraph CLI["Cliente"]
        LOAD["LoadingUI / MainMenu"]
        ACS_C["ACS_Framework + ACS_EventHandler"]
        GUIS["GUIs: Prancheta, Armário, Loja, Rádio, Prisão, Heist, PIX..."]
    end
    LS --> PSTATE
    ECO --> PSTATE
    PSTATE --> GUIS
    GUIS <--> EV
    ACS_C <--> ACSE
    ACS_S <--> ACSE
    PRIS <--> PSR
    HEIST <--> EV
    PS <--> EV
    LOAD <--> EV
```

## Dependências
- **Módulos utilizados:** `Packages.Knit` (servidor/cliente), `ACS_Engine.GameRules.Config`, `ACS_Engine.Modules.*`, `TextSafety` (servidor), `CodigosModule`.
- **Eventos recebidos/enviados:** listados na tabela acima.
- **Dados consumidos/produzidos:** objetos por jogador listados acima; persistência em [[Fluxo de Dados]].

## Integrações
- **Sistemas relacionados:** ACS, economia, times/patente, prisão, heist, servidor privado, UI.
- **Como se comunicam:** RemoteEvents/RemoteFunctions (inclusive criados em runtime), BindableEvents, valores replicados e atributos.
- **O que acontece se a dependência falhar:** se `ReplicatedStorage.Eventos` faltar, os scripts ficam em `WaitForChild` indefinidamente (ex.: `MainMenuService`, `LS`); se o servidor não responder a um pedido de GUI, o cliente fica sem feedback (ex.: `PrivateServerClient` depende das RemoteFunctions criadas pelo `PrivateServerService`).

## Implementação
- **Estruturas de dados:** tabelas de debounce/cooldown por jogador no servidor (`resetDebounce`, `playerLoaded`, `holding`, `heldBy`, `lastAction`); estado de UI no cliente.
- **Regras de negócio:** cliente nunca recebe o `accessCode` de servidor privado (só o shortCode); validações de texto e rate limit centralizadas em `ServerScriptService.TextSafety`.
- **Limitações conhecidas:** múltiplos canais de remotes dispersos (4 famílias + remotes dinâmicos); parte dos eventos ACS apenas retransmite dados do cliente; estado do jogador espalhado por vários objetos em vez de um perfil único.

## Estado
**Completo** para o mapa de fronteira e canais. A análise de segurança de cada remote é dos documentos de segurança.

## Rastreabilidade
- `ServerScriptService.MainMenuService` → `menuEvent.OnServerEvent`.
- `ServerScriptService.ACS_Server` → `Evt.Damage.OnServerInvoke = Damage` e `Evt.HitEffect.OnServerEvent:Connect(...FireAllClients...)`.
- `ServerScriptService.PrivateServerService` → `getOrCreateRemote("RemoteFunction", "CreateServer"/"JoinServer")` e `teleportOptions.ReservedServerAccessCode`.
- `StarterPlayer.StarterPlayerScripts.LoadingUI` → `loadingFinished:FireServer()`.

## Links
[[Visão Geral]] · [[Inicialização]] · [[Fluxo de Dados]] · [[Dependências]] · [[Arquitetura Geral]] · [[RemoteEvents]] · [[RemoteFunctions]] · [[ACS Framework]] · [[Catálogo de Arquivos]]
