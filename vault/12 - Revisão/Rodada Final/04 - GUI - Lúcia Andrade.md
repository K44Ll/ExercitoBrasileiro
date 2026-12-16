---
tags: [revisao, rodada-final, gui]
status: concluido
---

# GUI - Lúcia Andrade (Rodada Final - Verificação)

## Resumo

Varredura final de UI no estado atual do Studio, somente leitura (sem playtest). Os 19 scripts da minha área estão **byte a byte iguais** aos snapshots em `game-source/` - nenhum outro agente mexeu neles desde a Rodada 2. Compilei 27 scripts de UI via `loadstring` (sem executar): **todos OK**. Os patches da Beatriz (`LoadingUI`, `Data`, `AbreGUI`) e da Helena (`Loja`) compilam e não quebraram layouts/estados de forma evidente; encontrei apenas observações de baixo risco e uma questão de modalidade do menu principal. Fiz uma única correção segura: tabela de personagens do `DeathCameraTween` passou a ser fraca (risco residual 3 da Rodada 2).

## Evidência

- **Igualdade Studio × snapshots (19/19 IGUAIS):** `UIController` (531), `MobileGuiAdapter` (84), `UniversalHoverEffect` (79), `DeathCameraTween` (44), `AdminBarClient` (382), `MobileOptimizer` (206), `ConfigLogic` (271), `CursorHandler` (82), `DragScript` Armário/Rádio/Loja (50 cada), `TorreClient` (177), `ViagemRapidaClient` (238), `KillFeedClient` (43), `EconomiaGUI.MainScript` (371), `PranchetaManager` (787), `BTN_RADIO.LocalScript` (69), `GUI_RADIO.LocalScript` (222), `Armario UI.LocalScript` (493).
- **Compilação (`loadstring` via `execute_luau`, sem executar) - 27/27 OK:**
  - Meus: `UIController`, `MobileGuiAdapter`, `MobileOptimizer`, `ConfigLogic`, `CursorHandler`, `AdminBarClient`, `UniversalHoverEffect`, `DeathCameraTween`, 3× `DragScript`.
  - Outros: `LoadingUI`, `Loja.OPENLOJA`, `Loja.Frame.BTN_FECHA`, `VIP`, `DINHEIRO2X`, `RADIO`, `Data.LocalScript`, `AbreGUI`.
- **Datamodel:** `get_studio_state` → modo Edit, apenas DataModel Edit disponível. Houve um playtest transitório de outro agente durante a rodada (execute_luau recusou uma vez); repeti depois e funcionou.

## Revisão dos patches de outros agentes

### LoadingUI (Beatriz) - sem quebra de layout

- **U-01 corrigido:** o loop da patente agora tem deadline de 20 s (`os.clock()`) com `warn` e liberação do menu. ✅
- **Novo:** espera o sinal de servidor `Ready` (atributo ou BoolValue em `leaderstats`, 30 s de timeout). Verifiquei o servidor: `ServerScriptService.LS` cria `Ready` (linha 279) e faz `leaderstats:SetAttribute("Ready", true)` (linha 316) dentro do `task.spawn` do `PlayerAdded` - **não** depende do `LoadingFinished`, então não há deadlock cliente↔servidor. ✅
- **Novo:** `controls:Disable()` ao mostrar o menu e `Enable()` no Play (PlayerModule). Sem efeito colateral no layout; se o PlayerModule não carregar em 10 s, simplesmente não congela (tratado com `if controls`).
- **Remanescente U-12:** `creditsPanel` continua 420×220 fixo (linha 169) - estoura telas de 320-360 px.
- **Remanescente U-11:** o PLAY ainda dispara `MainMenuEvent` e destrói o menu imediatamente, sem confirmação do servidor.
- **Remanescente U-26:** "EXERCITO BRASILEIRO"/"CREDITOS" sem acento.
- **Observação (Baixa):** a espera do `Ready` está dentro do `if patente then` - se `Patente` não existir após 15 s, o `Ready` não é aguardado.

### Loja (Helena) - sem quebra de layout evidente

- `OPENLOJA` cria `MobileScroll` (ScrollingFrame com `AutomaticCanvasSize.Y`), reparenta `VIP`/`RADIO`/`DINHEIRO2X` para ele e move `BTN_FECHA`. O fluxo ícone TopbarPlus ↔ `frame.Visible` está fechado nos dois sentidos.
- **Observação (Baixa):** mais um escritor de `Frame.Size/Position` no mobile (0.9×0.85) concorrendo com `UIController.adaptStaticScreens` (0.96×0.9 + `UnifiedMaxSize` 920×620) - a mesma classe do U-04.
- **Observação (Info):** os 3 scripts de compra são idênticos (duplicação) e chamam `MarketplaceService:UserOwnsGamePassAsync` no cliente dentro de `pcall` - se a API não for permitida no cliente, o selo "Comprado" não aparece, mas o prompt de compra continua funcionando (sem erro visível).

### Data.LocalScript / AbreGUI

- `Data` agora deriva `OnMobile` de `UserInputService.PreferredInput` (+ listener) em vez de `KeyboardEnabled/TouchEnabled`. Compila e os consumidores usam o mesmo caminho `PlayerScripts.Data.OnMobile`.
- **Observação (Baixa, inferido):** se `PreferredInput` ainda estiver `None` no primeiro frame, `OnMobile` pode começar `false` em um celular até o próximo `PreferredInput` mudar de valor.
- `AbreGUI` conecta os ProximityPrompt do Armário com limpeza em `Destroying` e abre a ScreenGui - sem regressão.

