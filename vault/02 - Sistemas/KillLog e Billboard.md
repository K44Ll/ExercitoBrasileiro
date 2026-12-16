---
tags: [sistema, roleplay, killlog, billboard, tags]
status: analisado
---

# KillLog e Billboard

Dois subsistemas independentes que compartilham a mesma fonte de dados (`leaderstats`/`Player.Team`): o **KillLog** (registro de mortes no chat visual + Discord) e o **Billboard** (etiqueta de nome/patente sobre a cabeça do jogador).

## Identificação
- **Objetivo:**
  - KillLog: anunciar mortes no jogo (RichText) e no Discord, distinguindo PvP, suicídio/reset e morte "natural"/por script.
  - Billboard: mostrar sobre cada jogador `Nome - Patente` e `Divisão | Subdivisão | Curso`, com cor do time (ou dourado para VIP).
- **Localização (instâncias):**
  - `StarterGui.KillFeedGUI` (ScreenGui) → `ListFrame` (Frame com `UIListLayout`) + `KillFeedClient` (LocalScript).
  - `ReplicatedStorage.Eventos.KillFeedEvent` (RemoteEvent).
  - `ServerScriptService.services.KillLogService`.
  - `ServerScriptService.Billboard` (Script; cria `BillboardGui` em runtime na `Head`).
- **Arquivos/scripts envolvidos:**
  - `ServerScriptService.services.KillLogService`
  - `StarterGui.KillFeedGUI.KillFeedClient`
  - `ServerScriptService.Billboard`

## Funcionamento
- **Inicialização:**
  - `KillLogService` espera `KillFeedEvent` e conecta `Humanoid.Died` para cada personagem (jogadores já presentes e futuros).
  - `KillFeedClient` espera `ListFrame` e escuta `KillFeedEvent.OnClientEvent`.
  - `Billboard` conecta `Players.PlayerAdded`, espera `leaderstats` e os valores `Divisão`, `Patente`, `Dispositivo`, `Subdivisão`, `Curso` e `VIP`, e então cria a tag em cada `CharacterAdded`.
- **Condições de execução:**
  - KillLog: precisa de `Humanoid` no personagem e de `Humanoid.Died`.
  - Billboard: se `leaderstats` ou qualquer um dos valores não existir dentro do timeout, o jogador fica sem tag (warn no output).
- **Estados:**
  - KillLog: `killer` local por morte (derivado de `humanoid.creator`).
  - Billboard: `BillboardGui.PlayerTag` na Head (a antiga é destruída ao respawnar).
- **Eventos que alteram estado:**
  - `Humanoid.Died` → gera a mensagem e o embed.
  - `divisao/patente/subdivisao/curso/dispositivo/vip:GetPropertyChangedSignal("Value")` e `Player.Team` → `atualizar()` da tag.
  - `KillFeedEvent.OnClientEvent` → cria o `TextLabel`.
- **Resultados produzidos:**
  - Linha no kill feed (fade após 6 s e destruição).
  - Embed no webhook do Discord.
  - `BillboardGui` 340x58, `StudsOffset = (0, 2.95, 0)`, `AlwaysOnTop`, `MaxDistance = 100`, `LightInfluence = 0`.

```mermaid
flowchart LR
    H[Humanoid.Died] --> K{humanoid.creator existe?}
    K -- sim, é Player --> PvP[KillFeed: Matador ☠ Vítima]
    K -- sim, é a própria vítima --> S[KillFeed: se matou]
    K -- não --> Kal[KillFeed: Kali ☠ Vítima]
    PvP --> W[Webhook Discord: 🔫 Matou]
    S --> W2[Webhook Discord: 💀 Cometeu suicídio]
    Kal --> W3[Webhook Discord: ⚡ Eliminou]
```

## Dependências
- **Módulos utilizados:** nenhum.
- **Funções chamadas:** `getDecColor`, `getHeadshot`, `getPlayerNamePat`, `getRichColor`, `getRichPlayerString`, `sendDiscordEmbed`, `onCharacterAdded`; no Billboard `atualizar()`.
- **Eventos recebidos:** `Humanoid.Died`, `Players.PlayerAdded`, `Player.CharacterAdded`, property-changed de `Value` e `Team`, `KillFeedEvent.OnClientEvent`.
- **Eventos enviados:** `KillFeedEvent:FireAllClients(richTextMsg)`.
- **Dados consumidos:** `humanoid.creator` (ObjectValue criado por `ACS_Server` no instante do dano e destruído após 1 s via `Debris`), `leaderstats.Patente`, `Player.Team.TeamColor`, `Player.Name`, `userId`; no Billboard também `Divisão`, `Subdivisão`, `Curso`, `Dispositivo`, `VIP`.
- **Dados produzidos:** texto do kill feed e embeds no Discord; tag visual por jogador.

