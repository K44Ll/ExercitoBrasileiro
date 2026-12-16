---
tags: [segurança, validação, rede]
status: analisado
---

# Validações

O que o servidor valida (e o que não valida) em cada entrada vinda do cliente.

## Identificação
- **Objetivo:** mapear as validações existentes nos handlers de remotes e identificar lacunas de tipo, faixa, permissão, distância e rate limit.
- **Localização (instâncias):** handlers em `ServerScriptService` e módulos `TextSafety`/`ACS_Server`.
- **Arquivos/scripts envolvidos:** `ServerScriptService.TextSafety`, `ServerScriptService.ACS_Server`, `ServerScriptService.AdminService`, `ServerScriptService.PrisaoServer`, `ServerScriptService.CodigosService`, `ServerScriptService.KaliShopService`, `ServerScriptService.HeistJoalheriaV2`, `ServerScriptService.ArmarioService`, `ServerScriptService.TorreServer`, `ServerScriptService.ViagemRapidaServer`, `ServerScriptService.MainMenuService`, `ServerScriptService.PrivateServerService`, `ServerScriptService.RecrutamentoChatService`, `ServerScriptService.services.MoneyService`, `ServerScriptService.services.SegurarService`, `ServerScriptService.Gamepasses.radioconfig`, `ServerScriptService.LS`.

## Funcionamento

### Camada TextSafety (`ServerScriptService.TextSafety`)
| Função | O que valida | O que não valida |
|---|---|---|
| `ValidateFreeText(value, max)` | tipo string, UTF-8 válido, não vazio, comprimento em caracteres ≤ max | conteúdo impróprio (depende de filtro depois) |
| `ValidateIdentifier(value, max, pattern)` | tipo string, não vazio, comprimento bruto ≤ max, formato por pattern | semântica do valor |
| `CheckRateLimit(player, chave, cooldown)` | tipo Player, intervalo por UserId e por sistema em memória | não persiste entre servidores; não limita chamadas concorrentes |
| `FilterForUser/FilterForBroadcast` | valida texto, autor/destinatário Player e filtra via TextService | não substitui validação de tipo dos demais argumentos |

É a única validação de texto do jogo e é usada por Admin, Prisão, Códigos, Rádio e Recrutamento.

### Matriz por remote
| Remote | Tipo dos args | Comprimento/valor | Permissão | Rate limit | Observação |
|---|---|---|---|---|---|
| `AdminEvent` | parcial (`ValidateIdentifier` exige string) | regex + whitelist de comandos + `Extra` regex | `isAdmin` (IDs fixos) | 30 s | Bom nível de validação |
| `ConfirmarPrisao` | `tonumber` no tempo; motivo string | motivo ≤100 UTF-8; tempo 1–60 min | `isOficial` | 30 s | Alvo vem da tabela pendente do servidor |
| `SolicitarAlvo` | apenas `alvo` não nulo | **nenhuma** para Model; sem distância | `isOficial` | nenhum | Aceita Player ou Model arbitrário |
| `CancelarPrisao` | nenhum | nenhum | `isOficial` | nenhum | |
| `ArmarioEvent` | `data` string verificada em `resolveAccessoryForPlayer` | nome deve existir nas pastas do time | time via pasta de acessórios | debounce 0,5 s | `action` não é validada como tipo, mas só há branches para strings conhecidas |
| `ResgataCode` | string | ≤64 antes; regex `^[A-Z0-9_-]+$`; ≤32 | qualquer jogador | 30 s | Código inexistente/uso único |
| `EnviarDevice` | string | whitelist `M/P/C` | qualquer jogador | nenhum | |
| `MainMenuEvent` | qualquer | só `"Play"` | qualquer jogador | debounce 4 s | Força `LoadCharacter` |
| `LoadingFinished` | nenhum | nenhum | qualquer jogador | nenhum | Sem validação |
| `RadioAction` | string/número para Play | dígitos, ≤20, ≠0 | possui rádio | 30 s só no Play | Volume/Speed/Hide/Show sem limite |
| `SegurarEvent` | `action` comparado a string; `targetEntity` Instance Player/Model | **nenhuma** permissão | **nenhuma** | nenhum | Qualquer cliente pode imobilizar qualquer alvo |
| `ViagemRapidaEvent` | `destinoName` não tipado | precisa existir em `Workspace["Viagem Rapida"]`; `ExclusiveTeam` | time | sem cooldown | Um tipo errado pode gerar erro no `FindFirstChild` |
| `TorreEvent` | `duration = tonumber(value)` | **sem clamp** | `courseEditing` + patente | nenhum | Duração arbitrária |
| `Heist_HackSubmit` | `success` usado como booleano | **nenhuma** verificação | `state.isRobberyActive` | nenhum | Cliente decide o sucesso |
| `Heist_BuyJammer`/`BuyFAL` | nenhum | saldo ≥ preço | qualquer jogador | nenhum | Sem checar proximidade ou participação |
| `Heist_SellJewels` | nenhum | `Joias` do servidor | qualquer jogador | nenhum | Sem checar local |
| `DoorEvent` | `Door` deve ter a estrutura esperada | **nenhuma** para a instância; sem distância | **nenhuma** | nenhum | Mode 4 desbloqueia qualquer Locked |
| `Grenade` | CFrame/Vector3/tabela | code + `secureSettings` + Type + modelo | code | nenhum | `Power` e posição sem limites |
| `Equip` | Tool/instância/tabelas | nome da arma no personagem | posse da ferramenta | nenhum | `Settings`/`Anim` do cliente usados diretamente |
| `Damage` | Humanoid/tabelas/números | code + `secureSettings` (10 campos) | arma no personagem | heurística de log | Vítima, distância, membro e ModTable não validados |
| `ServerBullet`/`Atirar`/`HitEffect`/`GunStance`/`SVLaser`/`SVFlash`/`HeadRot` | qualquer | só NaN/inf textual em Origin/Direction do `ServerBullet` | **nenhuma** | nenhum | Relays puros |
| `Whizz`/`Suppression` | qualquer Instance | **nenhuma** | **nenhuma** | nenhum | `FireClient` para qualquer jogador |
| `Squad` | string | whitelist | personagem com ACS_Client | 30 s | Bom |
| `Surrender` | Player/nil | personagens existentes | própria pessoa | nenhum | Pode limpar rendição de outro |
| `Drag` | Instance/nil | exige `Collapsed` da vítima | próprio personagem | nenhum | `Collapsed` nunca é setado → inócuo |
| `Refil` | Value + número | é armadilha | — | — | Kick |
| `Breach` | qualquer | é armadilha | — | — | Kick |
| `CreateServer` | tabela opcional | `type(trainingInfo) == "table"`, `type(trainingInfo.type) == "string"`, whitelist | `canCreateServer` (time) | 30 s | Bom |
| `JoinServer` | string | ≤20, normalização | qualquer jogador | 30 s | Bom |
| `RecrutamentoChatGate` | número inteiro | 1–70 | tem Tool Recrutamento | 30 s | Bom |
| `SendPix` | string + número | nome ≤50, `> 0`, saldo, alvo existe | próprio jogador | 30 s | Falta NaN/∞; recurso inacessível ao cliente legítimo |

