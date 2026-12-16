---
tags: [sistema, combate, acs, armas, modelos]
status: analisado
---

# ACS - Armas e Modelos

## Identificação
- **Objetivo:** catálogo e anatomia dos recursos de combate: Tools de arma (configuração e animação), modelos 3D (`GunModels`), acessórios (`AttModels`/`AttModules`), braços do viewmodel (`ArmModel`) e o módulo de textura/luz embutido no AK.
- **Localização (instâncias):**
  - `ReplicatedStorage.Armas` → `FN FAL` (Tool), `golden AK-47` (Tool).
  - `ReplicatedStorage.ACS_Engine.GunModels` → `FN FAL` (Model), `golden AK-47` (Model).
  - `ReplicatedStorage.ACS_Engine.AttModels` (16 Models), `ReplicatedStorage.ACS_Engine.AttModules` (16 ModuleScripts), `ReplicatedStorage.ACS_Engine.ArmModel.Arms` (Model R6 com Humanoid, Left Arm, Right Arm).
  - `ReplicatedStorage.ACS_Engine.GrenadeModels` → **vazio**.
- **Arquivos/scripts envolvidos:** `ReplicatedStorage.Armas.FN FAL.ACS_Settings`, `...golden AK-47.ACS_Settings`, `...ACS_Animations` de cada arma, `ReplicatedStorage.ACS_Engine.AttModules.*`, `ReplicatedStorage.ACS_Engine.GunModels.golden AK-47.Handle.Chamber.Shell.CoreTextureSystem` (+ filho `TextureConfiguration`).

## Funcionamento

### Tool de arma (`ReplicatedStorage.Armas.*`)
As Tools são **virtuais**: `RequiresHandle = false`, `ManualActivationOnly = true`, `CanBeDropped = false`, e contêm apenas dois ModuleScripts:
- `ACS_Settings` → tabela de estatísticas/comportamento.
- `ACS_Animations` → CFrames e funções de animação (viewmodel e poses do servidor).

O modelo 3D não fica na Tool: é clonado de `GunModels[Tool.Name]` pelo cliente (viewmodel) e pelo servidor (`S<Tool.Name>` no personagem).

### Campos de `ACS_Settings`

| Campo | FN FAL | golden AK-47 | Uso |
|---|---|---|---|
| `SlideEx` | `CFrame.new(0,0,-0.4)` | idem | deslocamento do ferrolho |
| `SlideLock` | true | true | trava o ferrolho na última bala |
| `canAim` / `Zoom` / `Zoom2` | true / 40 / 40 | true / 60 / 60 | ADS e FOV |
| `gunName` | nome da Tool | nome da Tool | HUD/validação de settings |
| `Type` | "Gun" | "Gun" | Gun / Melee / Grenade |
| `EnableHUD` | true | true | mostrar GunHUD |
| `IncludeChamberedBullet` | true | true | +1 na câmara |
| `Ammo` / `AmmoInGun` | 20 / 20 | 60 / 60 | carregador |
| `StoredAmmo` / `MaxStoredAmmo` | 120 / 120 | **math.huge** / **math.huge** | reserva (AK infinita) |
| `CanCheckMag`, `MagCount` | true, true | true, true | check mag / exibir carregadores |
| `ShellInsert` | false | false | recarga cartucho a cartucho |
| `ShootRate` | 525 | 800 | RPM |
| `Bullets` / `BurstShot` | 1 / 3 | 1 / 3 | projéteis por tiro / rajada |
| `ShootType` | 3 (Auto) | 3 (Auto) | 1 semi, 2 burst, 3 auto, 4 pump, 5 bolt |
| `FireModes` | ChangeFiremode, Semi, Auto | idem | modos permitidos |
| `LimbDamage` | {35,40} | {35,40} | dano por membro |
| `TorsoDamage` | {57,62} | {57,62} | dano no torso |
| `HeadDamage` | {150,150} | {150,150} | headshot sempre letal |
| `DamageFallOff` | 1 | 1 | queda por 25 studs |
| `MinDamage` | 5 | 5 | piso de dano |
| `IgnoreProtection` | false | false | ignora colete/capacete |
| `BulletPenetration` | 72 | 72 | penetração vs proteção |
| `adsTime` | 1 | 1 | (não usado no cálculo do cliente) |
| `CrossHair` / `CenterDot` / `CrosshairOffset` | false / false / 0 | false / **true** / 0 | mira dinâmica |
| `CanBreachDoor` | false | false | permite destruir porta com tiro |
| `SightAtt`/`BarrelAtt`/`UnderBarrelAtt`/`OtherAtt` | "" | "" | acessórios equipados |
| `camRecoil` | up {12,15}, tilt {10,15}, left {7,10}, right {6,9} | todos {0,0} | recoil de câmera |
| `gunRecoil` | up {20,25}, tilt {10,20}, left {15,20}, right {15,20} | todos {0,0} | recoil visual da arma |
| `AimRecoilReduction` / `AimSpreadReduction` | 4 / 1 | 4 / 1 | redução em ADS |
| `MinRecoilPower`/`MaxRecoilPower`/`RecoilPowerStepAmount` | .5 / 1.5 / .1 | 0 / 0 / 0 | acúmulo de recoil |
| `MinSpread`/`MaxSpread`/`AimInaccuracyStepAmount`/`AimInaccuracyDecrease`/`WalkMult` | .75 / 100 / .75 / .25 / 0 | idem | spread |
| `EnableZeroing`/`MaxZero`/`ZeroIncrement`/`CurrentZero` | true / 500 / 50 / 0 | idem | zeroing |
| `BulletType` | "7.62x51mm" | "5.56x45mm" | texto do HUD |
| `MuzzleVelocity` | 1500 | 1500 | impulso do projétil |
| `BulletDrop` | .25 | .25 | gravidade da bala |
| `Tracer`/`BulletFlare`/`TracerColor`/`RandomTracer`/`TracerEveryXShots`/`RainbowMode` | true / false / branco / desligado / 3 / false | idem | visual |
| `InfraRed` | false | false | laser IV |
| `CanBreak` / `Jammed` | true / false | true / false | falha/engasgo |

