---
tags: [sistema, mundo, portas, interacoes, fisica]
status: parcial
---

# Portas e Interações do Mundo

## Identificação
- **Objetivo:** documentar tudo o que o jogador pode tocar/ativar no mundo: portas automáticas, portões com `ProximityPrompt`, portas com Gamepass, partes letais, bandeiras animadas, scanner de armas, NPC do refeitório, teleportador e placeholders.
- **Localização (instâncias):** `Workspace.LADO DE FORA`, `Workspace["segmento-muro"]`, `Workspace["BASE-TREINO"]`, `Workspace["Base-BAC"]`, `Workspace["Base-CIE"]`, `Workspace["Base-FE"]`, `Workspace["Base-PE"]`, `Workspace.Scanner`, `Workspace.Refeitório`, `Workspace.PRISAO`.
- **Arquivos/scripts envolvidos:** `ServerScriptService.portaconfig`, `Workspace.BASE-TREINO.botao.ProximityPrompt.Script`, `Workspace.Base-BAC.botao.ProximityPrompt.Script`, `Workspace["segmento-muro"].Portao-base.botao-porta.ProximityPrompt.Script`, `Workspace["segmento-muro"].Part.Script`, `Workspace.Base-BAC.Union.Script`, `Workspace.Base-BAC.Part.Script`, `Workspace.Scanner.view.Script`, `Workspace.Refeitório.Edvaldo.Head.Script`, `Workspace.Refeitório.Edvaldo.Animate`, `Workspace["BASE-TREINO"].Flag.AnimatedFlag.Animate`, `Workspace.LADO DE FORA.PLANALTO.teleportador.teleporter`.

## Funcionamento

### 1. Portas giratórias automáticas — `ServerScriptService.portaconfig`
- Varre `workspace:GetDescendants()` procurando **Models** com um filho chamado `Porta`.
- Para cada model: ao tocar na parte `Porta`, se quem tocou tem `Humanoid`, gira o modelo 90° (`SPEED = rad(90)/s`), espera 2 s e fecha de volta à posição original.
- Sem verificação de time, dono, cela ou trava: qualquer personagem (jogador ou NPC) abre.
- Models encontrados no Edit: `Workspace.LADO DE FORA.Joalheria` (seu filho `Porta` é um **Model** de `Luz`/`Paredes`) e `Workspace.PRISAO.Cela1..Cela8` (filho `Porta` é `UnionOperation`).
- **Defeito inferido:** `Porta` da Joalheria é um Model, e `Model` não tem evento `Touched`; em `porta.Touched:Connect(...)` o script erra e a thread morre. Como a Joalheria aparece antes da PRISAO na ordem de descendentes, as celas provavelmente nunca são conectadas. Não foi possível confirmar sem playtest.

### 2. Portões de base com botão (`ProximityPrompt` + `TweenService`)
Cada script usa o `ProximityPrompt` do botão, localiza o portão (`PORTAO-BAC`/`PORTAO-CIE`/`PORTAO-TREINO`), dá tween de 5 s entre posição fechada/aberta e alterna o `BoolValue` `Aberto` (com som).

| Script (5 cópias) | Portão | Quem pode abrir |
|---|---|---|
| `Workspace.Base-PE.botao.ProximityPrompt.Script` | `Base-PE.PORTAO-BAC` | apenas `[PE] Polícia do Exército` |
| `Workspace.Base-CIE.botao.ProximityPrompt.Script` | `Base-CIE.PORTAO-CIE` | apenas `[CIE] Centro de Inteligência do Exército` |
| `Workspace.Base-BAC.botao.ProximityPrompt.Script` | `Base-BAC.PORTAO-BAC` | apenas `[BAC] Comandos` |
| `Workspace.Base-FE.botao.ProximityPrompt.Script` | `Base-FE.PORTAO-BAC` | apenas `[FE] Forças Especiais` |
| `Workspace.BASE-TREINO.botao.ProximityPrompt.Script` | `BASE-TREINO.PORTAO-TREINO` | todos **exceto** `[PR] Praças`, `[GD] Graduados`, `[C] Civil` |

Os 5 scripts são **diferentes** entre si (posições-alvo e checagem de time mudam por base); a estrutura é a mesma. Todos os portões têm `Aberto` (`BoolValue`) e `Sound`.