## Findings remanescentes

| ID | Gravidade | Título | Status / dono |
|----|-----------|--------|---------------|
| U-07 | Média | Layout interno fixo do Armário estoura em telas pequenas | Aberto - dono: Armário UI (Sofia) |
| U-08 | Média | HUD de dinheiro no canto do joystick (inferido) | Aberto - dono: EconomiaGUI (Helena) |
| U-10 | Média | Gate `GetRankInGroup(0)` morto no cliente **e** no servidor | Aberto - bloqueado: exige mudança coordenada em `AdminService` (Carla) |
| U-11 | Média | PLAY destrói o menu antes de confirmar o spawn | Aberto - dono: LoadingUI (Beatriz) |
| U-12 | Média | Painel de créditos 420×220 fixo | Aberto - dono: LoadingUI (Beatriz) |
| U-17 | Baixa | Duas UIScale concorrentes (MobileAdapterScale × UnifiedResponsiveScale) | Aberto (mitigado na Rodada 2) |
| U-21 | Baixa | Rádio invisível se `Radio` chegar atrasado | Aberto |
| U-22 | Baixa | Feedback do código some antes da hora | Aberto - dono: EconomiaGUI |
| U-24 | Baixa | Prancheta esconde sem reabrir | Aberto - dono: Prancheta (Sofia) |
| U-25 | Baixa | UI legada da Prancheta mantida | Aberto - dono: Prancheta (Sofia) |
| U-27 | Baixa | Tema não aplica fonte a TextLabels | Aberto (decisão de design) |
| U-28 | Baixa | `isMobile` da economia calculado uma vez | Aberto - dono: EconomiaGUI |

### Observações novas desta rodada

| ID | Gravidade | Título | Local | Evidência | Impacto | Correção proposta |
|----|-----------|--------|-------|-----------|---------|-------------------|
| N-01 | Média | Menu principal não é modal: HUDs por baixo continuam recebendo toque/clique | `LoadingUI` (MainMenu) × `ACS`, `EconomiaGUI` | O `mainFrame` do MainMenu é um `Frame` comum sem `Active = true` (LoadingUI:33-37); em Roblox, frame inativo não consome input. Os botões de HUD por baixo (ex.: `BTN_Plus` da economia, botões de toque do ACS) continuam clicáveis através do overlay (efeito inferido). | Jogador pode atirar/resgatar código "às cegas" enquanto o menu cobre a tela. | Enquanto o menu existir, desabilitar/ocultar os HUDs de jogo (ou usar `Active = true` + um TextButton full-screen para absorver input). Dono: LoadingUI (Beatriz) em coordenação com ACS/Economia. |
| N-02 | Baixa | `OnMobile` pode iniciar falso em celular | `Data.LocalScript` | `updateMobile()` usa `uis.PreferredInput`; se o valor inicial for `None`, nenhum ramo seta `OnMobile` (fica no default `false`) até o `PreferredInput` mudar (inferido). | Layout desktop momentâneo no celular até o primeiro evento. | Tratar `None` com fallback `TouchEnabled and not KeyboardEnabled`. |
| N-03 | Baixa | Mais um escritor concorrente do `Loja.Frame` no mobile | `Loja.BTN_OPENLOJA.OPENLOJA` × `UIController` | Loja seta `0.9×0.85` (linhas 136-138); UIController seta `0.96×0.9` + MaxSize 920×620 (UIController:391) | Tamanho final depende da ordem de execução. | Unificar no UIController (como no U-04). |

Nenhum finding novo nos **meus** scripts: `UIController`, `MobileGuiAdapter`, `MobileOptimizer`, `ConfigLogic`, `CursorHandler`, `AdminBarClient`, `DragScripts`, `TorreClient`, `ViagemRapidaClient`, `KillFeedClient`, `UniversalHoverEffect` e `DeathCameraTween` estão no estado aprovado na Rodada 2 (`ZERO findings` próprios).

## Correções seguras aplicadas

| Finding | Script | Mudança | Verificação |
|---------|--------|---------|-------------|
| Risco residual 3 da Rodada 2 (U-19) | `StarterPlayer.StarterPlayerScripts.DeathCameraTween` | `local hookedCharacters = {}` → `setmetatable({}, {__mode = "k"})` (chaves fracas: personagens antigos podem ser coletados) | `loadstring` OK; snapshot atualizado |

Nenhuma outra correção foi aplicada: os remanescentes exigem scripts de outros donos (LoadingUI, Loja, Economia, Prancheta, Armário) ou decisão de design. Não editei fora dos meus arquivos.

## Veredito

**Sem regressões no meu código (ZERO findings próprios).** A UI como um todo está estável: 27/27 scripts compilam, os patches recentes de LoadingUI/Loja/Data/AbreGUI não quebraram layouts ou estados conhecidos, e resta uma questão de modalidade do menu (N-01) mais os findings já rastreados de outros donos. Sem playtest, o comportamento visual continua não comprovado - as observações acima estão marcadas como confirmadas por código ou inferidas.

## Links

[[Home]] · [[Equipe de Revisão]] · [[04 - GUI - Lúcia Andrade]]
