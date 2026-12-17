---
tags: [eb, ui, qa, redesign, baseline]
status: pos-redesign-concluido
autor: Camila Duarte (agente 5 - QA Engineer & UI Tester)
data: 2026-12-16
studio_id: f4086611-5482-4136-b54c-4a6a44edff81
rodada: QA de linha de base + QA pós-redesign (com playtest)
---

# 07 - Relatório de QA

> [!info] Escopo e método
> QA **somente leitura** do DataModel aberto no Roblox Studio (`Exército Brasileiro [EB]`, placeId `121821352024962`, universId `10150560129`), em modo **Edit**, em 2026-12-16. Nada foi editado no jogo.
> Ferramentas usadas: `search_game_tree`, `inspect_instance`, `script_read`, `script_grep` e `execute_luau` apenas para enumerar propriedades, fontes e contagens.
> Base de comparação: [[02 - Inventário de GUIs]] (Heitor) e [[05 - Auditoria Multiplataforma]] (Rafael); o QA confirma ou corrige o que foi afirmado lá.
> Investigação conduzida com a skill `systematic-debugging` (causa raiz antes de qualquer correção).

Convenções: **[C]** confirmado no código/DataModel · **[I]** inferido (exige playtest) · **[?]** desconhecido.
Escala de gravidade: **S1** bloqueante · **S2** grave · **S3** moderado · **S4** leve (mesma escala de 05).

---

## 1. Resumo executivo

O código das GUIs está, na maioria, **bem estruturado e defensivo** (pcall em Datastores, validação no servidor de vários fluxos, guards de debounce). Os piores problemas estão onde a UI e o sistema se desencontram:

1. **O menu de interação do HUD (equipes, arrastar, render, tratar, ombro, rappel) é inacessível em PC e console [C].** O atalho de teclado foi comentado (`StatusUI.Main:99-104`) e a tecla está `Unknown` (`GameRules.Config:48`); o único jeito de abrir é o botão ALT do `MobileUI`, que só existe no toque (`Main:89-96`).
2. **Nenhuma navegação de gamepad existe no projeto [C]:** ~55 handlers usam `MouseButton1Click` e 0 botões têm `SelectionGroup`/`SelectionOrder` (varredura própria + 05).
3. **O `AntiCheatClient` trava para sempre na linha 7 [C]:** ele espera `ReplicatedStorage.AntiCheatConfig` e `AntiCheatRemote`, que não existem no DataModel nem são criados por nenhum script.
4. **Botões mortos no HUD de combate:** Rappel aponta para `Evt.Rappel`, inexistente (`Main:254-281`), e a ação de Ombro está comentada (`Main:242-250`).
5. **Conflito de três adaptadores de layout + duas camadas de tema** escrevendo nas mesmas propriedades - o resultado final depende da ordem de execução [C].
6. **GPS recria todos os blips a cada frame** (`GPS:93-112`) - churn de instâncias em `RenderStepped`.

> [!warning] Correção importante ao inventário (02 §8.4, item 23)
> `EconomiaGUI` **não** usa remotes inexistentes em jogo. `ResgataCode` e `CodeResult` são criados em runtime pelo servidor em `ServerScriptService.CodigosService:105-117`. Eles só não existem em Edit mode (por isso não aparecem no Explorer). O defeito real é outro: o cliente os espera **sem timeout** (`MainScript:341-342`) e o botão de resgate fica sem callback enquanto isso; se `CodigosService` falhar antes de criar os remotes, a UI fica muda para sempre. O mesmo vale para `RecrutamentoChatGate`, criado por `RecrutamentoChatService:5-13`.

> [!note] Resposta a uma pergunta aberta de 02 §10
> `ACConfig` **não** está disponível ao cliente: ele é um ModuleScript em `ServerScriptService.AntiCheat.src.ACConfig` (server-only). O `ACClientSignals` cai no `FALLBACK_CONFIG` e mantém a `GUI_ALLOWLIST` local - portanto `RecrutamentoGUI` (e outras GUIs legítimas) disparam G-01. Ver QA-26/QA-27.

**Contagem:** 41 achados registrados - **2 S1**, **9 S2**, **20 S3**, **10 S4** (detalhe na seção 6).

---

## 2. Baseline (antes do redesign)

### 2.1 HUD de combate (ACS)

| ID | GUI / sistema | Problema | Evidência | Grav. | Dono sugerido |
| --- | --- | --- | --- | --- | --- |
| QA-01 | `StatusUI.InteractionMenu` | Menu de interação inacessível em PC/console: atalho de teclado comentado, `InteractionMenuKey = Unknown`, único abridor é o ALT do MobileUI (toque). | `ACS_Engine.HUD.StatusUI.Main:89-96,99-104`; `GameRules.Config:48`; `InteractionMenu.Visible=false` | S1 | **Corrigido (Rafael)**: LeftAlt/Y via CAS + `UINavigation` no menu - validar com gamepad |
| QA-02 | `InteractionMenu.Rappel` | Botão morto: `Evt.Rappel` não existe em `ACS_Engine.Events` (22 remotes, nenhum Rappel); o clique só emite `warn`. | `StatusUI.Main:254-281` | S2 | **Mitigado (Rafael)**: botão oculto enquanto o remote não existir |
| QA-03 | `InteractionMenu.Ombro` | Ação removida: `Evt.Ombro:FireServer` comentado e sem remote; o botão apenas fecha o menu. | `StatusUI.Main:242-250` | S2 | **Mitigado (Rafael)**: botão oculto (ação removida) |
| QA-04 | `InteractionMenu.Breach/Fortify/Porta` | Frames interativos nunca ficam visíveis e não têm callback em nenhum script do jogo. | `InteractionMenu.*` `Visible=false`; `script_grep "InteractionMenu.Breach"` sem resultados | S4 | Luna/Heitor |
| QA-05 | `CombatLog` | Lista inteira é destruída e recriada a cada refresh; `Close()` destrói a GUI inteira (não reabre). | `CombatLog.CLS:5-25` | S3 | Heitor |
| QA-06 | `GPShud` | `RenderStepped` destrói e clona blips de jogadores e de membros do esquadrão **a cada frame**. | `GPShud.GPS:45-146` (destruição em 70-75 e 93-98; recriação em 77-90 e 100-145) | S2 | **Corrigido (Rafael)**: blips reaproveitados; só destrói quando o jogador sai |
| QA-07 | `StatusUI.FomeSede` | Loop infinito de drenagem sem pausa em menu/morte; valores são `IntValue` criados no cliente e resetados a cada spawn - mecânica puramente decorativa, nenhum consumidor no servidor. | `StatusUI.FomeSede:18-34,69-79`; grep `HungerVal/ThirstVal` só acha esse script | S4 | ACS |
| QA-08 | `MobileGunUI.Attachments` | Botão de anexos só responde a `TouchTap`; mouse/gamepad não abrem a lista. | `AttachmentList:5-15` | S4 | Rafael |

