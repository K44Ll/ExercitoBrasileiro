---
tags: [sistema, administração, admin, moderação, hd-admin]
status: analisado
---

# Administração

## Identificação
- **Objetivo:** dar a um pequeno conjunto de jogadores comandos administrativos sobre outros jogadores (kick, ban, team, kill, heal, teleporte, speed, jump, freeze) e, em paralelo, manter um sistema administrativo de terceiros (HD Admin) e um anti-cheat que tenta banir voo.
- **Localização (instâncias):**
  - `ServerScriptService.AdminService` (Script) - autoridade dos comandos.
  - `StarterPlayer.StarterPlayerScripts.AdminBarClient` (LocalScript) - barra de comandos (tecla **P**).
  - `Workspace.HD Admin` (Folder) - pacote de terceiros (HD Admin).
  - `ServerScriptService.CDA Revision AC` (Script) - anti-cheat de ban.
  - `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework` - cliente que dispara `Eventos.Ok`.
  - `StarterPlayer.StarterPlayerScripts.AntiCheatClient` - cliente do anti-cheat (fora desta área; ver [[ACS - Cliente]]).
- **Arquivos/scripts envolvidos:** os acima; `ReplicatedStorage.Eventos.AdminEvent` e `ReplicatedStorage.Eventos.Ok` são os canais usados.

## Funcionamento

### AdminService (servidor)
`AdminEvent.OnServerEvent(player, command, targetName, extra)`:

1. `isAdmin(player)` - senão `warn` e retorno.
   ```lua
   local ADMIN_IDS = { 416122579, 4315636604, 8162835602 }
   return table.find(ADMIN_IDS, player.UserId) ~= nil
       or player:GetRankInGroup(0) >= 200
   ```
   O `GetRankInGroup(0)` usa **grupo 0** (inválido) - o comentário do código diz "troque o 0 pelo seu ID caso queira usar ranks". Na prática a permissão é só a lista fixa de IDs.
2. Valida `command` (`^[a-z]+$`, até 12), `targetName` (`^[%w_]+$`, até 20) e `extra` (`^[%w_%-]+$`, até 20) com `TextSafety.ValidateIdentifier`; rejeita comandos fora de `ALLOWED_COMMANDS`.
3. Rate limit de **30 s por admin** (`TextSafety.CheckRateLimit(player, "AdminCommand", 30)`) compartilhado entre todos os comandos.
4. Resolve o alvo por `Players:FindFirstChild(targetName)` (nome exato, não DisplayName) e executa:

| Comando | Efeito |
|---|---|
| `kick` | `target:Kick("You have been kicked by an administrator.")` |
| `ban` | `Players:BanAsync{UserIds={target.UserId}, Duration=-1, DisplayReason, PrivateReason="Banned by <admin>"}` em `pcall` + `target:Kick` |
| `team` | `target.Team = <team cujo nome contém [CÓDIGO]>` (ex.: `C`, `BAC`) |
| `kill` | `Humanoid.Health = 0` |
| `heal` | `Humanoid.Health = MaxHealth` |
| `to` / `goto` | teleporta o **admin** para 3 studs na frente do alvo |
| `bring` | teleporta o **alvo** para 3 studs atrás do admin |
| `speed` | `Humanoid.WalkSpeed = tonumber(extra)` |
| `jump` | `UseJumpPower = true; JumpPower = tonumber(extra)` |
| `freeze` | `HumanoidRootPart.Anchored = true` |
| `thaw` / `unfreeze` | `HumanoidRootPart.Anchored = false` |

Não há log persistente: apenas `print`/`warn` no console do servidor.

### AdminBarClient (cliente)
- Só cria a UI se `isAdmin(player)` (lista duplicada de IDs - precisa ser mantida em sincronia com o servidor).
- Tecla **P** abre/fecha a barra; autocompletar de comandos e nomes de jogadores (até 5 sugestões, Tab aceita).
- Ao confirmar, dispara `AdminEvent:FireServer(cmd, target[, extra])`.
- O cliente é apenas conveniência: um explorador pode disparar `AdminEvent` diretamente; a validação real é do servidor.

