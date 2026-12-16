---
tags: [sistema, combate, acs, hud, interface]
status: parcial
---

# ACS - HUD

## Identificação
- **Objetivo:** interface de combate e interação do ACS: HUD da arma (munição, modo de tiro, acessórios, zeroing), mira/crosshair, efeitos de dano e supressão, posturas, oxigênio, menu de interação (portas, esquadrão, rendição, arrasto, tratamento), botões mobile, GPS e log de combate.
- **Localização (instâncias):** templates em `ReplicatedStorage.ACS_Engine.HUD`:
  - `StatusUI` (ScreenGui) com `Main`, `Stances`, `FomeSede`, `InteractionMenu` (+ `LocalScript`), `GunHUD`, `Crosshair`, `MobileGunUI`, `MobileUI`, `Efeitos`, `GrenadeForce`, `MainFrame`, `Frame` (Fome/Sede/Oxygen), `Supressao`, `OmbroTexto`, `Old`.
  - `GPShud` (ScreenGui com `GPS`, LocalScript).
  - `CombatLog` (ScreenGui com `CLS`, `Refresh` BindableEvent, `HUD`, `Fx`).
  - `CrossHair` (BillboardGui), `TeamTagUI`, `DoorTag`, `BreachTag` (BillboardGuis).
- **Arquivos/scripts envolvidos:** `StatusUI.Main`, `StatusUI.Stances`, `StatusUI.FomeSede`, `StatusUI.InteractionMenu.LocalScript`, `StatusUI.MobileGunUI.Fire.ActivateCircle.LocalScript`, `StatusUI.MobileGunUI.Attachments.AttachmentList`, `StatusUI.MobileUI.GrenadeKnife.ActivateCircle.LocalScript`, `GPShud.GPS`, `CombatLog.CLS`, além de `ACS_Framework` (que clona o StatusUI e atualiza o GunHUD) e `ACS_EventHandler` (que clona o CombatLog e trata efeitos).

## Funcionamento

### Inicialização
- `ACS_Framework` clona `HUD.StatusUI` inteiro para `PlayerGui` ao equipar (na verdade no carregamento do personagem, antes de qualquer arma). Todos os LocalScripts internos rodam imediatamente.
- `ACS_EventHandler` clona `HUD.CombatLog` sob demanda quando recebe `Evt.CombatLog.OnClientEvent`.
- `GPShud` só seria clonado se `gameRules.EnableGPS` existisse — a chave **não existe** no `Config`, logo o GPS nunca é criado.

### `Main` (menu de interação)
- Loop `RenderStepped`:
  - detecta a porta mais próxima (`getNearest`, raio 5 studs em `ACS_WorkSpace.Doors`) e mostra/oculta botões de abrir, trancar, lockpick e breach;
  - mostra nome do jogador sob o mouse quando aliado (`InteractionMouse.Fundo`);
  - com o menu aberto (`Yeet`), raycast de 6 studs identifica alvo humano e habilita `Arrastar` (se `Collapsed`/`Algemado`), `Tratar` e, se render-se, `Liberar`/`Revistar`;
  - gerencia botão de rappel conforme `Stances.Can_Rappel`/`Rappeling`.
- Botões:
  - equipes → `Evt.Squad:FireServer(nome)` (Delta/Charlie/Bravo/Alpha/"").
  - porta → `Evt.DoorEvent:FireServer(porta, modo, chave)`.
  - breach → raycast e `Evt.Breach:InvokeServer(...)` (**resulta em kick**).
  - rendição → `Evt.Surrender:FireServer(nil|alvo)`.
  - arrasto → `Evt.Drag:FireServer(Target|nil)`.
  - rappel → `Evt.Rappel.PlaceEvent/CutEvent` — **o remote `Rappel` não existe** em `ACS_Engine.Events` → erro.
- **Problemas confirmados no código:** `Human(Hit)` (linha do loop) não é definida neste script → erro ao mirar em algo com o menu aberto; `Sis.Visible = false` no botão `SeRender` → `Sis` é nil (sistema médico removido); binding de teclado do menu está comentado ("Menu Interaction disabled") → no desktop o menu só abre por botão mobile; a distância da porta é checada só no cliente.

