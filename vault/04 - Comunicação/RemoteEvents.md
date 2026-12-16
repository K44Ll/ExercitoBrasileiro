---
tags: [comunicação, remotes, rede]
status: analisado
---

# RemoteEvents

## Identificação
- **Objetivo:** inventariar todos os `RemoteEvent` do jogo e documentar quem dispara, quem escuta, argumentos, validações e efeitos.
- **Localização (instâncias):** `ReplicatedStorage.LoadingFinished`, `ReplicatedStorage.TorreEvent`, `ReplicatedStorage.Eventos` (21), `ReplicatedStorage.PrisaoRemotes` (6), `ReplicatedStorage.ACS_Engine.Events` (18). Total confirmado no DataModel Edit: **47 RemoteEvents**.
- **Arquivos/scripts envolvidos:** `ServerScriptService.ACS_Server`, `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework`, `StarterPlayer.StarterPlayerScripts.ACS_EventHandler`, `ReplicatedStorage.ACS_Engine.HUD.StatusUI.Main`, `ServerScriptService.AdminService`, `ServerScriptService.ArmarioService`, `ServerScriptService.PrisaoServer`, `ServerScriptService.TorreServer`, `ServerScriptService.ViagemRapidaServer`, `ServerScriptService.HeistJoalheriaV2`, `ServerScriptService.PrivateServerService`, `ServerScriptService.CodigosService`, `ServerScriptService.KaliShopService`, `ServerScriptService.MainMenuService`, `ServerScriptService.services.SegurarService`, `ServerScriptService.services.PatenteService`, `ServerScriptService.services.GamepassesService`, `ServerScriptService.Gamepasses.radioconfig`, `ServerScriptService.services.KillLogService`, `ServerScriptService.LS`, `ServerScriptService.CDA Revision AC`, `StarterPlayer.StarterPlayerScripts.LoadingUI`, `StarterPlayer.StarterPlayerScripts.EnviaDevice`, `StarterPlayer.StarterPlayerScripts.PrisaoClient`, `StarterPlayer.StarterPlayerScripts.HeistClientSystem`, `StarterPlayer.StarterPlayerScripts.PixClientSystem`, `StarterGui.Armario-Armario.bg.UI.LocalScript`, `StarterGui.TorreUI.TorreClient`, `StarterGui.ViagemRapidaGUI.MainFrame.ViagemRapidaClient`, `StarterGui.RadioGUI.GUI_RADIO.LocalScript`, `StarterGui.EconomiaGUI.MainScript`, `ServerStorage.Prisão.ToolClient`.
- **Método:** varredura do DataModel (`search_game_tree` por classe), `script_grep` de `FireServer`, `FireClient`, `FireAllClients`, `OnServerEvent`, `OnClientEvent`, leitura integral dos scripts listados e consulta pura via `execute_luau`.

> Convenção: "cliente" = qualquer jogador, inclusive explorador. Em Roblox, o cliente é totalmente controlável; toda validação marcada como "nenhuma" significa que o servidor aceita o que o cliente enviar.

## Funcionamento

### 1. ACS_Engine.Events (combate) — `ReplicatedStorage.ACS_Engine.Events`

