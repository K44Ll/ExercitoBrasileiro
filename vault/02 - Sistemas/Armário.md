---
tags: [sistema, roleplay, armario, equipamento]
status: analisado
---

# Armário

## Identificação
- **Objetivo:** permitir ao jogador equipar/remover acessórios cosméticos liberados para o seu time e configurar uma lista de **auto-equip** persistente entre sessões.
- **Localização (instâncias):**
  - Interface: `StarterGui.Armario-Armario` (ScreenGui, `Enabled = false`, `ResetOnSpawn = false`).
  - Armários físicos: modelos `Armario-armario` em `Workspace.Build-EB`, `Workspace.Base-PE`, `Workspace.Base-CIE`, `Workspace.Base-BAC` e `Workspace.Base-FE`.
  - Catálogo: `ReplicatedStorage.Character` (`Accessories`, `AcessoriesBAC`, `AcessoriesPE`, `AcessoriesCIE`, `AcessoriesFE`, além de `Radio` no nível raiz).
  - Rede: `ReplicatedStorage.Eventos.ArmarioEvent` (RemoteEvent) e `ReplicatedStorage.Eventos.TriggerAutoEquip` (BindableEvent criado em runtime).
- **Arquivos/scripts envolvidos:**
  - `ServerScriptService.ArmarioService` (servidor)
  - `StarterGui.Armario-Armario.bg.UI.LocalScript` (interface)
  - `StarterGui.Armario-Armario.bg.DragScript` (arrastar a janela)
  - `Workspace.*.Armario-armario.Part.Script` (billboard "ARMÁRIO" sobre o móvel)
  - `Workspace.*.Armario-armario.Lockers.Locker.PROMPT.ProximityPrompt.LocalScript` (abre a GUI ao interagir)

## Funcionamento
- **Inicialização:**
  - `ArmarioService` obtém o DataStore `AutoEquip_v2`, espera `Eventos.ArmarioEvent` e `Character`, e cria `TriggerAutoEquip` se ainda não existir (`Instance.new("BindableEvent")` parentado em `ReplicatedStorage.Eventos`).
  - `Part.Script` monta um `BillboardGui` (`ArmarioUI`, 220x70, `AlwaysOnTop`, `MaxDistance = 20`) com o título "ARMÁRIO" e o subtítulo "Interaja para acessar".
  - Cada `ProximityPrompt` (`ActionText = "Abrir"`, `ObjectText = "Armário"`, tecla E / ButtonX, distância 10, exige linha de visão) tem um LocalScript que faz `player.PlayerGui["Armario-Armario"].Enabled = true` em `Triggered`.
  - A UI (`bg.UI.LocalScript`) monta a lista de acessórios por categoria, cria a câmera do `Mostruario` (ViewportFrame) e envia `ArmarioEvent:FireServer("Sync")`.
- **Condições de execução:** a GUI só abre pela interação com o prompt; as ações exigem um item selecionado (`selectedAccessory`). No servidor, civis (`[C] Civil`) são rejeitados em qualquer equipamento.
- **Estados:**
  - `selectedAccessory` / `selectedButton` (cliente): item em exibição.
  - `buttonsByName`, `allItemRecords` (cliente): índice da lista filtrada pela busca.
  - `AutoEquip` (Folder dentro do Player): um `BoolValue` por item salvo; `ChildAdded/ChildRemoved` atualizam a UI.
  - `sessionData[userId]` (servidor): cópia em memória da lista salva.
- **Eventos que alteram estado:**
  - `ArmarioEvent.OnServerEvent(player, action, data)` com `action` ∈ `Equip`, `Add`, `Sync` (debounce de 0,5 s por jogador).
  - `TriggerAutoEquip.Event:Connect(function(player) ...)` disparado por `PatenteService` depois de vestir a farda e dar a arma.
  - `Players.PlayerAdded` → sincroniza a pasta e conecta `Team` e `CharacterAdded`.
  - `Players.PlayerRemoving` / `game:BindToClose` → grava no DataStore.
- **Resultados produzidos:** acessório clonado no personagem (via `Humanoid:AddAccessory`), bônus de vida máxima, pasta `AutoEquip` sincronizada e lista persistida no DataStore.

