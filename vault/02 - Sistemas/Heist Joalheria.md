---
tags: [sistema, heist, economia, joalheria]
status: parcial
---

# Heist Joalheria

## Identificação
- **Objetivo:** assalto à joalheria: iniciar o assalto, hackear a porta de aço, quebrar as vitrines, acumular joias, vendê-las na loja da Kali e comprar equipamentos (Jammer / FN FAL), com alarme e HUD.
- **Localização (instâncias):**
  - `Workspace.LADO DE FORA.Joalheria` — `Botão` (Model com `Base`/`Cor`), `Porta` (Model com `Luz`/`Paredes`), `Porta 2` (Part), `Porta 2 ForceField` (Part), `Sirene` (Part com `Sound`), **10** `JoiasStand` (cada um com `promptPart`, `Vidro`, `Joias`, `breakSound`, `pickSound`, `resistanceSound`, `EmitterGlass`).
  - `Workspace.LADO DE FORA.Kali` — NPC (R6) sem prompt no Edit.
  - `ReplicatedStorage.Eventos` — `Heist_HackStart`, `Heist_HackSubmit`, `Heist_BreakGlass`, `Heist_BuyJammer`, `Heist_SellJewels`, `Heist_Alarm`, `Heist_HUD`, `Heist_Notification`, `Heist_BuyFAL` e `JoalheriaAlarme` (RemoteEvents).
  - `ServerStorage.Jammer` (Tool), `ReplicatedStorage.Armas` (`FN FAL`, `golden AK-47`).
- **Arquivos/scripts envolvidos:** `ServerScriptService.HeistJoalheriaV2`, `StarterPlayer.StarterPlayerScripts.HeistClientSystem`.

## Funcionamento

### Inicialização
- Servidor: espera `Workspace.Joalheria` e `Workspace.Kali` e os RemoteEvents. Cria no `Botão` um `ProximityPrompt` “Iniciar Assalto” (hold 2 s, 15 studs), na `Porta 2` um prompt “Hackear Porta de Aço” (hold 1 s, desabilitado) e na `Sirene` um prompt “Atrasar Alarme (Jammer)” (hold 3 s). Para cada `JoiasStand`, cria “Quebrar Vidro e Roubar” (hold 2 s, desabilitado).
- Cliente: cria HUD de joias, a GUI do minigame de hackeamento e a GUI da loja da Kali; conecta os eventos e, após 2 s, garante um prompt “Falar com Kali” no NPC.

### Constantes
| Constante | Valor | Uso |
|---|---|---|
| `COOLDOWN_TIME` | 600 s | duração máxima do assalto (auto-stop) |
| `JAMMER_PRICE` | 2000 | preço do Jammer na Kali |
| `FAL_PRICE` | 2000 | preço da FN FAL na Kali |
| `JAMMER_DELAY` | 30 s | atraso do alarme se o Jammer foi usado |

### Estados (servidor)
`state = { isRobberyActive, isDoorHacked, jammerUsed, robbers (por UserId), startTime, alarmSound }`.

### Fluxo
1. **Início** (`MainPrompt.Triggered`): bloqueia times militares (`PE, FE, BAC, CIE, OF, GD, PR`; a lista inclui o time inexistente `Black Team`). Marca o jogador como ladrão, fecha as portas de aço (`DiamondPlate`, cinza escuro), habilita o hack, dispara o alarme (ou agenda +30 s se `jammerUsed`), envia HUD “Start” e notificação. Agenda `stopRobbery` após 600 s.
2. **Hack**: o prompt da `Porta 2` envia `Heist_HackStart` ao cliente, que mostra um anagrama de palavra (`JOIA`, `DIAMANTE`, `ESMERALDA`, `RICO`, `DINHEIRO`, `MILIONARIO`) com 30 s de tempo. O cliente envia `Heist_HackSubmit(true/false)`; **o servidor confia no booleano**. Em sucesso: `Porta 2` e `ForceField` ficam invisíveis/não colidíveis e os prompts das vitrines são habilitados.
3. **Vidrines**: o prompt só funciona com `isDoorHacked`; militares são bloqueados. Esconde vidro e joias, toca `breakSound`, soma 1 ao atributo `Joias` do jogador e atualiza o HUD.
4. **Venda** (`Heist_SellJewels`, na Kali): cada joia vale `math.random(1000, 3000)`; credita em `player.Economia.Dinheiro`, zera o atributo e remove o jogador da lista de ladrões. Se não restar ninguém, encerra o assalto.
5. **Compras** (`Heist_BuyJammer` / `Heist_BuyFAL`): cobra 2000 do `Economia.Dinheiro` e clona o Jammer (`ServerStorage`) ou a FN FAL (`ReplicatedStorage.Armas`) para o `Backpack`.
6. **Jammer**: se o jogador tiver a Tool Jammer (na mão ou mochila), ela é destruída e `jammerUsed` (global do servidor) passa a `true`.
7. **Alarme**: o servidor envia `Heist_Alarm(true)` apenas para jogadores de times militares, toca som na `Sirene` e notifica. No cliente, um `Sound` local toca em loop.
8. **Encerramento** (`stopRobbery`): reseta o estado, abre as portas (vidro ciano), reabilita o prompt principal, envia HUD “Stop” e `Alarm(false)` a todos, restaura vitrines/vidros e desabilita os prompts até um novo assalto.