### HD Admin (terceiro)
- Origem: pacote **HD Admin** (README aponta a Creator Store, asset `857927023`; "2025 Update Log"). O núcleo não está embutido: `Workspace.HD Admin.Core.MainModule` contém apenas `return require(3239236979)` - o código real é carregado do asset 3239236979 em runtime, portanto **não foi possível auditar** o interior.
- `Loader` (Script em Workspace) faz `require(MainModule)` e `mainModule.initialize(loader)`.
- Configuração visível em `Workspace.HD Admin.Settings`:
  - Prefixo `.`; ranks Owner/HeadAdmin/Admin/Mod/VIP/NonAdmin.
  - `Ranks` sem usuários ou grupos configurados (`{"",0}` nas entradas).
  - `Groups = {}`; `Friends = "NonAdmin"`; `FreeAdmin = "NonAdmin"`.
  - `Gamepasses = { [1836212393] = "VIP" }` - a mesma gamepass VIP da Loja dá rank VIP no HD Admin (rank 1: comandos só em si mesmo).
  - `PlayerDataStoreVersion = "V1.0"` e `SystemDataStoreVersion = "V1.0"` - HD Admin mantém DataStores próprios (dados de jogador e de sistema/banland); os **nomes das chaves não são visíveis** aqui.
  - `Config.Commands.Server` só tem exemplos comentados; `Config.Commands.Client` tem um `example2` inativo no servidor - nenhum comando customizado ativo.
- O Owner do HD Admin é atribuído automaticamente ao dono da experiência.

### CDA Revision AC (anti-cheat de ban)
- `rmt = ReplicatedStorage.Eventos.Ok`; em `Eventos.Ok:OnServerEvent` faz `plr.Banned.Value = true` e `plr:Kick("Você foi banido por: "..script.Name)`.
- No `PlayerAdded`, espera 5 s e, se `plr.Banned.Value` for verdadeiro, expulsa o jogador.
- Quem dispara: `StarterCharacterScripts.ACS_Client.ACS_Framework` conecta `ChildAdded` em todos os descendentes do personagem e, ao detectar `BodyGyro`/`BodyVelocity`, chama `Eventos.Ok:FireServer()`.
- **Problema crítico:** nenhum script do lugar cria `plr.Banned` (grep por "Banned" só encontra o Settings do HD Admin, o próprio CDA e listas temporárias do ACS). Portanto `plr.Banned.Value` deve gerar erro `attempt to index nil` e o ban **não acontece**; se algum pacote externo criasse esse valor, qualquer cliente poderia disparar `Eventos.Ok` e banir a si mesmo (o handler não valida nada).
- Também há bug de precedência no cliente: `body:IsA("BodyGyro") or body:IsA("BodyVelocity") and not table.find(ac, body.Name)` - `BodyGyro` dispara sempre, mesmo se estiver na lista permitida.

### Banimentos paralelos
| Mecanismo | Persistência | Alcance |
|---|---|---|
| `Players:BanAsync` (AdminService) | Roblox (nativo) | permanente (`Duration = -1`) |
| HD Admin banland | DataStore interno do HD Admin | conforme rank |
| `_G.TempBannedPlayers` (ACS) | memória do servidor | só a sessão |
| `Eventos.Ok`/`plr.Banned` | **inexistente** | quebrado |

## Dependências
- **Módulos utilizados:** `TextSafety`; `HD Admin` (pacote externo); `ACS_Client` no disparo de `Eventos.Ok`.
- **Funções chamadas:** `Players:BanAsync`, `Player:Kick`, `Player:GetRankInGroup`, `TextSafety.ValidateIdentifier`, `TextSafety.CheckRateLimit`.
- **Eventos recebidos:** `Eventos.AdminEvent.OnServerEvent`, `Eventos.Ok.OnServerEvent`, `Players.PlayerAdded`.
- **Eventos enviados:** nenhum (respostas não são enviadas ao cliente da barra).
- **Dados consumidos:** lista fixa de UserIds; nomes de times em `Teams`.
- **Dados produzidos:** nenhum persistente próprio (o ban nativo do Roblox e os DataStores do HD Admin são externos).