| Caminho | Quem dispara | Quem escuta | Argumentos | Validações no servidor | Efeitos |
|---|---|---|---|---|---|
| `Atirar` | Cliente `ACS_Framework` (`Evt.Atirar:FireServer(WeaponTool, Suppressor, FlashHider)`) | Servidor `ACS_Server` → `FireAllClients` → `ACS_EventHandler` | Arma (Tool), Suppressor (bool), FlashHider (bool) | **Nenhuma** | Relay de som/faísca do cano para todos os clientes |
| `ServerBullet` | Cliente `ACS_Framework` (`Evt.ServerBullet:FireServer(Origin, Direction, WeaponData, ModTable)`) | Servidor `ACS_Server` → `FireAllClients` → `ACS_EventHandler` | Origin (Vector3), Direction (Vector3), WeaponData (tabela), ModTable (tabela) | Filtra `nan`/`inf` apenas via `tostring` de Origin/Direction | Cria projétil visual local em todos os clientes com impulso `Direction * WeaponData.MuzzleVelocity * ModTable.MuzzleVelocity` |
| `HitEffect` | Cliente `ACS_Framework` (2 chamadas: hit e ao acertar alvo distante) | Servidor `ACS_Server` → `FireAllClients` → `ACS_EventHandler` | Position (Vector3), HitPart (Instance), Normal (Vector3), Material (Enum), Settings (tabela) | **Nenhuma** | Efeito de impacto (partículas/sons) em todos os clientes |
| `GunStance` | Cliente `ACS_Framework` (9 chamadas) | Servidor `ACS_Server` → `FireAllClients` → `ACS_EventHandler` | stance (número), Data (tabela com CFrames `SV_RightArmPos`, `RightAim`, etc.) | **Nenhuma** | Tweens de braços do personagem de quem atirou, na visão de todos |
| `Stance` | Cliente `ACS_Framework` (`Stance:FireServer(Stances, Virar)`) | Servidor `ACS_Server` | Stance (número), Virar (-1, 0, 1) | Verifica personagem vivo, `ACS_Client` e juntas `RootJoint`, ombros e quadris | Anima juntas do próprio personagem via Tween (`C1`) |
| `SVLaser` | Cliente `ACS_Framework` (3 chamadas) | Servidor `ACS_Server` → `FireAllClients` → `ACS_EventHandler` | Position (Vector3/nil), Modo (1/2), Cor (Color3), IRmode (bool), Arma (Tool) | **Nenhuma** | Cria/atualiza/apaga `Part` de laser em `ACS_WorkSpace.Server` para todos |
| `SVFlash` | Cliente `ACS_Framework` | Servidor `ACS_Server` → `FireAllClients` → `ACS_EventHandler` | Arma (Tool), Mode (bool) | **Nenhuma** | Liga/desliga luz de lanterna da arma do jogador para todos |
| `HeadRot` | Sem emissor legítimo encontrado no código | Servidor `ACS_Server` → `FireAllClients` → `ACS_EventHandler` | CF (CFrame) | **Nenhuma** | Relay de CFrame; qualquer cliente pode disparar |
| `Surrender` | Cliente `StatusUI.Main` (`Evt.Surrender:FireServer(nil/Target)`) | Servidor `ACS_Server` | Victim (Player/nil) | Verifica personagens e `ACS_Client` | Alterna atributo `Surrender` em `ACS_Client`; se `Victim`, limpa o atributo do outro jogador |
| `Whizz` | Cliente `ACS_Framework` | Servidor `ACS_Server` → `FireClient(Victim)` | Victim (qualquer Instance) | **Nenhuma** | Toca som de "whizz" no cliente da vítima |
| `Suppression` | Cliente `ACS_Framework` | Servidor `ACS_Server` → `FireClient(Victim, Mode, Intensity, Time)` | Victim, Mode, Intensity, Time | **Nenhuma** | Efeito de supressão/ear-ring na vítima; `Time` arbitrário |
| `Squad` | Cliente `StatusUI.Main` | Servidor `ACS_Server` | SquadName (string), SquadColor (enviado mas ignorado) | `type == string`, whitelist `Alpha/Bravo/Charlie/Delta/""`, rate limit 30 s | Define `SquadName`/`SquadColor` em `ACS_Client.FireTeam` |
| `CombatLog` | Servidor `ACS_Server` (comando `/acslog`) | Cliente `ACS_EventHandler` | CombatLog (tabela de strings) | Servidor autoriza apenas criador/grupo dono ou Studio | Popula HUD de combat log |
| `Equip` | Cliente `ACS_Framework` (`Evt.Equip:FireServer(Tool, 1, WeaponData, AnimData)` e `(WeaponTool, 2)`) | Servidor `ACS_Server` | Arma (Tool), Mode (1 equipar / 2 desequipar), Settings (tabela), Anim (tabela) | Confere nome da arma no personagem; `Settings`/`Anim` são tabelas do cliente usadas diretamente | Clona modelo da arma no servidor, cria `AnimBase`, welds, carrega attachments via `loadAttachment(ServerGun, Settings)` |
| `Refil` | Cliente responde a `OnClientEvent` (`Evt.Refil:FireServer(Stored, NewStored)`) | Servidor `ACS_Server` (honeypot) e cliente `ACS_Framework` | Stored (IntValue), NewStored (número) | Verifica se Args[1] é Value e Args[2] número; se sim, aciona webhook que **dá kick** | O servidor nunca emite o `OnClientEvent`; é armadilha anti-exploit |
| `Grenade` | Cliente `ACS_Framework` (`Evt.Grenade:FireServer(WeaponTool, WeaponData, cam.CFrame, cam.CFrame.LookVector, Power, SKP_02)`) | Servidor `ACS_Server` | WeaponTool, WeaponData, CFrame, LookVector, Power (número), Code (string) | Exige code `ACS_0-UserId`, `secureSettings` (tabela de arma), `Type == "Grenade"`, modelo existente | Clona granada, solda NoCollisionConstraints, posiciona em `CFrame` do cliente, aplica impulso `LookVector * Power * massa`, solta no workspace |
| `DoorEvent` | Cliente `ACS_EventHandler` (interação G) e `StatusUI.Main` (abrir/lock/lockpick) | Servidor `ACS_Server` | Door (Instance), Mode (1–4), Key (string/nil) | **Nenhuma** verificação de que `Door` pertence a `ACS_WorkSpace.Doors`, distância ou permissão | Alterna cadeado/porta; Mode 4 desbloqueia qualquer `Locked`; Mode 1 aceita `Key` enviada pelo cliente |
| `Drag` | Cliente `StatusUI.Main` | Servidor `ACS_Server` | Victim (Instance/nil) | Verifica personagem e `ACS_Client`; exige atributo `Collapsed` da vítima | Ancora o torso da vítima no colo do jogador enquanto `Dragging` |

