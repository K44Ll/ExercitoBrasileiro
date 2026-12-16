---
tags: [revisao, rodada-1, arquitetura]
status: concluido
---

# Arquitetura - Beatriz Vasconcelos

## Resumo

Revisei o bootstrap do projeto: 9 scripts da minha área, os 3 serviços Knit e a hierarquia dos serviços. A estrutura funciona, mas a inicialização não tem um ponto único de verdade: `LoadingUI` libera o servidor quando só a `Patente` saiu de `CARREGANDO...`, o menu não bloqueia o personagem, e o `Knit.Start()` engole qualquer falha de serviço.
Ordem observada: `KnitServer` (3 serviços) → `LS` (leaderstats → patente → time → divisão → itens) → `LoadingUI` (barra 90% → espera `Patente` → 100% → `LoadingFinished`) → menu PLAY → `MainMenuService.LoadCharacter()`.
Nenhum finding Crítico; 1 Alta, 5 Médias, 4 Baixas, 2 Info.

## Findings

| ID | Gravidade | Título | Local | Evidência | Impacto | Correção proposta |
|----|-----------|--------|-------|-----------|---------|-------------------|
| A-01 | Média | Loading libera antes de time/divisão/itens terminarem | `StarterPlayerScripts.LoadingUI` + `ServerScriptService.LS` | `LS` (task.spawn do `PlayerAdded`): `Patente.Value = patente`, depois `datime(plr, patente)`, depois `Div.Value = dadivisao(plr)` (chamada HTTP) e só no fim `DaItem(plr)`. `LoadingUI`: `while patente.Value == "CARREGANDO..." do task.wait(0.1) end` → `notifyLoadedOnce()`. `PatenteService` e `GamepassesService` reagem a `LoadingFinished.OnServerEvent`. | Farda, arma e gamepass são aplicados com o time provisório (auto-assign ou Civil) e antes das ferramentas; o clique PLAY pode trocar o personagem no meio da entrega. Há auto-cura parcial porque `PatenteService` reage a mudança de `Team`. | Publicar um sinal único de "pronto" no fim do pipeline do `LS` (ex.: atributo em `leaderstats`) e fazer `LoadingUI` esperar por ele; ou inverter a ordem e setar `Patente` por último. |
| A-02 | Média | Menu não bloqueia o personagem; segundo spawn no PLAY | `LoadingUI`, `MainMenuService`, `Players.CharacterAutoLoads` | `Players.CharacterAutoLoads = true` (verificado no DataModel); `MainMenuService`: `player:LoadCharacter()`; nenhum script desativa controles (`script_grep "Controls"` só encontra TopbarPlus/RadioGUI; sem uso de `PlayerModule`). | O jogador anda e usa itens atrás do menu; o PLAY destrói e recria o personagem, resetando o que foi entregue antes (ver A-01). | `CharacterAutoLoads = false` e spawn só após o PLAY, ou congelar controles e walk speed enquanto o menu está visível. |
| A-03 | Média | `MoneyService:AddMoney` trava em `WaitForChild("Money2x")` | `ServerScriptService.services.MoneyService` | Linha 15: `plr:WaitForChild("Money2x")` sem timeout; `Economia` cria `2xMoney` (`createValue("BoolValue", "2xMoney", plr, false)`); `AddMoney`/`RemoveMoney` não têm chamadores hoje (`script_grep`). | Qualquer chamador futuro congela a thread para sempre e o bônus 2x nunca aplica. Já registrado em [[Fluxo de Dados]]. | Ler `2xMoney` com timeout e default `false`; alinhar o nome em todos os scripts. |
| A-04 | Média | Bootstrap Knit engole falha e é ponto único | `ServerScriptService.KnitServer` + `services.*` | `Knit.Start():catch(warn)`; `AddServices` requer os 3 ModuleScripts em série; `GamepassesService` indexa `rs.Armas` e `rs.Character` no topo do módulo; `PatenteService` usa `plr.Backpack` sem checar existência. | Um erro de require ou `KnitInit` impede o start de TODOS os serviços Knit, com apenas um warn no Output. | Encapsular cada require/`KnitInit` com `pcall` e log do nome do serviço; `WaitForChild` com timeout nas dependências de topo. |
| A-05 | Alta | Credencial de API embutida no LS, impressa em URL e HTTP sem TLS | `ServerScriptService.LS` | `local API_BASE = "http://node62.lunes.host:3233"`; `local API_PASSWORD = "<segredo>"` (linha 8); `print(url)` (linhas 16-17) imprime a URL com a senha; a mesma URL é usada em `puxapat`, `dadivisao` e `buscarDadoPerfil`. | Senha exposta em qualquer vazamento do place ou do snapshot e no Output do Studio; tráfego em texto claro. | Mover para configuração fora do código (ServerStorage/Secret), usar HTTPS e nunca imprimir a URL. |
| A-06 | Baixa | `LS` sem catch-up e sem limites; `LoadingUI` sem timeout no loop | `ServerScriptService.LS`, `StarterPlayerScripts.LoadingUI` | `LS` só conecta `Players.PlayerAdded` (não varre `Players:GetPlayers()`); `http:GetAsync` sem timeout próprio; `LoadingUI`: `while patente.Value == "CARREGANDO..." do task.wait(0.1) end` sem limite máximo. | Jogador já presente quando o `LS` inicia fica sem leaderstats; API lenta ou presa deixa o menu infinito. | Varrer jogadores existentes no boot; timeout no loop com fallback de menu e aviso. |
| A-07 | Baixa | `AbreGUI` duplica a abertura do armário e acumula referências | `StarterPlayerScripts.AbreGUI` + 24× `Workspace.*.Armario-armario.Lockers.Locker.PROMPT.ProximityPrompt.LocalScript` | `AbreGUI` conecta todo `ProximityPrompt` sob `Armario-armario` (`connectedPrompts[prompt] = true`); o LocalScript do próprio prompt já faz `armarioGUI.Enabled = true` (`script_grep "Armario"`); a tabela nunca é limpa. | A GUI abre por duas conexões e prompts destruídos pelo streaming ficam retidos na tabela em sessões longas; `workspace:GetDescendants()` no boot do cliente é custoso. | Manter uma única camada (remover `AbreGUI` ou os LocalScripts dos prompts) e limpar a tabela em `Destroying`. |
| A-08 | Baixa | `Data.LocalScript` se reparenta para o BoolValue e usa detecção de input legada | `StarterPlayerScripts.Data.LocalScript` | Linhas 10-12: cria `OnMobile` e faz `script.Parent = OnMobile`; usa `KeyboardEnabled`/`TouchEnabled`; `LastInputTypeChanged:Connect(function(inputtype, chat)` usa um 2º parâmetro que a API atual não fornece (docs oficiais: `LastInputTypeChanged(lastInputType)`). | O script "desaparece" do Explorer e fica difícil de depurar; não há branch explícito para console/gamepad; `if not chat` é sempre verdadeiro hoje. | Criar o valor em um Folder estável sem mover o script; usar `UserInputService.PreferredInput` e tratar gamepad. |
| A-09 | Info | Scripts placeholder no boot | `ServerScriptService.Script`, `StarterPlayerScripts.Client` | `print("Hello world!")` e `print("Hello world, from client!")`. | Ruído e falsos pontos de entrada na árvore. | Remover ou marcar como intencionais. |
| A-10 | Média | `SoftShutdown` usa teleporte obsoleto e espera sem limite no `BindToClose` | `ServerScriptService.SoftShutdown` | `TeleportService:TeleportToPrivateServer` (linha 57; docs oficiais marcam obsoleto), `ReserveServer` bloqueante (linha 48) dentro do `BindToClose`, `while #Players:GetPlayers() > 0 do task.wait(1) end` (linhas 64-66). | O shutdown tem orçamento de ~30 s: reservar, teleportar e esperar pode estourar e deixar jogadores na tela "Atualizando servidores". | Usar `TeleportAsync` com `TeleportOptions.ReservedServerId`; reservar antes do fechamento quando possível; limitar a espera. |
| A-11 | Info | Pasta `services` mistura serviços Knit e scripts autônomos | `ServerScriptService.services` | `AddServices` ignora não-ModuleScript (linhas 218-224 do pacote): entram `MoneyService`, `PatenteService`, `GamepassesService`; `SegurarService` e `KillLogService` rodam soltos. | Convenção enganosa: mover ou renomear um script muda o boot sem aviso. | Separar em `services/` (Knit) e `scripts/`, ou documentar no nome. |
| A-12 | Baixa | `MainMenuEvent("Play")` sem validação de estado | `ServerScriptService.MainMenuService` | `menuEvent.OnServerEvent` com debounce de 4 s por jogador, sem flag de "menu exibido" ou "primeira vez"; qualquer cliente pode disparar. | Respawn a cada 4 s (custo e reset de personagem), inclusive sem passar pelo menu. | Validar estado no servidor (flag por sessão; só aceitar após `LoadingFinished`) e centralizar o debounce. |

