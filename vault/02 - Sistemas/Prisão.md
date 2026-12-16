---
tags: [sistema, roleplay, prisao, detencao]
status: analisado
---

# Prisão

## Identificação
- **Objetivo:** dar aos oficiais uma ferramenta para prender jogadores (ou NPCs) em celas com contador de tempo, motivo filtrado e persistência da pena entre servidores.
- **Localização (instâncias):**
  - Ferramenta: `ServerStorage.Prisão` (Tool, `RequiresHandle = false`, `CanBeDropped = false`, sem `Handle`; filho `ToolClient` (LocalScript)).
  - Remotes: `ReplicatedStorage.PrisaoRemotes` → `AbrirGUI`, `ConfirmarPrisao`, `CancelarPrisao`, `UpdateCountdown`, `LiberarPreso`, `SolicitarAlvo` (todos RemoteEvent).
  - Celas: `Workspace.PRISAO.Cela1` … `Cela8` (Model, cada uma com uma `Porta` do tipo `UnionOperation`).
  - GUIs do oficial e do preso são criadas em runtime em `PlayerGui`.
- **Arquivos/scripts envolvidos:**
  - `ServerScriptService.PrisaoServer`
  - `StarterPlayer.StarterPlayerScripts.PrisaoClient`
  - `ServerStorage.Prisão.ToolClient`
  - `ServerScriptService.TextSafety` (validação/filtro do motivo)

## Funcionamento
- **Inicialização:**
  - `PrisaoServer` espera os 6 remotes, o `TextSafety` e o Tool, e em `Players.PlayerAdded` chama `darTool` e `verificarPendencia`.
  - `darTool` espera `leaderstats` e `Patente`, aguarda sair de `CARREGANDO...` (até 15 s), confere `isOficial` e clona a Tool no `Backpack` e no `StarterGear`.
  - `ToolClient` (na Tool) liga o modo ao equipar, troca o cursor para mira, e em `Activated` identifica o alvo sob o mouse (`mouse.Target` → ancestro Model com Humanoid vivo) e dispara `SolicitarAlvo:FireServer(targetPlayer ou char)`.
  - `PrisaoClient` escuta `AbrirGUI`, `UpdateCountdown` e `LiberarPreso`, construindo as GUIs dinamicamente.
- **Condições de execução:**
  - O oficial precisa estar na patente de oficial (`isOficial`: `Patente` carregada e **não** presente em `NAO_OFICIAIS`).
  - O alvo precisa existir e não ser o próprio oficial; não pode já estar preso (`celaState[i].preso == alvo`).
  - O motivo passa por `TextSafety.ValidateFreeText` (máx. 100 caracteres), rate-limit de 30 s (`PrisonReason`) e `TextSafety.FilterForUser`.
  - O tempo é `math.clamp(math.floor(tonumber(tempoMinutos)), 1, 60) * 60` segundos.
- **Estados:**
  - `celaState[1..8] = { ocupado, preso, countdown }`.
  - `pendencias` (não usado como tabela; o DataStore é a fonte).
  - `aguardandoConfirmacao[oficial.UserId] = alvo`.
  - Cliente: `oficialGui`, `presoGui`, `countdownLabel`.
- **Eventos que alteram estado:** `SolicitarAlvo.OnServerEvent`, `ConfirmarPrisao.OnServerEvent`, `CancelarPrisao.OnServerEvent`, `Players.PlayerAdded/PlayerRemoving`, `Patente.Value` (property changed), `Humanoid.Died`? (não trata morte), `UpdateCountdown.OnClientEvent`, `LiberarPreso.OnClientEvent`.
- **Resultados produzidos:** teleporte do preso para o pivot da cela +3 studs, fechamento da porta (Tween para a posição original), contador atualizado a cada segundo no cliente, abertura da porta e liberação ao fim, e gravação da pena restante no DataStore `PrisaoEB_v1`.

