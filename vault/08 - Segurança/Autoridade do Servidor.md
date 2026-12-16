---
tags: [segurança, autoridade, arquitetura]
status: analisado
---

# Autoridade do Servidor

Quem decide cada tipo de estado no jogo e onde essa decisão vive.

## Identificação
- **Objetivo:** avaliar se o servidor é a fonte da verdade para dinheiro, inventário, patente, prisão, dano, portas e teleportes.
- **Localização (instâncias):** `ServerScriptService` (scripts de serviço), `ReplicatedStorage.Eventos`/`PrisaoRemotes`/`ACS_Engine.Events` (remotes), `Workspace` (script de portas e de mundo).
- **Arquivos/scripts envolvidos:** `ACS_Server`, `PrisaoServer`, `AdminService`, `ArmarioService`, `Economia`, `CodigosService`, `KaliShopService`, `HeistJoalheriaV2`, `PrivateServerService`, `LS`, `services.MoneyService`, `services.SegurarService`, `TorreServer`, `ViagemRapidaServer`, `CDA Revision AC`, `ACS_Framework` (cliente).

## Funcionamento

### Quadro de autoridade
| Domínio | Fonte da verdade | Evidência | Confiança |
|---|---|---|---|
| Patente, time, divisão | Servidor (`LS`) consultando API HTTP externa | `puxapat`, `datime`, `dadivisao`; `leaderstats.Patente` criado no servidor | Servidor decide, mas depende de serviço de terceiros |
| Dinheiro | Servidor (`Economia`, `CodigosService`, `KaliShopService`, `HeistJoalheriaV2`, `MoneyService`) | `Player.Economia.Dinheiro` é IntValue server-side; clientes só leem | Server-authoritative na escrita; persistência frágil |
| Inventário/ferramentas | Servidor (`PatenteService`, `GamepassesService`, `KaliShopService`, `Heist`, `PrisaoServer`) | `Tool:Clone().Parent = Backpack/StarterGear` apenas em Scripts | Server-authoritative |
| Gamepasses | Servidor (`MarketplaceService:UserOwnsGamePassAsync`) | `GamepassesService` | Server-authoritative |
| Dano/vida | **Misto**: cliente detecta o acerto e pede; servidor calcula e aplica | `Damage`/`CalculateDMG` em `ACS_Server` | Cliente escolhe vítima, membro, distância e modificadores |
| Movimento, velocidade, pulo | **Cliente/engine** (network ownership do personagem) | Nenhum script de servidor valida WalkSpeed fora de Admin/Segurar | Client-authoritative |
| Portas e cadeados | Servidor, mas remoto sem validação | `DoorEvent` em `ACS_Server` | Cliente pede qualquer porta, modo e chave |
| Prisão | Servidor (`PrisaoServer`) | Contagem, cela, teleporte e persistência no servidor | Server-authoritative, porém gatilho sem validação de distância |
| Heist (porta/hack) | **Cliente decide sucesso** | `Heist_HackSubmit.OnServerEvent(player, success)` | Cliente diz "hackeei" e servidor destranca |
| Joias/dinheiro do heist | Servidor (atributo `Joias`) | `player:SetAttribute("Joias", ...)` | Server-authoritative |
| Teleporte rápido | Servidor (`ViagemRapidaServer`) | Checagem de time e combate | Server-authoritative (com estado de combate inferido por dano) |
| Servidores privados | Servidor (`PrivateServerService`) | `ReserveServer`, MemoryStore, validação de `trainingInfo` | Server-authoritative |
| Respawn no menu | Servidor (`MainMenuService`) | `player:LoadCharacter()` após debounce de 4 s | Qualquer cliente pode pedir |
| Admin | Servidor (`AdminService`) | `isAdmin`, whitelist de comandos, cooldown | Server-authoritative |
| Rendição/laser/efeitos/anim | Cliente → servidor apenas repassa | relays do ACS | Cliente controla |
| Rádio (asset de áudio) | Cliente escolhe o ID; servidor valida formato e aplica | `RadioAction` | Cliente escolhe o asset |
| Dispositivo (mobile/PC/console) | Cliente informa | `EnviarDevice` → `LS` | Cliente informa, servidor valida whitelist |
| Anti-cheat | Cliente (detectores locais) | `AntiCheatClient`, `CDA Revision AC`, detector de fly do `ACS_Framework` | Client-side; contornável e parcialmente quebrado |

### Análise
- **Prática correta dominante:** dinheiro, ferramentas, times, gamepasses e estado de prisão são escritos apenas no servidor. Não foi encontrado nenhum caso de o servidor ler um valor de dinheiro/patente setado pelo cliente.
- **Violação estrutural no combate:** o servidor nunca reconstrói o tiro (raycast/latência/visibilidade). Ele confia na vítima e na tabela de modificadores enviadas pelo cliente. O "código de acesso" não é segredo (ver [[RemoteFunctions]]).
- **Violação em portas:** `DoorEvent` não confere se a porta pertence à pasta de portas do ACS, nem distância, nem permissão; o modo 4 desbloqueia qualquer `Locked`.
- **Violação no heist:** o resultado do minigame de hack é um booleano do cliente.
- **Movimento:** sendo o personagem de propriedade de rede do cliente, speed/fly só são barrados por sistemas client-side (inúteis contra explorador) ou HD Admin.
- **Estado de combate:** `ViagemRapidaServer` e o cliente inferem combate por `HealthChanged`; um cliente pode simplesmente não sofrer dano localmente? O dano real é aplicado no servidor, logo `HealthChanged` no servidor é confiável para esse fim.

## Dependências
- **Dados consumidos:** API externa de patentes, DataStores, MemoryStore, MarketplaceService.
- **Dados produzidos:** estado de jogador, dinheiro, prisão, códigos privados.

## Integrações
- **Sistemas relacionados:** [[Protocolos]], [[Validações]], [[Vulnerabilidades Potenciais]], [[Comunicação Cliente-Servidor]].
- **O que acontece se a dependência falhar:** API de patente indisponível → todos viram Civil; DataStore indisponível → kick ou perda de dados; MarketplaceService indisponível → `pcall` mantém atributos anteriores/false.

## Implementação
- **Regras de negócio confirmadas pelo código:** dinheiro só muda em scripts de servidor; ferramentas só são clonadas no servidor; prisão é decidida no servidor.
- **Limitações conhecidas:** o limite de confiança está mal posicionado no ACS (dano), no Heist (hack) e em portas.

## Estado
Arquitetura híbrida: forte autoridade em economia/inventário/prisão, fraca em combate/movimento/portas.

## Rastreabilidade
- `ServerScriptService.ACS_Server` → `Damage`, `CalculateDMG`, `DoorEvent`, relays.
- `ServerScriptService.HeistJoalheriaV2` → `r_HackSubmit.OnServerEvent`.
- `ServerScriptService.LS` → `puxapat`, `datime`.
- `ServerScriptService.Economia` → leitura/escrita de `PlayerData` e `Dinheiro`.
- `ServerScriptService.services.SegurarService` → manipulação de Humanoid do alvo.

## Links
[[Protocolos]] · [[Validações]] · [[Vulnerabilidades Potenciais]] · [[RemoteEvents]] · [[RemoteFunctions]] · [[Comunicação Cliente-Servidor]]
