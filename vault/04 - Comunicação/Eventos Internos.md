---
tags: [comunicação, estado, atributos]
status: analisado
---

# Eventos Internos

Barramento interno do jogo: `BindableEvent`/`BindableFunction`, atributos (`Instance:SetAttribute`) e `ValueBase` (BoolValue, IntValue, StringValue, ObjectValue...) usados como estado compartilhado.

## Identificação
- **Objetivo:** documentar os canais que não atravessam a fronteira cliente/servidor por RemoteEvent, mas que carregam estado ou disparam lógica.
- **Localização (instâncias):**
  - `ReplicatedStorage.ACS_Engine.Events.NVG` (BindableEvent)
  - `ReplicatedStorage.ACS_Engine.HUD.CombatLog.Refresh` (BindableEvent)
  - `Workspace.Refeitório.Edvaldo.Animate.PlayEmote` (BindableFunction)
  - `ReplicatedStorage.Eventos.TriggerAutoEquip` (BindableEvent criado em runtime)
  - ValueObjects: `StarterPlayer.StarterCharacterScripts.ACS_Client.*`, `Workspace.<Base>.Portao*.Aberto`, `Workspace.<Base>.Portao*.aberto`, `Workspace.Viagem Rapida.*.ExclusiveTeam`, `Workspace.FE_BASE.ExclusiveTeam`, `StarterGui.Prancheta.Aprovados`, `StarterGui.Prancheta.Click.Ativado`, `Workspace.Joalheria.*.IsOpen` (atributo), `ReplicatedStorage.ACS_Engine.AttModels.*` (metadados de armas).
- **Arquivos/scripts envolvidos:** `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework`, `StarterPlayer.StarterPlayerScripts.ACS_EventHandler`, `ServerScriptService.ArmarioService`, `ServerScriptService.services.PatenteService`, `ServerScriptService.ACS_Server`, `ServerScriptService.ViagemRapidaServer`, `StarterGui.Prancheta.PranchetaManager`, `ReplicatedStorage.ACS_Engine.HUD.CombatLog.CLS`, `ServerScriptService.Gamepasses.radioconfig`.

## Funcionamento

### 1. BindableEvents / BindableFunctions no DataModel Edit
| Caminho | Classe | Emissor | Ouvinte | Payload | Observações |
|---|---|---|---|---|---|
| `ReplicatedStorage.ACS_Engine.Events.NVG` | BindableEvent | `ACS_Framework` (`Evt.NVG:Fire(NVG)`, `:Fire(false)`) | `ACS_EventHandler` (`Evt.NVG.Event:Connect`) | bool | Curioso: está dentro da pasta de eventos replicados do ACS, mas Bindable não cruza cliente/servidor; é um barramento local. |
| `ReplicatedStorage.ACS_Engine.HUD.CombatLog.Refresh` | BindableEvent | `ACS_EventHandler` (`CL.Refresh:Fire(CombatLog)`) | `HUD.CombatLog.CLS` (LocalScript) | tabela de strings | Atualiza a HUD de combat log. |
| `Workspace.Refeitório.Edvaldo.Animate.PlayEmote` | BindableFunction | Nenhum chamador encontrado no código | `Workspace.Refeitório.Edvaldo.Animate` (`OnInvoke`) | emote | Cosmético; `OnInvoke` definido no `Animate` do NPC do refeitório, sem `Invoke` em nenhum script. |

### 2. BindableEvent criado em runtime
| Caminho | Criado por | Emissor | Ouvinte | Payload | Observações |
|---|---|---|---|---|---|
| `ReplicatedStorage.Eventos.TriggerAutoEquip` | `ArmarioService` (se não existir) | `PatenteService` (`trigger:Fire(plr)`) | `ArmarioService` | Player | Reaplica os acessórios de auto-equip quando a farda/patente muda. |

> `TriggerAutoEquip` não existe no Edit DataModel: é criado sob demanda em `ArmarioService` (`ReplicatedStorage.Eventos:FindFirstChild("TriggerAutoEquip") or Instance.new("BindableEvent")`).