### 2.2 `StarterGui`

| ID | GUI | Problema | Evidência | Grav. | Dono sugerido |
| --- | --- | --- | --- | --- | --- |
| QA-09 | `EconomiaGUI` | HUD/popup são construídos antes do carregamento de dados; se `Economia/Dinheiro` não chegar em 30 s o script dá `return` **antes** de conectar `+`, fechar, resgatar e `FocusLost` - botões visíveis e inertes, HUD preso em "$0". | `MainScript:297-302` (return) antes de `:311-321,358-377` | S3 | Luna/Heitor |
| QA-10 | `EconomiaGUI` | `WaitForChild("ResgataCode"/"CodeResult")` sem timeout; remotes são criados em runtime pelo servidor (ver correção §1). | `MainScript:341-342`; `CodigosService:105-117` | S4 | Heitor |
| QA-11 | `EconomiaGUI` | HUD inferior-esquerdo sobrepõe o GPS e a área do joystick; popup 280×216 cobre quase toda a altura útil de um celular de 338 px. | `MainScript:97-107,169-173`; `GPShud.Frame Pos={0,0},{0.80,0} Size={0.10,0},{0.20,0}` | S2 | Rafael/Luna |
| QA-12 | `RadioGUI` | Corrida do gamepass: se `Radio` não existir em 5 s, nenhum `Changed` é conectado e o botão nunca aparece depois. | `BTN_RADIO.LocalScript:7-9,60-62` | S3 | Heitor |
| QA-13 | `RadioGUI` | Painel fixo de 300 px de largura, `UIAspectRatioConstraint` 0.65 e conteúdo em Offset: Mostrar/Esconder abaixo da borda em telas de 338 px; 11 botões com altura < 44. | `GUI_RADIO Size={0,300},{0.88,0}`; 05 §5.1 | S2 | Rafael |
| QA-14 | `RadioGUI` | Dois modelos de fechamento: `BTN_FECHA` esconde localmente e `BTN_ESCONDER` esconde via servidor; ícone TopbarPlus só existe no mobile. | `GUI_RADIO.LocalScript:170-221`; `BTN_RADIO.LocalScript:16-64` | S4 | Luna/Heitor |
| QA-15 | `Loja` | Botões de compra com 458 px fixos: fora da tela em Galaxy A06, iPhone, Quest e VGA; 6 elementos fora em retrato. | `Loja.Frame.*.BTN_*_COMPRA Size={0,458},{0,50}`; 05 §5.2 | S2 | Rafael |
| QA-16 | `Loja` | Layout mobile aplicado uma única vez no início (reparenta itens, redimensiona); não reage a `ViewportSize`/`OnMobile` e depois é sobrescrito pelo `UIController`. | `OPENLOJA:102-145`; `UIController:284-292,388-401` | S3 | Rafael |
| QA-17 | `ConfiguracoesUI` | Preferências (volume, AutoJJS, mutar rádios) só existem como atributos de sessão do cliente - não persistem entre sessões. | `ConfigLogic:112-121`; consumidores `AudioConfigManager:21-33` e `AutoJJSHandler:29` | S3 | Heitor |
| QA-18 | `ConfiguracoesUI` | Corrida do tween: fechar e reabrir rápido pode terminar com `panel.Visible=false` e `isOpen=true`. | `ConfigLogic:135-156` | S4 | Heitor |
| QA-19 | `ConfiguracoesUI` | Slider de volume (10 px de altura) só aceita mouse/toque - gamepad e teclado não ajustam. | `ConfigLogic:253-270`; 05 §5.6 | S2 | Rafael |
| QA-20 | `Armario-Armario` | Botões só por `MouseButton1Click`; `Active=false` é apenas visual (o clique continua disparando o handler). | `bg.UI.LocalScript:184-201,443-463` | S3 | Rafael |
| QA-21 | `Armario-Armario` | Rotação do mostruário em `RenderStepped` eterno, mesmo com a GUI fechada (o modelo só existe quando há seleção, mas a conexão nunca para). | `bg.UI.LocalScript:270-275` | S4 | Heitor |
| QA-22 | `TorreUI` | O fechamento depende de `child.Text == "X"`; se o texto mudar (ou faltar), não há como fechar a janela. | `TorreClient:77-81,106-110` | S4 | Luna |
| QA-23 | `ViagemRapidaGUI` | Botões e fechar só por `MouseButton1Click`; a espera do teleporte pode bloquear 3 s quando `startPos` é nil (personagem ausente). | `ViagemRapidaClient:96-99,128,152-163,228-237` | S3 | Rafael |
| QA-24 | `MainMenu` | PLAY/CRÉDITOS/FECHAR por `MouseButton1Click`; painel de créditos 420×220 fixo estoura em retrato. | `LoadingUI:269,288,293,166-173`; 05 §5.11 | S3 | Rafael |