### Lacunas transversais
1. **NaN/∞:** só `ServerBullet` tenta filtrar (via `tostring`), e de forma textual. `Damage`, `Grenade`, `SendPix`, `Stance`, `Squad` e `ViagemRapida` não rejeitam `NaN`/`math.huge`.
2. **Ownership de instâncias:** remotes que recebem `Instance` (Door, Victim, targetEntity, Arma, HitPart) não verificam se a instância pertence ao jogador ou ao mundo legítimo.
3. **Distância/proximidade:** ausente em prisão, segurar, portas, compras (Kali/Heist) e teleporte.
4. **Permissão:** ausente em `SegurarEvent`, relays ACS, `DoorEvent`, `Heist_*`, `Surrender`, `Drag`, `Whizz`, `Suppression`.
5. **Rate limit:** presente só em Admin, Prisão (motivo), Códigos, Rádio (Play), Squad, PrivateServer, Recrutamento e Money; ausente em ACS, portas, segurar, torre, heist, LoadingFinished.
6. **Tipos de tabela:** `WeaponData`, `ModTable`, `Settings`, `Anim`, `Data` (GunStance) do cliente são indexados sem schema; campos ausentes geram erro no handler.
7. **Persistência:** sem `UpdateAsync`/session lock; `SetAsync` concorrente entre `Economia` e `CodigosService`.

## Dependências
- **Módulos utilizados:** `TextSafety`.
- **Dados consumidos:** argumentos de remotes, atributos server-side, leaderstats.

## Integrações
- **Sistemas relacionados:** [[Autoridade do Servidor]], [[Vulnerabilidades Potenciais]], [[RemoteEvents]], [[RemoteFunctions]].
- **O que acontece se a validação falhar:** os handlers retornam silenciosamente ou geram erro capturado pelo dispatcher de eventos do Roblox; não há log central de rejeições (exceto `warn` pontual).

## Implementação
- **Funções importantes:** `TextSafety.ValidateFreeText`, `ValidateIdentifier`, `CheckRateLimit`, `FilterForUser`; `secureSettings` e `compareTables` no ACS.
- **Limitações conhecidas:** validação concentrada em texto e em alguns fluxos administrativos; o núcleo de combate e interação física não valida o que importa.

## Estado
Parcial: bons padrões em serviços administrativos/sociais, ausência de validação nos sistemas de maior impacto (dano, portas, apreensão).

## Rastreabilidade
- `ServerScriptService.TextSafety` → funções exportadas.
- `ServerScriptService.ACS_Server` → `Damage`, `secureSettings`, `DoorEvent`, `Grenade`.
- `ServerScriptService.PrisaoServer` → `SolicitarAlvo`, `ConfirmarPrisao`.
- `ServerScriptService.services.MoneyService` → `SendPix`.

## Links
[[Autoridade do Servidor]] · [[Vulnerabilidades Potenciais]] · [[RemoteEvents]] · [[RemoteFunctions]] · [[Protocolos]] · [[Eventos Internos]]
