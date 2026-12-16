---
tags: [sistema, radio, audio, interface]
status: analisado
---

# Rádio

## Identificação

- **Objetivo:** permitir que donos do gamepass de Rádio equipem um rádio no personagem, toquem IDs de áudio da Roblox para todos ao redor, controlem pausa, volume, velocidade e visibilidade do aparelho, e registrar cada música tocada em um webhook do Discord.
- **Localização (instâncias):**
  - `StarterGui.RadioGUI` (ScreenGui estático, `Enabled = true`, `ResetOnSpawn = true`)
    - `BTN_RADIO` (TextButton 50×50, `Visible = false` no template) + `BTN_RADIO.LocalScript`
    - `GUI_RADIO` (Frame 300 px de largura × 0,88 de altura, `Visible = false`, com `UIAspectRatioConstraint`) + `GUI_RADIO.LocalScript` + `GUI_RADIO.DragScript`
  - `ReplicatedStorage.Character.Radio` (Accessory modelo, com `Handle.Sound` loopado e `SoundId` vazio)
  - `ServerScriptService.Gamepasses.radioconfig` (Script do servidor - metade servidor do rádio)
  - `ReplicatedStorage.Eventos.RadioAction` (RemoteEvent) e `ReplicatedStorage.Eventos.ID` (RemoteEvent legado)
- **Arquivos/scripts envolvidos:** os três LocalScripts da GUI, `radioconfig`, `GamepassesService` (gamepass `RADIOID = 1840927349` e BoolValue `plr.Radio`), `Workspace.TopbarPlus.Icon` (ícone no mobile), `ServerScriptService.TextSafety` (validação/rate limit), `AudioConfigManager` (grupo de som do rádio - ver [[Som e Áudio]]).

## Funcionamento

### Pré-condição: gamepass

- `GamepassesService:Radio(plr)` consulta `MarketplaceService:UserOwnsGamePassAsync(plr.UserId, 1840927349)` e seta `plr.Radio.Value = true/false` (BoolValue criada no servidor); também clona o Accessory no personagem.
- `radioconfig` escuta `plr.Radio` e, no `CharacterAdded` (com 2 s de espera) ou quando o valor muda, clona `ReplicatedStorage.Character.Radio` no personagem com o nome `Radio` e cria um `Sound` chamado `Sound` **filho direto do modelo Radio** (não do Handle).

### Interface (`BTN_RADIO` e `GUI_RADIO`)

- `BTN_RADIO.LocalScript`:
  - Espera `plr.Radio` (5 s) e `PlayerScripts.Data.OnMobile` (criado por `StarterPlayerScripts.Data.LocalScript`).
  - **Desktop:** `BTN_RADIO.Visible = hasPass`; clique alterna `GUI_RADIO.Visible`.
  - **Mobile:** esconde o botão físico, cria um ícone TopbarPlus `"📻 Rádio"` (ordem 3) quando possui o gamepass, habilita/desabilita conforme `plr.Radio`, e mantém ícone e painel sincronizados por `Visible`.
  - Força `GUI_RADIO` para 320×480 centralizado no mobile.
- `GUI_RADIO.LocalScript`: aplica tema (verde militar), estiliza todos os botões/labels e dispara ações no remote:
  - `BTN_PLAY` → `RadioAction:FireServer("Play", id)` (usa `tonumber(txtId.Text)` ou o placeholder).
  - `BTN_PAUSE` → `"Pause"`.
  - `BTN_VOL1..3` → `"Volume", i` (destaque visual azul no selecionado).
  - `BTN_SPD1..3` → `"Speed", i` (destaque roxo).
  - `BTN_MOSTRAR`/`BTN_ESCONDER` → `"Show"`/`"Hide"` (transparência do `Handle`).
  - `BTN_FECHA` → apenas `GUI_RADIO.Visible = false`.
- `GUI_RADIO.DragScript`: arrasta o painel inteiro pela área livre (`InputBegan`/`InputChanged` + `UserInputService.InputChanged`).

### Servidor (`radioconfig`)

`radioAction.OnServerEvent:Connect(function(plr, action, value)`:

- Obtém `radio` e `sound` via `getRadioData(plr)` - exige `plr.Radio.Value == true`, personagem com `Radio` e `Sound` (cria se faltar). Se não houver, **retorna silenciosamente**.
- `"Play"`:
  1. Aceita só `string`/`number`; remove o prefixo `rbxassetid://`.
  2. `TextSafety.ValidateIdentifier(id, 20, "^%d+$")`; rejeita `nil` ou `0`.
  3. `TextSafety.CheckRateLimit(plr, "RadioPlay", 30)` - 30 s entre músicas por jogador.
  4. `sound.SoundId = "rbxassetid://" .. id`, `sound:Play()`, `SendWebhook(plr, id)`.
- `"Pause"` → `sound:Pause()`.
- `"Volume"` → `1 = 0.33`, `2 = 0.66`, `3 = 1`.
- `"Speed"` → `1 = 0.5`, `2 = 1`, `3 = 1.5` (PlaybackSpeed).
- `"Hide"`/`"Show"` → `Handle.Transparency = 1`/`0`.