### 2.3 GUIs criadas em runtime

| ID | GUI | Problema | Evidência | Grav. | Dono sugerido |
| --- | --- | --- | --- | --- | --- |
| QA-25 | `RecrutamentoGUI` | Fora do `managedScreens` e da `GUI_ALLOWLIST` → G-01 falso positivo; usa `Draggable=true` (obsoleto) e botões por `MouseButton1Click`. | `Gd.Recrutamento.LocalScript:61,88,161`; `ACClientSignals:407-420,632-636`; `UIController:10-29` | S3 | Heitor |
| QA-26 | `ViagemTransition`, `SoftShutdownUI` | GUIs legítimas criadas em runtime ficam fora da allowlist → G-01 falso positivo (advisory). | `ViagemRapidaClient:137-142`; `SoftShutdown:5-10`; `ACClientSignals:407-420` | S3 | Heitor |
| QA-27 | `PixGUI` | Fecha só pelo botão (sem Esc/gamepad); enviar/fechar por `MouseButton1Click`; nome do destinatário sem trim/validação local. | `PixClientSystem:99-109,113-155`; prompt em `BankSystemServer:7-12` | S3 | Rafael |
| QA-28 | `HackMinigameGUI` | Após enviar uma tentativa errada o loop do timer continua e, ao zerar, envia `Heist_HackSubmit("")` de novo (dois envios); botão por `MouseButton1Click`. | `HeistClientSystem:193-222` | S3 | Heitor |
| QA-29 | `AdminBarGui` | Só abre pela tecla P (PC) ou pelo botão de toque em touch-only; sem gamepad. | `AdminBarClient:164-181,317-343`; 05 §5.12 | S3 | Rafael |
| QA-30 | `PrivateServerGui` | Muitos botões por `MouseButton1Click` (criar, entrar, copiar, fechar, popup); é o **único** menu que fecha com Esc. | `PrivateServerClient:346-365,496-503,663-749` | S3 | Rafael |

### 2.4 Transversal

| ID | Sistema | Problema | Evidência | Grav. | Dono sugerido |
| --- | --- | --- | --- | --- | --- |
| QA-31 | `AntiCheatClient` | `WaitForChild("AntiCheatConfig")` e `WaitForChild("AntiCheatRemote")` sem timeout para módulos que não existem no DataModel nem são criados por script algum → o LocalScript trava para sempre na linha 7 e o anti-cheat de cliente fica silenciosamente morto. | `AntiCheatClient:7-8`; `script_grep` sem criador; `ACConfig` só existe em `ServerScriptService.AntiCheat.src` | S2 | Heitor/Coordenação |
| QA-32 | Console/gamepad | Zero `SelectionGroup`/`SelectionOrder`/`GuiService.SelectedObject` no jogo; ~55 handlers `MouseButton1Click` contra 24 menções a `Activated`; hover sem equivalente de foco; B = Reload impede "B fecha". | Varredura própria (55/24) + 05 §7 | S1 | Rafael |
| QA-33 | `UIController` | Referência fantasma `playerGui.Mobile.Correr`: nenhuma GUI "Mobile" é criada no jogo. | `UIController:443-448`; grep "Correr" só acha UIController e ACS | S4 | Heitor |
| QA-34 | 3 adaptadores mobile | `MobileOptimizer`, `MobileGuiAdapter` e `UIController` escrevem nas mesmas propriedades (`Size`, `Position`, `UIScale`, `AspectRatio`) - resultado depende da ordem. | `MobileOptimizer:13,36-42,185-193`; `MobileGuiAdapter:25-70,78-83`; `UIController:284-343,367-449` | S2 | Rafael |
| QA-35 | `UIController` | `adaptAll` recentraliza e redimensiona painéis a cada `ChildAdded`/`ViewportSize`, desfazendo arrasto do jogador e tamanhos definidos por `ConfigLogic`/`MobileOptimizer`. | `UIController:481-493,284-292` | S3 | Heitor |
| QA-36 | Tema | Duas camadas de tema: `colorMap` do UIController + `applyTheme()` de cada GUI - a cor final depende da ordem de execução. | `UIController:72-111,194-260`; ex. `RadioGUI.GUI_RADIO.LocalScript:27-167` | S3 | Luna |
| QA-37 | Fechamento/navegação | Só o `PrivateServerGui` fecha com Esc; Loja, Rádio, Config, Torre, Viagem, Pix, Heist e Admin não têm Esc/B. | Conexões de `InputBegan` do projeto | S3 | Rafael/Heitor |
| QA-38 | Dimensionamento/legibilidade | 106 textos `TextScaled`, **97 sem `UITextSizeConstraint`**; 16 textos com `TextSize < 14`; offsets fixos grandes (Loja 458, Rádio 300, Torre 300×300, Viagem 30×30, prisão 420×300, Heist 400×300, Pix 350×400). | Medição própria + 05 §§5,8,10 | S3 | Rafael |
| QA-39 | `CustomCursorGUI` | Esconde o cursor do sistema globalmente e o reesconde sempre que outro script tenta reativá-lo; sem fallback em erro; sem tratamento de gamepad; `RenderStepped` eterno. | `CursorHandler:6-9,19-29,36-43,81` | S3 | Rafael |
| QA-40 | `Prancheta` | Raycast + `RaycastParams` novos a cada frame no modo clique; `InputBegan` global pode adicionar um jogador ao clicar no próprio painel **[I]**. | `PranchetaManager:746-765,767-784` | S3 | Heitor |
| QA-41 | `DragScript` | O mesmo script de arrasto está duplicado em Armário, Loja e Rádio (e há versões próprias em Economia e Prancheta), com regras de clamp diferentes. | `Armario.bg.DragScript`, `Loja.Frame.DragScript`, `RadioGUI.GUI_RADIO.DragScript` | S4 | Heitor |

