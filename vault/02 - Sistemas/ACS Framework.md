---
tags: [sistema, combate, acs, arquitetura]
status: analisado
---

# ACS Framework

## Identificação
- **Objetivo:** motor de combate do jogo: armas de fogo (viewmodel em primeira pessoa, munição, recarga, recoil, spread), faca/corpo-a-corpo, granadas, posturas (em pé/agachado/deitado/encostado), HUD de combate, log de combate, seleção de esquadrão (squad), portas/interação, rendição (surrender), arrasto de jogador caído e proteção balística (colete/capacete).
- **Origem:** framework comercial/aberto "ACS" (Advanced Combat System) de `00Scorpion00`, versão declarada **`ACS 2.0.1 - R6`** em `ReplicatedStorage.ACS_Engine.GameRules.Config` (`Version`). O código foi fortemente modificado para o Exército Brasileiro: comentários em português, remoção do sistema médico ("MedSys removed"), HUDs em português (Fome/Sede/Ombro), remotes extras (Squad, Surrender, Drag, CombatLog, NVG) e um anti-exploit próprio ("CDA AC REVISION ACS").
- **Localização (instâncias):**
  - `ReplicatedStorage.ACS_Engine` (Configuration) — motor, módulos, eventos, HUDs, modelos.
  - `ReplicatedStorage.Armas` (Folder) — Tools `FN FAL` e `golden AK-47`.
  - `Workspace.ACS_WorkSpace` (Folder) com `Client` e `Server` (contêineres de balas).
  - `ServerScriptService.ACS_Server` (Script) + filhos `Webhook` e `kick_message`.
  - `StarterPlayer.StarterCharacterScripts.ACS_Client` (Configuration) com `ACS_Framework` e `FX` (LocalScripts), `FireTeam`, `Kit`, `Protecao`, `Stances`, `Variaveis`.
  - `StarterPlayer.StarterPlayerScripts.ACS_EventHandler` (LocalScript).
- **Arquivos/scripts envolvidos:** ver seções de cada subsistema: [[ACS - Servidor]], [[ACS - Cliente]], [[ACS - HUD]], [[ACS - Armas e Modelos]], [[Combate]].

## Arquitetura

O ACS é dividido em três camadas:

1. **Servidor autoritativo de combate** (`ServerScriptService.ACS_Server`): aplica dano, valida token/permissão, cria o modelo da arma no personagem, gerencia posturas por Tween em juntas, portas, granadas, arrasto, rendição, esquadrão e log de combate.
2. **Cliente de combate** (`StarterCharacterScripts.ACS_Client.ACS_Framework`): input, viewmodel em primeira pessoa, simulação de projétil (raycast por passo do projétil), HUD do armamento, munição/recarga, animações e envio do RemoteFunction de dano.
3. **Cliente global de eventos** (`StarterPlayerScripts.ACS_EventHandler`): ouve os broadcasts do servidor (sons de tiro dos outros jogadores, efeitos de impacto, laser, lanterna, supressão, whizz, posturas das armas dos outros, CombatLog) e instancia os HUDs.

```mermaid
flowchart LR
  subgraph Cliente
    A[ACS_Framework<br/>input + viewmodel + tiro] --> B[ACS_EventHandler<br/>broadcasts/HUD]
    A --> C[StatusUI<br/>HUD de status]
  end
  subgraph Servidor
    S[ACS_Server]
  end
  A -- Damage RF, Atirar, Equip, Stance, Grenade, Surrender, Squad, Drag, Refil, ServerBullet, HitEffect, SVLaser, SVFlash --> S
  S -- Atirar, HitEffect, GunStance, ServerBullet, SVLaser, SVFlash, Whizz, Suppression, CombatLog --> B
  S -- Tween de juntas (replicado) --> A
```

## Componentes principais (ReplicatedStorage.ACS_Engine)

| Filho | Tipo | Papel |
|---|---|---|
| `Events` | Folder | 21 remotes do ACS (18 RemoteEvents + 3 RemoteFunctions: `AcessId`, `Damage`, `Atirar`, `Equip`, `Grenade`, `HitEffect`, `GunStance`, `Stance`, `Surrender`, `Squad`, `Drag`, `Refil`, `ServerBullet`, `SVLaser`, `SVFlash`, `Whizz`, `Suppression`, `CombatLog`, `DoorEvent`, `Breach`, `HeadRot`) + `NVG` (BindableEvent). |
| `Modules` | Folder | `Spring` (springs de recoil/sway), `Hitmarker` (efeitos de impacto por material), `Thread` (Spawn/Wait via BindableEvent+Heartbeat), `Utilities` (Weld/WeldComplex/CheckForHumanoid), `Ragdoll`. |
| `GameRules` | Configuration | `Config` (regras globais) e `CombatLog` (tabela compartilhada do log). |
| `GunModels` | Folder | Modelos das armas (`FN FAL`, `golden AK-47`) usados no viewmodel e no modelo do servidor. |
| `GrenadeModels` | Folder | **Vazio** neste place (nenhuma granada existe). |
| `AttModels` / `AttModules` | Folders | 16 modelos de acessório e 16 módulos de comportamento de acessório. |
| `ArmModel` | Folder | Modelo de braços do viewmodel (`Arms`, R6). |
| `HUD` | Folder | Templates de HUD (`StatusUI`, `GPShud`, `CombatLog`, `CrossHair`, `TeamTagUI`, `DoorTag`, `BreachTag`). |
| `FX` | Folder | Sons de impacto, hitmarker, breaching e partículas de explosão. |
| `Essential` | Folder | **Vazio** (código antigo referencia `Essential.TeamTag`). |
| `Assets` | Folder | Vazio. |

## Ciclo de vida de uma arma

