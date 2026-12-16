---
tags: [sistema, audio, interface]
status: parcial
---

# Som e Áudio

## Identificação

- **Objetivo:** centralizar o roteamento de áudio do jogo em SoundGroups controláveis pelo jogador (volume geral e mudo de rádios) e documentar onde estão os sons do DataModel.
- **Localização (instâncias):**
  - `SoundService` - sem filhos no DataModel em Edit.
  - `StarterPlayer.StarterPlayerScripts.AudioConfigManager` (LocalScript) - cria os SoundGroups em runtime.
  - `StarterGui.ConfiguracoesUI.ConfigLogic` (LocalScript) - escreve as preferências em atributos do jogador.
  - `StarterGui.RadioGUI.*` + `ServerScriptService.Gamepasses.radioconfig` - rádio (ver [[Rádio]]).
  - Sons espalhados por `Workspace`, `ReplicatedStorage.ACS_Engine`, `ReplicatedStorage.Character.Radio` etc.
- **Arquivos/scripts envolvidos:** `AudioConfigManager`, `ConfigLogic`, `radioconfig`, além dos scripts de armas/ACS que tocam os sons (fora desta área).

## Funcionamento

### Inicialização

`AudioConfigManager` roda no cliente logo ao entrar:

1. Procura `SoundService.MasterVolume`; se não existir, cria um `SoundGroup`.
2. Procura `SoundService.MasterVolume.RadiosVolume`; se não existir, cria um `SoundGroup` **filho** do MasterVolume (grupos aninhados: o volume efetivo do rádio = Master × Radios).
3. Define `updateVolumes()` a partir de `player:GetAttribute("Config_Volume")` e `player:GetAttribute("Config_MuteRadios")`.
4. Conecta `GetAttributeChangedSignal` dos dois atributos e roda uma vez.
5. Percorre `Workspace:GetDescendants()` e `Players:GetDescendants()` aplicando `handleSound`, e conecta `DescendantAdded` de ambos.

### Atribuição de SoundGroups (`handleSound`)

```
se o som se chama "Sound" e o pai se chama "Radio" → SoundGroup = RadiosVolume
senão, se não tem SoundGroup (ou já é MasterVolume) → SoundGroup = MasterVolume
```

- Isso captura o som criado pelo `radioconfig` (filho do modelo `Radio`).
- **Não** captura `ReplicatedStorage.Character.Radio.Handle.Sound` (o pai é `Handle`), que fica no Master.
- Sons em `ReplicatedStorage`, `StarterGui` (template) ou `SoundService` não são percorridos; só passam a ser tratados quando clonados para `Workspace` ou para algum descendente de `Players` (o que inclui `PlayerGui`, já que `PlayerGui` é filho de `Player`). Na prática não há sons em GUIs, então o efeito é nulo.
- Sons já pertencentes a outro SoundGroup não são sobrescritos.

### Preferências do jogador

`ConfiguracoesUI.ConfigLogic` define, **a cada sessão**:

```lua
player:SetAttribute("Config_AutoJJS", false)
player:SetAttribute("Config_MuteRadios", false)
player:SetAttribute("Config_Volume", 0.5)
```

e depois atualiza os atributos quando o jogador mexe nos controles:

| Atributo | Controle | Efeito |
|---|---|---|
| `Config_Volume` | Slider da aba Configurações (0..1) | `MasterVolume.Volume` |
| `Config_MuteRadios` | Toggle "Radios" | `RadiosVolume.Volume = 0` ou `1` |
| `Config_AutoJJS` | Toggle "AutoJJS" | Liga a animação automática em `AutoJJSHandler` (não é áudio) |

**Não há persistência**: nenhum DataStore, file ou outro script grava/lê esses atributos além de `ConfigLogic` e dos consumidores. Ao reentrar no jogo os valores voltam aos padrões (0,5 de volume, rádios ligados, AutoJJS desligado). Dentro da mesma sessão os atributos persistem entre respawns porque o `Player` não é recriado.

> Observação (inferida): atributos escritos pelo cliente em `Player` valem apenas no cliente; o servidor não os replica nem os usa para nada.

### Propriedades do SoundService (Edit)

| Propriedade | Valor |
|---|---|
| `AmbientReverb` | `NoReverb` |
| `DistanceFactor` | 3,33 |
| `DopplerScale` | 1 |
| `RolloffScale` | 1 |
| `RespectFilteringEnabled` | true |
| `DefaultListenerLocation` | `Camera` |

Não há SoundGroups estáticos no SoundService - tudo é criado no cliente em runtime.

### Inventário de sons (Edit)

Contagem feita direto no DataModel:

- **341 instâncias `Sound`**, **46 `SoundId`s distintos**, **4 loopados**, **0 com SoundGroup**.
- Categorias principais:
  - **ACS/armas:** FN FAL e golden AK-47 (fire, echo, bolt, magazine, safety, aim, equip...), presentes em `Workspace` (armas equipadas/mapa) e `ReplicatedStorage.ACS_Engine.GunModels`.
  - **Efeitos ACS:** `ReplicatedStorage.ACS_Engine.FX` (`EarRing` loopado, `ShellCasing`, `FallDamage`, `FortFX`, `Hitmarker`, `HelmetBreak`, `DoorBreachFX`, `BreachCharge` com beep loopado).
  - **Mundo:** portões/ceras com o mesmo `SoundId` (`rbxassetid://96300853670235`) repetido dezenas de vezes; sirene da joalheria (loopada); sons de scanner; sons da joalheria (`pickSound`, `breakSound`, `resistanceSound`).
  - **Rádio:** `ReplicatedStorage.Character.Radio.Handle.Sound` (loopado, ID vazio).
  - **CoreGui do editor:** sons do BrickCutter (não fazem parte do jogo publicado).
- **Não existe música de fundo/ambiente** no DataModel (apenas os 4 sons loopados citados são sirene, beep de carga, ear ring e o som vazio do rádio).

### Quem toca o quê

| Origem | Som | Grupo efetivo |
|---|---|---|
| `radioconfig` (servidor) | `Sound` filho do modelo `Radio` no personagem | `RadiosVolume` (via `AudioConfigManager`) |
| ACS (armas/FX) | sons em Tools/Handle/FX | `MasterVolume` (se não tiver grupo) |
| Scripts do mundo (portões, joalheria, sirene) | `Sound` em Parts/Models | `MasterVolume` |
| `Handle.Sound` do modelo de rádio | som loopado vazio | `MasterVolume` |
| UI (`StarterGui`) | nenhum som encontrado | - |

### Estados

- Volume geral: 0..1 (padrão 0,5).
- Rádios: audíveis (1) ou mudos (0); não há volume intermediário de rádio pela UI.
- SoundGroups existem apenas depois que o cliente roda; cada cliente tem os seus.

## Dependências

- **Módulos utilizados:** nenhum módulo de áudio dedicado; `ReplicatedStorage.UITheme` é usado pela UI de configurações.
- **Funções chamadas:** `Instance.new("SoundGroup")`, `player:GetAttribute/SetAttribute`.
- **Eventos recebidos:** `AttributeChanged` de `Config_Volume`/`Config_MuteRadios`; `Workspace.DescendantAdded`; `Players.DescendantAdded`.
- **Eventos enviados:** nenhum.
- **Dados consumidos:** atributos do jogador; sons do DataModel.
- **Dados produzidos:** SoundGroups em runtime e `SoundGroup` atribuído a cada som.

## Integrações

- **Sistemas relacionados:** [[Rádio]] (som do rádio), [[Configurações]] (controles), [[Loja e Gamepasses]] (gamepass do rádio), [[ACS Framework]] / [[ACS - Armas e Modelos]] (sons de armas).
- **Como se comunicam:** atributos do jogador + hierarquia de SoundGroups.
- **O que acontece se a dependência falhar:** sem atributos (por exemplo, se `ConfigLogic` não rodar) os volumes ficam no padrão 1 do SoundGroup; sons criados fora de Workspace/Players não são agrupados.

## Implementação

- **Funções importantes:** `updateVolumes`, `handleSound`, `handleDescendant`.
- **Variáveis relevantes:** `masterGroup`, `radiosGroup`.
- **Estruturas de dados:** dois SoundGroups aninhados.
- **Algoritmos:** varredura de descendentes + conexão de novos descendentes; filtro por nome/pai.
- **Regras de negócio:** o volume geral afeta tudo; o mudo de rádios afeta apenas sons identificados como rádio.
- **Limitações conhecidas:**
  - Sem persistência de preferências (ver [[Configurações]]).
  - Dois sistemas de hover (`UIController` e `UniversalHoverEffect`) não têm relação com áudio, mas aumentam o custo de UI - ver [[Mobile]]/[[Menus]].
  - Sons de UI não são roteados para nenhum grupo.
  - Não há música ambiente ou trilha sonora no jogo.
  - O `Sound` do rádio é global (todos ouvem), e o mudo é local de cada cliente.
  - Não foram analisados em profundidade os efeitos de `RollOff`/equalização do ACS (fora da área).

## Estado

**Parcialmente implementado / funcional.** O controle de volume e o mudo de rádios funcionam na sessão, mas não há salvamento das preferências nem UI de áudio além do slider e do toggle. A base de sons do jogo é grande e vem de terceiros (ACS) e do mundo; esta análise cobre a estrutura, o roteamento e o inventário, não o comportamento de cada efeito.

## Rastreabilidade

- `StarterPlayer.StarterPlayerScripts.AudioConfigManager` → `updateVolumes` → `masterGroup.Volume = masterVol` / `radiosGroup.Volume = muteRadios and 0 or 1`.
- `StarterPlayer.StarterPlayerScripts.AudioConfigManager` → `handleSound` → `if sound.Name == "Sound" and sound.Parent.Name == "Radio"`.
- `StarterGui.ConfiguracoesUI.ConfigLogic` → `player:SetAttribute("Config_Volume", percent)` no slider.
- Consulta ao DataModel (`execute_luau`): `Sound total=341 | looped=4 | com SoundGroup=0 | SoundIds distintos=46`.

## Links

[[Rádio]] · [[Configurações]] · [[Loja e Gamepasses]] · [[ACS Framework]] · [[ACS - Armas e Modelos]] · [[HUD]]