## Dependências
- **Módulos utilizados:** nenhum (tudo inline).
- **Serviços:** `Players`, `Teams`, `TweenService` (não usado, mas citado nas GUIs), `ReplicatedStorage`, `ServerStorage`.
- **Eventos recebidos:** `MainPrompt.Triggered`, `hackPrompt.Triggered`, `jammerPrompt.Triggered`, `QuebrarPrompt.Triggered`, `Heist_HackSubmit.OnServerEvent`, `Heist_BuyJammer.OnServerEvent`, `Heist_BuyFAL.OnServerEvent`, `Heist_SellJewels.OnServerEvent`.
- **Eventos enviados:** `Heist_HackStart`, `Heist_Alarm`, `Heist_HUD`, `Heist_Notification` (FireClient) e `Heist_Alarm(false)`/`Heist_HUD("Stop")` (FireAllClients).
- **Dados consumidos:** `player.Team`, `player.Economia.Dinheiro`, atributo `Joias`, Tools no `Backpack`.
- **Dados produzidos:** atributo `Joias`, `Economia.Dinheiro`, Tools Jammer/FN FAL, materiais/visibilidade das portas e vitrines.

## Integrações
- **Economia (MoneyService):** o heist altera `Dinheiro` diretamente, sem passar pelo `MoneyService`; o multiplicador `Money2x` **não** se aplica à venda de joias nem às compras.
- **Scanner de armas:** uma FN FAL comprada por civil é destruída ao passar no scanner (`Workspace.Scanner.view.Script`) — sistemas se anulam.
- **PIX / Kali:** a loja da Kali divide a GUI com os botões de venda/compra (o dinheiro vendido pode ser transferido por PIX).
- **Portas (`portaconfig`):** tenta girar `Joalheria.Porta` por toque, mas `Porta` é `Model` (não `Part`) → `porta.Touched` erra e o script deve abortar antes das demais portas (inferido; exige playtest).
- **Falha de dependência:** sem `Workspace.Joalheria` no topo, o servidor trava no `WaitForChild` e nada do heist inicia.

## Implementação
- **Funções importantes:** `getPromptParent`, `modifyParts`, `setPortasAco`, `triggerAlarm`, `stopRobbery`, `shuffle` (cliente).
- **Variáveis relevantes:** `militaryTeams`, `state`, `palavras`, `hackActive`, `timeLimit`.
- **Regras de negócio:** militares não podem assaltar; só quem hackeou pode quebrar vidros; a venda encerra a participação.
- **Limitações conhecidas:**
  - `HeistJoalheriaV2` faz `Workspace:WaitForChild("Joalheria")` e `Workspace:WaitForChild("Kali")`, mas ambas estão dentro de `Workspace.LADO DE FORA` (confirmado: `Workspace:FindFirstChild("Joalheria") == nil`). O script trava na linha 8 e nunca roda. O cliente trava em `WaitForChild("Kali")` (linha 274).
  - O servidor confia no resultado do hack enviado pelo cliente (`Heist_HackSubmit`) → exploit trivial para pular o minigame.
  - `Heist_BuyJammer`, `Heist_BuyFAL` e `Heist_SellJewels` não validam distância/local: podem ser disparados de qualquer lugar.
  - `jammerUsed` é global do servidor, não por jogador; usar o Jammer fora de um assalto deixa o atraso “armado” para o próximo.
  - `COOLDOWN_TIME` é apenas duração máxima: ao encerrar, o prompt é reabilitado imediatamente (não há cooldown real entre assaltos).
  - `Heist_BreakGlass` e `JoalheriaAlarme` existem em `Eventos` mas nenhum script os usa.
  - `robbers` nunca é limpo quando um jogador sai do servidor (só no stop por tempo).
  - `tick()` (deprecado) usado no controle de tempo.

## Estado
**Parcialmente implementado / provavelmente inativo.** O código do loop do assalto está completo, mas os `WaitForChild` de `Joalheria` e `Kali` impedem a inicialização com a hierarquia atual; mesmo corrigindo, há dependência do cliente no hack e remotes sem validação de local.

## Rastreabilidade
- `ServerScriptService.HeistJoalheriaV2` → `local joalheria = Workspace:WaitForChild("Joalheria")` / `local kali = Workspace:WaitForChild("Kali")`.
- `ServerScriptService.HeistJoalheriaV2` → `if player.Team and table.find(militaryTeams, player.Team.Name) then` → bloqueio militar.
- `ServerScriptService.HeistJoalheriaV2` → `r_HackSubmit.OnServerEvent:Connect(function(player, success)` → `if success and not state.isDoorHacked then` (confiança no cliente).
- `ServerScriptService.HeistJoalheriaV2` → `prompt.Triggered` das vitrines → `player:SetAttribute("Joias", current + 1)`.
- `ServerScriptService.HeistJoalheriaV2` → `r_SellJewels.OnServerEvent` → `for i = 1, joias do totalGanhos = totalGanhos + math.random(1000, 3000) end`.
- `StarterPlayer.StarterPlayerScripts.HeistClientSystem` → `eventos:WaitForChild("Heist_HackStart").OnClientEvent` → `shuffle(currentWord)` / timer de 30 s.
- `StarterPlayer.StarterPlayerScripts.HeistClientSystem` → `local kaliModel = Workspace:WaitForChild("Kali")` → `ProximityPromptService.PromptTriggered` abre a loja.

## Links
[[Mundo]] · [[Regras]] · [[Estados]] · [[PIX]] · [[Portas e Interações do Mundo]] · [[Viagem Rápida]]
