---
tags: [sistema, combate, acs, cliente]
status: analisado
---

# ACS - Cliente

## Identificação
- **Objetivo:** lado cliente do ACS: capturar input, montar o viewmodel em primeira pessoa (braços + arma), simular o projétil com raycast, controlar munição/recarga/cadência, recoil/spread, acessórios, animações, HUD de arma, posturas, e receber/executar os broadcasts do servidor (sons de tiro de terceiros, impactos, laser, lanterna, supressão, CombatLog).
- **Localização (instâncias):**
  - `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework` (LocalScript, **2.846 linhas** — o maior script do jogo).
  - `StarterPlayer.StarterCharacterScripts.ACS_Client.FX` (LocalScript) + `FX.config`.
  - `StarterPlayer.StarterPlayerScripts.ACS_EventHandler` (LocalScript).
- **Arquivos/scripts envolvidos:** os acima; dependem de `ReplicatedStorage.ACS_Engine` (Events, Modules, HUD, ArmModel, GunModels, AttModels, AttModules, GameRules) e da configuração `ACS_Client`.

## Funcionamento (ACS_Framework)

### Inicialização
1. Espera personagem, `ACS_Client`, `OnMobile` (`PlayerScripts.Data.OnMobile`).
2. `local SKP_01 = Evt.AcessId:InvokeServer(plr.UserId)` → recebe o GUID do servidor; token de dano = `SKP_01.."-"..plr.UserId`.
3. Clona `HUD.StatusUI` para `PlayerGui` (todos os LocalScripts internos passam a rodar: `Main`, `Stances`, `FomeSede`, `InteractionMenu`), ativa HUD móvel se `OnMobile`.
4. Configura câmera (Custom, subject Humanoid), `CameraMode.Classic`, `MouseIconEnabled = true`.
5. Liga detecção de fly: para cada descendente do personagem, `ChildAdded` observa `BodyGyro`/`BodyVelocity` fora da whitelist (`ADONIS_FLIGHT_GYRO`, `ADONIS_FLIGHT_POSITION`) e dispara `ReplicatedStorage.Eventos.Ok:FireServer()`.
6. Liga `RenderStepped` (camada de viewmodel/recoil/sway/crosshair/reticule/laser) e `Run.RenderStepped` de lean (`BindToRenderStep("Camera Update", 200, ...)`).

### Equipar (`setup(Tool)` / `unset()`)
- Disparado por `char.ChildAdded` quando entra uma Tool com `ACS_Settings` cujo `Type` é `Gun`, `Melee` ou `Grenade` (ignora se o humanoid está sentado em VehicleSeat).
- `setup`:
  - exige `GunModels[Tool.Name]`; `ToolEquip = true`; esconde mouse; `CameraMode = LockFirstPerson`.
  - `WeaponData = require(Tool.ACS_Settings)`, `AnimData = require(Tool.ACS_Animations)`.
  - clona `GunModels[Tool.Name]` para `WeaponInHand` (PrimaryPart = Handle).
  - `Evt.Equip:FireServer(Tool, 1, WeaponData, AnimData)` (o servidor monta o modelo/AnimBase).
  - clona `ArmModel.Arms` como `Viewmodel` na câmera; cria `AnimPart` (invisível, Anchorado) e Motor6D `LeftArm`/`RightArm`/`Handle`.
  - lê `AnimData.MainCFrame/GunCFrame/LArmCFrame/RArmCFrame`, ajusta crosshair conforme `CrossHair`/`CenterDot`/`Bullets`.
  - define `ModTable.ZoomValue/Zoom2Value` e `IREnable` a partir de `WeaponData`.
  - `CAS:BindAction` para `Fire` (MouseButton1/ButtonR2), `ADS` (MouseButton2/ButtonL2), `Reload` (R/ButtonB), `CycleAimpart` (T), `CycleLaser` (H), `CycleLight` (J), `CycleFiremode` (V), `CheckMag` (M), `ZeroDown` (`[`), `ZeroUp` (`]`).
  - `loadAttachment(WeaponInHand)` (lê `AttModules`/`AttModels`), calcula `BSpread`/`RecoilPower` iniciais, zera munição a partir de `AmmoInGun`/`StoredAmmo`, solda peças ao Handle, parenta a arma no ViewModel, toca `EquipAnim`.
