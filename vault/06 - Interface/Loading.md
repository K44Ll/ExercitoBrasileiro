---
tags: [interface, loading, menu]
status: analisado
---

# Loading

## Identificação

- **Objetivo:** montar a tela de carregamento/menu principal do jogador, esconder a mochila até o "Play" e sinalizar ao servidor quando o carregamento terminou.
- **Localização (instâncias):** `StarterPlayer.StarterPlayerScripts.LoadingUI` (LocalScript). A GUI **não é estática**: todo o `ScreenGui` `MainMenu` é criado por código no `PlayerGui`.
- **Arquivos/scripts envolvidos:** `LoadingUI`; consumidores do sinal `ReplicatedStorage.LoadingFinished` → `ServerScriptService.services.PatenteService`, `ServerScriptService.services.GamepassesService`; `ServerScriptService.MainMenuService` (recebe o "Play"); `StarterPlayerScripts.UIController` (gerencia `MainMenu`); `Workspace.TopbarPlus` (barra).

## Funcionamento

### Inicialização

1. Espera `ReplicatedStorage.LoadingFinished` (RemoteEvent) e `ReplicatedStorage.Eventos.MainMenuEvent`.
2. Tenta `StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)` em `pcall`.
3. Cria `MainMenu` (ScreenGui, `IgnoreGuiInset = true`, `ResetOnSpawn = false`, `DisplayOrder = 1000`) com:
   - fundo `mainFrame` (1×1, RGB 8,11,8) + `UIGradient` diagonal + vinheta;
   - título "EXERCITO BRASILEIRO" (GothamBlack, `TextScaled`, 26..58);
   - subtítulo "CARREGANDO SISTEMAS";
   - barra de progresso (`progressShell` + `progressBar`);
   - `buttonHolder` (280×132) com `PLAY` e `CREDITOS` (oculto até o fim);
   - painel de créditos ("Exercito Brasileiro [EB] / Desenvolvimento e sistemas: Equipe EB / Obrigado por jogar.") com botão X.

### Progresso

- Laço `1..90` com `task.wait(0.01)` → ~0,9 s, enchendo até 90%.
- Espera `leaderstats` (15 s) e a `Patente` (15 s); se a patente existir, fica em `while patente.Value == "CARREGANDO..." do task.wait(0.1) end` - **sem timeout**.
- Laço `91..100` → 100%.
- `notifyLoadedOnce()` dispara `LoadingFinished:FireServer()`; `task.wait(0.25)`; `showMenu()` troca o subtítulo para "PRONTO PARA ENTRAR", esconde a barra e faz fade-in dos botões.

### Play

`playButton.MouseButton1Click` (com guarda `playPressed`):

1. Texto vira "ENTRANDO...", `AutoButtonColor = false`, créditos desativados.
2. `notifyLoadedOnce()` (no-op, já disparado).
3. `menuEvent:FireServer("Play")`.
4. `pcall(StarterGui:SetCoreGuiEnabled(Backpack, true))`.
5. `fadeOutAndDestroy()` - tween de transparência em todos os descendentes e `screenGui:Destroy()`.

No servidor, `MainMenuService` recebe `"Play"` (ignora qualquer outra ação), aplica debounce de 4 s por jogador e chama `player:LoadCharacter()` se o jogador ainda estiver em `Players`.

```mermaid
sequenceDiagram
    participant C as LoadingUI (Cliente)
    participant R as ReplicatedStorage
    participant P as PatenteService / GamepassesService
    participant M as MainMenuService
    C->>C: cria MainMenu + barra 0→90%
    C->>R: espera leaderstats.Patente != "CARREGANDO..."
    C->>C: barra 90→100%
    C->>P: LoadingFinished:FireServer()
    P->>P: entrega farda/arma/VIP (se personagem existe)
    C->>C: mostra PLAY / CREDITOS
    C->>M: MainMenuEvent:FireServer("Play")
    M->>M: debounce 4s
    M->>M: player:LoadCharacter()
    C->>C: fade out e Destroy do MainMenu
```

### Estados

- **Carregando** (barra + sem botões) → **menu pronto** (PLAY/CREDITOS) → **créditos** (painel aberto, botões escondidos; X volta) → **entrando** (botão travado) → **GUI destruída**.

### Resultados produzidos

- `MainMenu` no PlayerGui (até o Play).
- `LoadingFinished` disparado uma vez.
- `MainMenuEvent("Play")` no servidor.

## Dependências

- **Módulos utilizados:** nenhum.
- **Funções chamadas:** `StarterGui:SetCoreGuiEnabled`, `player:WaitForChild`, `TweenService:Create`.
- **Eventos recebidos:** clique em PLAY/CREDITOS/X.
- **Eventos enviados:** `LoadingFinished`, `MainMenuEvent`.
- **Dados consumidos:** `leaderstats.Patente`.
- **Dados produzidos:** `MainMenu` (ScreenGui).

## Integrações

- **Sistemas relacionados:** [[Menus]] (é o menu principal), [[Configurações]]/[[HUD]] (o Backpack fica oculto até o Play), [[Progressão]] (Patente), [[Loja e Gamepasses]] (entrega de VIP no loading), [[Fluxos de Interface]].
- **Como se comunicam:** RemoteEvents `LoadingFinished`/`MainMenuEvent`; valores em `leaderstats`.
- **O que acontece se a dependência falhar:** se `Patente` nunca sair de "CARREGANDO...", a barra fica travada em 90% (sem timeout); se `MainMenuEvent` não existir, o script para no `WaitForChild`; se `LoadCharacter` falhar, o menu já foi destruído e o jogador fica sem o respawn forçado (o personagem original continua).

## Implementação

- **Funções importantes:** `makeButton`, `notifyLoadedOnce`, `showMenu`, `fadeOutAndDestroy`.
- **Variáveis relevantes:** `notifiedLoaded`, `playPressed`.
- **Regras de negócio:** o carregamento termina quando a patente resolve, não quando assets carregam; o Play força um novo carregamento de personagem.
- **Limitações conhecidas:**
  - A barra é **cosmética** (não há `ContentProvider:PreloadAsync` nem espera de assets).
  - `while patente.Value == "CARREGANDO..."` pode travar para sempre.
  - O menu principal não tem opções além de Play/Créditos (sem configurações antes do jogo).
  - `LoadCharacter()` no Play gera um respawn extra mesmo com `Players.CharacterAutoLoads = true`.
  - `IgnoredGuiInset` + `DisplayOrder = 1000` cobrem tudo, inclusive o chat/topbar até o Play.

## Estado

**Completo** como tela de entrada, com as ressalvas acima. A GUI é 100% gerada por código; não existe `MainMenu` no StarterGui.

## Rastreabilidade

- `StarterPlayer.StarterPlayerScripts.LoadingUI` → laço `for i = 1, 90` e `while patente.Value == "CARREGANDO..."`.
- `StarterPlayer.StarterPlayerScripts.LoadingUI` → `playButton.MouseButton1Click` → `menuEvent:FireServer("Play")`.
- `ServerScriptService.MainMenuService` → `menuEvent.OnServerEvent` → `if action ~= "Play" then return end` + `player:LoadCharacter()`.
- `ServerScriptService.services.PatenteService` → `loadingFinished.OnServerEvent` → `self:BotaFarda(plr)` / `self:DaArma(plr)`.
- `ServerScriptService.services.GamepassesService` → `loadingFinished.OnServerEvent` → `self:VIP(plr)`.

## Links

[[Menus]] · [[Fluxos de Interface]] · [[HUD]] · [[Progressão]] · [[Loja e Gamepasses]] · [[Private Server]]