Observações:
- Os dois valores de dano são **idênticos**; o AK se diferencia por 60 balas, 800 RPM, reserva infinita e recoil zero (configurado), o que o torna estritamente superior ao FAL (distribuído por gamepass/VIP segundo `GamepassesService`).
- `StoredAmmo = math.huge` quebra qualquer aritmética de reserva (`inf - x`) em telas de munição e no refil.

### `ACS_Animations`
Módulo por arma com:
- CFrames de referência: `MainCFrame`, `GunCFrame`, `LArmCFrame`, `RArmCFrame`, `GunModelFixed`.
- Funções de animação do viewmodel recebendo `{RArmWeld, LArmWeld, GunWeld, WeaponInHand, ViewModel}`: `EquipAnim`, `IdleAnim`, `LowReady`, `HighReady`, `Patrol`, `SprintAnim`, `ReloadAnim`, `TacticalReloadAnim`, `JammedAnim`, `PumpAnim`, `MagCheck`, `meleeAttack`, `GrenadeReady`, `GrenadeThrow`.
- CFrames de pose usadas pelo **servidor** para as juntas R6: `SV_GunPos`, `SV_RightArmPos`, `SV_LeftArmPos`, `Right/LeftHighReady`, `Right/LeftLowReady`, `Right/LeftPatrol`, `Right/LeftAim`, `Right/LeftSprint`.

```mermaid
flowchart TD
  T[Tool ACS_Settings + ACS_Animations] --> C[Cliente ACS_Framework]
  T --> S[Servidor ACS_Server]
  G[GunModels.Nome] --> C
  G --> S
  A[AttModels + AttModules] --> C
  A --> S
  C --> V[ViewModel na câmera]
  S --> W["S&lt;Nome&gt; + AnimBase no personagem"]
```

### `GunModels` (anatomia)
`FN FAL`:
- Model com dezenas de `MeshPart`/`Part` (Slide, Bolt, Mag, lower, Cube, Cylinder.*, Text, thing, AimPart…).
- `Handle` (Part, invisível, `PrimaryPart` inferida em runtime): filhos `Muzzle` (Attachment), `Chamber` (Attachment), sons `Click`, `MagPouch`, `MagPouchIn`, `SafetyClick`, `Movement`, `AimDown`, `AimUp`, `Equip`, `MagIn`, `MagOut`.

`golden AK-47`:
- Model com 21 filhos diretos e 54 descendentes (`MeshPart`s `Part`, `Slide`, `Handguard`, `Selector`, `Mag`, `Bolt`, além de `AimPart`, `Chamber`, `SmokePart`, `Handle`).
- `Nodes` (Folder) com `Sight`, `Barrel`, `UnderBarrel`, `Other` — pontos de encaixe dos acessórios.
- `Handle` com sons `AimDown/AimUp/Click/MagIn/MagOut/MagPouch/SafetyClick/ShellInsert` e Attachments `Chamber`/`Muzzle`.
- `Handle.Chamber` → `Shell` (ParticleEmitter) e `Smoke` (ParticleEmitter); `Shell` contém o ModuleScript `CoreTextureSystem` e seu filho `TextureConfiguration`.

### `CoreTextureSystem` (dentro do AK)
- Módulo utilitário de gerenciamento de texturas/luz (autor original `@Retsatrophe`, 2022): constrói camadas de configuração (`Configuration`), aplica `SpotLight` em peças chamadas `LightPart`, reage à hora do dia (`Lighting:GetMinutesAfterMidnight`) e à mudança de propriedades, com fade-in/out/flicker.
- Requer `TextureConfiguration` (ModuleScript irmão) via atributo `Version`.
- **Não é requerido por nenhum script do ACS** (nenhuma referência fora dele mesmo) → código inerte embutido no modelo; se o modelo for clonado, o módulo vai junto, mas nada o executa.