### 2. Eventos do jogo — `ReplicatedStorage.Eventos`

| Caminho | Quem dispara | Quem escuta | Argumentos | Validações no servidor | Efeitos |
|---|---|---|---|---|---|
| `Ok` | Cliente `ACS_Framework` (detector local de `BodyGyro`/`BodyVelocity`) | Servidor `CDA Revision AC` | nenhum | **Nenhuma** | Tenta `plr.Banned.Value = true` e `Kick`; `Banned` não existe no DataModel → erro em tempo de execução |
| `ID` | Nenhum emissor cliente encontrado (nenhum `ID:FireServer` existe; fallback legado sem uso) | Servidor `radioconfig` | id (string/número) | Valida dígitos e tamanho; rate limit 30 s | Troca `SoundId` do rádio do jogador |
| `ArmarioEvent` | Cliente `Armario UI` (`Equip`, `Add`, `Sync`) | Servidor `ArmarioService` | action (string), data (string/nil) | Nome do acessório validado contra pastas do time; debounce 0,5 s | Equipa acessório, altera auto-equip, responde `FireClient("Result", payload)` |
| `AdminEvent` | Cliente `AdminBarClient` | Servidor `AdminService` | command, targetName, extra | `isAdmin` (IDs fixos), regex `^[a-z]+$`/`^[%w_]+$`, whitelist de comandos, cooldown 30 s | kick/ban/team/kill/heal/to/goto/bring/speed/jump/freeze/thaw |
| `EnviarDevice` | Cliente `EnviaDevice` | Servidor `LS` | device ("M"/"P"/"C") | Whitelist `{M,P,C}` | Escreve emoji em `leaderstats.Dispositivo` |
| `MainMenuEvent` | Cliente `LoadingUI` | Servidor `MainMenuService` | action ("Play") | Só aceita "Play"; debounce 4 s | `player:LoadCharacter()` |
| `SegurarEvent` | Cliente Tool `Segurar` | Servidor `SegurarService` | action ("Toggle"), targetEntity (Player/Model) | **Nenhuma** permissão, distância ou exigência da tool | Solda alvo ao HRP do jogador, zera WalkSpeed/JumpPower, `PlatformStand`, massa e colisão |
| `RadioAction` | Cliente `GUI_RADIO` | Servidor `radioconfig` | action ("Play"/"Pause"/"Volume"/"Speed"/"Hide"/"Show"), value | Play: tipo string/número, só dígitos, ≤20, rate limit 30 s. Demais: sem rate limit | Controla o `Sound` do rádio do próprio jogador |
| `KillFeedEvent` | Servidor `KillLogService` (`FireAllClients`) | Cliente `KillFeedClient` | string com RichText | Servidor gera o texto a partir de nomes/patentes | Exibe kill feed |
| `ViagemRapidaEvent` | Cliente `ViagemRapidaClient` | Servidor `ViagemRapidaServer` | destinoName | Bloqueia Civis; valida `ExclusiveTeam`; bloqueia 15 s após dano | Teleporta o personagem para `destinoPart.CFrame + 4` |
| `Heist_HackStart` | Servidor `HeistJoalheriaV2` | Cliente `HeistClientSystem` | nenhum | — | Abre minigame de anagrama |
| `Heist_HackSubmit` | Cliente `HeistClientSystem` | Servidor `HeistJoalheriaV2` | success (boolean) | **Nenhuma** além de `state.isRobberyActive` | Se `true`, destranca a porta de aço e habilita quebra de vidros |
| `Heist_BuyJammer` | Cliente `HeistClientSystem` | Servidor `HeistJoalheriaV2` | nenhum | Saldo ≥ 2000 | Deduz dinheiro e dá Jammer (deduz antes de checar se o item existe) |
| `Heist_SellJewels` | Cliente `HeistClientSystem` | Servidor `HeistJoalheriaV2` | nenhum | Usa atributo `Joias` do servidor | Zera `Joias`, soma `math.random(1000,3000)` por joia ao dinheiro |
| `Heist_Alarm` | Servidor | Cliente | bool | — | Liga/desliga sirene local |
| `Heist_HUD` | Servidor | Cliente | ("Start"/"Stop"/"Update", n) | — | Mostra/atualiza HUD de joias |
| `Heist_Notification` | Servidor | Cliente | string | — | Notificação |
| `Heist_BuyFAL` | Cliente `HeistClientSystem` | Servidor `HeistJoalheriaV2` | nenhum | Saldo ≥ 2000 e arma existente | Deduz dinheiro e dá FN FAL |
| `LoadingFinished` (fora de Eventos) | Cliente `LoadingUI` | Servidores `PatenteService`, `GamepassesService` | nenhum | **Nenhuma** | Entrega farda/arma, aplica VIP, dispara `TriggerAutoEquip` |
| `TorreEvent` (fora de Eventos) | Cliente `TorreClient` (`"Start", t`) | Servidor `TorreServer` (e servidor → cliente `"OpenGui"`) | ("Start", duração) / ("OpenGui", nome) | Exige `courseEditing[plr]` definido por ProximityPrompt e patente não proibida. `duration` sem clamp; sem rate limit | Inicia cronômetro de prova e conecta `Touched` na parte final |

