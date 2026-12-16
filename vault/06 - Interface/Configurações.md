---
tags: [interface, configuracoes, audio]
status: analisado
---

# Configurações

## Identificação

- **Objetivo:** painel de preferências do jogador com três controles - AutoJJS (animação automática de continência no chat), mudo de rádios e volume geral - aplicados em tempo real na sessão.
- **Localização (instâncias):**
  - `StarterGui.ConfiguracoesUI` (ScreenGui estático, `Enabled = true`, `ResetOnSpawn = false`, `IgnoreGuiInset = true`)
    - `ConfigLogic` (LocalScript)
    - `OpenConfigBtn` (TextButton 55×55, canto superior esquerdo na posição 0.011/0.55)
    - `MainPanel` (Frame 0.85×0.85, `Visible = false`) com `Title`, `CloseBtn`, `ListFrame` (`AutoJJS`, `Volume`, `Radios`) e `UIAspectRatioConstraint`
- **Arquivos/scripts envolvidos:** `StarterGui.ConfiguracoesUI.ConfigLogic`; consumidores: `StarterPlayer.StarterPlayerScripts.AudioConfigManager` (áudio), `StarterPlayer.StarterPlayerScripts.AutoJJSHandler` (animação), `StarterPlayerScripts.Data.LocalScript` (`OnMobile`), `Workspace.TopbarPlus.Icon` (ícone no mobile).

## Funcionamento

### Inicialização

1. `ConfigLogic` pega `OpenConfigBtn`, `MainPanel`, `CloseBtn`, `ListFrame`.
2. `applyTheme()` aplica a paleta verde-militar diretamente nas instâncias (fundo 10,16,10; painel 18,28,18; destaque 72,200,72; vermelho 195,45,45; texto 210,230,210), cria `UICorner`/`UIStroke` se faltarem e uma linha decorativa `HeaderLine`.
3. Lê `PlayerScripts.Data.OnMobile` (BoolValue criada por `Data.LocalScript`).
4. Destrói um `_G.ConfigIcon` anterior, se existir.
5. Define os atributos padrão no `Player`:
   - `Config_AutoJJS = false`
   - `Config_MuteRadios = false`
   - `Config_Volume = 0.5`

> **Importante:** esses `SetAttribute` sobrescrevem qualquer valor anterior a cada execução. Como não há leitura de DataStore em nenhum script deste sistema, as preferências **não são salvas**: cada entrada no jogo volta aos padrões.

### Abertura

- **Desktop:** `OpenConfigBtn.Activated` alterna o painel.
- **Mobile:** `OpenConfigBtn.Visible = false`; é criado um ícone TopbarPlus `"Config"` (ordem 5), guardado em `_G.ConfigIcon`, que abre/fecha o painel por `selected`/`deselected`.
- `CloseBtn.Activated` também alterna.
- Abertura anima o tamanho de 300×400 para 350×450 (desktop) ou 0,8→0,9 de largura / 0,75→0,85 de altura (mobile) com `EasingStyle.Back`; o fechamento anima de volta com `Quad/In`.

### Controles

| Controle | Implementação | Atributo | Efeito |
|---|---|---|---|
| **AutoJJS** | `setupToggle(AutoJJS, ..., "Config_AutoJJS")` | `Config_AutoJJS` | `AutoJJSHandler` toca uma animação (`rbxassetid://136632944686887`) quando o jogador envia mensagem **toda em maiúsculas, terminando em `!` e com ao menos uma letra maiúscula** |
| **Radios** | `setupToggle(Radios, ..., "Config_MuteRadios")` | `Config_MuteRadios` | `RadiosVolume.Volume = 0` (mudo) ou `1` |
| **Volume** | Slider (`SliderBg.Fill`) com `InputBegan`/`InputChanged`/`InputEnded` | `Config_Volume` | `MasterVolume.Volume = 0..1` |