### Acessórios (`AttModels` / `AttModules`)
- 16 modelos: Flash Hider, Compensator, Muzzle Brake, Acog, Reflex, TA33 Acog, Angled Grip, Vertical Grip, Laser, Suppressor, Flashlight, AN PEQ, Bipod, PM II, EOTech, Aimpoint.
- 16 módulos correspondentes + `Base` com os defaults (zoom 0, sem supressor/flash hider/bipé/laser/lanterna/IR, `DamageMod = 1`, `minDamageMod = 1`, multiplicadores de recoil/spread = 1, `MuzzleVelocityMod = 1`).
- Exemplo `Suppressor`: `IsSuppressor = true`, `IsFlashHider = true`, `DamageMod = .85`, `MinSpread = 1.5`, `MuzzleVelocityMod = .75`.
- Carregamento: cliente em `loadAttachment` (solda no viewmodel + `setMods`); servidor em `loadAttachment` (solda no modelo replicado, sem `setMods`).

### `ArmModel.Arms`
- Modelo R6 usado como base do viewmodel: `Humanoid`, `Left Arm`, `Right Arm`. O `ACS_Framework` clona e substitui por um `AnimPart` invisível com Motor6D `LeftArm`/`RightArm`/`Handle`.

## Dependências
- **Módulos utilizados:** `AttModules` (pelo cliente), `ACS_Settings`/`ACS_Animations` (cliente e servidor), `Modules.Utilities` (soldas).
- **Dados consumidos:** nomes das Tools iguais aos nomes em `GunModels` (contrato implícito por `FindFirstChild(Tool.Name)`).
- **Dados produzidos:** modelos clonados no viewmodel e no personagem; HUD/estatísticas.

## Integrações
- **Sistemas relacionados:** `ACS_Framework`, `ACS_Server`, serviços que entregam as Tools (`KaliShopService`, `PatenteService`, `GamepassesService`, `HeistJoalheriaV2`), `Scanner`.
- **Como se comunicam:** pelo nome da Tool = nome do modelo; módulos `ACS_Settings`/`ACS_Animations` na própria Tool; `Nodes` nos modelos.
- **O que acontece se a dependência falhar:** Tool sem modelo homônimo → não equipa (aviso "Tool Or Gun Model Doesn't Exist"); acessório sem módulo → erro no `require` do cliente; modelo sem `Nodes` → acessórios não carregam.

## Implementação
- **Estruturas de dados:** tabela `self` de `ACS_Settings`; tabela de funções/CFrames de `ACS_Animations`; `Nodes` (pontos de encaixe); `AttModules` (multiplicadores).
- **Algoritmos:** solda por `Motor6D` (`Utilities.Weld` e `WeldComplex`), posicionamento por `SetPrimaryPartCFrame` nos Nodes, clonagem dupla (cliente/servidor).
- **Regras de negócio:** 2 armas de fogo disponíveis; sem melee/granadas; acessórios alteram dano, recoil, spread, zoom, velocidade de boca e comportamento (bipé, laser, lanterna, IR).
- **Limitações conhecidas:**
  1. `GunModels`/`AttModels` são públicos em `ReplicatedStorage` (o cliente vê todos os modelos, inclusive o AK de gamepass).
  2. Só 2 armas de fogo e nenhuma granada/faca, apesar do framework suportar.
  3. `StoredAmmo = math.huge` no AK.
  4. `GrenadeModels` vazio → `Evt.Grenade` nunca cria nada.
  5. `CoreTextureSystem` inerte e fora de contexto (dentro de um ParticleEmitter).

## Estado
**Completo para 2 armas de fogo; parcial para acessórios** (16 modelos/módulos prontos, nenhum equipado por padrão); **inativo** para granadas e melee. `CoreTextureSystem` está **aparentemente abandonado** (não referenciado).

## Rastreabilidade
- `ReplicatedStorage.Armas.FN FAL` → `RequiresHandle = false`, `ManualActivationOnly = true`, 2 filhos.
- `ReplicatedStorage.Armas.golden AK-47.ACS_Settings` → `self.StoredAmmo = math.huge`.
- `ReplicatedStorage.ACS_Engine.GunModels.golden AK-47.Handle.Chamber.Shell.CoreTextureSystem` → `local TextureConfiguration = require(script:WaitForChild("TextureConfiguration", 4):GetAttribute("Version"))`.
- `ReplicatedStorage.ACS_Engine.AttModules.Suppressor` → `module.IsSuppressor = true`, `module.DamageMod = .85`.

## Links
[[ACS Framework]] · [[ACS - Servidor]] · [[ACS - Cliente]] · [[Combate]]