## Integrações
- **Sistemas relacionados:** [[Progressão]] (patente/time), [[Segurar]] (mesmo webhook), [[Prisão]] (usa a patente para autoridade).
- **Como se comunicam:** `KillFeedEvent` (RemoteEvent); o Billboard lê os `StringValue` do `leaderstats` criados por `LS`.
- **O que acontece se a dependência falhar:**
  - Sem `creator` no Humanoid, toda morte é atribuída a "Kali".
  - Sem `leaderstats`, o Billboard não cria a tag.
  - Se o webhook falhar (`pcall`), o feed no jogo continua funcionando.
  - Sem `ListFrame`, o `KillFeedClient` fica preso em `WaitForChild`.

## Implementação
- **Funções importantes:**
  - `KillLogService.getPlayerNamePat(plr)` → `pat .. " " .. plr.Name` (fallback `[C]`).
  - `getRichPlayerString(plr)` → `<font color="#HEX">[Pat] Nome</font>`.
  - `sendDiscordEmbed(killer, victim)` → 3 casos (suicídio, PvP, Kali) com cor do time, autor, thumbnail e descrição.
  - `Billboard.onCharacter(character)` → cria a tag na Head e conecta as atualizações.
- **Variáveis relevantes:** `WEBHOOK_URL` (hardcoded, igual ao do SegurarService), `KALI_AVATAR`, `BILLBOARD_SIZE = UDim2.new(0, 340, 0, 58)`.
- **Estruturas de dados:** tabela de embed do Discord; `BillboardGui` com `Container` → `Nome` e `Informacoes`.
- **Regras de negócio:**
  - Nome do matador em cor do time; vítima idem.
  - VIP deixa o nome dourado (`255, 215, 0`) e acrescenta " [VIP]".
  - A tag mostra divisão/subdivisão/curso, não a patente em si (a patente vai no nome).
- **Limitações conhecidas:**
  - `KillLogService` e `SegurarService` compartilham o **mesmo webhook com token hardcoded** (risco de abuso/banimento do webhook e vazamento de segredo).
  - `creator` é um `ObjectValue` criado pelo `ACS_Server` no momento do dano e destruído após 1 s (`Debris`): mortes por armas não-ACS, ou mortes que demorem mais de 1 s após o último dano, perdem o matador real e aparecem como "Kali".
  - Não há limite de linhas no kill feed: uma sequência rápida de mortes empilha labels por até 6 s.
  - O Billboard conecta `Dispositivo` ao `atualizar`, mas nunca usa o valor (código morto); o `Dispositivo` só aparece no leaderstats.
  - A tag fica na `Head`; com `MaxDistance = 100` some à distância e não há anti-spam de recriação.
  - Se `VIP` demorar mais de 30 s, o jogador fica sem tag para sempre (o script desiste).
  - A tag é 100% server-side (cria BillboardGui no personagem), sem filtro de texto (usa apenas `Player.Name`/valores do leaderstats).

## Estado
**KillLog:** Completo (depende de `creator`), integração Discord ativa.
**Billboard:** Completo, com código morto (`Dispositivo`) e dependência rígida do `leaderstats`.

## Rastreabilidade
- `ServerScriptService.services.KillLogService` → `humanoid.Died` → `local creator = humanoid:FindFirstChild("creator")`.
- `ServerScriptService.services.KillLogService` → `KillFeedEvent:FireAllClients(killerRich .. " <font color='#FF5555'>☠</font> " .. victimRich)`.
- `StarterGui.KillFeedGUI.KillFeedClient` → `KillFeedEvent.OnClientEvent` → `task.delay(6, function() ... lbl:Destroy() end)`.
- `ServerScriptService.Billboard` → `onCharacter` → `infos.Text = divisao.Value .. " | " .. subdivisao.Value .. " | " .. curso.Value`.
- `ServerScriptService.Billboard` → `atualizar` → `nome.Text = player.Name .. " - " .. patente.Value .. " [VIP]"`.

## Links
[[Progressão]] · [[Segurar]] · [[Prisão]]