```mermaid
sequenceDiagram
    participant O as Oficial (ToolClient)
    participant S as PrisaoServer
    participant C as PrisaoClient
    participant DS as DataStore PrisaoEB_v1
    O->>S: SolicitarAlvo(alvo)
    S->>S: isOficial? alvo já preso? é ele mesmo?
    S-->>C: AbrirGUI(nome, userId)
    C->>C: formulário motivo + tempo
    C->>S: ConfirmarPrisao(motivo, minutos)
    S->>S: ValidateFreeText + rate limit + FilterForUser
    S->>S: escolherCela() + prenderJogador()
    Note over S: getCelaSpawnCFrame procura workspace.CelaN<br/>e falha (celas estão em Workspace.PRISAO)
    S-->>C: UpdateCountdown(segundos, motivo, oficial, cela)
    loop a cada 1 s
        S->>S: remaining -= 1 (salva a cada 10 s)
        S-->>C: UpdateCountdown(remaining, ...)
    end
    S->>DS: SetAsync/RemoveAsync
    S-->>C: LiberarPreso
```

## Dependências
- **Módulos utilizados:** `ServerScriptService.TextSafety` (`ValidateFreeText`, `CheckRateLimit`, `FilterForUser`).
- **Funções chamadas:** `isOficial`, `getPorta`, `fecharPorta`, `abrirPorta`, `getCelaSpawnCFrame`, `escolherCela`, `salvarPendencia`, `limparPendencia`, `carregarPendencia`, `iniciarCountdown`, `prenderJogador`, `darTool`, `verificarPendencia`.
- **Eventos recebidos:** os 6 remotes de `PrisaoRemotes`; `Players.PlayerAdded/PlayerRemoving`; `leaderstats.Patente` changed.
- **Eventos enviados:** `AbrirGUI`, `UpdateCountdown`, `LiberarPreso` (servidor → cliente); `ConfirmarPrisao`, `CancelarPrisao`, `SolicitarAlvo` (cliente → servidor).
- **Dados consumidos:** `Player.leaderstats.Patente`, `Player.Character.HumanoidRootPart`, `Workspace.PRISAO.CelaN` (na prática não alcançados), `DataStore PrisaoEB_v1`.
- **Dados produzidos:** DataStore `PrisaoEB_v1` (chave = UserId, valor `{ tempo = segundos }`), Tool no inventário do oficial.

## Integrações
- **Sistemas relacionados:** [[Progressão]] (patente decide quem pode prender), [[Segurar]] (outra ferramenta de "controle" de jogadores), [[KillLog e Billboard]] (patente exibida na tag e usada no kill log).
- **Como se comunicam:** tudo via `leaderstats.Patente` e `PrisaoRemotes`.
- **O que acontece se a dependência falhar:**
  - Sem `leaderstats.Patente` em 30 s, `darTool` desiste: oficial fica sem a Tool.
  - Sem `TextSafety`, o servidor quebra no require.
  - Sem DataStore, as penas não persistem (pcall engole o erro).
  - Se o alvo sair do jogo entre o clique e a confirmação, a prisão é abortada com warn.

## Implementação
- **Funções importantes:**
  - `isOficial(plr)` → `return not NAO_OFICIAIS[pat.Value]` (**lista de exclusão**: qualquer patente desconhecida é tratada como oficial).
  - `escolherCela()` → sorteia cela desocupada; se todas ocupadas, pega a de menor contagem (sempre 1).
  - `prenderJogador(preso, celaIndex, tempo, motivo, oficial)` → teleporta o `HumanoidRootPart` para `cf * CFrame.new(0, 3, 0)` e inicia o countdown.
  - `iniciarCountdown(...)` → marca a cela, fecha a porta, dispara `UpdateCountdown`, conta 1 s por vez e salva a cada 10 s, libera ao final.
  - `verificarPendencia(plr)` → se houver pena salva, aplica **5 minutos fixos** ("Fuga durante cumprir pena", autor "Sistema") após 2 s.
  - `darTool(plr)` → concede a Tool a oficiais e reage a mudanças de patente.
- **Variáveis relevantes:** `NUM_CELAS = 8`, `PRISON_TEXT_COOLDOWN = 30`, `PRISON_REASON_MAX_LENGTH = 100`, `NAO_OFICIAIS` (Civil, Recruta, Soldado, Cabo, 3º/2º/1º Sargento, Subtenente, "CARREGANDO...").
- **Estruturas de dados:** `celaState` (array de registros por cela), `aguardandoConfirmacao` (mapa UserId → alvo), `portaOrigins` (CFrame original por cela).
- **Regras de negócio:**
  - Só oficiais prendem; o tempo é limitado a 1–60 minutos; o motivo é filtrado por texto do Roblox para jogadores.
  - NPCs não recebem motivo: o servidor usa "Detencao" fixo e não replica texto livre.
  - Pena pendente ao reentrar = nova prisão de 5 minutos.