### 3. Prisão — `ReplicatedStorage.PrisaoRemotes`

| Caminho | Quem dispara | Quem escuta | Argumentos | Validações no servidor | Efeitos |
|---|---|---|---|---|---|
| `SolicitarAlvo` | Cliente Tool `Prisão` | Servidor `PrisaoServer` | alvo (Player **ou Model**) | Exige `isOficial` (patente); **não** valida distância nem tipo Player | Abre GUI de prisão no oficial |
| `ConfirmarPrisao` | Cliente `PrisaoClient` | Servidor `PrisaoServer` | motivo (string), tempoMinutos (número/string) | `isOficial`, alvo pendente, `ValidateFreeText` ≤100, `FilterForUser`, cooldown 30 s, `tonumber` + clamp 1–60 min | Teleporta o alvo para a cela e inicia contagem |
| `CancelarPrisao` | Cliente `PrisaoClient` | Servidor `PrisaoServer` | nenhum | Exige `isOficial` | Limpa a pendência do oficial |
| `AbrirGUI` | Servidor | Cliente | nomeAlvo (string), userId (número) | — | Abre formulário |
| `UpdateCountdown` | Servidor | Cliente | tempo, motivo, nomeOficial, celaIndex | — | Atualiza HUD do preso |
| `LiberarPreso` | Servidor | Cliente | nenhum | — | Fecha a HUD do preso |

### RemoteEvents órfãos (sem nenhuma referência no código)
`Eventos.AbreUIs`, `Eventos.JoalheriaAlarme`, `Eventos.Heist_BreakGlass`. Confirmado por varredura do `Source` de todos os scripts: nenhuma ocorrência desses nomes. Provavelmente legado de versões anteriores (**inferido**).