> [!note] Total da tabela
> 41 achados: **2 S1** · **9 S2** · **20 S3** · **10 S4** (contagem detalhada na seção 6).

---

## 3. Detalhes dos achados mais graves

### QA-01 - InteractionMenu inacessível fora do mobile [C]
```lua
-- StatusUI.Main:99-104
-- Menu Interaction disabled
-- UserInputService.InputBegan:Connect(function(input, gameProcessed)
--   if input.KeyCode == ServerConfig.InteractionMenuKey then
--     InteractionMenuButton()
```
`GameRules.Config:48` define `InteractionMenuKey = Enum.KeyCode.Unknown`. A única chamada restante de `InteractionMenuButton()` vem de `MobileUI.ALT` (toque). Como `InteractionMenu.Visible` começa `false` e só o próprio `Main` o torna visível, PC e console não têm como abrir equipes, arrastar, render, tratar, ombro ou rappel.

### QA-06 - GPS recria a UI a cada frame [C]
`GPShud.GPS:93-98` destrói todo filho de `RadarFrame` que não esteja em `SaveList` (os blips de jogadores têm nome de jogador e são destruídos), e `:100-145` os clona de novo. O mesmo padrão ocorre com `Squad.Membros` (`:70-90`). Em 20 jogadores são ~40 operações de instância por frame, em `RenderStepped`.

### QA-31 - AntiCheatClient trava em referência inexistente [C]
```lua
-- AntiCheatClient:7-8
local AntiCheatConfig = require(ReplicatedStorage:WaitForChild("AntiCheatConfig") :: ModuleScript)
local AntiCheatRemote = require(ReplicatedStorage:WaitForChild("AntiCheatRemote") :: ModuleScript)
```
Varredura de `game:GetDescendants()` por nome contendo "anticheat" retorna apenas `ServerScriptService.AntiCheat`, `StarterPlayerScripts.AntiCheatClient` e um debugger do Studio - nenhum `AntiCheatConfig`/`AntiCheatRemote` em `ReplicatedStorage`. Sem timeout, o script fica suspenso para sempre (sem erro no output) e o `print("[AntiCheatClient] ...")` final nunca executa.

### QA-02 / QA-03 - Botões do HUD sem ação [C]
- Rappel: `Main:254-281`; o guard `if not Evt:FindFirstChild("Rappel")` avisa e retorna. `ACS_Engine.Events` tem 22 remotes, nenhum chamado Rappel; nenhum script cria esse remote.
- Ombro: `Main:242-250`; o único efeito do clique é fechar o menu (`--Evt.Ombro:FireServer(Target)` está comentado).

---

## 4. Padrões de defeito (causas raiz)

1. **Input acoplado a mouse/hover**: não existe camada de input; cada GUI se conecta direto a `MouseButton1Click`/`MouseEnter`. Isso gera o bloco de console (QA-32) e a inacessibilidade do InteractionMenu (QA-01). Correção estrutural: `Activated` + `SelectionGroup` + helper de foco (ver 03/05).
2. **Feature desligada pela metade**: UI presente, lógica/remote removidos (`Ombro`, `Rappel`, `Breach/Fortify/Porta`). O padrão é "guard com warn" ou comentário - nunca um botão oculto de propósito.
3. **Registries divergentes**: `UIController.managedScreens` (18), `ACClientSignals.GUI_ALLOWLIST` (19) e os criadores reais (20+ identidades) não concordam; `Mobile` é fantasma e `RecrutamentoGUI`/`ViagemTransition`/`SoftShutdownUI` faltam na allowlist.
4. **Três adaptadores e dois temas escrevendo nas mesmas propriedades**: a ordem de execução decide tamanho/cor final (QA-34/QA-35/QA-36).
5. **Referências a instâncias "de runtime" tratadas como estáticas**: `AntiCheatConfig/Remote` (inexistentes em qualquer tempo) × `ResgataCode/CodeResult` e `RecrutamentoChatGate` (existem em runtime). É preciso separar "não existe" de "é criado depois".
6. **Loops por frame com churn de instâncias**: GPS, cursor, rotação do armário, raycast da Prancheta.
7. **Estado sem persistência/reconciliação**: configurações só em atributos de sessão; corridas de tween (`ConfiguracoesUI`) e de layout (`Loja`).

---

## 5. O que NÃO pôde ser testado sem playtest (registro explícito)

A rodada foi **somente leitura em Edit mode**; nenhum playtest foi autorizado. Ficam **[I]** e precisam de playtest:

- **Execução real dos fluxos**: cliques disparando remotes, respostas do servidor, compras (`PromptGamePassPurchase` com IDs reais 1836212393 / 1836554340 / 1840927349), prisão, heist, PIX (Knit `MoneyService`), servidor privado, armário (equipar/auto-equip) e resgate de códigos.
- **GUIs criadas em runtime**: MainMenu, Economia, Prisão, Heist, Pix, LojaKali, Hack, PrivateServer, AdminBar, InteractionMenu aberto - só foram auditadas no código.
- **HUDs do ACS**: não são renderizados em Edit mode; overlap e posição em tela não medidos.
- **Adaptadores mobile**: qual tamanho/escala realmente vence entre `MobileOptimizer`, `MobileGuiAdapter` e `UIController`.
- **Gamepad físico**: `Activated` disparando com foco, ordem de foco entre GUIs abertas, comportamento de B.
- **Toque e cursor**: joystick virtual, cursor custom em híbridos, tablets com teclado.
- **Layout em aparelho físico**: as medições de 05 vêm do Device Simulator (proporções, não pixels do aparelho); notch/recorte real não testado.
- **Sobreposição do `InputBegan` da Prancheta** (QA-40): se clicar no painel também adiciona o jogador atrás dele.
- **Contraste após o tema em runtime** (o `colorMap` muda as cores).
- **Falsos positivos do anti-cheat**: se G-01 de `RecrutamentoGUI`/`ViagemTransition`/`SoftShutdownUI` realmente chega ao servidor e gera evidência.
- **Persistência**: se as configurações deveriam durar entre sessões (hoje não duram).
- **Validade dos IDs de gamepass/produto** e dos assets de imagem/som referenciados.

---

## 6. Contagem final

Contagem exata das 41 linhas da seção 2:

| Gravidade | Qtde | IDs |
| --- | --- | --- |
| S1 | 2 | QA-01, QA-32 |
| S2 | 9 | QA-02, QA-03, QA-06, QA-11, QA-13, QA-15, QA-19, QA-31, QA-34 |
| S3 | 20 | QA-05, QA-09, QA-12, QA-16, QA-17, QA-20, QA-23, QA-24, QA-25, QA-26, QA-27, QA-28, QA-29, QA-30, QA-35, QA-36, QA-37, QA-38, QA-39, QA-40 |
| S4 | 10 | QA-04, QA-07, QA-08, QA-10, QA-14, QA-18, QA-21, QA-22, QA-33, QA-41 |
| **Total** | **41** | |

---

## 7. Recomendações priorizadas

1. **(S1)** Restaurar a abertura do `InteractionMenu` em PC/console (atalho de teclado e/ou bind de gamepad) antes de qualquer redesign do HUD.
2. **(S1)** Migrar `MouseButton1Click` → `Activated` e desenhar `SelectionGroup`/`SelectedObject` (ver 05 §12).
3. **(S2)** Corrigir `AntiCheatClient` (criar os módulos em `ReplicatedStorage` ou apontar para `ACRemoteRegistry`/`ACConfig` corretos) ou remover o script morto.
4. **(S2)** Decidir o destino de Rappel/Ombro (religar com remote ou esconder) e remover os botões mortos.
5. **(S2)** Otimizar o GPS (reusar blips em vez de destruir/clonar por frame).
6. **(S2)** Unificar adaptador e tema (um `UIScale` por painel, um `UIAdapter`, tokens do `UITheme`).
7. **(S3)** Persistir configurações; corrigir corridas de tween; reconciliar allowlist e registries; remover a referência `Mobile` fantasma.

---

## 8. Pós-redesign (QA da Rodada 4)

> [!info] Escopo e método
> QA **pós-redesign** sobre o estado atual do Studio (`f4086611-5482-4136-b54c-4a6a44edff81`): o redesign da Luna ([[06 - Redesign por GUI]]), a implementação do Rafael ([[05 - Auditoria Multiplataforma]] §I1-I10) e o lote 2 do HUD. **Playtest autorizado** (Play, 1 jogador local), confirmado por cliques/teclas reais e leitura do `PlayerGui` em runtime.
> Input testado: **teclado + mouse**. **Gamepad não é testável nesta máquina** (nenhum controle conectado: `GamepadEnabled=false`, 0 gamepads) e **toque** não existe no desktop. `screen_capture` foi executado, mas as imagens não são inspecionáveis nesta sessão - a verificação foi por `AbsolutePosition`/`AbsoluteSize` e estado lido no `PlayerGui`. Viewport do playtest: **1006×497** (padrão do Studio).
> DataStore: API Services habilitado no Studio; persistência conferida no store `PlayerData` (`ServerScriptService.Economia`).

### 8.1 Problemas encontrados