### 3. Portão da muralha — `Workspace["segmento-muro"].Portao-base`
- Regra pretendida no script: pode abrir quem **não** for `[C] Civil` nem `[PR] Praças`, **ou** quem for Cabo (`patente.Value == "[Cb] Cabo"`).
- **Defeito confirmado por hierarquia:** o script faz `game.Workspace["Portao-base"].Portao.Basepart`, mas `Portao-base` está dentro de `Workspace["segmento-muro"]` — `Workspace:FindFirstChild("Portao-base")` retorna `nil`. Ao acionar o prompt o script erra e o portão não abre.
- **Defeito de regra:** o valor canônico da patente de Cabo é `[Cb]` (ver `ServerScriptService.LS`), então `"[Cb] Cabo"` nunca casa; Cabos ficam barrados por serem `[PR] Praças` (inferido).

### 4. Porta com Gamepass — `Workspace["segmento-muro"].Part.Script`
- Gamepass `1836212393` (verifica via `MarketplaceService:UserOwnsGamePassAsync`, com cache por `UserId`).
- Passa quem: tem o Gamepass **ou** não é `[C] Civil`/`[PR] Praças` **ou** é Cabo (`[Cb]`, aqui no formato correto).
- Se barrado e for Civil: destrói **todas** as Tools da mão e da mochila e chama `PromptGamePassPurchase`. Cooldown interno de debounce + 2 s após o prompt.
- `debounce` é global (um jogador por vez); a porta fica `Transparency = 1` mas `CanCollide` volta a `true` após 1 s.

### 5. Portas internas `Union` (4 cópias)
`Workspace.Base-{PE,CIE,BAC,FE}.Union.Script`: no `Touched`, se o jogador for do time da base, `CanCollide = false` por 1 s e volta. É uma passagem temporária, não uma porta com estado.

### 6. Partes letais (kill on touch)
`Workspace.Base-{PE,CIE,BAC,FE}.Part.Script` (4 cópias, cada uma com o time da base): se o jogador que tocar **não** for do time da base, `char.Humanoid.Health = 0`. Não há checagem de `plr`/`Humanoid` nulos (NPCs sem dono podem gerar erro) e não há prisão: é morte instantânea.

### 7. Bandeiras animadas — `Flag.AnimatedFlag.Animate`
- Script curto em loop infinito: a cada 0,05 s esconde todos os `MeshPart` e mostra um dos numerados `"1".."16"`, simulando ondulação.
- **13 cópias idênticas** (ver tabela de duplicatas). Cada cópia roda um loop perpétuo no servidor.

### 8. Scanner de armas — `Workspace.Scanner.view.Script`
- Só age para `[C] Civil`.
- Percorre o `Backpack` do jogador e destrói Tools chamadas `FN FAL` ou `golden AK-47`.
- A luz (`luz`) fica vermelha por 1 s e volta a verde sempre; o som toca por 2 s apenas se alguma arma foi encontrada.
- Não verifica a arma equipada na mão (só a mochila), nem tools renomeadas.

### 9. Refeitório / NPC Edvaldo
- `Workspace.Refeitório.Edvaldo.Head.Script` (Script no servidor):
  - Cria um `Dialog` (sistema legado de diálogo) no Head, com `Purpose = Shop`, saudação e escolhas aninhadas.
  - Cada escolha usa `InsertService:LoadAsset(id)` e entrega a primeira `Tool` ao `Backpack` do jogador, **sem custo**: Feijão (`103358098`), Bloxaide (`15112053831`), Pizza (`22596452`), Chocolate (`39258329`).
  - Toca animação `rbxassetid://92411210435875` ao cumprimentar.
- `Workspace.Refeitório.Edvaldo.Animate` é o Animate R6 legado padrão (LocalScript). **Inferido:** por ser LocalScript dentro do Workspace (fora de PlayerScripts/PlayerGui/Character), ele provavelmente não executa no cliente moderno.

### 10. Teleportador do Planalto
`Workspace.LADO DE FORA.PLANALTO.teleportador.teleporter` contém apenas `print("Hello world!")` — o teleportador é decorativo/morto. O teleporte real do jogo é a Viagem Rápida ([[Viagem Rápida]]).

### 11. Luz de emergência da CIE
`Workspace.Base-CIE.Build-CIE.Model.Part.Script`: loop infinito que pisca a part de preto para vermelho com intervalo aleatório (0,1–1 s), ligando `PointLight` e tocando `Sound`.

