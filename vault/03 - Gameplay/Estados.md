---
tags: [gameplay, estados, maquina-de-estados]
status: analisado
---

# Estados

## Identificação
- **Objetivo:** catalogar os estados de jogador e de mundo que os sistemas desta área produzem, onde ficam guardados e como mudam.
- **Fontes:** `ServerScriptService.HeistJoalheriaV2`, `StarterPlayer.StarterPlayerScripts.HeistClientSystem`, `ServerScriptService.TorreServer`, `StarterGui.TorreUI.TorreClient`, `ServerScriptService.ViagemRapidaServer`, `StarterGui.ViagemRapidaGUI.MainFrame.ViagemRapidaClient`, `ServerScriptService.portaconfig`, `StarterPlayer.StarterPlayerScripts.PixClientSystem`, `ServerScriptService.services.MoneyService`, `ServerScriptService.RopeDamper`, `ServerScriptService.PrisaoServer` (externo, resumido).

## Estados do jogador
| Estado | Onde vive | Valores | Quem altera |
|---|---|---|---|
| `Patente` | `leaderstats.Patente` (StringValue) | `CARREGANDO...` → `[C]`, `[Rcr]`, ... | `ServerScriptService.LS` (API externa) |
| `Team` | `Player.Team` | 8 times | `LS` a partir da patente/divisão |
| `Dinheiro` | `player.Economia.Dinheiro` | número | `MoneyService`, heist (joias/compras), outros sistemas |
| `Joias` | atributo do Player | 0..10 por assalto | `HeistJoalheriaV2` (quebra de vitrine / venda) |
| Tools | `Backpack` / mão | `Jammer`, `FN FAL`, `Prisão`, `Prancheta`, comidas | heist, prisão, refeitório, outros |
| `inCombat` | tabela no `ViagemRapidaServer` | timestamp ou ausente | dano recebido (`HealthChanged`) |
| `lastDamageTime` | variável no cliente | timestamp | dano recebido |
| `courseEditing` | tabela no `TorreServer` | nome da pista ou ausente | acionar prompt de torre/parkour |
| `isProcessing` | variável no `PixClientSystem` | `true`/`false` | clique em “ENVIAR PIX” |
| Preso | `celaState` no `PrisaoServer` + DataStore | `ocupado`, `preso`, `countdown`; pendência | oficial prende / tempo expira / reconexão |
| Ladrão | tabela `state.robbers` | `true` por `UserId` | início do assalto, morte, venda |

```mermaid
stateDiagram-v2
  [*] --> Carregando: PlayerAdded
  Carregando --> PatenteDefinida: LS recebe patente da API
  PatenteDefinida --> EmJogo: Team aplicado
  EmJogo --> Preso: oficial confirma prisão
  Preso --> EmJogo: countdown = 0 / liberado
  Preso --> Pendente: sai do jogo
  Pendente --> Preso: reentra (pena de 5 min)
  EmJogo --> EmJogo: muda patente/divisão
```

## Estados do mundo
| Sistema | Estado | Onde vive | Transições |
|---|---|---|---|
| Heist | `isRobberyActive`, `isDoorHacked`, `jammerUsed`, `startTime`, `alarmSound` | tabela `state` no servidor | ver diagrama abaixo |
| Heist (cliente) | `hackActive`, `currentWord`, HUD visível | variáveis locais | eventos `Heist_*` |
| Portões de base | `Aberto` (BoolValue) | em cada portão (`PORTAO-*`) | prompt → tween 5 s → alterna |
| Porta da muralha | `aberto` (BoolValue) | `segmento-muro.Portao-base.Portao.Basepart.aberto` | inalterado (script quebra) |
| Portas giratórias | `aberta`, `movendo` | tabela `portas` em `portaconfig` | toque → abre 90° → 2 s → fecha |
| Torres/Parkour | `activeTest`, `testEndTime`, `passedPlayers` | tabela `courseData` no servidor | `Start` → contagem → fim |
| Torres (UI) | `Frame.Visible` | `TorreUI` | `OpenGui` / clique / “X” |
| Celas | `celaState[i].ocupado/preso/countdown` | tabela no `PrisaoServer` | prende / libera / expira |
| Bandeiras | loop infinito de transparência | script `Animate` | nunca termina |
| RopeDamper | `trackedParts` | duas tabelas no script | novas `RopeConstraint`s / parts destruídas |
| Viagem Rápida | `gui.Visible`, `debounce` | cliente | toque / clique / “SAIR” |
| PIX | `mainFrame.Visible`, `isProcessing` | cliente | prompt / enviar / sair |

```mermaid
stateDiagram-v2
  [*] --> Inativo
  Inativo --> Ativo: MainPrompt acionado (não militar)
  Ativo --> Ativo: alarme / HUD Start
  Ativo --> PortaHackeada: Heist_HackSubmit(true)
  PortaHackeada --> PortaHackeada: quebrar vidro (+1 joia)
  Ativo --> Inativo: 600 s / último ladrão morre
  PortaHackeada --> Inativo: última joia vendida / 600 s / último ladrão morre
  Inativo --> Inativo: stopRobbery restaura portas e vitrines
```

```mermaid
stateDiagram-v2
  [*] --> Ocioso
  Ocioso --> ProvaAtiva: TorreEvent("Start", N)
  ProvaAtiva --> ProvaAtiva: jogador toca fim (entra no ranking)
  ProvaAtiva --> Ocioso: tempo esgotado
```

## Persistência
- **Persistente:** patente/time e economia (sistemas de dados externos), pena de prisão pendente (`PrisaoEB_v1`).
- **Somente em memória (perde no restart):** estado do assalto, portas abertas, provas, `Joias`, `inCombat`, `trackedParts`, `celaState`.
- `Joias` é atributo de sessão: sair do jogo com joias não as salva (não há código de persistência para o atributo).

## Observações
- Não há um “estado global de partida” (round) nos scripts desta área: o mundo é persistente e cada sistema tem sua própria máquina de estados.
- `portaconfig` mantém estado por modelo (`aberta`, `movendo`), mas o erro na Joalheria provavelmente interrompe a inicialização antes das celas (ver [[Portas e Interações do Mundo]]).
- O `RopeDamper` mantém **dois** conjuntos de estado independentes por causa do código duplicado (ver [[Parkour e Obby]]).

## Links
[[Regras]] · [[Heist Joalheria]] · [[Torres]] · [[Viagem Rápida]] · [[PIX]] · [[Portas e Interações do Mundo]] · [[Parkour e Obby]] · [[Mundo]]