### `Stances`
- Controla as poses `Levantado/Agaixado/Deitado/Esg_Left/Esg_Right`, `Bleeding`, ícones de colete/capacete (`Protecao.VestProtect/HelmetProtect`) e stamina (`Variaveis.Stamina`, com tremor de câmera quando < 50%).
- `Surrender` (atributo) mudou → `Evt.Stance:FireServer(nil, nil, Valor)` (o servidor espera `(stance, virar)`, o 3º argumento é ignorado).
- `Bleeding`/`Injured` (atributos) → mostra botão de medic no mobile e colore poses de vermelho.
- Loop `while wait()` de afogamento: se `CanDrown`, lê voxels de água na cabeça e reduz `air`; a 0 mata o próprio jogador (`Humanoid.Health = 0`), no cliente, sem validação do servidor.

### `FomeSede`
- **Quebrado:** linha 3 requer `Engine.ServerConfigs.Config`, que **não existe** (Config fica em `GameRules`). O script erra ao carregar e a fome/sede nunca funciona. O `Config` ainda tem `EnableHunger = true` comentado "(Removed)" e `HungerWaitTime = 25`. Quando corrigido o caminho, o script apenas decrementa `HungerVal`/`ThirstVal` do jogador a cada 25 s e tweena os ícones; nenhum efeito de dano.

### `InteractionMenu.LocalScript`
- Percorre os frames do menu e liga `MouseEnter/MouseLeave` para mostrar `CirculoSelecao` de cada botão (puramente visual).

### `MobileGunUI.Fire.ActivateCircle.LocalScript` e `MobileUI.GrenadeKnife.ActivateCircle.LocalScript`
- Tornam o botão de tiro/faca arrastável na tela (InputBegan/InputChanged/InputEnded; volta ao centro ao soltar).

### `MobileGunUI.Attachments.AttachmentList`
- Toggle de visibilidade da lista de acessórios no mobile (com debounce de 0,01 s).

### `GunHUD` (atualizado por `UpdateGui` em `ACS_Framework`)
- Campos: `NText` (nome da arma), `BText` (calibre), `FText` (Semi/Burst/Auto/Pump/Bolt), `ZeText` (zeroing em metros), `SAText` (munição reservada ou carregadores se `MagCount`), `Magazines`/`Bullets`, `CMText` (check mag), `B` (indicador de munição na câmara), `A` (modo seguro), `Att.Silencer/Laser/Flash/Bipod`, `Sens`.
- Visível apenas se `WeaponData.EnableHUD`.

### `Crosshair`
- Frame com `Up/Down/Left/Right/Center`; usa `WeaponData.CrossHair`, `CenterDot`, `CrosshairOffset`, `BSpread` e velocidade para o spread visual; em ADS as linhas convergem ao centro.

### `Efeitos`
- `Health`, `LowHealth`, `Suppress`, `Dirty`, `Oxigen`, `Aim`. Em `ACS_Framework`, os tweens de sangue foram **comentados** (`--BloodScreen:Play()`), e `HealthChanged` apenas força transparência 1 (os efeitos de sangre estão inativos); em `FX` o blur é criado por dano.

### `ACS_EventHandler` (HUD/efeitos globais)
- `Evt.Atirar.OnClientEvent`: toca `Muzzle.Fire/Supressor` e emite `FlashFX`/`Smoke` no modelo `S<arma>` do atirador; faz kick visual do `AnimBaseW`.
- `Evt.HitEffect.OnClientEvent`: se o atirador não sou eu, renderiza `Hitmarker.HitEffect`.
- `Evt.SVLaser/SVFlash`: cria/atualiza o laser e liga/desliga a lanterna dos outros jogadores.
- `Evt.Whizz`: toca som de bala passando. `Evt.Suppression`: efeitos visuais/sonoros (imagem de supressão, "dirty", zumbido).
- `Evt.GunStance.OnClientEvent`: tweena `RAW`/`LAW` do atirador conforme `AnimData` (idle, ADS, high/low ready, patrol, sprint).
- `Evt.HeadRot.OnClientEvent`: tween do `Neck` (nenhum cliente dispara `HeadRot`).
- `Evt.CombatLog.OnClientEvent`: clona `HUD.CombatLog`, habilita `CLS` e dispara o BindableEvent `Refresh`.
- Também trata interação de portas (`G`, `DoorEvent`) e cria o comando de ajuda `/acs` quando `WaterMark`.