### 12. Armários (billboard)
`Armario-armario.Part.Script` (24 cópias idênticas): cria um `BillboardGui` com o texto “ARMÁRIO / Interaja para acessar”. É puramente visual; o menu do armário é feito pelos `Lockers.Locker.PROMPT.ProximityPrompt.LocalScript` (24 cópias, sistema de loadout de outra área).

## Dependências
- **Serviços:** `TweenService`, `Teams`, `Players`, `MarketplaceService`, `InsertService`, `RunService` (portaconfig), `ProximityPromptService`.
- **Instâncias de dados:** `BoolValue` `Aberto` em cada portão; `Sound` nos portões e no scanner; `ExclusiveTeam` não é usado por portas.
- **Eventos recebidos:** `ProximityPrompt.Triggered`, `BasePart.Touched`.
- **Eventos enviados:** nenhum `RemoteEvent`; tudo é servidor→mundo.

## Integrações
- **Regras de acesso:** ver [[Regras]] (times e patentes).
- **Prisão:** as mesmas celas são usadas por `ServerScriptService.PrisaoServer` (fora desta área) e por `portaconfig`.
- **Torres/Parkour:** botões de torre usam `ProximityPrompt` próprio do `TorreServer` ([[Torres]], [[Parkour e Obby]]).
- **Se um script de porta falhar:** o portão fica preso no estado atual; não há fallback.

## Implementação

### Tabela de duplicatas (idênticas byte a byte)
| Script | Cópias | Locais |
|---|---|---|
| `Flag.AnimatedFlag.Animate` | 13 | `LADO DE FORA.PLANALTO` (2), `Build-EB` (2), `Base-PE.Build-BPE` (2), `Base-CIE.Build-CIE` (2), `Base-BAC.Build-BAC` (2), `Base-FE.Build-BFE` (2), `BASE-TREINO` (1) |
| `Armario-armario.Part.Script` (billboard) | 24 | `Build-EB` (8), `Base-PE` (4), `Base-CIE` (4), `Base-BAC` (4), `Base-FE` (4) |
| `Lockers.Locker.PROMPT.ProximityPrompt.LocalScript` | 24 | mesmos locais acima (fora do escopo deste doc) |
| Placeholder `print("Hello world!")` | 8 | `LADO DE FORA.PLANALTO.teleportador.teleporter`, `Torre 1.botao-torre1.ClickDetector.Script`, `Torre 2.botao-torre2.ClickDetector.Script`, `Parkour 1..4.botao-parkourN.ClickDetector.Script`, `Kit-Obby.botao-torre.ClickDetector.Script` |

### Scripts únicos/que variam
- 5 gate buttons (variam), 4 Union doors (variam pelo time), 4 kill parts (variam pelo time), 1 Portao-base, 1 Gamepass door, 1 Scanner, 1 Edvaldo.

## Estado
**Parcialmente implementado.**
- Funciona (pelo código): portões de base com prompt, portas Union, kill parts, scanner, bandeiras, refeitório.
- Quebrado/morto: Portão da muralha (caminho errado), teleportador (placeholder), scripts dos botões de Torre/Parkour (`Hello world!`), `portaconfig` (provável erro na Joalheria antes das celas).
- Risco: morte instantânea por toque e autoatendimento das celas (sem trava) se `portaconfig` for corrigido.

## Rastreabilidade
- `ServerScriptService.portaconfig` → loop `workspace:GetDescendants()` → `objeto:IsA("Model") and objeto:FindFirstChild("Porta")` → `porta.Touched:Connect`.
- `Workspace["segmento-muro"].Portao-base.botao-porta.ProximityPrompt.Script` → `local porta = game.Workspace["Portao-base"].Portao.Basepart`.
- `Workspace["segmento-muro"].Part.Script` → `GAMEPASS_ID = 1836212393`; `isCabo = (patente and patente.Value == "[Cb]")`.
- `Workspace.Base-BAC.Part.Script` → `if plr.Team ~= teams["[BAC] Comandos"] then char.Humanoid.Health = 0 end` (mesmo padrão PE/CIE/FE).
- `Workspace.Scanner.view.Script` → `if bl[tool.Name] then tool:Destroy()` com `bl = {["FN FAL"]=true, ["golden AK-47"]=true}`.

## Links
[[Mundo]] · [[Regras]] · [[Estados]] · [[Torres]] · [[Parkour e Obby]] · [[Heist Joalheria]] · [[Viagem Rápida]]