```mermaid
sequenceDiagram
    participant P as Jogador
    participant Prompt as ProximityPrompt.LocalScript
    participant UI as bg.UI.LocalScript
    participant Srv as ArmarioService
    participant DS as DataStore AutoEquip_v2
    P->>Prompt: interage (E)
    Prompt->>UI: PlayerGui["Armario-Armario"].Enabled = true
    UI->>Srv: ArmarioEvent FireServer("Sync")
    Srv->>DS: GetAsync(userId) (primeira vez)
    Srv-->>UI: FireClient("Result", {ok, message, status})
    P->>UI: seleciona item + EQUIPAR
    UI->>Srv: FireServer("Equip", nome)
    Srv->>Srv: resolveAccessoryForPlayer + AddAccessory + applyBuffs
    Srv-->>UI: Result
    P->>UI: FECHAR
```

## Dependências
- **Módulos utilizados:** nenhum ModuleScript; tudo em scripts soltos. `triggerAutoEquip` é consumido por `PatenteService`.
- **Funções chamadas:** `resolveAccessoryForPlayer`, `cleanSavedList`, `syncAutoEquipFolder`, `applyBuffs`, `equipAccessory`, `setAutoEquip`.
- **Eventos recebidos:** `ArmarioEvent.OnServerEvent`, `TriggerAutoEquip.Event`, `Players.PlayerAdded/PlayerRemoving`, `Player.Team` (property changed), `Player.CharacterAdded`, `AutoEquip.ChildAdded/ChildRemoved`, `ScreenGui.Enabled`.
- **Eventos enviados:** `ArmarioEvent:FireClient(player, "Result", {...})`; no cliente não há outros remotes.
- **Dados consumidos:** `Player.Team.Name`, `ReplicatedStorage.Character.<pasta>.<Accessory>`, DataStore `AutoEquip_v2`.
- **Dados produzidos:** pasta `Player.AutoEquip` (BoolValues) e registro no DataStore `AutoEquip_v2` (chave = UserId em string).

## Integrações
- **Sistemas relacionados:** [[Progressão]] (o time decide as categorias visíveis e o que o servidor aceita), farda/avatar (`PatenteService` dispara `TriggerAutoEquip`), econômica/inventário (não usa).
- **Como se comunicam:** `PatenteService` chama `TriggerAutoEquip:Fire(player)`; `Player.Team` é lido por `isCivil`, `playerTeamKey` e `visibleTeamCategories`.
- **O que acontece se a dependência falhar:**
  - Sem `PatenteService`, o auto-equip só é aplicado em `CharacterAdded` (com espera de 1 s).
  - Sem DataStore (API desligada), `readSaved` retorna `{}` por pcall e o sistema funciona só na memória.
  - Sem `ArmarioEvent` (removido), o LocalScript fica preso em `WaitForChild` para sempre.

## Implementação
- **Funções importantes:**
  - `resolveAccessoryForPlayer(player, accessoryName)` → procura primeiro em `Accessories`, depois na pasta do time (`TEAM_FOLDERS`), depois no nível raiz de `Character`; retorna `(accessory, folderName)` ou `(nil, "NotAllowed")`.  - `accessoryKind(name)` → heurística por substring: contém `cap|helm|boina|gorro|chapeu|bone` ⇒ `Head`; contém `colt|vest|colete` ⇒ `Vest`; senão `Other`.
  - `equipAccessory(player, name)` → se já existe acessório com o mesmo nome no personagem, destrói (toggle de desequipar); se for `Head`/`Vest`, destrói os concorrentes do mesmo tipo; se `Other`, respeita `MAX_ACCESSORIES`; clona e aplica via `Humanoid:AddAccessory` (com fallback `clone.Parent = character` em pcall).
  - `applyBuffs(player)` → recalcula `MaxHealth = 100 * (1 + 0,15 por capacete + 0,15 por colete)` e limita a vida atual.
  - `setAutoEquip(player, name)` → alterna na lista salva (máx. 9), atualiza a pasta e devolve `AutoAdded`/`AutoRemoved`.
  - `StarterGui.Armario-Armario.bg.DragScript` → arrasta a janela: em `InputBegan` (MouseButton1/Touch) guarda `dragStart`/`startPos`; em `UserInputService.InputChanged` atualiza `gui.Position` pelo delta.