### `GPS`
- **Quebrado/dormente:** requer `Engine.ServerConfigs.Config` (inexistente), espera `Character.Saude` (o nome atual é `ACS_Client`) e usa `ServerConfig.GPSdistance` (chave inexistente). Se funcionasse, desenharia blips de aliados/inimigos num radar 2D.

### `CombatLog.CLS`
- Ao receber `Refresh`, limpa a lista e recria um `TextLabel` por linha do `CombatLog` recebido. Botão `Close` destrói o HUD. Funciona desde que o servidor envie o log (`/acslog`).

## Dependências
- **Módulos utilizados:** `GameRules.Config`, `Modules.Utilities`, `Modules.Spring` (Stances), `Hitmarker` (EventHandler), `FX` (sons).
- **Eventos recebidos:** `HitEffect`, `Atirar`, `SVLaser`, `SVFlash`, `Whizz`, `Suppression`, `GunStance`, `HeadRot`, `CombatLog`, `NVG` (Bindable).
- **Eventos enviados:** `Squad`, `DoorEvent`, `Surrender`, `Drag`, `Breach (Invoke)`, `Stance`, `Refil`, `Rappel` (inexistente).
- **Dados consumidos:** atributos/values do `ACS_Client` (`Surrender`, `Bleeding`, `Injured`, `Protecao`, `Stances`, `Variaveis`, `FireTeam`), `Config`, `WeaponData`.
- **Dados produzidos:** estado visual do jogador (poses, HUD, ícones), `PlayerSelecionado` (alvo do menu), atributos `Rappeling` (cliente).

## Integrações
- **Sistemas relacionados:** `ACS_Framework` (dono do GunHUD/crosshair), `ACS_Server` (remotes do menu), `ACS_EventHandler` (efeitos), sistema de câmera, personagem/medicina (atributos).
- **Como se comunicam:** valores/atributos no `ACS_Client`, remotas em `ACS_Engine.Events` e HUDs clonados em `PlayerGui`.
- **O que acontece se a dependência falhar:** sem `ACS_Client` os scripts de HUD param em `WaitForChild`; sem `ServerConfigs` `FomeSede` e `GPS` quebram; sem remotes `Rappel` o botão de rappel quebra; sem atributos de saúde o HUD fica neutro.

## Implementação
- **Funções importantes:** `getNearest`, `InteractionMenuButton`, `InteractDoor`, `Vest`, `Helmet`, `Stamina`, `L_150_.Update`, `Refresh` (CombatLog), toggles mobile.
- **Variáveis relevantes:** `Yeet` (menu aberto), `Target` (jogador alvo), `air`/`maxAir` (oxigênio), `Stances`/`Virar` (duplicados do framework), `SaveList` (GPS).
- **Regras de negócio:** menu de interação só para alvos humanos próximos; botões de porta dependem de `Locked`, `RequiresKey`, `Destroyed`, `BreachCharges`.
- **Limitações conhecidas:** ver problemas por script acima; em resumo: `Main` tem erros de runtime (`Human`, `Sis`, `Rappel`), `FomeSede` e `GPS` estão quebrados, o binding de teclado do menu foi desativado e o afogamento é aplicado no cliente.

## Estado
**Parcialmente implementado.** GunHUD, crosshair, poses, supressão e CombatLog operam; menu de interação funciona com ressalvas; fome/sede e GPS estão quebrados; partes do menu (médico, rappel, breach) são legado/armadilha.

## Rastreabilidade
- `ReplicatedStorage.ACS_Engine.HUD.StatusUI.FomeSede` → `require(Engine.ServerConfigs:WaitForChild("Config"))` → erro de caminho.
- `ReplicatedStorage.ACS_Engine.HUD.StatusUI.Main` → `local FoundHuman,VitimaHuman = Human(Hit)` → função inexistente.
- `...Main` → `Sis.Visible = false` → variável nil.
- `...Main` → `Evt.Rappel.PlaceEvent:FireServer` → remote ausente.
- `ReplicatedStorage.ACS_Engine.HUD.GPShud.GPS` → `Character:WaitForChild("Saude")` → nome legado.
- `ReplicatedStorage.ACS_Engine.HUD.CombatLog.CLS` → `Evt.Event:Connect(Refresh)`.

## Links
[[ACS Framework]] · [[ACS - Cliente]] · [[ACS - Servidor]] · [[Combate]]