O remote legado `Eventos.ID` repete exatamente o fluxo de `"Play"` (mesma validação, rate limit e webhook).

### Webhook do Discord

`SendWebhook(plr, id)` monta um embed `"📻 Rádio"` com o nome do jogador como author, o ID como campo e footer `"[Maj] Kali"`, usando `HttpService:PostAsync` em `pcall`. A URL do webhook está hardcoded no script do servidor (token omitido aqui).

### Estados

- Rádio **não equipado** (sem gamepass) → botão/ícone oculto.
- Rádio **equipado, som parado** → play disponível.
- Rádio **tocando** → pausa, volume, velocidade e hide/show disponíveis.
- `GUI_RADIO` visível/oculto independente do som.
- Os botões de volume/velocidade mostram seleção apenas localmente; não há retorno do servidor sincronizando o estado entre jogadores.

## Dependências

- **Módulos utilizados:** `ServerScriptService.TextSafety` (`ValidateIdentifier`, `CheckRateLimit`); `Workspace.TopbarPlus.Icon`.
- **Funções chamadas:** `getRadioData`, `EquipRadio`, `SendWebhook`, `MarketplaceService:UserOwnsGamePassAsync`.
- **Eventos recebidos:** `RadioAction.OnServerEvent`, `Eventos.ID.OnServerEvent`, `plr.Radio` (`GetPropertyChangedSignal`), `CharacterAdded`.
- **Eventos enviados:** `RadioAction:FireServer` (cliente), webhook HTTP.
- **Dados consumidos:** `plr.Radio` (BoolValue), ID digitado, `ReplicatedStorage.Character.Radio`.
- **Dados produzidos:** `Sound` no personagem (SoundId/Volume/PlaybackSpeed), log no Discord.

## Integrações

- **Sistemas relacionados:** [[Som e Áudio]] (o som do rádio é roteado para o SoundGroup `RadiosVolume`), [[Loja e Gamepasses]] (gamepass e BoolValue), [[Configurações]] (mudo de rádios), [[Data Stores]] (não há persistência do rádio tocado).
- **Como se comunicam:** RemoteEvents `RadioAction`/`ID`; BoolValue `plr.Radio`; SoundGroup do cliente.
- **O que acontece se a dependência falhar:** sem `TextSafety` o script quebra ao tocar; sem gamepass o servidor ignora as ações; sem `Sound` no personagem o servidor recria; sem `plr.Radio` o botão fica oculto.

## Implementação

- **Funções importantes:** `EquipRadio`, `getRadioData`, `SendWebhook`, o handler de `radioAction`.
- **Variáveis relevantes:** `RADIO_PLAY_COOLDOWN = 30`, `MAX_AUDIO_ID_LENGTH = 20`, `acs = ReplicatedStorage.Character.Radio`, `_G.RadioIcon`.
- **Estruturas de dados:** Sound único por personagem; tabela de embeds do Discord.
- **Algoritmos:** validação numérica do ID + rate limit antes de tocar.
- **Regras de negócio:** só quem tem o gamepass usa o rádio; ID precisa ser numérico; uma música a cada 30 s; toda música tocada é registrada.
- **Limitações conhecidas:**
  - O som é criado no **servidor** e replicado: todos os jogadores próximos ouvem a mesma música, com o mesmo volume e velocidade - qualquer ouvinte não pode escolher volume individual além do "mudo rádios".
  - Não há catálogo, playlist, fila ou histórico no jogo; o jogador digita o ID.
  - Volume/velocidade não são validados além de `tonumber` (valores fora de 1..3 são ignorados).
  - `Handle.Sound` do modelo original fica ligado ao grupo **Master**, não ao de rádios (ver [[Som e Áudio]]).
  - O webhook expõe nome do jogador e música tocada a terceiros (privacidade).

## Estado

**Completo** para o fluxo de rádio (gamepass → equipar → tocar/controlar → log), dependendo de sistemas externos para validação de texto e grupo de áudio. A UI é **estática** (StarterGui) com estilo aplicado por código; só os ícones da topbar e o som são gerados em runtime.

## Rastreabilidade

- `StarterGui.RadioGUI.BTN_RADIO.LocalScript` → `updateVisibility` → gate por `plr.Radio.Value` e ícone TopbarPlus no mobile.
- `StarterGui.RadioGUI.GUI_RADIO.LocalScript` → `BTN_PLAY.MouseButton1Click` → `RadioAction:FireServer("Play", id)`.
- `ServerScriptService.Gamepasses.radioconfig` → `radioAction.OnServerEvent` → `TextSafety.CheckRateLimit(plr, "RadioPlay", RADIO_PLAY_COOLDOWN)`.
- `ServerScriptService.Gamepasses.radioconfig` → `EquipRadio` → `acsclone.Name = "Radio"` + `Sound` filho do modelo.
- `ServerScriptService.services.GamepassesService` → `Radio(plr)` → `RADIOID = 1840927349` e `plr.Radio.Value`.
- `ReplicatedStorage.Character.Radio.Handle.Sound` → `Looped = true`, `SoundId = ""`.

## Links

[[Som e Áudio]] · [[Loja e Gamepasses]] · [[Configurações]] · [[Menus]] · [[Mobile]] · [[HUD]]