## Inventário revisado

- Scripts lidos: 19
  - Minha área (9): `ServerScriptService.KnitServer`, `ServerScriptService.Script`, `ServerScriptService.LS`, `ServerScriptService.MainMenuService`, `ServerScriptService.SoftShutdown`, `StarterPlayer.StarterPlayerScripts.Client`, `StarterPlayer.StarterPlayerScripts.Data.LocalScript`, `StarterPlayer.StarterPlayerScripts.AbreGUI`, `StarterPlayer.StarterPlayerScripts.LoadingUI`.
  - Apoio ao bootstrap (10): `services.MoneyService`, `services.PatenteService`, `services.GamepassesService`, `Packages.Knit`, `Packages.Knit.KnitServer`, `ServerScriptService.TextSafety`, `Gamepasses.Launch`, `Gamepasses.radioconfig`, `StarterPlayerScripts.EnviaDevice`, `CDA Revision AC`.
  - Duplicados: nenhum. Cada caminho da minha área retornou uma única instância.
- Instâncias inspecionadas: árvores de `ServerScriptService`, `StarterPlayer`, `ReplicatedStorage` (incl. `Eventos`, `ACS_Engine.Events`, `Packages._Index`), `ServerStorage` e `Workspace.Build-EB.Armario-armario`; propriedades globais `Workspace.StreamingEnabled = true`, `Players.CharacterAutoLoads = true`, `HttpService.HttpEnabled = true`, `ChatVersion = TextChatService`, `StarterPlayer.*`; contagens de `Script`/`LocalScript`/`ModuleScript` (170/137), `Teams` (8) e HUD (9 LocalScripts).
- Documentos do vault revisados: [[Visão Geral]], [[Inicialização]], [[Cliente e Servidor]], [[Fluxo de Dados]], [[Dependências]], [[Catálogo de Arquivos]] (mais [[Manual da Revisão]], [[Equipe de Revisão]] e o Brief).
- Snapshot gravado em `game-source/`: `ServerScriptService/KnitServer.lua`, `ServerScriptService/Script.lua`, `ServerScriptService/LS.lua`, `ServerScriptService/MainMenuService.lua`, `ServerScriptService/SoftShutdown.lua`, `StarterPlayer/StarterPlayerScripts/Client.lua`, `StarterPlayer/StarterPlayerScripts/Data/LocalScript.lua`, `StarterPlayer/StarterPlayerScripts/AbreGUI.lua`, `StarterPlayer/StarterPlayerScripts/LoadingUI.lua`.
  - Exceção documentada: em `LS.lua`, o literal da senha da API foi substituído por `<segredo>` pela regra de nunca gravar segredos; o restante do arquivo é cópia exata.

