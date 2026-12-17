---
tags: [eb, ui, qa, redesign, baseline]
status: baseline-concluido
autor: Camila Duarte (agente 5 - QA Engineer & UI Tester)
data: 2026-12-16
studio_id: f4086611-5482-4136-b54c-4a6a44edff81
rodada: QA de linha de base (antes do redesign)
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
| QA-01 | `StatusUI.InteractionMenu` | Menu de interação inacessível em PC/console: atalho de teclado comentado, `InteractionMenuKey = Unknown`, único abridor é o ALT do MobileUI (toque). | `ACS_Engine.HUD.StatusUI.Main:89-96,99-104`; `GameRules.Config:48`; `InteractionMenu.Visible=false` | S1 | Heitor/Rafael (input) + responsável ACS |
| QA-02 | `InteractionMenu.Rappel` | Botão morto: `Evt.Rappel` não existe em `ACS_Engine.Events` (22 remotes, nenhum Rappel); o clique só emite `warn`. | `StatusUI.Main:254-281` | S2 | Coordenação (ACS) |
| QA-03 | `InteractionMenu.Ombro` | Ação removida: `Evt.Ombro:FireServer` comentado e sem remote; o botão apenas fecha o menu. | `StatusUI.Main:242-250` | S2 | Coordenação (ACS) |
| QA-04 | `InteractionMenu.Breach/Fortify/Porta` | Frames interativos nunca ficam visíveis e não têm callback em nenhum script do jogo. | `InteractionMenu.*` `Visible=false`; `script_grep "InteractionMenu.Breach"` sem resultados | S4 | Luna/Heitor |
| QA-05 | `CombatLog` | Lista inteira é destruída e recriada a cada refresh; `Close()` destrói a GUI inteira (não reabre). | `CombatLog.CLS:5-25` | S3 | Heitor |
| QA-06 | `GPShud` | `RenderStepped` destrói e clona blips de jogadores e de membros do esquadrão **a cada frame**. | `GPShud.GPS:45-146` (destruição em 70-75 e 93-98; recriação em 77-90 e 100-145) | S2 | Heitor (perf) |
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

Relacionado: [[Brief do Redesign]] · [[02 - Inventário de GUIs]] · [[05 - Auditoria Multiplataforma]] · [[03 - Arquitetura do Sistema de UI]] · [[Equipe de Revisão]]
