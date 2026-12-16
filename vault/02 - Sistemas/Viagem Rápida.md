---
tags: [sistema, viagem, teleporte, mundo]
status: analisado
---

# Viagem Rápida

## Identificação
- **Objetivo:** rede de teleporte por toque: o jogador toca um ponto, escolhe um destino na GUI e é movido até o ponto correspondente, com restrições por time e por combate.
- **Localização (instâncias):**
  - `Workspace["Viagem Rapida"]` (Folder) com 9 Parts: `PORTÃO`, `BASE-EB`, `ZONA-RECRUTAMENTO`, `ZONA-TREINO`, `PERCURSOS`, `PE_BASE`, `CIE_BASE`, `FE_BASE`, `BAC_BASE` (4 com `ExclusiveTeam`).
  - `StarterGui.ViagemRapidaGUI` → `MainFrame` (`Title`, `BtnFechar`, `ListFrame` com `TemplateButton`, `ViagemRapidaClient`), `Enabled=true`, `MainFrame.Visible=false`.
  - `ReplicatedStorage.Eventos.ViagemRapidaEvent` (RemoteEvent).
- **Arquivos/scripts envolvidos:** `ServerScriptService.ViagemRapidaServer`, `StarterGui.ViagemRapidaGUI.MainFrame.ViagemRapidaClient`.

## Funcionamento

### Inicialização
- Servidor: cria o rastreador de combate para cada jogador e personagem (`HealthChanged`), guardando `inCombat[player] = tick()` quando a vida diminui.
- Cliente: conecta `Touched` dos Parts da pasta (existentes e futuros via `ChildAdded`) e monta os botões de destino a partir de uma tabela fixa.

### Tabela de destinos (duplicada no cliente e no servidor)
| Nome | Exclusivo de | Coordenada |
|---|---|---|
| `PORTÃO` | — | (1469, 2, 4977) |
| `BASE-EB` | — | (3415, 3, 5136) |
| `ZONA-RECRUTAMENTO` | — | (1832, 2, 5223) |
| `ZONA-TREINO` | — | (3170, 2, 5056) |
| `PERCURSOS` | — | (3194, 2, 5274) |
| `PE_BASE` | `[PE] Polícia do Exército` | (2667, 3, 3817) |
| `CIE_BASE` | `[CIE] Centro de Inteligência do Exército` | (3126, 3, 4600) |
| `FE_BASE` | `[FE] Forças Especiais` | (2649, 3, 4598) |
| `BAC_BASE` | `[BAC] Comandos` | (3146, 3, 3816) |

### Condições de execução
- **Cliente (abrir a GUI):** jogador não pode ser `[C] Civil`; se o ponto tiver `ExclusiveTeam`, o time precisa ser exatamente o do `StringValue`; Humanoid vivo; sem dano nos últimos 15 s.
- **Servidor (efetuar o teleporte):** mesmas regras de time e exclusividade, mais o combat log de 15 s; só então `character:PivotTo(destino.CFrame * CFrame.new(0, 4, 0))`.

### Estados
`debounce` (cliente: 2 s por toque, 3 s quando avisa combate), `lastDamageTime` (cliente), `inCombat[player]` (servidor), `gui.Visible` (aberta/fechada), `fadeGui` (transição).

### Eventos que alteram estado
- `Part.Touched` por personagem → abre a GUI (`OpenGUI(part.Name)`).
- Clique num botão → esconde a GUI, escurece a tela, dispara `ViagemRapidaEvent:FireServer(nome)`, espera 0,5 s, clareia e destrói a transição.
- `BtnFechar.MouseButton1Click` → fecha.

### Resultados produzidos
- Personagem reposicionado 4 studs acima do destino.
- GUI refeita a cada abertura (botões antigos destruídos, exceto o template).

## Dependências
- **Módulos utilizados:** nenhum.
- **Serviços:** `Players`, `ReplicatedStorage`, `StarterGui`, `TweenService`, `UserInputService`.
- **Eventos recebidos:** `Touched`, `ChildAdded`, `ViagemRapidaEvent.OnServerEvent`.
- **Eventos enviados:** `ViagemRapidaEvent:FireServer(destinoName)`.
- **Dados consumidos:** `player.Team`, `ExclusiveTeam.Value`, `Humanoid.Health`.
- **Dados produzidos:** nova `CFrame` do personagem.

## Integrações
- **Mundo:** os 9 pontos estão descritos em [[Mundo]].
- **Portões/bases:** a viagem é o caminho alternativo aos portões; destinos exclusivos ficam nas bases.
- **Regras:** ver [[Regras]].
- **Falha de dependência:** se um destino não existir no servidor, o servidor retorna silenciosamente (o cliente já fez o fade, dando impressão de falha).

## Implementação
- **Funções importantes:** `SetupCombatTracker` (servidor), `ApplyHover`, `OpenGUI`, `SetupToucho`, `TrySetupParts` (cliente).
- **Variáveis relevantes:** `COMBAT_TIMEOUT = 15`, `DESTINOS`, `debounce`, `locaisAtuais`.
- **Regras de negócio:** civis não viajam; destinos exclusivos por time; combate bloqueia.
- **Limitações conhecidas:**
  - **Sem validação de origem no servidor:** qualquer cliente pode disparar `ViagemRapidaEvent` com qualquer destino (respeitando time/exclusividade/combate) de qualquer lugar do mapa.
  - **Combat log assimétrico:** só conta dano **recebido** (`HealthChanged` diminuindo); quem ataca não entra em combate e pode viajar.
  - `inCombat` não é limpo quando o jogador sai do servidor (leak).
  - Sem cooldown no servidor: após o toque, o cliente tem 2 s de debounce, mas o remote pode ser disparado em sequência.
  - Tabela de destinos duplicada no cliente: novos pontos/partes renomeadas não aparecem na GUI (o cliente nem verifica se a part existe).
  - O fade é cosmético: se o servidor negar, o jogador vê a transição e continua no lugar.
  - `PivotTo` não verifica se o destino está ocupado/colidindo; o deslocamento fixo de +4 studs pode falhar em tetos baixos (inferido).
  - `Workspace.FE_BASE` (Part órfã em (2608,3,4143) com `ExclusiveTeam`) não é usada; o destino real está na pasta.

## Estado
**Completo em funcionalidade / parcial em segurança.** O teleporte e a GUI funcionam pelo código; faltam validação de origem, cooldown e um combat log dos dois lados.

## Rastreabilidade
- `ServerScriptService.ViagemRapidaServer` → `viagemEvent.OnServerEvent:Connect(function(player, destinoName)` → `if player.Team and player.Team.Name == "[C] Civil" then return end` → `local excl = destinoPart:FindFirstChild("ExclusiveTeam")` → `character:PivotTo(destinoPart.CFrame * CFrame.new(0, 4, 0))`.
- `ServerScriptService.ViagemRapidaServer` → `humanoid.HealthChanged` → `if health < lastHealth then inCombat[player] = tick() end`.
- `StarterGui.ViagemRapidaGUI.MainFrame.ViagemRapidaClient` → `local DESTINOS = {...}` (tabela fixa) → `OpenGUI` → `viagemEvent:FireServer(destino.Name)`.
- `StarterGui.ViagemRapidaGUI.MainFrame.ViagemRapidaClient` → `SetupToucho(part)` → `part.Touched:Connect` → `OpenGUI(part.Name)`.

## Links
[[Mundo]] · [[Regras]] · [[Estados]] · [[Portas e Interações do Mundo]]
