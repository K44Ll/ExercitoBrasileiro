---
tags: [comunicação, protocolos, arquitetura, rede]
status: analisado
---

# Protocolos

Padrões de comunicação, convenções e contratos observados no "Exército Brasileiro [EB]".

## Identificação
- **Objetivo:** descrever como cliente e servidor conversam, quais camadas existem e quais contratos são implícitos.
- **Localização (instâncias):** `ReplicatedStorage.Eventos`, `ReplicatedStorage.PrisaoRemotes`, `ReplicatedStorage.ACS_Engine.Events`, `ReplicatedStorage.PrivateServer`, `ReplicatedStorage.Packages.Knit`, `Workspace.HD Admin`.
- **Arquivos/scripts envolvidos:** todos os listados em [[RemoteEvents]] e [[RemoteFunctions]], além de `ServerScriptService.KnitServer`, `ServerScriptService.TextSafety`, `ServerScriptService.LS`, `ServerScriptService.Economia`, `ServerScriptService.CodigosService`, `ServerScriptService.PrivateServerService`.

## Funcionamento

### Camadas de comunicação
1. **Replicação nativa do Roblox** — personagens, parts, ValueObjects e atributos de instâncias server-side.
2. **Barramento de RemoteEvents/RemoteFunctions** em pastas do `ReplicatedStorage` (`Eventos`, `PrisaoRemotes`, `ACS_Engine.Events`).
3. **Framework ACS** (`ACS_Server` + `ACS_Framework` + `ACS_EventHandler`) com handshake próprio de "código de acesso".
4. **Camada de validação textual** (`TextSafety`) usada por Admin, Prisão, Códigos, Rádio e Recrutamento.
5. **Camada anti-exploit ACS** (webhook Discord + kick) e armadilhas (`Refil`, `Breach`).
6. **Persistência** (`DataStoreService` + `MemoryStoreService`).
7. **API externa de patentes** via `HttpService` (HTTP simples).
8. **Knit** para serviços (`MoneyService`, `PatenteService`, `GamepassesService`).
9. **HD Admin** (biblioteca de terceiros) com remotes próprios criados em runtime.

### Convenções observadas
- Nomes em português, agrupados por domínio (`Eventos`, `PrisaoRemotes`, `Heist_*`).
- Um mesmo RemoteEvent serve de **pedido** (cliente → servidor) e **resposta** (servidor → cliente) em alguns sistemas (ex.: `TorreEvent`, `Heist_HUD`), usando o primeiro argumento como tag de ação (`"Start"`, `"Stop"`, `"Update"`, `"OpenGui"`, `"Result"`).
- Respostas de UI costumam ser `FireClient(player, "Result", { ok = bool, message = string, status = string, itemName = string? })` (ex.: `ArmarioEvent`).
- Remotes são **criados sob demanda** quando o script precisa deles (`getOrCreateRemote`, `FindFirstChild(...) or Instance.new(...)`). Isso significa que o inventário real de remotes é maior que o do DataModel Edit (ver [[RemoteEvents]]).
- O cliente recebe códigos/flags e o servidor decide o efeito real apenas onde há código de validação (nem todos os remotes têm).
- Ferramentas interativas (Tool `Prisão`, `Segurar`, `Recrutamento`, `Prancheta`) mandam comandos por string (`"Toggle"`, `"Equip"`, `"Add"`, `"Sync"`).

### Contratos principais
| Sistema | Remoto | Contrato |
|---|---|---|
| ACS combate | `Damage` (RF) | `(WeaponTool, VictimHumanoid, Distance, Limb, WeaponData, ModTable, SelfDamageFlag?, SelfDamage?, AccessCode)` → `nil` |
| ACS handshake | `AcessId` (RF) | `(UserId)` → `ACS_0` (string GUID) |
| ACS efeitos | `HitEffect`, `GunStance`, `ServerBullet`, `Atirar`, `SVLaser`, `SVFlash`, `HeadRot` | dados do cliente repassados a todos os clientes |
| ACS estado | `Stance`, `Surrender`, `Squad`, `Drag` | comandos de estado do próprio personagem |
| Armaria | `ArmarioEvent` | `("Equip"|"Add"|"Sync", nomeDoAcessório?)` ↔ `("Result", payload)` |
| Admin | `AdminEvent` | `(comando, nomeDoAlvo, extra?)`; sem resposta |
| Prisão | `PrisaoRemotes` | ver [[RemoteEvents]]; servidor responde com `AbrirGUI`/`UpdateCountdown`/`LiberarPreso` |
| Heist | `Heist_*` | cliente pede início/fim/hack; servidor responde HUD/alarme/notificação |
| Torre | `TorreEvent` | `("Start", segundos)` ↔ `("OpenGui", nomeDaPista)` |
| Códigos | `ResgataCode` → `CodeResult` | `(código)` → `(sucesso, mensagem, status)` |
| Servidor privado | `CreateServer`/`JoinServer` (RF) | `(trainingInfo?)` → `{success, error, code}`; `(code)` → `{success, error}` |
| PIX | `MoneyService.SendPix` (RF via Knit) | `(nomeAlvo, valor)` → `(sucesso, mensagem)` |
| Recrutamento | `RecrutamentoChatGate` (RF) | `(lineIndex)` → `boolean` |

### Protocolo anti-exploit do ACS
1. O cliente chama `AcessId(UserId)`; o servidor devolve `ACS_0` (GUID do servidor).
2. O cliente envia `ACS_0 .. "-" .. UserId` em remotes sensíveis (`Damage`, `Grenade`).
3. O servidor compara a string e também confere se a arma existe no personagem (`secureSettings`).
4. Detecções chamam `SendWebhook`, que **dá kick** com uma mensagem de `kick_message` e publica um embed no Discord.