## Erros na documentação existente

- [[Cliente e Servidor]], tabela de canais: `Eventos.ID` e `PrisaoRemotes.*` aparecem na linha "RemoteFunctions de sistema", mas são `RemoteEvent` (árvore do DataModel: `PrisaoRemotes` = 6 RemoteEvents; `Eventos.ID` = RemoteEvent). Correção: mover para a linha de RemoteEvents.
- [[Cliente e Servidor]], mesma tabela: a linha "RemoteEvents de gameplay | ReplicatedStorage.Eventos (22)" conta 22 remotes, mas são 21 RemoteEvents + 1 RemoteFunction (`Eventos.Check`). Correção: "21 RemoteEvents + `Check` (RemoteFunction)".
- [[Dependências]], tabela de dependências externas: a senha da API está escrita em texto puro. Correção: redigir como `<segredo>` (regra de ouro 4 do manual).
- [[Dependências]], tabela de webhooks do Discord: a lista de scripts omite `ServerScriptService.Gamepasses.radioconfig`, que também tem webhook embutido (URL deliberadamente não reproduzida aqui).

## Perguntas em aberto

1. O menu principal deve congelar o personagem até o PLAY? Hoje não congela (A-02).
2. A entrega de farda/arma/gamepass deveria acontecer somente depois do PLAY? Hoje `LoadingFinished` dispara antes do clique (A-01).
3. `ServerScriptService.Script` e `StarterPlayerScripts.Client` são placeholders intencionais ou esquecidos?
4. `AbreGUI` é necessário, já que cada `ProximityPrompt` do armário já tem LocalScript que abre a GUI?
5. O `SoftShutdown` é usado em produção? Faz sentido reservar servidor antes do shutdown?
6. A API de patente será migrada para HTTPS com segredo fora do código? (A-05)

## Links

[[Home]] · [[Equipe de Revisão]]