```mermaid
sequenceDiagram
  participant ServGiver as Serviço servidor (KaliShopService / PatenteService / GamepassesService)
  participant Backpack as Backpack do jogador
  participant Cli as ACS_Framework (cliente)
  participant Srv as ACS_Server
  ServGiver->>Backpack: Clone da Tool (ReplicatedStorage.Armas.X)
  Backpack->>Cli: jogador equipa a Tool (pilha vai para o Character)
  Cli->>Cli: setup(Tool) lê ACS_Settings e ACS_Animations
  Cli->>Srv: Evt.Equip:FireServer(Tool, 1, WeaponData, AnimData)
  Srv->>Srv: clona GunModels[X] como "SX" no personagem e cria AnimBase (RAW/LAW)
  Cli->>Cli: clona GunModels[X] no ViewModel + carrega acessórios
  Cli->>Cli: Fire -> CreateBullet -> CastRay
  Cli->>Srv: Evt.Damage:InvokeServer(tool, humanoid, distância, zona, WeaponData, ModTable, nil, nil, token)
  Srv->>Srv: valida token/tool/settings, calcula dano e aplica TakeDamage
  Cli->>Srv: Evt.Equip:FireServer(Tool, 2) ao desequipar
  Srv->>Srv: destrói "SX" e AnimBase
```

Detalhes completos em [[ACS - Servidor]], [[ACS - Cliente]] e [[ACS - Armas e Modelos]].

## Estados do sistema
- **Ativo:** armas de fogo (2 armas), viewmodel, dano, HUD de arma, posturas, portas, arrasto, rendição, squad, log de combate, supressão visual/sonora.
- **Inativo/legado:** granadas (sem modelos e sem Tool), faca/corpo-a-corpo (sem Tool), fome/sede (`FomeSede` quebrado), GPS (`GPS` quebrado), sistema médico (removido), laser replicado e team tags (desligados por falta de chaves no Config), `HeadRot` (nenhum cliente dispara).
- **Quebrado por construção:** `Breach` (RemoteFunction que expulsa quem chama) e `Refil` (expulsa quem chama).

## Dependências
- **Módulos utilizados:** `GameRules.Config`, `GameRules.CombatLog`, `Modules.Spring`, `Modules.Hitmarker`, `Modules.Thread`, `Modules.Utilities`, `Modules.Ragdoll`; no servidor também `TextSafety` (`ServerScriptService.TextSafety`, fora do ACS) e `Webhook`/`kick_message`.
- **Dados consumidos:** `ACS_Settings` e `ACS_Animations` de cada Tool; atributos de `ACS_Client` (`Surrender`, `Collapsed`, `Injured`, `Bleeding`, `Tourniquet`, `Dragging`, `DragPlayer`); valores `FireTeam`, `Kit`, `Protecao`, `Stances`, `Variaveis`; `GameRules.Config`.
- **Dados produzidos:** dano no Humanoid, `creator` (ObjectValue) no Humanoid da vítima, `CombatLog`, atributos de rendição/arrasto, `S<arma>` e `AnimBase` no personagem, balas visuais em `ACS_WorkSpace`.

## Integrações
- **Sistemas relacionados:** lojas de armas (`KaliShopService`), patentes (`PatenteService`), gamepasses (`GamepassesService`), heist (`HeistJoalheriaV2`), sistema de saúde/atributos do personagem (quem define `Injured`/`Bleeding`/`Collapsed` não existe neste place), `TextSafety` (rate limit de texto).
- **Como se comunicam:** remotes em `ACS_Engine.Events`, atributos/values no `ACS_Client` e Tools em `ReplicatedStorage.Armas`.
- **O que acontece se a dependência falhar:** sem `GunModels[X]` a arma não abre (cliente avisa no console e o servidor não cria o modelo); sem `ACS_Settings` a Tool é ignorada; sem modelos de granada a granada nunca aparece; sem o sistema de saúde os estados `Injured/Bleeding/Collapsed` ficam sempre falsos (só a rendição é alterável via remote).

## Implementação
- **Funções importantes:** `setup`, `unset`, `Shoot`, `CreateBullet`, `CastRay`, `meleeCast`, `Reload`, `GunFx`, `UpdateGui` (cliente); `Damage`, `CalculateDMG`, `secureSettings`, `SetupCharacter`, `loadAttachment`, `ToggleDoor`, `UpdateLog` (servidor).
- **Estruturas de dados:** `ModTable` (multiplicadores de acessórios), `WeaponData` (retorno de `ACS_Settings`), `AnimData` (CFrames e funções de animação), `LogDamage` (controle de tentativas de dano por jogador), `CombatLog` (array de strings).
- **Limitações conhecidas:** ver [[ACS - Servidor]], [[ACS - Cliente]] e [[Combate]].

## Estado
**Parcialmente implementado / adaptado.** O núcleo de armas de fogo funciona (equip, tiro, dano, HUD), mas subsistemas do framework original foram removidos sem limpeza completa (médico, granadas, melee, fome/sede, GPS) e há remotes "armadilha" que expulsam quem os usa legitimamente (`Breach`, `Refil`). Classificação detalhada em cada documento filho.

## Rastreabilidade
- `ReplicatedStorage.ACS_Engine.GameRules.Config` → `Version` → `"ACS 2.0.1 - R6"`.
- `ServerScriptService.ACS_Server` → `Damage`, `CalculateDMG`, `secureSettings`, `SetupCharacter`.
- `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework` → `setup`, `Shoot`, `CreateBullet`, `CastRay`.
- `StarterPlayer.StarterPlayerScripts.ACS_EventHandler` → handlers `Evt.*.OnClientEvent`.

## Links
[[ACS - Servidor]] · [[ACS - Cliente]] · [[ACS - HUD]] · [[ACS - Armas e Modelos]] · [[Combate]]
