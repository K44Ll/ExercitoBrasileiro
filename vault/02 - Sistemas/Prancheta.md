---
tags: [sistema, roleplay, prancheta, recrutamento]
status: analisado
---

# Prancheta

## Identificação
- **Objetivo:** ferramenta de recrutamento/avaliação: o operador clica nos jogadores no mundo para montar uma lista de candidatos, dá notas e filtra os aprovados por nota mínima.
- **Localização (instâncias):**
  - Ferramenta: `ReplicatedStorage.Gd.Prancheta` (Tool com `Handle`, `RequiresHandle = true`, `CanBeDropped = false`; filhos `Prancheta` (LocalScript), 6 `Clip`, `Paper`, `Handle`).
  - Interface: `StarterGui.Prancheta` (ScreenGui, `Enabled = false`, `ResetOnSpawn = true`).
  - Distribuição: `ServerScriptService.LS` (função `DaItem`).
- **Arquivos/scripts envolvidos:**
  - `ReplicatedStorage.Gd.Prancheta.Prancheta` (LocalScript)
  - `StarterGui.Prancheta.PranchetaManager` (LocalScript, 784 linhas)

## Funcionamento
- **Inicialização:**
  - `Gd.Prancheta.Prancheta`: em `tool.Activated` → `plr.PlayerGui.Prancheta.Enabled = true`; em `tool.Unequipped` → `Enabled = false`.
  - `PranchetaManager` roda quando a GUI é clonada para o `PlayerGui`: oculta a UI antiga (`Fundo`, `ListaPainel`, `BTN_Lista`, `Limpa`, `ExportFrame`, `POPUP_LISTA`, `Click`), monta um painel novo (`PranchetaPanel` 310x470), o popup de aprovados e conecta drag, raycast e renderização.
- **Condições de execução:** só quem recebeu a Tool pelo `LS.DaItem` (`Prancheta` + `Recrutamento` juntas) consegue abrir. Não há validação no servidor do conteúdo da prancheta.
- **Estados:**
  - `clipboard` (lista de nomes), `playerScores` (nome → nota), `clickActive` (modo de captura ligado/desligado), `selectedButton`/`selectedAccessory` no Armário não; aqui `highlight` (Instance Highlight parentada no personagem sob o cursor).
- **Eventos que alteram estado:**
  - `btnToggle.MouseButton1Click` → liga/desliga o modo de clique (`modeBadge` OFF/ON).
  - `UserInputService.InputBegan` + `RunService.RenderStepped` (raycast do cursor a cada frame quando o modo está ligado).
  - `scoreBox.FocusLost` → grava a nota digitada.
  - `btnRem.MouseButton1Click` → remove o card.
  - `btnLimpa.MouseButton1Click` → limpa lista e notas.
  - `btnAprovados.MouseButton1Click` / filtros → gera o texto dos aprovados.
  - `screenGui.Enabled` → reseta o modo de clique ao reabrir.
- **Resultados produzidos:** lista local de recrutas com notas e texto de aprovados copiável (popup com TextBox). **Nada é enviado ao servidor.**

```mermaid
flowchart TD
    A[Tool Prancheta equipada] --> B[Activated abre PlayerGui.Prancheta]
    B --> C[PranchetaManager monta painel]
    C --> D{Modo de clique ON?}
    D -- não --> E[Botão 🎯 liga]
    D -- sim --> F[Raycast a cada frame]
    F --> G{Acertou personagem de outro jogador/NPC com Humanoid?}
    G -- sim --> H[Highlight verde no alvo]
    H --> I[Clique adiciona nome à lista]
    I --> J[Card com TextBox de nota e botão X]
    J --> K[Filtro de aprovados >= 5.0 / 5.5 / 6.0]
    K --> L[ResultBox para copiar]
```

## Dependências
- **Módulos utilizados:** nenhum; só serviços (`Players`, `UserInputService`, `RunService`, `TweenService`, `SoundService`).
- **Funções chamadas:** `getTargetNameFromChar`, `applyResponsiveLayout`, `renderCards`, `updateCount`.
- **Eventos recebidos:** `tool.Activated`, `tool.Unequipped`, `Tool.Equipped`? (não usa), `ScreenGui.Enabled`, `Camera.ViewportSize`, `UserInputService.InputBegan/InputChanged`.
- **Eventos enviados:** nenhum.
- **Dados consumidos:** `Players:FindFirstChild(name)` (avatar headshot), `workspace:Raycast`, `player.Character` (excluído do raycast).
- **Dados produzidos:** nenhum dado persistente; apenas estado em memória da sessão da GUI.