### RemoteEvents criados em tempo de execução (não existem no Edit)
| Caminho | Criado por | Emissor / receptor | Contrato |
|---|---|---|---|
| `Eventos.ResgataCode` | `CodigosService` | Cliente `EconomiaGUI` → servidor | código (string) |
| `Eventos.CodeResult` | `CodigosService` | Servidor → cliente | (sucesso: bool, mensagem: string, status?: string) |
| `Eventos.CompraArmaKali` | `KaliShopService` | **Nenhum emissor encontrado** | weaponName (string) |
| `Eventos.CompraArmaKaliResult` | `KaliShopService` | Servidor → cliente | (sucesso: bool, mensagem: string) |
| `Eventos.TriggerAutoEquip` | `ArmarioService` (BindableEvent) | Servidor `PatenteService` → servidor `ArmarioService` | player (Player) |
| Remotes de serviço Knit | `KnitServer`/`comm` | `ReplicatedStorage.Packages.Knit.Services.<Serviço>.RF/RE` | Ex.: `MoneyService.SendPix` (ver [[RemoteFunctions]]) |
| `PrivateServer.Events.CreateServer` / `JoinServer` | `PrivateServerService` | Cliente → servidor (RemoteFunctions) | ver [[RemoteFunctions]] |
| Remotes do HD Admin | `Workspace.HD Admin.Core.MainModule` | Sistema externo | Fora do escopo detalhado (biblioteca de terceiros) |

## Dependências
- **Dados consumidos:** instâncias do DataModel, tabelas de configuração do cliente (`ACS_Settings`, `ACS_Animations`), dinheiro em `Player.Economia.Dinheiro`, atributo `Player.Joias`, `leaderstats.Patente`.
- **Dados produzidos:** efeitos no mundo (lasers, balas, sons), alterações de atributos (`Surrender`, `Dragging`, `Joias`), movimento de personagens, estados de porta, contagem de prisão, dinheiro.

## Integrações
- **Sistemas relacionados:** [[RemoteFunctions]], [[Eventos Internos]], [[Protocolos]], [[Autoridade do Servidor]], [[Validações]], [[Vulnerabilidades Potenciais]].
- **Como se comunicam:** RemoteEvents de `ReplicatedStorage`; o servidor é o único que aplica efeitos de estado reais (dano, dinheiro, prisão), mas vários handlers apenas repassam dados do cliente para todos.

## Implementação
- **Regra de negócio observada:** eventos de "pedido" vêm do cliente; eventos de "resposta" usam `FireClient` com tags de string (`"Result"`, `"Start"`, `"Stop"`, `"Update"`, `"OpenGui"`).
- **Limitações conhecidas:** a maioria dos relays do ACS não valida tipos, tabelas, CFrames ou magnitude; vários remotes aceitam `Instance` arbitrária; não há verificação de distância em serviços de interação (prisão, segurar, portas, loja).
- **Estado:** sistema ativo e completo no que diz respeito ao inventário; porém com contratos fracos (ver [[Vulnerabilidades Potenciais]]).

## Rastreabilidade
- `ReplicatedStorage.ACS_Engine.Events.*` → varredura `search_game_tree` (47 RemoteEvents) → tabela acima.
- `ServerScriptService.ACS_Server` → `Evt.Damage.OnServerInvoke = Damage`, `Evt.DoorEvent.OnServerEvent`, `Evt.Grenade.OnServerEvent`, `Evt.Equip.OnServerEvent`.
- `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework` → `Evt.AcessId:InvokeServer(plr.UserId)`, `Evt.Damage:InvokeServer(...)`, `Evt.Atirar:FireServer(...)`.
- `ServerScriptService.Eventos` (instância) → inspeção `inspect_instance`: 22 filhos (21 RemoteEvents + `Check` RemoteFunction).

## Links
[[RemoteFunctions]] · [[Eventos Internos]] · [[Protocolos]] · [[Autoridade do Servidor]] · [[Validações]] · [[Vulnerabilidades Potenciais]] · [[Comunicação Cliente-Servidor]]