- **Variáveis relevantes:** `MAX_ACCESSORIES = 9`; `COMMON_FOLDERS = { "Accessories" }`; `TEAM_FOLDERS = { BAC = "AcessoriesBAC", PE = "AcessoriesPE", CIE = "AcessoriesCIE", FE = "AcessoriesFE" }`; `debounce[player]`.
- **Estruturas de dados:** lista de nomes (`saved`) por UserId; `sessionData`; `buttonsByName`; `allItemRecords = { {name, button, category} }`.
- **Algoritmos:** filtragem por busca textual (`applySearch`), exclusividade por tipo de acessório, bônus multiplicativo de vida.
- **Regras de negócio:**
  - Civis não equipam nem usam auto-equip (mensagem "Civis não podem usar auto-equip.").
  - Item só é aceito se existir na pasta comum, na pasta do time atual ou no nível raiz de `Character`.
  - Máximo de 9 acessórios equipados e 9 no auto-equip.
  - Capacete e colete dão +15% de vida máxima cada.
- **Limitações conhecidas:**
  - `accessoryKind("CAPA")` contém "cap" ⇒ a capa é classificada como `Head` e, ao equipá-la, **destrói o capacete/boina**; o mesmo vale para nomes com "bone" (ex.: `BONE_TATICO_CIE`).
  - O bônus de vida sobrescreve qualquer `MaxHealth` definido por outro sistema (usa base fixa 100).
  - O limite de 9 conta **todos** os `Accessory` do personagem, incluindo acessórios padrão do avatar e o `Radio`.
  - Gravação só no `PlayerRemoving`/`BindToClose` com `SetAsync` (sem `UpdateAsync`, sem session-lock, sem autosave): crash do servidor ou troca rápida de servidor pode perder/duplicar a lista.
  - A UI mostra categorias do time, mas o servidor resolve o item de forma independente; civis conseguem abrir a GUI e selecionar itens, mas recebem erro ao equipar.
  - A lista salva é filtrada pelo time atual em `cleanSavedList`; itens de outro time deixam de aparecer (mas continuam no DataStore até uma gravação).
- **Cópias duplicadas (todas idênticas, verificadas por leitura):**
  - `Armario-armario.Part.Script`: **24 ocorrências** — 8 em `Workspace.Build-EB`, 4 em `Workspace.Base-PE`, 4 em `Workspace.Base-CIE`, 4 em `Workspace.Base-BAC`, 4 em `Workspace.Base-FE`.
  - `PROMPT.ProximityPrompt.LocalScript`: **24 ocorrências** com a mesma distribuição (8/4/4/4/4).
  - O briefing citava 8 cópias; a verificação no DataModel encontrou 24 de cada (o modelo foi replicado por base).

## Estado
**Completo** para o papel (equipar + auto-equip + persistência), com ressalvas de robustez (DataStore sem lock, heurística de tipo por nome, bônus de vida global). Não há playtest confirmando o comportamento visual do `ViewportFrame`.

## Rastreabilidade
- `ServerScriptService.ArmarioService` → `ArmarioEvent.OnServerEvent` → `if action == "Equip" then local ok, message, status = equipAccessory(player, data)`.
- `ServerScriptService.ArmarioService` → `Players.PlayerRemoving` → `autoEquipStore:SetAsync(tostring(player.UserId), data)`.
- `StarterGui.Armario-Armario.bg.UI.LocalScript` → `btnEquipa.MouseButton1Click` → `ArmarioEvent:FireServer("Equip", selectedAccessory)`.
- `StarterGui.Armario-Armario.bg.UI.LocalScript` → `CATEGORY_CONFIG` → `{ key = "EB", folder = "Accessories", ... }`.
- `Workspace.Build-EB.Armario-armario.Lockers.Locker.PROMPT.ProximityPrompt.LocalScript` → `script.Parent.Triggered:Connect(function() armarioGUI.Enabled = true end)`.

## Links
[[Progressão]] · [[Prancheta]] · [[Recrutamento]]
