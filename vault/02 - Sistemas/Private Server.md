---
tags: [sistema, servidor-privado, interface]
status: analisado
---

# Private Server

## Identificação

- **Objetivo:** permitir que jogadores autorizados criem servidores privados reservados e entrem neles por um código curto compartilhável; para treinamentos de patente, anunciar o código em um webhook do Discord e apagar a mensagem automaticamente.
- **Localização (instâncias):**
  - `ServerScriptService.PrivateServerService` (Script do servidor)
  - `StarterPlayer.StarterPlayerScripts.PrivateServerClient` (LocalScript, 763 linhas)
  - `ReplicatedStorage.PrivateServer.Config` (ModuleScript de configuração)
  - `ReplicatedStorage.PrivateServer.Events` (Folder + `CreateServer`/`JoinServer` RemoteFunctions) - **criados em runtime** pelo serviço; não existem no DataModel em Edit.
  - `ReplicatedStorage.Eventos.MainMenuEvent` (RemoteEvent) - usado apenas indiretamente pelo fluxo de entrada (ver [[Loading]]).
- **Arquivos/scripts envolvidos:** `PrivateServerService` (servidor), `PrivateServerClient` (cliente), `ReplicatedStorage.PrivateServer.Config` (módulo compartilhado), `Workspace.TopbarPlus.Icon` (ícone da barra superior).

## Funcionamento

### Inicialização

1. `PrivateServerService` espera `ReplicatedStorage.PrivateServer` (10 s) e faz `require` de `Config`; se a pasta não existir, chama `error`.
2. Cria a pasta `Events` e, se faltar, as `RemoteFunction` `CreateServer` e `JoinServer` (`getOrCreateRemote`).
3. Em Studio (`RunService:IsStudio()`), usa uma tabela Lua local (`localCodeStore`). Fora de Studio, tenta `MemoryStoreService:GetHashMap(Config.MemoryStoreName)`; se falhar, avisa e continua sem `codeStore`.
4. `PrivateServerClient` espera a pasta, o `Config` e as duas RemoteFunctions (timeouts de 10 s) e monta toda a GUI por código (não há GUI estática de servidor privado no StarterGui).

### Criação de servidor (`CreateServer`)

Handler `CreateServerFunc.OnServerInvoke = function(player, trainingInfo)`:

1. `checkCooldown(player)` - cooldown de `Config.ActionCooldown` (30 s) por `UserId`, guardado em `lastAction`.
2. `canCreateServer(player)` - bloqueia se `player.Team.Name` estiver em `Config.RestrictedTeams`.
3. Valida `trainingInfo`: se não for `nil`, precisa ser tabela com campo `type` string existente em `Config.TrainingTypes`.
4. `TeleportService:ReserveServer(Config.PlaceId)` (pega só o primeiro retorno, o access code). Em Studio, se falhar, usa `"STUDIO_FAKE_ACCESS_CODE"`.
5. `generateUniqueCode()` - 8 caracteres do charset, tentando até 20 vezes um código ainda não existente no store.
6. `storeCode(shortCode, accessCode)` no MemoryStore com expiração de 48 h (em Studio, tabela local).
7. Se for treinamento e não-Studio, envia o webhook do Discord de forma síncrona (`?wait=true`) para obter o `messageId`, e agenda a exclusão em `Config.WebhookDeleteDelay` (60 s).
8. Cria `TeleportOptions` com `ReservedServerAccessCode` e `SetTeleportData({ serverCode, isCreator = true, trainingType, webhookMessageId, webhookCreatedTime })`.
9. `TeleportService:TeleportAsync(Config.PlaceId, { player }, teleportOptions)` e retorna `{ success = true, code = shortCode }` (na prática o jogador já foi teleportado). Em Studio retorna `{ success = true, code, studio = true, trainingType }` sem teleportar.

```mermaid
sequenceDiagram
    participant J as Jogador
    participant C as PrivateServerClient
    participant S as PrivateServerService
    participant MS as MemoryStore
    participant D as Webhook Discord
    participant T as TeleportService
    J->>C: "+ Criar Servidor" (opcional: toggle Treinamento + Praças/Graduados)
    C->>S: CreateServer:InvokeServer(trainingInfo)
    S->>S: checkCooldown + canCreateServer + valida treinamento
    S->>T: ReserveServer(PlaceId)
    T-->>S: accessCode
    S->>S: generateUniqueCode()
    S->>MS: SetAsync(shortCode, accessCode, 48h)
    opt Treinamento
        S->>D: POST webhook ?wait=true
        D-->>S: messageId
        S->>S: agenda DELETE da mensagem em 60s
    end
    S->>T: TeleportAsync(PlaceId, {player}, TeleportOptions)
    T-->>J: chega ao servidor privado
    S-->>C: {success = true, code}
    Note over C: Em Studio: closeGui + popup com o código<br/>Em jogo: o popup reaparece no destino via TeleportData
```

### Entrada com código (`JoinServer`)

Handler `JoinServerFunc.OnServerInvoke = function(player, rawCode)`:

1. Exige `string`; normaliza com `rawCode:upper():gsub("%s+", "")`; rejeita vazio e mais de 20 caracteres.
2. `checkCooldown` (30 s por jogador).
3. `retrieveCode(code)` no MemoryStore; se não existir (expirado/inválido), retorna erro `"Codigo invalido, expirado ou servidor nao encontrado."`.
4. Cria `TeleportOptions` com `ReservedServerAccessCode` e `TeleportService:TeleportAsync(Config.PlaceId, { player }, teleportOptions)`. Em Studio apenas simula e retorna `{ success = true, studio = true }`.

Não há restrição de time para **entrar** - só para criar (comentário explícito no Config).

### Ciclo de vida do webhook

- O servidor de origem agenda `queueWebhookDeletion(messageId, 60)` após enviar.
- Quando o jogador chega ao servidor privado, `Players.PlayerAdded` lê `player:GetJoinData().TeleportData`; se houver `webhookMessageId` + `webhookCreatedTime`, calcula o tempo restante (`60 - (os.time() - createdTime)`) e agenda a exclusão lá também.
- A exclusão usa `HttpService:RequestAsync({ Url = TrainingWebhookUrl .. "/messages/" .. messageId, Method = "DELETE" })` e aceita status 204 ou `Success`.

### Estados

- **Menu fechado** (`overlay.Visible = false`, `mainPanel.Visible = false`) → **aberto** (tween de `GroupTransparency` para 0) → **fechado** (tween de volta e reset do formulário).
- `isOpen` e `guiLocked` evitam animação dupla. `Esc`, botão X e clique no overlay fecham.
- O ícone TopbarPlus ("Privado", ordem 1) é criado em **todas** as plataformas e dirige o menu por `selected`/`deselected`.

### Resultados produzidos

- `ReplicatedStorage.PrivateServer.Events.CreateServer` / `JoinServer` (RemoteFunctions).
- Código curto de 8 caracteres exibido ao criador e no Discord.
- Teleporte para servidor reservado.
- Mensagem de webhook temporária.

## Configuração (`ReplicatedStorage.PrivateServer.Config`)

| Chave | Valor | Efeito |
|---|---|---|
| `RestrictedTeams` | `"[C] Civil"`, `"[PR] Praças"`, `"[Gd] Graduados"` | Times que não podem **criar** servidores |
| `CodeLength` | `8` | Tamanho do código curto |
| `CodeExpiry` | `60*60*48` (48 h) | Expiração no MemoryStore |
| `CodeCharset` | `"ABCDEFGHJKMNPQRSTUVWXYZ23456789"` | Sem caracteres ambíguos (0, O, 1, I, L) |
| `ActionCooldown` | `30` s | Cooldown por jogador para criar/entrar |
| `MemoryStoreName` | `"PrivateServerCodes_v1"` | Nome do HashMap |
| `PlaceId` | `game.PlaceId` | Place alvo do teleporte |
| `TrainingWebhookUrl` | URL de webhook Discord **com token embutido** | Webhook de treinamentos (omitido neste documento) |
| `WebhookDeleteDelay` | `60` s | Tempo até apagar a mensagem |
| `AvatarUrlTemplate` | URL de headshot da Roblox com `%d` | Avatar do webhook |
| `TrainingTypes` | `Praças` (⚔️, azul, RoleId próprio), `Graduados` (⭐, dourado, RoleId próprio) | Tipos de treinamento e menções de cargo |

## Interfaces do cliente (geradas por código)

- `PrivateServerGui` (ScreenGui, `ResetOnSpawn = false`, `IgnoreGuiInset = true`) com `Overlay` (TextButton preto) e `MainPanel` (CanvasGroup 0.9×0.85, limitado por `UISizeConstraint` a 420×380, mínimo 280×260).
- Seções: **CRIAR SERVIDOR** (descrição, toggle de treinamento, seletor Praças/Graduados, botão) e **ENTRAR COM CÓDIGO** (TextBox centralizado, botão).
- Popup de código (`CanvasGroup`, máx. 380×285) com código formatado `ABCD 1234`, botão "Copiar Código" (tenta `GuiService:SetClipboard`, com fallback para `setclipboard`).
- Tema próprio (`THEME`) com verde militar; não usa `ReplicatedStorage.UITheme`.

## Dependências

- **Módulos utilizados:** `ReplicatedStorage.PrivateServer.Config`; `Workspace.TopbarPlus.Icon` (cliente).
- **Serviços:** `TeleportService`, `MemoryStoreService`, `HttpService`, `Players`, `ReplicatedStorage`, `RunService`, `TweenService`, `UserInputService`.
- **Eventos recebidos:** `CreateServer.OnServerInvoke`, `JoinServer.OnServerInvoke`, `Players.PlayerAdded/PlayerRemoving`.
- **Eventos enviados:** `TeleportOptions:SetTeleportData`, `TeleportService:TeleportAsync`.
- **Dados consumidos:** código curto, `PlaceId`, time do jogador, dados de treinamento.
- **Dados produzidos:** `shortCode → accessCode` no MemoryStore; mensagem no Discord; teleporte.