- O knob do toggle anima entre `UDim2.new(0, 2, 0.5, -11)` e `UDim2.new(1, -24, 0.5, -11)`, e o fundo entre cinza-escuro e verde.
- O slider calcula `math.clamp((mouseX - absPos) / absSize, 0, 1)`, ajusta `Fill.Size` e seta o atributo.
- O `Fill` já nasce em 0,5 (coerente com o padrão).

### Estados

- Painel **fechado** (`Visible = false`) → **aberto** → **fechado**.
- Toggles ligado/desligado; slider contínuo.
- Não há botão "aplicar" nem "restaurar padrão".

## Dependências

- **Módulos utilizados:** nenhum (não usa `UITheme`).
- **Funções chamadas:** `TweenService:Create`, `Instance.new`.
- **Eventos recebidos:** `Activated`, `InputBegan/InputChanged/InputEnded`.
- **Eventos enviados:** nenhum RemoteEvent - tudo por atributos do `Player`.
- **Dados consumidos:** `OnMobile`.
- **Dados produzidos:** `Config_AutoJJS`, `Config_MuteRadios`, `Config_Volume`.

## Integrações

- **Sistemas relacionados:** [[Som e Áudio]] (os dois primeiros atributos viram volumes de SoundGroup), [[Rádio]] (mudo do rádio), [[Mobile]] (ícone e tamanho do painel), [[Menus]], [[HUD]].
- **Como se comunicam:** atributos no `Player` + `GetAttributeChangedSignal`.
- **O que acontece se a dependência falhar:** sem `AudioConfigManager` os toggles mudam atributos mas não têm efeito; sem `AutoJJSHandler` o toggle não faz nada; sem `OnMobile` o painel usa o layout desktop.

## Implementação

- **Funções importantes:** `applyTheme`, `makeCorner`, `togglePanel`, `setupToggle`, `updateSlider`.
- **Variáveis relevantes:** `isOpen`, `autoJJS`, `muteRadios`, `volume`, `dragging`, `_G.ConfigIcon`.
- **Estruturas de dados:** atributos no Player (string→bool/number).
- **Algoritmos:** mapeamento posição do mouse → percentual → volume.
- **Regras de negócio:** volume padrão 50%; rádios audíveis por padrão; AutoJJS desligado por padrão.
- **Limitações conhecidas:**
  - **Sem persistência** entre sessões (não há DataStore envolvido).
  - `setupToggle(frame, varName, attributeName)`: o parâmetro `varName` não é usado.
  - `OpenConfigBtn.TextColor3 = Color3.fromRGB(27, 42, 53)` (azul-escuro) sobre fundo escuro - contraste ruim.
  - `panel.Size` é redefinido após cada animação; redimensionamento de tela não reposiciona o painel (UIController adapta por heurística de tamanho).
  - O slider só responde a MouseButton1/Touch - não há suporte a gamepad/teclado.

## Estado

**Completo** como painel de configurações da sessão, **incompleto** como sistema de preferências (falta persistência). A UI é estática no StarterGui; o script apenas aplica tema, comportamentos e atributos.

## Rastreabilidade

- `StarterGui.ConfiguracoesUI.ConfigLogic` → `player:SetAttribute("Config_Volume", 0.5)` (padrões na inicialização).
- `StarterGui.ConfiguracoesUI.ConfigLogic` → `updateSlider` → `player:SetAttribute("Config_Volume", percent)`.
- `StarterGui.ConfiguracoesUI.ConfigLogic` → `setupToggle(list:WaitForChild("Radios"), "muteRadios", "Config_MuteRadios")`.
- `StarterPlayer.StarterPlayerScripts.AudioConfigManager` → `player:GetAttributeChangedSignal("Config_Volume"):Connect(updateVolumes)`.
- `StarterPlayer.StarterPlayerScripts.AutoJJSHandler` → `if not player:GetAttribute("Config_AutoJJS") then return end`.
- `StarterGui.ConfiguracoesUI.MainPanel.ListFrame.Volume.SliderBg.Fill.Size = {0.5, 0}, {1, 0}` (estado inicial do slider).

## Links

[[Som e Áudio]] · [[Rádio]] · [[Mobile]] · [[Menus]] · [[HUD]] · [[Fluxos de Interface]]
