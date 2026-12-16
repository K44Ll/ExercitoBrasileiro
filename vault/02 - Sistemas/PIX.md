---
tags: [sistema, pix, economia, banco]
status: parcial
---

# PIX

## Identificação
- **Objetivo:** permitir transferências de dinheiro entre jogadores via “caixa eletrônico” (PIX), com taxa aleatória, limite de destino e cooldown.
- **Localização (instâncias):**
  - `Workspace.LADO DE FORA.BankBuild` — **2 modelos** (em (767,12,4436) e (767,12,4224)), cada um com **4** `CaixaEletronico` (Part + Unions) → **8 caixas**.
  - `ReplicatedStorage.Packages.Knit` (framework), `ReplicatedStorage.Eventos` (não usado pelo PIX).
- **Arquivos/scripts envolvidos:**
  - `ServerScriptService.BankSystemServer` (cria o prompt `PixPrompt` nos caixas).
  - `ServerScriptService.services.MoneyService` (Knit Service; `Client:SendPix` e `Pix`).
  - `StarterPlayer.StarterPlayerScripts.PixClientSystem` (GUI e chamada ao serviço).

## Funcionamento

### Inicialização
- `BankSystemServer` faz `Workspace:WaitForChild("BankBuild")` e, para cada filho `CaixaEletronico`, cria um `ProximityPrompt` chamado `PixPrompt` (“Acessar Caixa Eletrônico” / “Fazer um PIX”, hold 1 s, 15 studs) na primeira `BasePart` do modelo. Também reage a novos caixas via `ChildAdded`.
- `PixClientSystem` cria uma `ScreenGui` `PixGUI` (DisplayOrder 110) com campos “Nome do Jogador”, “Valor ($)”, botão “ENVIAR PIX” e “SAIR”.

### Fluxo
1. O jogador aciona o `PixPrompt` → `ProximityPromptService.PromptTriggered` no cliente (se `prompt.Name == "PixPrompt"`) mostra a GUI e limpa os campos.
2. Ao clicar em enviar: valida campos localmente (`targetName ~= ""`, `amount > 0`), bloqueia cliques repetidos (`isProcessing`), exige `Knit` carregado.
3. `Knit.OnStart():andThen(...)` → `MoneyService:SendPix(targetName, amount)`.
4. No servidor (`MoneyService.Client:SendPix`):
   - tipos válidos; nome validado por `TextSafety.ValidateIdentifier` (máx. 50);
   - `TextSafety.CheckRateLimit(player, "PixTransfer", 30)` → **cooldown de 30 s**;
   - valor arredondado (`math.floor`) e > 0;
   - saldo suficiente em `player.Economia.Dinheiro`;
   - localiza o destino por `Name` **ou** `DisplayName` (case-insensitive, primeiro encontrado);
   - proíbe enviar para si mesmo;
   - chama `self.Server:Pix(player, targetPlayer, amount)`.
5. `MoneyService:Pix(emissor, remetente, q)`: `taxa = q * random(10..30)/100`; `emissor -= q`; `remetente += q - taxa`. **A taxa é descontada de quem recebe**, não de quem envia.
6. Retorno `(sucesso, mensagem)` exibido via `StarterGui:SetCore("SendNotification")`; em sucesso a GUI fecha.

### Estados
`isProcessing` (cliente), cooldown de 30 s por jogador no servidor (`TextSafety`), saldo (`Economia.Dinheiro`).

## Dependências
- **Módulos utilizados:** `ReplicatedStorage.Packages.Knit` (cliente e servidor), `ServerScriptService.TextSafety` (servidor: `ValidateIdentifier`, `CheckRateLimit`, `FilterForUser` em outros sistemas).
- **Serviços:** `ProximityPromptService`, `StarterGui`, `Players`, `DataStoreService` (declarado no MoneyService, mas não usado no PIX).
- **Eventos recebidos:** `ProximityPrompt.Triggered` / `PromptTriggered`; chamada Knit `SendPix`.
- **Eventos enviados:** retorno da chamada Knit (`andThen`/`catch`).
- **Dados consumidos:** `player.Economia.Dinheiro`, `Players:GetPlayers()`, `Name`/`DisplayName`.
- **Dados produzidos:** alteração direta de `Economia.Dinheiro` de dois jogadores.

## Integrações
- **Economia:** o PIX altera `Dinheiro` diretamente; o multiplicador `Money2x` (aplicado em `MoneyService:AddMoney`) **não** vale para PIX.
- **Heist:** o dinheiro roubado/vendido na joalheria é o que circula no PIX.
- **Falha de dependência:** `Workspace:WaitForChild("BankBuild")` nunca resolve, porque `BankBuild` está dentro de `Workspace.LADO DE FORA` (confirmado: `Workspace:FindFirstChild("BankBuild") == nil`). Sem isso, nenhum `PixPrompt` é criado e a GUI nunca abre. O cliente em si continua funcional se o prompt existir.

## Implementação
- **Funções importantes:** `MoneyService.Client:SendPix`, `MoneyService:Pix`, `MoneyService:AddMoney/RemoveMoney` (fora do PIX), `addPromptToModel` (BankSystemServer).
- **Variáveis relevantes:** `PIX_COOLDOWN = 30`, `MAX_TARGET_NAME_LENGTH = 50`, `taxat = math.random(10, 30)`.
- **Regras de negócio:** cooldown 30 s; sem autotransferência; destino precisa estar no servidor; taxa aleatória de 10–30%.
- **Limitações conhecidas:**
  - `BankSystemServer` trava no `WaitForChild("BankBuild")` → PIX inacessível na hierarquia atual.
  - Sem confirmação de valor/nome e sem limite máximo; o campo só filtra números no `FocusLost`.
  - Taxa cobrada do receptor (pode zerar/negativar? `q - taxa` é sempre > 0, pois taxa < q).
  - `DisplayName` ambíguo resolve para o primeiro jogador da lista.
  - Transferência não é transacional com DataStore: é alteração em memória (persistência fica a cargo do serviço de dados).
  - O cooldown depende de `TextSafety`; se o módulo falhar, a chamada inteira falha.
  - A GUI é 100% criada no cliente; não há `RemoteEvent` próprio do PIX além do Knit.

## Estado
**Parcialmente implementado.** O fluxo servidor/cliente está completo, mas o sistema está inativo por causa do caminho do `BankBuild`; faltam limites e uma transação de persistência.

## Rastreabilidade
- `ServerScriptService.BankSystemServer` → `local bank = Workspace:WaitForChild("BankBuild")` → `prompt.Name = "PixPrompt"`.
- `ServerScriptService.services.MoneyService` → `local PIX_COOLDOWN = 30` → `TextSafety.CheckRateLimit(player, "PixTransfer", PIX_COOLDOWN)`.
- `ServerScriptService.services.MoneyService` → `function MoneyService:Pix(emissor, remetente, q)` → `local taxat = math.random(10, 30)` → `dinheiroremetente.Value += q - taxa`.
- `StarterPlayer.StarterPlayerScripts.PixClientSystem` → `mainFrame.Visible = true` quando `prompt.Name == "PixPrompt"`.
- `StarterPlayer.StarterPlayerScripts.PixClientSystem` → `MoneyService:SendPix(targetName, amount):andThen(function(sucesso, msg)`.

## Links
[[Mundo]] · [[Heist Joalheria]] · [[Regras]] · [[Estados]]