- `unset`:
  - `Evt.Equip:FireServer(WeaponTool, 2)`; desfaz bindings; restaura câmera/mouse; salva `Ammo`/`StoredAmmo` de volta em `WeaponData`; destrói ViewModel; limpa todas as referências e `resetMods()`; esconde HUDs; se `gameRules.ReplicatedLaser` desliga o laser remoto.

### Disparo (`Shoot`)
`Fire` (CAS) → `FireButtonStart` → só atira se `AnimDebounce` (arma pronta). `Shoot` decide pelo `WeaponData.Type` e `ShootType`:
- `Gun`: bloqueia se `shooting`, `reloading`, `runKeyDown`, `SafeMode`, `CheckingMag`, `Ammo <= 0` ou `Jammed` (toca `Click`).
  - `ShootType 1` (semi): 1 tiro por clique; `ShootType 2` (burst): `BurstShot` tiros; `ShootType 3` (auto): `while mouse1down`; `ShootType 4/5` (pump/bolt): 1 tiro + `PumpAnim`.
  - Cada tiro: `Evt.Atirar:FireServer(WeaponTool, Suppressor, FlashHider)`; para cada `Bullets`, `Thread:Spawn(CreateBullet)`; `Ammo -= 1`; `GunFx()`; `JamChance()`; `UpdateGui()`; `Thread:Spawn(Recoil)`; `wait(60/ShootRate)`.
- `Melee`: `meleeCast()` + `meleeAttack()` (uma vez por `shooting`).
- `Grenade`: `FireButtonStart` marca `CookGrenade` e chama `Grenade()`.

### Projétil (`CreateBullet` → `CastRay`)
- Cria uma Part esférica invisível em `ACS_WorkSpace.Client`.
- Origem = `WeaponInHand.Handle.Muzzle.WorldPosition`; direção = `Muzzle.LookVector + UpVector * ((BulletDrop * CurrentZero/4)/MuzzleVelocity)/2` (compensação de zeroing).
- Aplica spread `balaspread` (CFrame.Angles aleatório) com base em `BSpread`, velocidade do personagem e `WalkMult`; ADS divide pela `AimSpreadReduction` quando `Bullets <= 1`.
- `ApplyImpulse(direction * MuzzleVelocity * ModTable.MuzzleVelocity)` e `BodyForce` para bullet drop; `Debris` de 5 s.
- `CastRay` percorre o projétil a cada `Heartbeat` e faz `workspace:Raycast` do segmento anterior→atual, ignorando `Ignore_Model` (`camera`, personagem, `ACS_WorkSpace.Client/Server`):
  - >7000 studs → destrói.
  - Jogadores a <25 studs do projétil → `Whizz`/`Suppression` (som de bala passando).
  - Recasts sucessivos ao bater em acessórios, vidro, itens de armadura/capacete/colete etc. (listas de nomes).
  - No acerto final: destrói a bala, chama `HitMod.HitEffect` local e `Evt.HitEffect:FireServer(...)`, e se acertou humanoid vivo invoca `Evt.Damage:InvokeServer(tool, humanoid, distância, zona, WeaponData, ModTable, nil, nil, token)`.
  - Zona: 1 = cabeça (`Head`, `Top`, `Headset`, `Olho`, `Face`, `Numero`), 2 = torso/braços (`Torso`, `UpperTorso`, `LowerTorso`, `Chest`, `Waist`, braços), 3 = pernas.
- `meleeCast` repete a lógica com raycast único de `BladeRange` a partir da câmera.