### 3. Atributos (Instance:SetAttribute / GetAttribute)
Atributos encontrados no DataModel Edit (varredura de todas as instâncias dos serviços principais):

| Atributo | Onde | Quem escreve | Quem lê | Papel |
|---|---|---|---|---|
| `Surrender` | `ACS_Client` | Servidor `ACS_Server` (`Surrender`) | Cliente `ACS_Framework`, `StatusUI.Main`, `StatusUI.Stances`, servidor | Estado de renderização de mãos ao se render |
| `Collapsed` | `ACS_Client` | **Ninguém no código** (valor inicial `false` no template) | `ACS_Framework`, `StatusUI.Main`, `ACS_Server` (Drag) | Estado "caído"; nunca é setado → o sistema de arrastar nunca engata |
| `Dragging` | `ACS_Client` | Servidor `ACS_Server` (`Drag`) | Servidor | Controle do loop de arrasto |
| `DragPlayer` | `ACS_Client` | Servidor `ACS_Server` (`Drag`) | Servidor | Nome do alvo arrastado |
| `Bleeding`, `Injured`, `Tourniquet` | `ACS_Client` | Sistema médico (MedSys removido) | `ACS_Framework` | Resquícios do sistema médico removido |
| `Joias` | `Player` | Servidor `HeistJoalheriaV2` | Servidor `HeistJoalheriaV2` | Contador de joias roubadas |
| `Config_Volume`, `Config_MuteRadios`, `Config_AutoJJS` | `Player` (cliente) | Cliente `ConfiguracoesUI.ConfigLogic` | Clientes `AudioConfigManager`, `AutoJJSHandler` | Preferências locais; **não replicam para o servidor** |
| `Area`, `Reduction`, `Resistance` | Acessórios em `ReplicatedStorage.Character` | Autoria do jogo (estático) | **Nenhum script no jogo** | Metadados de proteção não utilizados |
| `Faction` | `Team` | **Nunca é setado** | `ACS_Server.CalculateDMG` | A checagem de facção sempre lê `nil` |
| `WasMassless`, `WasCanCollide` | Partes do alvo | Servidor `SegurarService` | Servidor `SegurarService` | Salva/restaura propriedades ao soltar |
| `By_Stone`, `_lemonadeUniqueId` | `Eventos` e 1479 instâncias | Plugins de terceiros (Stone/Lemonade) | Ferramentas de edição | Metadados de editor, sem efeito no jogo |
| `CommandLimitPerMinute` | `Workspace.HD Admin.Config` | Configuração do HD Admin | HD Admin | Limite de comandos |

**Fato de autoridade:** atributos definidos pelo cliente em instâncias existentes (por exemplo no próprio `Player`) **não** se replicam ao servidor. Por isso `Config_*` só afeta o cliente, e `Surrender`/`Joias` só valem porque são escritos pelo servidor.

### 4. ValueObjects como barramento de estado
ValueObjects relevantes para o jogo (excluindo metadados cosméticos de acessórios/animais e textos 3D):