## Integrações

- **Sistemas relacionados:** [[Menus]] (GUI e ícone da topbar), [[Loading]] (MainMenuEvent/fluxo de entrada), [[Loja e Gamepasses]] (o botão de rádio depende do gamepass), [[DataStores]] (MemoryStore), [[Vulnerabilidades Potenciais]]/[[Autoridade do Servidor]].
- **Como se comunicam:** RemoteFunctions em `ReplicatedStorage.PrivateServer.Events`; o cliente nunca recebe o `accessCode`.
- **O que acontece se a dependência falhar:** MemoryStore indisponível → cai para tabela local (só funciona no mesmo servidor); `ReserveServer` falha em jogo → erro ao usuário; `TeleportAsync` falha → mensagem de erro e o código já foi consumido (o servidor reservado fica órfão até expirar).

## Implementação

- **Funções importantes:** `getOrCreateRemote`, `storeCode`, `retrieveCode`, `generateCode`, `generateUniqueCode`, `canCreateServer`, `checkCooldown`, `queueWebhookDeletion`, `sendTrainingWebhook`, handlers `OnServerInvoke`.
- **Variáveis relevantes:** `codeStore`, `localCodeStore`, `lastAction`, `isStudio`; no cliente `THEME`, `isOpen`, `guiLocked`, `isTraining`, `trainingType`.
- **Algoritmos:** geração aleatória de código + verificação de unicidade no MemoryStore; formatação do código em duas metades para exibição.
- **Regras de negócio:** só times não restritos criam; qualquer jogador pode entrar com código válido; treinamentos geram menção de cargo e mensagem efêmera; códigos duram 48 h.
- **Limitações conhecidas:**
  - Não há persistência além do MemoryStore (48 h); não é possível listar/gerenciar servidores criados.
  - O dono do servidor não tem poderes especiais no servidor reservado (sem kick/ban específico documentado aqui).
  - O webhook só é apagado se algum servidor com o `TeleportData` ainda estiver rodando, ou o de origem continuar aberto; se tudo cair, a mensagem fica.

## Problemas e riscos

| Gravidade | Problema |
|---|---|
| **Alta** | `TrainingWebhookUrl` (com token do Discord) está em um ModuleScript **em ReplicatedStorage**, portanto replicado para todos os clientes; qualquer jogador pode lê-lo e postar/apagar no canal. |
| **Média/Alta** | Inconsistência de nomes: `RestrictedTeams` usa `"[Gd] Graduados"`, mas o time real é `"[GD] Graduados"` (D maiúsculo). O bloqueio de criação **não se aplica a Graduados** (comparação exata `teamName == restricted`). O mesmo erro existe no cliente (`clientCanCreate`). |
| **Média** | Sem limite global de tentativas de código; só 30 s por jogador. Espaço de 32⁸ ≈ 1,1×10¹² códigos reduz a força bruta, mas o código é compartilhado em Discord público do servidor. |
| **Média** | Se o MemoryStore falhar em jogo, `storeCode` retorna `true` usando a tabela local - o código deixa de ser resolvível em outros servidores sem aviso ao usuário. |
| **Baixa** | `tick()` está depreciado (use `os.clock`/`time`). |
| **Baixa** | O cooldown é marcado antes da validação completa (uma tentativa inválida consome os 30 s). |
| **Baixa** | Chamada HTTP síncrona (`PostAsync`) dentro do handler do RemoteFunction pode atrasar a resposta. |
| **Baixa** | Corrida teórica entre dois servidores gerando o mesmo código (verificação não é atômica). |

## Estado

**Completo** em funcionalidade (criar, entrar, treinamento, webhook, fallback de Studio), com as ressalvas de segurança e o bug de restrição de time acima. O cliente é inteiramente gerado por código e o servidor cria seus remotes em runtime - o sistema não tem GUI nem remotes estáticos no DataModel.

## Rastreabilidade

- `ServerScriptService.PrivateServerService` → `canCreateServer` → comparação `teamName == restricted`.
- `ServerScriptService.PrivateServerService` → `CreateServerFunc.OnServerInvoke` → `TeleportOptions.ReservedServerAccessCode` + `SetTeleportData`.
- `ServerScriptService.PrivateServerService` → `Players.PlayerAdded` → `joinData.TeleportData.webhookCreatedTime` → `queueWebhookDeletion`.
- `ReplicatedStorage.PrivateServer.Config` → `RestrictedTeams` / `CodeExpiry` / `TrainingWebhookUrl`.
- `StarterPlayer.StarterPlayerScripts.PrivateServerClient` → `THEME` → GUI gerada por código; `checkTeleportData` → `TeleportService:GetLocalPlayerTeleportData`.
- `Workspace.TopbarPlus.Icon` → `Icon.new()` / `:setLabel("Privado")` / `:setOrder(1)`.

## Links

[[Menus]] · [[Loading]] · [[Fluxos de Interface]] · [[Loja e Gamepasses]] · [[Rádio]] · [[DataStores]] · [[Vulnerabilidades Potenciais]] · [[Autoridade do Servidor]]