- **Limitações conhecidas / defeitos confirmados:**
  - **Celas no caminho errado (gravidade alta):** `getCelaSpawnCFrame` e `getPorta` procuram `workspace:FindFirstChild("Cela" .. i)`, mas as celas existem em `Workspace.PRISAO.CelaN`. Nenhum script reparenta as celas (verificado por varredura de fontes). Resultado: `prenderJogador` sempre cai em `warn("[PrisaoServer] Cela" .. celaIndex .. " não encontrada!")` e **nenhuma prisão é aplicada** no estado atual do lugar.
  - `darTool` remove a Tool do `Backpack` em rebaixamento, mas **não** do `StarterGear`: o oficial rebaixado continua recebendo a Tool ao respawnar.
  - O ramo de `prenderJogador` para `Model` (linha única comprimida) aceita qualquer Model vindo do cliente (inclusive o personagem de um jogador disfarçado de NPC): teleporta o HRP e inicia um countdown **sem** `UpdateCountdown`/`LiberarPreso` para o preso e sem filtrar motivo.
  - `SolicitarAlvo` aceita um `Model` e abre a GUI do oficial com `AbrirGUI:FireClient(oficial, alvo.Name, 0)`; o oficial pode confirmar e prender o Model sem motivo filtrado.
  - `PlayerRemoving` salva a pena restante, mas deixa `celaState[i].ocupado = true` até a thread do countdown liberar; se o servidor fechar antes, a pena pode se perder (não há `BindToClose` neste sistema).
  - O countdown salva a cada 10 s com `SetAsync`; não há session-lock, então um rejoin rápido pode sobrescrever a pena com valor antigo.
  - Sem verificação de distância entre oficial e alvo: o oficial pode prender remotamente enquanto o alvo estiver online.
  - `isOficial` usa lista de exclusão: patentes novas/desconhecidas (ex.: grafia diferente de `°` ou `º`, `[Al] Aluno`, `[Dev]`) ganham a Tool indevidamente.
  - `UpdateCountdown` é disparado todo segundo por preso; a GUI do preso ignora o `celaIndex` recebido.
  - A GUI do oficial não trata o caso do alvo morrer/sair durante o preenchimento; o servidor aborta com warn.
  - O cliente valida `1-60` antes de enviar, mas o servidor também clampa (defesa dupla correta).

## Estado
**Parcialmente funcional / quebrado na colocação**: a UI, os remotes, a validação de motivo e o fluxo de dados estão completos, mas a prisão efetiva falha porque as celas estão aninhadas em `Workspace.PRISAO`. Nenhum playtest foi rodado (somente leitura).

## Rastreabilidade
- `ServerScriptService.PrisaoServer` → `getPorta` → `local cela = workspace:FindFirstChild("Cela" .. celaIndex)`.
- `ServerScriptService.PrisaoServer` → `prenderJogador` → `if not cf then warn("[PrisaoServer] Cela" .. celaIndex .. " não encontrada!") return end`.
- `ServerScriptService.PrisaoServer` → `isOficial` → `return not NAO_OFICIAIS[pat.Value]`.
- `ServerScriptService.PrisaoServer` → `ConfirmarPrisao.OnServerEvent` → `local tempo = math.clamp(math.floor(tempoNumero), 1, 60) * 60`.
- `ServerStorage.Prisão.ToolClient` → `tool.Activated` → `SolicitarAlvo:FireServer(targetPlayer)` / `SolicitarAlvo:FireServer(char)`.
- `StarterPlayer.StarterPlayerScripts.PrisaoClient` → `UpdateCountdown.OnClientEvent` → `criarGUIPreso(tempoRestante, motivo, nomeOficial)`.

## Links
[[Progressão]] · [[Segurar]] · [[KillLog e Billboard]]