### Munição, recarga e modos
- `Reload` (tecla R): só para `Gun` com munição reservada e carregador incompleto; `ShellInsert` insere cartuchos um a um (cancelável); senão recarrega de uma vez (com contagem de câmara se `IncludeChamberedBullet`); toca animações `ReloadAnim`/`TacticalReloadAnim`.
- `CheckMagFunction` (M): mostra texto "Full/Nearly full/Almost half/Half/Less than half/Almost empty/Empty" no `CMText`.
- `Firemode`: alterna `ShootType` conforme `FireModes` (Semi/Burst/Auto).
- `Jammed`: se `CanBreak` e `JamChance` (1 em ~500 por tiro, `math.random(1000) > 2`) marca `Jammed`; a tecla R limpa.
- `ZeroUp/ZeroDown`: altera `CurrentZero` (máx. `MaxZero`, passo `ZeroIncrement`).
- `Bipod`: alterna apoio se houver acessório de bipé e raio no chão (`CanBipod`).

### Posturas e estados de arma
- `Stances` 0/1/2 = em pé/agachado/deitado; cada mudança dispara `Evt.Stance:FireServer(Stances, Virar)` (o servidor tweena as juntas), ajusta `CameraOffset`, `WalkSpeed` conforme `Config` (12 / 6 / 3; ferido 8/4) e habilita/desabilita pulo.
- `GunStance`: 0 idle, 2 ADS, 3 corrida, 1 high ready, -1 low ready, -2 patrol; cada transição `Evt.GunStance:FireServer(GunStance, AnimData)`.
- `SafeMode` desativa o disparo em low/patrol ready.

### Recoil e spread
- `Recoil()` sorteia valores de `WeaponData.camRecoil`/`gunRecoil` e aplica nos springs (câmera e arma), com redução em ADS (`AimRecoilReduction`) e multiplicadores de acessórios (`ModTable`).
- `BSpread`/`RecoilPower` crescem a cada tiro (`GunFx`) e decaem após `(60/ShootRate)*2` / `*1.5` sem atirar, com piso em `MinSpread`/`MinRecoilPower`.

### Acessórios
`loadAttachment(weapon)` lê `WeaponData.SightAtt/BarrelAtt/UnderBarrelAtt/OtherAtt`, clona o modelo de `AttModels`, posiciona em `Nodes.Sight/Barrel/UnderBarrel/Other`, solda no Handle e aplica o módulo correspondente via `setMods(AttModules[...])` (zoom, supressor, flash hider, bipé, laser, lanterna, infravermelho, multiplicadores de dano/recoil/spread/velocidade de boca).

### Eventos recebidos
- `Evt.Refil.OnClientEvent(Tool, Infinite, Stored)`: reabastece `StoredAmmo` e **devolve** `Evt.Refil:FireServer(Stored, NewStored)` (o servidor trata isso como exploit e expulsa — ver [[ACS - Servidor]]; nenhum script dispara esse evento hoje).

## Dependências
- **Módulos utilizados:** `GameRules.Config`, `Modules.Spring`, `Modules.Hitmarker`, `Modules.Thread`, `Modules.Utilities`; acessórios via `AttModules`; animações via `ACS_Animations` de cada arma.
- **Funções chamadas:** `Spring.new`, `Thread:Spawn/Wait`, `Ultil.Weld/WeldComplex`, `HitMod.HitEffect`, `AnimData.*`.
- **Eventos enviados:** `Evt.AcessId (Invoke)`, `Evt.Equip`, `Evt.Atirar`, `Evt.Damage (Invoke)`, `Evt.HitEffect`, `Evt.GunStance`, `Evt.Stance`, `Evt.ServerBullet`, `Evt.SVLaser`, `Evt.SVFlash`, `Evt.Whizz`, `Evt.Suppression`, `Evt.Grenade`, `Evt.Refil`, `Eventos.Ok` (não-ACS).
- **Eventos recebidos:** `Evt.Refil.OnClientEvent` (neste LocalScript); os demais broadcasts são tratados no `ACS_EventHandler` ([[ACS - HUD]]).
- **Dados consumidos:** Tool (`ACS_Settings`, `ACS_Animations`), `GunModels`, `AttModels`, `AttModules`, `ArmModel`, `HUD.StatusUI`, values/atributos do `ACS_Client`.
- **Dados produzidos:** `WeaponData.AmmoInGun/StoredAmmo` ao desequipar, balas em `ACS_WorkSpace.Client`, HUD de arma, dano via remote.