| ID | Área | Problema | Evidência | Grav. | Estado |
| --- | --- | --- | --- | --- | --- |
| QA-42 | 12 scripts | `UITheme` usado sem `require` local → `attempt to index nil with 'Colors'` no runtime. Scripts: `LoadingUI:38` (a **MainMenu nem era construída** - `ScreenGui` vazia, sem PLAY), `AdminBarClient:31`, `PrivateServerClient:21`, `HeistClientSystem:31`, `PixClientSystem:27`, `PrisaoClient:34`, `Gd.Recrutamento.LocalScript:50`, `Billboard:115` (servidor), `SoftShutdown:13`, `GPS:40`, `Stances:93`, `Hitmarker:32`. | Output do playtest + varredura estática | **S1** | **Corrigido pelo QA** (§8.2) |
| QA-43 | Armário (mundo) | As 24 cópias de `Armario-armario.Part.Script` (5 bases) agora fazem `require(UITheme)` na linha 1 e falham em playtest: *"The current thread cannot require 'UITheme' since 'UITheme' has the Sandboxed property set to false but the calling thread is sandboxed"*. A Billboard do armário não é construída. | Output (24+ ocorrências) | S2 | **Causa raiz identificada (Rafael)**: os Models `Armario-armario` do mundo têm `Sandboxed=true` → a thread do script é sandboxed e não pode `require(UITheme)`. Correção a combinar com o Davi (não editado) |
| QA-44 | `EconomiaGUI` | `MainScript:34` (`fmt`) recebe `nil` de `atualizaMoney:310` no encerramento do jogador → erro `invalid argument #1 to 'floor'`. Falta guard de nil. | Output do playtest | S4 | **Já corrigido na fonte atual**: `fmt` usa `tonumber(n) or 0` (verificado pelo Rafael, sem edição) |
| QA-45 | `Prancheta` | Painel `360×473` num viewport de 497 de altura fica em **y=-17**: o cabeçalho (título e botões de 44 px em y=-9) é cortado no topo. | Medição em runtime | S3 | **Mitigado (Rafael)**: MaxSize.Y 440 - confirmar em playtest |
| QA-46 | `Armario-Armario` | Botões de item da lista com **269×42** (abaixo de 44 de altura). | Medição em runtime | S4 | **Corrigido (Rafael)**: altura 42 → 44 |
| QA-47 | Fechamento | **Escape não fechou** o painel de Configurações no playtest (tecla processada pela engine, abre o menu Roblox). O caminho `B` do `UINavigation` não é testável sem gamepad. | Teste real + `UINavigation:97-105` | S3 | **Corrigido no código (Rafael)**: Escape ignora `gameProcessedEvent` + fallback `GuiService.MenuOpened` - validar em playtest |
| QA-48 | Persistência | Ao alterar `Dinheiro` e **encerrar o play imediatamente**, o save final não persistiu o valor e o `__sessionLock` ficou preso no registro (limpo manualmente pelo QA). O valor original não se perdeu. Numa parada sem alteração pendente o lock foi liberado corretamente. | DataStore `PlayerData` antes/depois | S3 | **Resolvido** (Débora, Rodada 4.2) - lease de 45 s renovado a cada 15 s, finalizador único com retry; 5 cenários validados em playtest por ela (§9.2) |
| QA-49 | `UINavigation` | As conexões `SelectionGained`/`SelectionLost` criadas em `refresh()` não entram na tabela `connections` → `destroy()` não as desconecta; o handle de `bindSlider` não é desconectado ao fechar o painel. | Leitura `UINavigation:158-189,246-252,310-327` | S4 | **Corrigido (Rafael)**: `destroy()` desconecta tudo, usa `RemoveSelectionGroup` e o slider tem ciclo de vida |
| QA-50 | `UIController` | Continua sobrescrevendo tamanhos redesenhados em telas pequenas (`centerResponsivePanel`: Rádio 0,86×0,88 máx 360×600; Loja 0,96×0,9 máx 920×620; Config 0,92×0,88; Viagem 0,92×0,82; Torre 0,82×0,78) e o `hookButton` adiciona hover duplicado em botões que já têm hover próprio (Torre/Viagem/Rádio/Loja/Armário). `SkipUnifiedStyling` = **0 ocorrências** (o opt-out de 06 §5.1 não foi implementado). | Leitura `UIController:158-192,367-449` + varredura | S3 | **Corrigido (Rafael)**: convenção `CustomHover` nos hover próprios; `SkipUnifiedStyling` continua ausente |

**Ainda em aberto do baseline, reconfirmados:** QA-01 (**corrigido na Rodada 4.2** - LeftAlt/Y via CAS e navegação no menu; botões internos de 40×40 continuam abaixo de 44 px), QA-02/QA-03 (Rappel sem remote e Ombro comentado em `Main:203`), QA-06 (**corrigido na Rodada 4.2** - blips reaproveitados), QA-31 (`AntiCheatClient:7-8` ainda espera `AntiCheatConfig`/`AntiCheatRemote` inexistentes).

### 8.2 Correções realizadas

1. **QA-42 (S1) - 12 `require`s de `UITheme` adicionados** com `multi_edit` (uma linha por script, preservando o resto): `LoadingUI`, `AdminBarClient`, `PrivateServerClient`, `HeistClientSystem`, `PixClientSystem`, `PrisaoClient`, `Gd.Recrutamento.LocalScript`, `Billboard`, `SoftShutdown`, `GPS`, `Stances`, `Hitmarker`.
   - Verificação: `loadstring` **12/12 OK**.
   - Verificação em playtest: a `MainMenu` passa a ser construída (30 descendentes, botão PLAY presente) e o clique em PLAY executa o fluxo e destrói o menu após o fade; o erro `attempt to index nil with 'Colors'` sumiu do Output.
2. **Limpeza do `__sessionLock`** preso (QA-48) no registro do jogador de teste, mantendo `Dinheiro=0` - restauração do estado original.
3. **Correções de input/acessibilidade (Rodada 4.2, Rafael):** QA-01, QA-02, QA-03, QA-06, QA-44 (já estava correto), QA-45, QA-47, QA-49, QA-50 e a causa raiz do QA-43 - detalhes em [[05 - Auditoria Multiplataforma]] §I12.

### 8.3 Testes executados no playtest (o que passou)

