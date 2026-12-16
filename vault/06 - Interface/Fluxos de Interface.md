---
tags: [interface, fluxos, mermaid]
status: parcial
---

# Fluxos de Interface

Diagramas dos caminhos de UI confirmados no código. Cada fluxo aponta o script que o implementa; o que não foi verificado está marcado no texto.

## Entrada no jogo

```mermaid
flowchart TD
    A[Jogador entra] --> B[PlayerAdded]
    B --> C[LS cria leaderstats:<br/>Patente/Divisão/Subdivisão/Curso = CARREGANDO...<br/>Dispositivo = -]
    B --> D[LoadingUI cria MainMenu<br/>e esconde a Backpack]
    C --> E[API externa retorna patente]
    E --> F[Patente deixa de ser CARREGANDO...]
    D --> G[Barra 0→90%]
    G --> H{Patente pronta?}
    F --> H
    H -- sim --> I[Barra 90→100%]
    I --> J[LoadingFinished:FireServer]
    J --> K[PatenteService: entrega farda/arma<br/>GamepassesService: reaplica VIP]
    J --> L[Mostra PLAY / CREDITOS]
    L --> M[PLAY]
    M --> N[MainMenuEvent Play]
    N --> O[MainMenuService → LoadCharacter com debounce de 4s]
    M --> P[Reabilita Backpack + fade out + Destroy do MainMenu]
    O --> Q[Jogo]
    P --> Q
    H -- não --> H2[Fica em 90%<br/>sem timeout]
```

## Menu principal

```mermaid
flowchart LR
    A[MainMenu] --> B{Botão}
    B -- PLAY --> C[Trava botão<br/>ENTRANDO...]
    C --> D[FireServer Play]
    C --> E[Backpack ON]
    C --> F[Fade out e Destroy]
    B -- CREDITOS --> G[Painel de créditos]
    G -- X --> A
```

## HUD em jogo

```mermaid
flowchart TD
    A[Personagem carregado] --> B[UIController aplica tema,<br/>DisplayOrder e área segura]
    A --> C[EconomiaGUI monta HUD de dinheiro<br/>e popup de códigos]
    A --> D[KillFeedGUI registra labels<br/>de KillFeedEvent]
    A --> E[CustomCursorGUI liga cursor<br/>customizado se não for toque]
    A --> F[DeathCameraTween conecta Died]
    A --> G[HUDs de ACS/prisão/heist<br/>aparecem conforme o sistema]
    F --> H[Morte: câmera Scriptable 40 studs acima]
    H --> I[Respawn: tween de volta 1,5s<br/>e CameraType Custom]
    C --> J[Botão + abre popup de código]
    J --> K[ResgataCode:FireServer]
    K --> L[CodeResult: feedback OK/X]
```

## Loja

```mermaid
flowchart TD
    A[Loja ScreenGui] --> B[BTN_OPENLOJA]
    B --> C{Mobile?}
    C -- sim --> D[Botão oculto + ícone 🛒 Loja<br/>Frame abre pelo ícone]
    C -- não --> E[Clique mostra Frame]
    D --> F[Frame da loja]
    E --> F
    F --> G[VIP<br/>PromptGamePassPurchase 1836212393]
    F --> H[2x Dinheiro<br/>PromptGamePassPurchase 1836554340]
    F --> I[Rádio<br/>PromptGamePassPurchase 1840927349]
    F --> J[Botão X]
    J --> K[Frame.Visible = false]
    G --> L[Servidor verifica posse no loading<br/>GamepassesService]
    I --> M[plr.Radio.Value = true →<br/>ícone do rádio no mobile]
```

> A compra em si (ProcessReceipt/entrega dos benefícios) pertence a [[Loja e Gamepasses]]; aqui está só o caminho da UI.

## Configurações

```mermaid
flowchart TD
    A[ConfiguracoesUI] --> B{Abre como?}
    B -- Desktop --> C[OpenConfigBtn.Activated]
    B -- Mobile --> D[Ícone Config da topbar]
    C --> E[togglePanel]
    D --> E
    E --> F[MainPanel visível<br/>tween de tamanho]
    F --> G[Toggle AutoJJS]
    F --> H[Toggle Radios]
    F --> I[Slider de Volume]
    G --> J[Config_AutoJJS no Player]
    H --> K[Config_MuteRadios]
    I --> L[Config_Volume 0..1]
    J --> M[AutoJJSHandler toca animação<br/>em mensagem MAIÚSCULA terminando em !]
    K --> N[AudioConfigManager:<br/>RadiosVolume 0 ou 1]
    L --> O[AudioConfigManager:<br/>MasterVolume = valor]
    F --> P[CloseBtn]
    P --> Q[tween de fechamento<br/>MainPanel invisível]
```

## Servidores privados (extra)

```mermaid
flowchart TD
    A[Ícone Privado] --> B[Menu de Servidores Privados]
    B --> C[Criar Servidor]
    B --> D[Entrar com código]
    C --> E{Time restrito?}
    E -- sim --> F[Seção some / servidor recusa]
    E -- não --> G[ReserveServer + código + MemoryStore]
    G --> H[Webhook Discord se treinamento]
    H --> I[TeleportAsync]
    I --> J[No destino: popup com o código<br/>via TeleportData isCreator]
    D --> K[Upper + remove espaços]
    K --> L[MemoryStore GetAsync]
    L -- achou --> M[TeleportAsync com access code]
    L -- não achou --> N[Mensagem de erro + shake do input]
```

## Observações

- Todos os fluxos são client-driven; o servidor valida as ações sensíveis (criar/entrar em servidor, tocar rádio, resgatar código).
- O `MainMenu` é a única UI que bloqueia o resto; os demais menus coexistem.
- Ordem de carregamento das camadas de estilo/responsividade não é determinística (ver [[Mobile]]).

## Links

[[Loading]] · [[Menus]] · [[HUD]] · [[Configurações]] · [[Mobile]] · [[Private Server]] · [[Rádio]] · [[Loja e Gamepasses]]