## Integrações
- **Sistemas relacionados:** `ACS_Server` (equip/dano/postura), `ACS_EventHandler` (sons de terceiros), HUD `StatusUI`, sistema de câmera do jogo, `Eventos.Ok` (anti-fly externo).
- **Como se comunicam:** remotas em `ACS_Engine.Events` e tabelas `WeaponData`/`AnimData` (enviadas ao servidor e retransmitidas a outros clientes).
- **O que acontece se a dependência falhar:** sem `GunModels` não equipa; sem `ACS_Animations` `setup` quebra no `require`; sem `Muzzle` a bala não nasce; sem `Handle.Slide`/`Bolt` `GunFx` quebra; sem `StatusUI` a HUD não é criada.

## Implementação
- **Funções importantes:** `handleAction`, `setup`, `unset`, `Shoot`, `CreateBullet`, `CastRay`, `meleeCast`, `GunFx`, `Recoil`, `Reload`, `Jammed`, `CheckMagFunction`, `Firemode`, `ADS`, `SetAimpart`, `SetLaser`, `SetTorch`, `Stand/Crouch/Prone/Lean`, `UpdateGui`, animações (`EquipAnim` … `GrenadeThrow`).
- **Variáveis relevantes:** `WeaponData`, `AnimData`, `WeaponInHand`, `ModTable`, `BSpread`, `RecoilPower`, `Ammo`, `StoredAmmo`, `shooting`, `reloading`, `aimming`, `mouse1down`, `SafeMode`, `GunStance`, `Stances`, `SKP_01` (GUID).
- **Estruturas de dados:** `ModTable` (multiplicadores), `WeaponData` (tabela por arma), `AnimData` (CFrames + callbacks de animação).
- **Limitações conhecidas:**
  1. **Alta:** toda a detecção de acerto é do cliente (ver [[Combate]]).
  2. **Média:** `WeaponData` é um módulo compartilhado em `ReplicatedStorage`: o cliente modifica `ShootType`, `CurrentZero`, `Jammed`, `AmmoInGun`, `StoredAmmo` em tempo de execução e essas alterações ficam na cópia do cliente (o servidor compara só alguns campos).
  3. **Média:** `AnimData` (funções e CFrames) é enviado ao servidor e retransmitido a outros clientes sem validação.
  4. **Baixa:** `HeadMovement()` desativado (`return` imediato); lean desativado globalmente; muitos `pcall` silenciam erros de animação.
  5. **Baixa:** `grr`/`glr` (`gunRecoilLeft/Right`) não são limitados se min > max no sorteio.
  6. **Baixa:** `FireButtonStart` chama `Shoot` antes de checar `WeaponData` em `Shoot` (protegido por `if WeaponData and ...`), mas `WeaponData.Type` no `if` seguinte de `FireButtonStart` pode indexar nil se não houver arma.

## Estado
**Ativo e funcional para armas de fogo.** Melee e granadas presentes porém dormentes (sem Tools/modelos). O sistema é "client-authoritative" na mira e no hit, com o servidor apenas recalculando o dano a partir dos dados do cliente.

## Rastreabilidade
- `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework` → `setup` → `Evt.Equip:FireServer(Tool,1,WeaponData,AnimData)`.
- `...ACS_Framework` → `CastRay` → `Evt.Damage:InvokeServer(WeaponTool, VitimaHuman, TotalDistTraveled, 1|2|3, WeaponData, ModTable, nil, nil, SKP_02)`.
- `...ACS_Framework` → `Shoot` → `Evt.Atirar:FireServer` + `Thread:Spawn(CreateBullet)`.
- `...ACS_Framework` → `Evt.Refil.OnClientEvent` → `Evt.Refil:FireServer(Stored, NewStored)`.
- `StarterPlayer.StarterCharacterScripts.ACS_Client.FX` → `Humanoid.HealthChanged` → BlurEffect de dano.

## Links
[[ACS Framework]] · [[ACS - Servidor]] · [[ACS - HUD]] · [[ACS - Armas e Modelos]] · [[Combate]]