## Integrações
- **Sistemas relacionados:** [[Progressão]] (times/patentes), [[Prisão]] (alternativa RP de punição), [[ACS Framework]] (dispara `Eventos.Ok`), [[Loja e Gamepasses]] (gamepass VIP vira rank HD Admin), [[DataStores]].
- **Como se comunicam:** RemoteEvents (`AdminEvent`, `Ok`); HD Admin usa chat/prefixo `.` e seus próprios remotes internos.
- **O que acontece se a dependência falhar:**
  - `AdminBarClient` sem `Economia`? não depende.
  - Se `GetRankInGroup` falhar, o comando do admin (por ID) continua funcionando por *short-circuit*; para não-admins o handler pode erro.
  - Sem `plr.Banned`, o CDA não bane (e gera erro).

## Quem tem permissão de admin (confirmado)
| Sistema | Quem | Evidência |
|---|---|---|
| AdminService + AdminBarClient | UserIds `416122579` (**thcruz**), `4315636604` (**calvo90470**), `8162835602` (**zzJuan_7**) | listas `ADMIN_IDS` |
| AdminService | rank ≥ 200 do grupo **0** | código; grupo inválido → efetivamente ninguém |
| HD Admin | dono da experiência (rank Owner automático), gamepass VIP (rank VIP) | README + Settings |
| Place/universo | criador: usuário `416122579` (thcruz), `CreatorType = User` | `game.CreatorId`/`CreatorType` |

> Nomes resolvidos via `Players:GetNameFromUserIdAsync` no Studio. Não há configuração de grupo militar que dê admin por patente do jogo.

## Implementação
- **Variáveis relevantes:** `ADMIN_IDS`, `ALLOWED_COMMANDS`, `ADMIN_COMMAND_COOLDOWN = 30`, `commands` (cliente), `GAMEPASS_ID` (muro VIP).
- **Estruturas de dados:** tabelas de IDs e de comandos; `Ranks`/`Gamepasses`/`Groups` do HD Admin.
- **Regras de negócio:** só IDs fixos; cooldown global de 30 s; `ban` é permanente via API nativa.
- **Limitações conhecidas:**
  - Lista de admins hardcoded em **dois** scripts (risco de divergência).
  - Grupo 0 não funciona; sem integração com patentes do jogo.
  - Sem auditoria/log persistente de comandos.
  - `ban` faz `BanAsync` dentro de `pcall` e expulsa mesmo se o ban falhar (jogador pode voltar).
  - `freeze` ancora o RootPart - não há timeout.
  - HD Admin não é auditável (núcleo externo).
  - CDA inoperante/arriscado.

## Estado
- **AdminService/AdminBarClient:** implementado e funcional (código completo, validação server-side).
- **HD Admin:** implementado como pacote de terceiro, pouca configuração local; interior desconhecido.
- **CDA Revision AC:** aparentemente abandonado/quebrado (depende de `plr.Banned` inexistente).

## Rastreabilidade
- `ServerScriptService.AdminService` → permissão → `ADMIN_IDS` + `player:GetRankInGroup(0) >= 200`.
- `ServerScriptService.AdminService` → ban → `Players:BanAsync({... Duration = -1 ...})`.
- `ServerScriptService.AdminService` → validação → `TextSafety.ValidateIdentifier(command, 12, "^[a-z]+$")`.
- `StarterPlayer.StarterPlayerScripts.AdminBarClient` → `if not isAdmin(player) then return end` e `AdminEvent:FireServer(cmd, target)`.
- `Workspace.HD Admin.Settings` → `Gamepasses = { [1836212393] = "VIP" }` e `Groups = {}`.
- `Workspace.HD Admin.Core.MainModule` → `return require(3239236979)`.
- `ServerScriptService.CDA Revision AC` → `plr.Banned.Value = true`.
- `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework` → `game.ReplicatedStorage.Eventos.Ok:FireServer()`.

## Links
[[Progressão]] · [[Prisão]] · [[ACS Framework]] · [[Loja e Gamepasses]] · [[DataStores]] · [[Autoridade do Servidor]] · [[Vulnerabilidades Potenciais]] · [[Bugs Identificados]]
