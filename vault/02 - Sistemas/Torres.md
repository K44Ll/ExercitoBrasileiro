---
tags: [sistema, torres, parkour, provas, treinamento]
status: parcial
---

# Torres

## Identificação
- **Objetivo:** permitir que um responsável configure provas cronometradas nas torres e pistas de parkour; durante a prova, registrar quem toca a linha de chegada e exibir o ranking num painel (`SurfaceGui`) na part `Passou-*`.
- **Localização (instâncias):**
  - `Workspace.Torre 1` — `botao-torre1`, `fim-torre1`, `Passou-torre1` (com `SurfaceGui`).
  - `Workspace.Torre 2` — `botao-torre2`, `fim-torre2`, `Passou-torre2`.
  - `Workspace.Parkour 1..4` — `botao-parkourN`, `fim-parkourN`, `Passou-parkourN`.
  - `Workspace.Kit-Obby` — `botao-torre`, `fim-torre`, `Passou-torre`.
  - `StarterGui.TorreUI` (Frame com título, botões 10–30 s e “X”).
  - `ReplicatedStorage.TorreEvent` (RemoteEvent).
- **Arquivos/scripts envolvidos:** `ServerScriptService.TorreServer`, `StarterGui.TorreUI.TorreClient`, `Workspace.Torre 1.botao-torre1.ClickDetector.Script`, `Workspace.Torre 2.botao-torre2.ClickDetector.Script`, `Workspace.Parkour 1..4.botao-parkourN.ClickDetector.Script`, `Workspace.Kit-Obby.botao-torre.ClickDetector.Script` (todos placeholders `print("Hello world!")`).

## Funcionamento

### Inicialização
- `TorreServer` percorre `coursesNames = {"torre","torre2","parkour1","parkour2","parkour3","parkour4","parkur5","parkour5"}` e, para cada nome, procura em **todo o Workspace** (descendentes) as `BasePart` chamadas `botao-<nome>`, `fim-<nome>` e `Passou-<nome>`.
- Para cada botão encontrado cria/reaproveita um `ProximityPrompt` (“Configurar <NOME>”, ObjectText “Painel”, hold 0,5 s, sem line of sight).
- Para cada `Passou-*` monta um `SurfaceGui` (Face Front, 50 px/stud) com `ScrollingFrame`, `UIListLayout` e `UIPadding`, se ainda não existir.

> As partes `botao-torre`, `fim-torre` e `Passou-torre` estão em `Kit-Obby`; `parkur5` e `parkour5` **não existem** em lugar nenhum → `warn("Botão não encontrado para a pista: ...")` para ambos.

### Restrição por patente (configuração)
`forbiddenRanks` bloqueia: `[C]`, `[Rcr]`, `[Sd]`, `[Cb]`, `[3° Sgt]`, `[2° Sgt]`, `[1° Sgt]`, `[ST]` — ou seja, civis e todo o time `[PR] Praças`. Esses valores batem com os códigos canônicos de patente carregados por `ServerScriptService.LS`.

### Fluxo da prova
1. Jogador autorizado aciona o prompt → `courseEditing[player] = nome` → `TorreEvent:FireClient(player, "OpenGui", nome)`.
2. `TorreClient` abre a UI e monta botões de duração: torres `10, 15, 20, 25, 30 s`; parkour `30, 40, 45, 50, 60, 100, 130 s`.
3. Ao clicar, envia `TorreEvent:FireServer("Start", duração)` e fecha a UI.
4. Servidor valida patente de novo, converte a duração (`tonumber`), marca `activeTest = true`, `testEndTime = os.time() + duração`, limpa `passedPlayers`, pinta `fim-*` de verde e conecta `fim.Touched`.
5. Todo jogador que tocar a linha de chegada durante a prova entra na lista (sem checagem de patente ou de ter começado no botão).
6. A cada segundo o painel mostra “PROVA ATIVA - Ns” e a lista “1. Nome…”. Ao fim, a cor volta ao original e o painel mostra “<NOME> APROVADOS”.

## Dependências
- **Módulos utilizados:** nenhum.
- **Serviços:** `ReplicatedStorage`, `Players`, `TweenService` (cliente).
- **Eventos recebidos:** `botao.ProximityPrompt.Triggered`, `fim.Touched`, `TorreEvent.OnServerEvent`.
- **Eventos enviados:** `TorreEvent:FireClient(player, "OpenGui", nome)`; cliente responde `TorreEvent:FireServer("Start", segundos)`.
- **Dados consumidos:** `player.leaderstats.Patente.Value`.
- **Dados produzidos:** ranking em memória (`passedPlayers`) e `SurfaceGui` visual; nada persistido.

## Integrações
- **Parkour:** as pistas `Parkour 1..4` compartilham o mesmo servidor de provas ([[Parkour e Obby]]).
- **Física:** as pontes de corda dos parkours são estabilizadas por `RopeDamper` ([[Parkour e Obby]]).
- **ClickDetectors:** existem `ClickDetector` dentro de cada botão, mas os scripts são placeholders `Hello world!`; quem realmente ativa a configuração é o `ProximityPrompt` criado pelo `TorreServer`.
- **Falha de dependência:** se um `Passou-*` não existir, o painel não é montado, mas a prova ainda roda (só sem placar).

## Implementação
- **Funções importantes:** `findPart(name)`, `setupSurfaceGui(data)`, `updateSurfaceGui(data, timeLeft)`.
- **Variáveis relevantes:** `coursesNames`, `forbiddenRanks`, `courseData`, `courseEditing`.
- **Regras de negócio:** só patentes fora da lista configuram provas; duração é escolhida pelo cliente; ranking é por ordem de chegada (tabela).
- **Limitações conhecidas:**
  - `parkur5` e `parkour5` não existem → dois avisos no console.
  - Nenhuma recompensa é dada aos aprovados: o sistema só exibe o ranking.
  - A duração não é validada no servidor (qualquer número, inclusive negativo ou gigante, pode ser enviado por um cliente que já acionou o prompt).
  - `courseEditing[player]` nunca é limpo quando o jogador sai (leak pequeno).
  - Se `Patente` ainda for `CARREGANDO...`, ela não está na lista proibida → o jogador é autorizado (inferido).
  - `findPart` varre todo o Workspace 8 vezes no boot.
  - Os botões `ClickDetector` não têm handler de `MouseClick` (mortos).

## Estado
**Parcialmente implementado.** O ciclo configurar → iniciar → cronometrar → rankear funciona pelo código; faltam 2 pistas, não há premiação e a validação de duração é fraca.

## Rastreabilidade
- `ServerScriptService.TorreServer` → `local coursesNames = {"torre", "torre2", "parkour1", "parkour2", "parkour3", "parkour4", "parkur5", "parkour5"}`.
- `ServerScriptService.TorreServer` → `forbiddenRanks` (8 códigos de patente).
- `ServerScriptService.TorreServer` → `prompt.Triggered:Connect` → `if pat and forbiddenRanks[pat.Value] then return end` → `event:FireClient(plr, "OpenGui", name)`.
- `ServerScriptService.TorreServer` → `data.connectionFim = data.fim.Touched:Connect` → `table.insert(data.passedPlayers, p.Name)`.
- `StarterGui.TorreUI.TorreClient` → `local torreTimes = {10, 15, 20, 25, 30}` / `local parkourTimes = {30, 40, 45, 50, 60, 100, 130}` → `event:FireServer("Start", t)`.

## Links
[[Mundo]] · [[Parkour e Obby]] · [[Regras]] · [[Estados]] · [[Portas e Interações do Mundo]]