| Caminho | Classe | Escritor | Leitor | Papel |
|---|---|---|---|---|
| `ACS_Client.FireTeam.SquadName` / `SquadColor` | StringValue / Color3Value | Servidor `ACS_Server` (`Squad`) | Cliente ACS | Identidade visual do esquadrão |
| `ACS_Client.Kit.*` (BloodBag, BreachCharges, EnergyShot, Fortifications, PainKiller, Splint) | IntValue | Cliente ACS (contadores de inventário) | Cliente ACS | Inventário médico/tático (MedSys removido) |
| `ACS_Client.Protecao.HelmetProtect` / `HelmetBlastProtect` / `VestProtect` / `VestBlastProtect` | NumberValue | Servidor (template) | Servidor `ACS_Server.CalculateDMG` | Valores de proteção de colete/capacete |
| `ACS_Client.Stances.*` (Algemado, Can_Rappel, Loudness, Mobility, Rappeling) | BoolValue/NumberValue | Cliente e servidor (algemado) | Cliente ACS | Estados de movimento |
| `ACS_Client.Variaveis.*` (Dor, HitCount, MLs, PlayerSelecionado, Sangue, Stamina) | Number/Int/Object/DoubleConstrained | Cliente ACS | Cliente ACS | Estado do HUD |
| `Workspace.<Base>.Portao*.Aberto` / `.aberto` | BoolValue | Servidores de porta (`Script` em Workspace) | Servidores de porta | Estado físico do portão |
| `Workspace.Viagem Rapida.<Destino>.ExclusiveTeam` e `Workspace.FE_BASE.ExclusiveTeam` | StringValue | Autoria do jogo | Servidor `ViagemRapidaServer` e cliente da GUI | Restrição de time por destino |
| `StarterGui.Prancheta.Aprovados` | StringValue | Cliente `PranchetaManager` | Cliente | Lista de aprovados (local) |
| `StarterGui.Prancheta.Click.Ativado` | BoolValue | Cliente `PranchetaManager` | Cliente | Modo "clicar para adicionar" |
| `ReplicatedStorage.Character.Radio.Handle.IR` | BoolValue | Cliente (modo infravermelho) | Cliente | Estado de visão noturna do rádio |
| `Workspace.Joalheria.Porta 2 ForceField.IsOpen` | atributo bool | Servidor `HeistJoalheriaV2` | Servidor/Clientes | Estado da porta |

> Os milhares de `StringValue`/`ObjectValue`/`CFrameValue` dentro de acessórios, `ThumbnailConfiguration`, `RBX_ANIMSAVES` e `ThreeDTextParams` são dados de asset/edição e não participam da lógica de rede do jogo.

## Dependências
- **Eventos recebidos:** `PatenteService` dispara `TriggerAutoEquip`; `ACS_Server` escreve atributos do ACS; `ACS_Framework` dispara `NVG`.
- **Eventos enviados:** `CombatLog.Refresh` alimenta a HUD de combat log.
- **Dados consumidos/produzidos:** estado de personagem e de portas.

## Integrações
- **Sistemas relacionados:** [[RemoteEvents]], [[Protocolos]], [[Autoridade do Servidor]].
- **O que acontece se a dependência falhar:** se `TriggerAutoEquip` não for criado (ex.: `ArmarioService` desabilitado), o jogador perde o re-equip automático ao trocar de farda; se `CombatLog.Refresh` for removido, a HUD de log para de atualizar.

## Implementação
- **Estruturas de dados:** atributos primitivos (bool, number, string) e ValueObjects simples; `Prancheta` mantém listas em variáveis locais (`clipboard`, `playerScores`).
- **Limitações conhecidas:** atributos `Collapsed` e `Faction` são lidos mas nunca escritos; `Area/Reduction/Resistance` são metadados órfãos; `Config_*` é apenas local.
- **Estado:** parcial/incompleto no que depende de atributos nunca escritos.

## Rastreabilidade
- `ServerScriptService.ACS_Server` → `PClient:SetAttribute("Surrender", true/false)`, `P1_Client:SetAttribute("DragPlayer", Victim.Name)`, `P1_Client:SetAttribute("Dragging", true)`.
- `ServerScriptService.HeistJoalheriaV2` → `player:SetAttribute("Joias", current + 1)`.
- `ServerScriptService.services.SegurarService` → `part:SetAttribute("WasMassless", ...)`.
- `ServerScriptService.ArmarioService` → criação do `TriggerAutoEquip`.
- `ServerScriptService.services.PatenteService` → `trigger:Fire(plr)`.

## Links
[[RemoteEvents]] · [[RemoteFunctions]] · [[Protocolos]] · [[Autoridade do Servidor]] · [[Validações]] · [[Comunicação Cliente-Servidor]]