## Integrações
- **Sistemas relacionados:** [[Progressão]] (a Tool é concedida por patente/time em `LS.DaItem`), [[Recrutamento]] (mesma Tool de chat de instrução é dada junto).
- **Como se comunicam:** `LS.DaItem` clona `Prancheta` e `Recrutamento` para `Backpack` e `StarterGear` quando `hasPrancheta` (Cabo+ **ou** fora de Praças/Civil).
- **O que acontece se a dependência falhar:** sem a Tool a GUI não abre; sem `leaderstats` o `LS` não roda; a pancada não tem persistência, então nada é salvo entre servidores.

## Implementação
- **Funções importantes:**
  - `getTargetNameFromChar(charModel)` → exclui o próprio jogador; para jogadores retorna `p.Name`; para NPCs com Humanoid retorna `charModel.Name`.
  - `applyResponsiveLayout()` → alterna layout mobile (viewport ≤ 760 ou altura ≤ 500, ou touch sem teclado) e desktop.
  - `renderCards()` → reconstrói os cards da lista, com headshot (`rbxthumb://type=AvatarHeadShot`), TextBox de nota e botão de remover.
  - Popup de aprovados: `filterDefs = { "Recrut. >=5.5", "Pracas >=5.0", "Grad. >=6.0" }`; cada botão filtra `clipboard` por `playerScores[name] >= minScore`.
  - `playSound()` → toca `rbxassetid://4676738150` via `SoundService`.
- **Variáveis relevantes:** `clipboard`, `playerScores`, `clickActive`, `highlight`, `pointerPosition`, `uiScale` (UIScale fixa em 1), `isTouchDevice`.
- **Estruturas de dados:** arrays paralelos por nome (`clipboard`, `playerScores`); cards recriados a partir deles.
- **Regras de negócio:**
  - Não é possível adicionar o próprio jogador.
  - Um nome só entra uma vez (aviso no output se já existe).
  - A nota é livre (TextBox) e convertida com `tonumber`; inválida vira 0.
  - Os filtros de aprovação são por nota e independentes de patente real do candidato.
- **Limitações conhecidas:**
  - Tudo é **client-side**: as notas e a lista não são autoritativas e não chegam ao servidor (o texto precisa ser copiado manualmente do popup).
  - A lista não reage a jogadores que entram/saem depois do clique (headshot fica vazio se o jogador sair).
  - `camera` e `isTouchDevice` são capturados uma única vez; troca de câmera/dispositivo em runtime não é refletida.
  - A UI antiga continua no lugar (apenas `Visible = false`), duplicando a árvore de GUI (`Fundo`, `ListaPainel`, `POPUP_LISTA`, `ExportFrame`, `Click` etc.).
  - Não há limite de itens na lista nem persistência entre servidores.
  - O `Highlight` fica parentado no personagem alvo; se o alvo morrer durante o modo de clique pode ficar órfão até o próximo frame.

## Estado
**Completo** (nova UI funcional, 100% local), com legado morto mantido na GUI e sem integração de dados com o servidor.

## Rastreabilidade
- `ReplicatedStorage.Gd.Prancheta.Prancheta` → `tool.Activated:Connect` → `plr.PlayerGui.Prancheta.Enabled = true`.
- `StarterGui.Prancheta.PranchetaManager` → `btnToggle.MouseButton1Click` → `clickActive = not clickActive`.
- `StarterGui.Prancheta.PranchetaManager` → `filterDefs` → `{label = "Recrut. >=5.5", min = 5.5, color = ACCENT}`.
- `StarterGui.Prancheta.PranchetaManager` → `UserInputService.InputBegan` → `table.insert(clipboard, targetName)`.
- `ServerScriptService.LS` → `DaItem` → `if hasPrancheta then ... prancheta:Clone().Parent = plr.Backpack`.

## Links
[[Progressão]] · [[Recrutamento]] · [[Armário]]