**Avaliação:** o passo 2 não protege contra um explorador, pois o próprio cliente recebe `ACS_0` no passo 1 (ver [[Vulnerabilidades Potenciais]]). As armadilhas `Refil`/`Breach` punem o jogador que as invoca, inclusive o legítimo (botão Breach da HUD).

### Protocolo de persistência
| Chave/Store | Serviço | Escritor | Leitor | Estratégia |
|---|---|---|---|---|
| `PlayerData` (DataStore) | `Economia`, `CodigosService` | `SetAsync` ao sair, ao fechar servidor e ao resgatar código | `GetAsync` ao entrar | Sem `UpdateAsync`, sem session lock, sem retry |
| `AutoEquip_v2` (DataStore) | `ArmarioService` | `SetAsync` ao sair/fechar | `GetAsync` ao entrar | Cache em memória |
| `CodigosUsados_v1` (DataStore) | `CodigosService` | `SetAsync` ao sair/fechar/resgatar | `GetAsync` ao entrar | Cache em memória |
| `PrisaoEB_v1` (DataStore) | `PrisaoServer` | `SetAsync` a cada 10 s e `RemoveAsync` ao soltar | `GetAsync` ao entrar | Persiste pena restante |
| `PrivateServerCodes_v1` (MemoryStore HashMap) | `PrivateServerService` | `SetAsync(shortCode, accessCode, 48h)` | `GetAsync` | Código curto → access code |

### Protocolo com API externa de patentes
- Script: `ServerScriptService.LS`.
- Base: `http://node62.lunes.host:3233` com senha de API embutida no código (valor redigido nesta documentação).
- Endpoints: `/patente/<senha>/<userId>`, `/div/divisao/<senha>/<userId>`, `/<rota>/<senha>/<userId>` (subdivisão, curso).
- Resposta JSON: `{ return = <valor> }`; `"0"` vira `"[C]"`; falha vira `"[C]"` (fail-closed para o menor privilégio).
- Consequência: `Patente` e `Team` de todos os jogadores dependem desse serviço HTTP de terceiros.

### Protocolo Knit
- `KnitServer` adiciona os módulos de `ServerScriptService.services` e inicia.
- Remotes ficam em `ReplicatedStorage.Packages.Knit.Services.<Serviço>.RF` (métodos) e `.RE` (sinais).
- No cliente **não existe** `Knit.Start()`; só o servidor inicia o framework. Consequência: o PIX do jogador comum não funciona.

### Protocolo HD Admin
- `Workspace.HD Admin.Core.Loader` executa `MainModule.initialize(loader)`.
- É uma biblioteca de terceiros com capacidades `LoadString`, `RemoteEvent`, `DataStore`, etc., mantida em `Workspace` (replicada ao cliente) em vez de `ServerScriptService`.

## Dependências
- **Módulos utilizados:** `TextSafety`, `Knit`, `CodigosModule`, `Webhook` (ACS), `Config` (PrivateServer).
- **Dados consumidos:** patente/time via API, saldo em `Player.Economia.Dinheiro`, `leaderstats`, atributos do ACS.
- **Dados produzidos:** dano, estado de prisão, dinheiro, códigos de servidor privado, logs em Discord.

## Integrações
- **Sistemas relacionados:** [[RemoteEvents]], [[RemoteFunctions]], [[Eventos Internos]], [[Autoridade do Servidor]], [[Validações]], [[Vulnerabilidades Potenciais]].
- **O que acontece se uma dependência falhar:** API de patente fora do ar → todos entram como `[C] Civil`; DataStore fora do ar → jogador é kickado (`Economia`) ou perde persistência silenciosamente; MemoryStore indisponível → `PrivateServerService` cai para tabela local (só funciona no mesmo servidor).

## Implementação
- **Algoritmos:** criação lazy de remotes; validação de texto centralizada; handshake GUID; persistência por `SetAsync`.
- **Regras de negócio:** só o servidor escreve dinheiro, ferramentas e estado de prisão; o cliente só pede.
- **Limitações conhecidas:** contratos informais (sem schemas), ausência de versionamento de protocolo, mistura de remotes de pedido e resposta no mesmo objeto.

## Estado
Sistema de comunicação ativo e funcional do ponto de vista do jogo, porém heterogêneo: núcleos bem validados (Admin, Prisão, PrivateServer, Recrutamento, Códigos) convivem com relays sem validação (ACS) e remotes órfãos.

## Rastreabilidade
- `ServerScriptService.ACS_Server` → `AccessID`, `Damage`, relays `OnServerEvent`.
- `ServerScriptService.PrivateServerService` → `CreateServerFunc.OnServerInvoke`, `JoinServerFunc.OnServerInvoke`.
- `ServerScriptService.LS` → `API_BASE`, `API_PASSWORD`, `puxapat`, `dadivisao`, `buscarDadoPerfil` (segredo redigido).
- `ReplicatedStorage.Packages.Knit.KnitServer` → `knitRepServiceFolder.Parent = script.Parent` (pasta `Services` sob `Packages.Knit`).

## Links
[[RemoteEvents]] · [[RemoteFunctions]] · [[Eventos Internos]] · [[Autoridade do Servidor]] · [[Validações]] · [[Vulnerabilidades Potenciais]] · [[Comunicação Cliente-Servidor]]