| Fluxo | Resultado |
| --- | --- |
| Loja: abrir pelo botão, fechar pelo X | ✅ clique real (`Activated`); compras 160×44, fechar 88×44, tudo dentro do viewport |
| Rádio: abrir, escolher volume 2, fechar | ✅ `BTN_VOL2` = "2 ✓" (seleção não depende só de cor) e painel fecha |
| Configurações: abrir, toggle AutoJJS, fechar, reabrir | ✅ texto DESLIGADO→LIGADO + atributo `Config_AutoJJS=true`; X fecha (com espera do tween) e reabre |
| Economia: `+` abre popup, digitar código inválido, RESGATAR | ✅ feedback "[X] Codigo invalido!" - os remotes `ResgataCode`/`CodeResult` existem em runtime e o callback responde |
| MainMenu (após correção) | ✅ PLAY funciona |
| TorreUI / ViagemRapidaGUI | ✅ abertos; 0 elementos fora da tela e 0 botões < 44 no viewport de teste |
| Loja / Rádio / Config / KillFeed / Economia (GUIs habilitadas no spawn) | ✅ 0 elementos fora e 0 botões < 44 no viewport de teste |
| PlayerData | ✅ carregou `Dinheiro=0` sem kick; ao encerrar, o store continua `version=1, Dinheiro=0` e sem lock → **sem perda de dados** |

### 8.4 Não testado (registro explícito)

- **Gamepad/console** (sem hardware): `SelectionGroup`, anel de foco, fechamento por `B`, slider por D-pad e ordem de foco entre GUIs.
- **Toque/mobile** e layout em aparelho físico (o playtest é desktop).
- **Captura visual** (contraste, repaint do `UIController`, legibilidade sobre o mundo 3D) - imagens não inspecionáveis nesta sessão.
- GUIs de runtime **não abertas**: Prisão, Heist, Pix, Servidor Privado, AdminBar, Loja Kali, Hack, KillFeed (sem evento de abate), InteractionMenu (inacessível no PC).
- HUD do ACS em jogo com personagem completo (só medição de layout: 40×40 no InteractionMenu, elementos de efeito maiores que o viewport por design).
- VR/Quest e 4K/TV.

### 8.5 Balanço

- **1 S1 encontrado e corrigido** (QA-42) e **1 S2 pendente** (QA-43 - armário quebrado por require em thread sandboxed).
- **2 S3 pendentes** novos (QA-45, QA-47/QA-48 conforme análise) + QA-50 (parcial de QA-34/35) e 3 S4 (QA-44, QA-46, QA-49). *Atualização posterior: QA-46/47/49/50 validados na §9; QA-48 resolvido pela Débora na Rodada 4.2 (§9.2).*
- O redesign **melhorou de fato** alvos de toque e dimensionamento nas GUIs estáticas: Loja, Rádio, Configurações, Torre e Viagem passaram no teste de 44 px e de overflow no viewport padrão; a Economia (popup) funciona.
- **Não validado:** tudo o que depende de gamepad, toque, imagem e das GUIs de runtime não abertas - ver §8.4. Nada disso deve ser considerado aprovado.

---

## 9. QA das correções pós-redesign (Rodada 4.1)

> [!info] Escopo e método
> Validação das correções de [[05 - Auditoria Multiplataforma]] §I11 (QA-43, QA-46, QA-47, QA-49, QA-50) e das mudanças de [[06 - Redesign por GUI]]. Studio reconectado com **novo `studio_id`** (`0fe4df79-cd99-41a1-a8a4-56f0f9d523da`; o anterior não estava mais conectado). Revisão estática (`loadstring` em 9 scripts-chave, leitura de `UINavigation`/`UIController`) + **playtest curto autorizado** (teclado/mouse; gamepad continua inexistente na máquina: `GamepadEnabled=false`). As sessões de play no Studio caíram sozinhas algumas vezes; as medições foram agrupadas em blocos por sessão.

### 9.1 Resultado por item

| Item | Resultado | Evidência |
| --- | --- | --- |
| **QA-43** - Armário do mundo com fallback de tema | **OK (com ressalva)** | `FALLBACK_THEME` + `pcall(require)` em **24/24** cópias (`Workspace.*.Armario-armario.Part.Script`). Em playtest: `Build-EB.Armario-armario.Part.ArmarioUI` existe e 24 avisos `[Armario] UITheme indisponível; usando tema de fallback` foram emitidos. **Ressalva:** o erro bruto *"cannot require 'UITheme' … calling thread is sandboxed"* continua impresso pela engine 24× no Output (não suprimível por `pcall`) - é ruído, não mais falha funcional. A causa raiz (thread sandboxed) segue sem explicação. |
| **QA-46** - Itens do Armário com 44 px | **OK** | `bg.UI.LocalScript:248`: `button.Size = UDim2.new(1, -10, 0, 44)`; medido em runtime: primeiro item `BTN_ALAMARES_` = 44 px de altura. |
| **QA-47** - Escape fecha painéis | **OK** | Em playtest: Configurações aberto → Escape → `MainPanel.Visible=false` (o cenário que falhava antes, com o menu da Roblox abrindo junto). `UINavigation:102-118` ignora `gameProcessedEvent` e tem fallback em `GuiService.MenuOpened`. **Não testado:** `B` de gamepad (sem hardware) e o caso de dois painéis abertos ao mesmo tempo (o fallback pode fechar dois - [I]). |
| **QA-49** - `UINavigation.destroy` sem vazamento | **OK** (estático + smoke test) | `destroy()` desconecta `connections` e `buttonConnections`, limpa atributo/ordem/anel e `SelectionGroup`; `bindSlider` conecta ao abrir e desconecta ao fechar. Smoke test (ScreenGui temporária, destruída): anel antes=true→depois=false, `UINavigationHooked` antes=true→depois=nil, `SelectionOrder` 1→0, `SelectionGroup` depois=false. Confirmado no Studio que `GuiService.RemoveSelectionParent` **não existe** nesta versão - `RemoveSelectionGroup` é o par correto de `AddSelectionParent` (Rafael estava certo). |
| **QA-50** - Hover duplicado eliminado | **OK** | `UIController.hookButton:146` e os handlers `MouseEnter`/`MouseLeave` checam `CustomHover`; `UniversalHoverEffect` idem. Em runtime: `ViagemRapidaGUI.MainFrame.BtnFechar` = `CustomHover=true`, `UnifiedHoverHooked=nil`, `HoverHooked=nil`; `Loja.BTN_OPENLOJA` (sem hover próprio) = `UnifiedHoverHooked=true` e `HoverHooked=nil` (um único sistema). Loja/Rádio não têm hover próprio, logo não precisam da marcação. |

### 9.2 Regressões e pendências

- **Nenhuma regressão nova observada** no playtest: `MainMenu` constrói e o PLAY funciona; `Dinheiro=0` carregou sem kick; **0** erros `attempt to index nil with 'Colors'`; nenhum outro erro além das linhas da engine do Armário (acima).
- **QA-48 resolvido na Rodada 4.2 (Débora)**: o lock virou um **lease de 45 s renovado a cada 15 s** (`SESSION_LOCK_TIMEOUT = 45`, `LOCK_REFRESH = 15`), com **finalizador único** (`finalizarSessao`, guard `finalizando`) e retry. Ela validou em playtest **5 cenários** (Stop durante autosave, Stop imediato, rejoin, lock de outro servidor, lock órfão) e restaurou o PlayerData para `{version=1, Dinheiro=0}`. Conferência do QA nesta rodada (somente leitura): o registro do jogador de teste está `version=1, Dinheiro=0`, **sem `__sessionLock`** - consistente com a validação dela. Esta evidência é da Débora; o QA não re-executou o playtest dos 5 cenários.
- **Ainda pendentes de rodadas anteriores:** QA-44 (`fmt(nil)` na Economia), QA-45 (topo da Prancheta cortado) e os itens do baseline QA-01/02/03/06/31.
- **Ressalva do Armário (QA-43):** o texto bruto do erro da engine *"cannot require 'UITheme' … calling thread is sandboxed"* continua aparecendo **24× no Output** no playtest (a Billboard é criada via fallback e 24 avisos `[Armario] … fallback` são emitidos). É ruído da engine, não falha funcional - a causa raiz da thread sandboxed segue aberta.

### 9.3 Não testado

Gamepad/console (`SelectionGroup`, anel de foco, `B`, slider por D-pad), toque/mobile, captura visual (contraste/repaint), GUIs de runtime não abertas (prisão, heist, Pix, servidor privado, admin, killfeed) e VR/Quest.

## 10. QA do driver do EB Core (playtest)

> 2026-12-17, Studio reconectado (`0fe4df79-cd99-41a1-a8a4-56f0f9d523da`), 1 jogador local. Detalhe completo em [[07 - Integracao do EB Core]] §11.

| Item | Resultado | Evidência |
| --- | --- | --- |
| Status do Output | **OK** | `[EBCore] modo observacao: 14 carregados, 0 falhas` |
| Driver (EventService + DataService) | **OK** | `DriverMode=Observation`, `DriverServices=EventService,DataService`, `ObservationLoaded=14`, `ObservationFailed=0` |
| `profile_v2` (store novo) | **OK** | Criado no play (antes não existia); lease renovado (`time` +31 s entre leituras); liberado no shutdown (`[EBCore] shutdown: 1 sessoes liberadas, 0 falhas`; lock ainda visível na leitura imediata pós-Stop e ausente ~1 min depois) |
| `PlayerData` do jogador de teste | **OK** | `version=1, Dinheiro=0` antes, `Dinheiro=0` durante e depois - o EB Core não toca este store (só o Economia legado o usa) |
| Achado menor | - | `[EventService] evento desconhecido: Data.Loading/Data.Loaded/Data.Saved/Data.Released` (catálogo incompleto, não bloqueia) |

## 11. QA final da operação

> 2026-12-17, playtest autorizado no Studio (`0fe4df79-cd99-41a1-a8a4-56f0f9d523da`), 1 jogador local. Balanço completo em [[18 - QA Final]].

| Área | Resultado | Evidência |
| --- | --- | --- |
| Início (menu → PLAY → personagem) | **OK** | PLAY clicado de verdade; personagem com `Health=100` |
| Driver do EB Core | **OK** | `[EBCore] modo observacao: 14 carregados, 0 falhas`; `DriverMode=Observation`, serviços `EventService,DataService` |
| Armário | **OK (parcial)** | Billboard criada; tela aberta programaticamente com 35 botões e itens de 44 px; fluxo por ProximityPrompt não exercitado |
| Prisão/algemas | **Mínimo estrutural** | `PrisaoRemotes` (6), `ServerStorage.Prisão` presente e init no Output; fluxo real não exercitado |
| Ciclo dia/noite | **OK** | `ClockTime` no cliente 16,339 → 16,419 em 6 s (`WorldAmbienceClient`); no servidor fica fixo por design |
| Anti-cheat | **OK** | `remote registry: 35 registrados, 1 ignorados` (o briefing cita 16 - confirmar com os donos) |
| `PlayerData` | **OK** | `version=1, Dinheiro=0` antes/durante/depois; lock do Economia transitório após o Stop e liberado. Sem perda |
| Erros NOVOS no Output | **Nenhum** | Só os ruídos conhecidos (assets 1840884617 e 203785492) |

Não testado: prisão funcional, heist, PIX, servidor privado, admin, rádio, gamepad/toque, multiplayer, rejoin e `profile_v2` entre sessões.

Relacionado: [[Brief do Redesign]] · [[02 - Inventário de GUIs]] · [[05 - Auditoria Multiplataforma]] · [[03 - Arquitetura do Sistema de UI]] · [[Equipe de Revisão]]
