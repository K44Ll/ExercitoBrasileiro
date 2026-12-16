---
tags: [gameplay, combate, mecânicas, acs]
status: analisado
---

# Combate

## Identificação
- **Objetivo:** regras efetivas de combate do jogo: como um tiro nasce, acerta, é validado, vira dano e mata; munição, recarga, cadência, recoil, spread, posturas, granadas, faca, fome/sede e estados do jogador.
- **Localização (instâncias):** lógica em `ServerScriptService.ACS_Server` e `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework`; parâmetros em `ReplicatedStorage.ACS_Engine.GameRules.Config` e nos `ACS_Settings` das Tools em `ReplicatedStorage.Armas`.
- **Arquivos/scripts envolvidos:** [[ACS Framework]], [[ACS - Servidor]], [[ACS - Cliente]], [[ACS - Armas e Modelos]], [[ACS - HUD]].

## Funcionamento

### Pipeline de um tiro

```mermaid
sequenceDiagram
  participant C as Cliente (atirador)
  participant S as Servidor
  participant O as Outros clientes
  C->>C: input Fire -> Shoot() -> CreateBullet()
  C->>C: CastRay (raycast por Heartbeat no cliente)
  C->>S: Atirar(tool, supressor, flashHider)
  S->>O: Atirar(Player, tool, supressor, flashHider) [som/efeito]
  C->>C: acerta humanoid -> zona (1 cabeça, 2 torso, 3 membros)
  C->>S: Damage:InvokeServer(tool, humanoid, distância, zona, WeaponData, ModTable, nil, nil, token)
  S->>S: token? tool no personagem? secureSettings? CalculateDMG
  S->>S: Humanoid:TakeDamage(dano)
  C->>S: HitEffect(pos, part, normal, material, WeaponData)
  S->>O: HitEffect(...) [efeitos visuais]
```

### Hitboxes e zonas
- O "hitbox" é o próprio personagem R6: `Head`, `Torso`, `Right Arm`, `Left Arm`, `Right Leg`, `Left Leg` (+ R15 suportado por nomes alternativos). O raycast do cliente ignora acessórios, vidros, itens de armadura/capacete e partes transparentes/sem colisão (listas de nomes em `CastRay`), refazendo o raycast até achar algo sólido.
- Classificação da zona (cliente):
  - **1 - cabeça:** `Head`, ou peças filhas de `Top`, `Headset`, `Olho`, `Face`, `Numero`.
  - **2 - torso/braços:** `Torso`, `UpperTorso`, `LowerTorso`, `Chest`, `Waist`, braços.
  - **3 - pernas:** `Right/Left Leg` e variantes R15.
- Alcance máximo de voo da bala: 7000 studs. Vida útil: 5 s.
- Whizz/Supressão: jogadores a menos de 25 studs da trajetória recebem som de bala passando e efeito de supressão.

### Dano (calculado no servidor)
`CalculateDMG`:
```
base   = random(WeaponData[zona].min, max)          -- zona: Head/Torso/Limb
piso   = WeaponData.MinDamage * ModTable.minDamageMod
dano   = max(piso, base * ModTable.DamageMod - (distância/25) * WeaponData.DamageFallOff)
```
- **Proteção:** se a vítima tem `ACS_Client` e `IgnoreProtection = false`:
  - cabeça: se `BulletPenetration < HelmetProtect` → `dano = max(0.5, dano * BulletPenetration / HelmetProtect)`;
  - torso/membros: idem com `VestProtect`.
  - Os valores padrão de `VestProtect`/`HelmetProtect` são **0** e nenhum script os altera → na prática a proteção não reduz nada.
- **Times:** mesmo time sem `TeamKill` → nada; mesmo time com `TeamKill` → `dano * TeamDmgMult` (1). Times diferentes ou vítima `Neutral` → dano integral.
- **Exemplo (FN FAL, torso, 25 studs, sem acessórios):** `random(57,62) * 1 - 1*1` ≈ **56–61**. Headshot = **150** (mata com 100 de vida). Membro ≈ 34–39.
- O piso mínimo de 5 evita dano zero a longa distância.

### Quem valida o quê

| Etapa | Cliente | Servidor |
|---|---|---|
| Origem/direção da bala | calcula (Muzzle + spread) | não valida |
| Raycast / linha de visão | executa | **não executa** |
| Hitbox/zona | classifica | aceita a zona enviada |
| Distância | envia | usa a enviada |
| Token de permissão | recebe via `AcessId` | confere `GUID-UserId` |
| Tool | envia | confere se é filha do personagem com o mesmo nome |
| Estatísticas da arma | envia `WeaponData` | compara 8 campos com `ACS_Settings` (`secureSettings`) |
| Modificadores | envia `ModTable` | **não valida** |
| Cadência | respeita `ShootRate` | **não verifica** |
| Dano final | prevê na HUD | calcula e aplica |

### Cadência, recoil e spread
- `ShootRate` (RPM): intervalo = `60/ShootRate` s, aplicado **somente no cliente** (FAL 525 RPM, AK 800 RPM).
- Spread inicial `BSpread = min(MinSpread * mod, MaxSpread * mod)`; a cada tiro cresce `AimInaccuracyStepAmount * mod` até `MaxSpread`; decai após `(60/ShootRate)*2` sem atirar.
- Recoil análogo com `RecoilPower` (passo `RecoilPowerStepAmount`, piso `MinRecoilPower`, teto `MaxRecoilPower`), decaimento em `(60/ShootRate)*1.5`.
- ADS: `AimSpreadReduction` divide o spread e `AimRecoilReduction` reduz o recoil (4 nas duas armas).

### Munição e recarga
- Carregador: FAL 20 (+1 câmara), AK 60 (+1 câmara); reserva FAL 120, AK infinita.
- Recarga normal (R) consome `Ammo - carregador` da reserva, com tratamento da bala da câmara (`IncludeChamberedBullet`); `ShellInsert` faria cartucho a cartucho (nenhuma arma usa).
- `SlideLock`: ferrolho trava na última bala.
- **Engasgo (jam):** a cada tiro, `math.random(1000) > 2` → 1 chance em ~500 de `Jammed = true` (só se `CanBreak`); R limpa com animação própria.
- Check mag (M) mostra qualitativo; o HUD mostra reserva ou carregadores.

### Estados do jogador e da arma
| Estado | Efeito |
|---|---|
| Em pé / agachado / deitado | `WalkSpeed` 12 / 6 / 3 (ferido 8 / 4); pulo desabilitado agachado/deitado; poses por Tween de juntas no servidor |
| Correndo | `WalkSpeed = 24`; bloqueia tiro, ADS e recarga; postura de arma 3 |
| High ready / Low ready / Patrol | `GunStance` 1 / -1 / -2; bloqueia tiro em low/patrol (`SafeMode`) |
| ADS | `GunStance = 2`, zoom, `MouseDeltaSensitivity = Sens/100`, FOV tween para `Zoom` |
| Rendição (`Surrender`) | poses servidoras de mãos na cabeça; no deitado zera `WalkSpeed` |
| Caído (`Collapsed`) | permite ser arrastado |
| Ferido/Sangrando (`Injured`/`Bleeding`) | ícones vermelhos; sem efeito de saúde (sistema médico removido) |
| Bipé | se apoiado, reduz recoil e estabiliza |
| Zeroing | `[`/`]` ajustam 0–500 m (passo 50) |
| Modos de tiro | Semi / Burst / Auto alternados por V |
| NVG (N) | exige capacete com `Up`; evento Bindable local |

- `AntiBunnyHop = true` porém `JumpCoolDown = 0` → efeito prático nulo.
- Velocidades de caminhada vêm de `Config` (`RunWalkSpeed 24`, `NormalWalkSpeed 12`, `SlowPaceWalkSpeed 6`, `CrouchWalkSpeed 6`, `ProneWalksSpeed 3`, `InjuredWalksSpeed 8`, `InjuredCrouchWalkSpeed 4`).

### Morte
- `Humanoid.BreakJointsOnDeath = false`; `Died` → registra no `CombatLog` (usando o `ObjectValue creator` temporário) e aplica `Ragdoll` no servidor.
- `EnableRagdoll = true` no Config (o módulo `Ragdoll` ainda é sempre aplicado no `Died`, sem checar a flag).

### Granadas (dormente)
Fluxo previsto: segurar → cozinhar (`CookGrenade`) → soltar → `Evt.Grenade:FireServer(tool, WeaponData, cam.CFrame, lookDirection, Power, token)`; o servidor clona `GrenadeModels[nome]`, aplica impulso e destrói a Tool. Potência alterna 150/100/50 ("High/Mid/Low Throw"). **Não existe Tool de granada nem modelo** → inoperante.

### Faca / melee (dormente)
`meleeCast` usa `BladeRange` a partir da câmera e a mesma classificação de zonas; `meleeAttack` toca a animação. Não há Tool melee em `Armas`.

### Fome e sede (quebrado)
`FomeSede` objetiva decrementar `HungerVal`/`ThirstVal` a cada `HungerWaitTime` (25 s) e mostrar ícones; o script quebra ao requerer `Engine.ServerConfigs.Config` (caminho inexistente). `EnableHunger` está marcado "(Removed)" no Config e não existe efeito de dano por fome.

### Dano de queda
`EnableFallDamage = false`. Quando ligado, o cliente mediria o pico de velocidade e invocaria `Damage` com o 7º argumento `true`; o handler do servidor tenta `SKP_2.Parent` (humanoid nil) antes de tratar a bandeira → erro. **Quebrado.**

### Afogamento
`CanDrown = true`: o script `Stances` do HUD calcula o ar no cliente e, ao chegar a 0, define `Humanoid.Health = 0` **no próprio cliente** (morte aplicada pelo cliente, sem validação do servidor).

### Supressão, whizz e hitmarker
- Supressão/som de bala passando são disparados pelo cliente do atirador via remotes e aplicados nos outros clientes (visual/áudio).
- `Hitmarker` (módulo) gera partículas/sons por material e efeitos especiais (vidro quebra, porta de tiro, alvo de treino). `HitmarkerSound = false`.

### Regras globais relevantes (`GameRules.Config`)
`TeamKill = true`, `TeamDmgMult = 1`, `ReplicatedBullets = true`, `AntiBunnyHop = true`, `JumpCoolDown = 0`, `JumpPower = 50`, `EnableRagdoll = true`, `HitmarkerSound = false`, `Crosshair = false`, `CoreGuiHealth = false`, `CoreGuiPlayerList = true`, `EnableHunger = true (Removed)`, `CanDrown = true`, `EnableStamina = true (Unused)`, `EnableMedSys = false`, `EnableFallDamage = false`, `VehicleMaxZoom = 150`, `AgeRestrictEnabled = false`, `Blacklist = {4 UserIds}`, `Version = "ACS 2.0.1 - R6"`.

## Dependências
- **Módulos utilizados:** `GameRules.Config`, `Modules.Spring`, `Modules.Hitmarker`, `Modules.Thread`, `Modules.Utilities`, `Modules.Ragdoll`, `AttModules` e `ACS_Settings`/`ACS_Animations` das armas.
- **Eventos usados:** `Damage`, `Atirar`, `Equip`, `Stance`, `GunStance`, `Grenade`, `HitEffect`, `ServerBullet`, `Whizz`, `Suppression`, `Surrender`, `Drag`, `Refil`, `Breach` (ver contrato em [[ACS - Servidor]]).
- **Dados consumidos:** atributos/values do `ACS_Client`, `WeaponData`, `ModTable`, `Humanoid` (vida, estado), `Team`/atributo `Faction` do time.
- **Dados produzidos:** dano, morte, ragdoll, `creator`, entradas de `CombatLog`, estados de rendição/arrasto.

## Integrações
- **Sistemas relacionados:** saúde/morte do personagem, sistema de times (`Team`, `Faction`, `Neutral`), lojas/patentes/gamepasses que dão armas, portas (`ACS_WorkSpace.Doors`), sistema de chat (`/acslog`).
- **Como se comunicam:** remotas de `ACS_Engine.Events`, atributos/values do `ACS_Client`, Tables de módulos compartilhados (`Config`, `CombatLog`, `WeaponData`).
- **O que acontece se a dependência falhar:** sem `TextSafety` o servidor ACS não carrega; sem `ACS_Client` no personagem o servidor não aplica proteção nem arrasto; sem o sistema de times não há distinção aliado/inimigo.

## Implementação
- **Funções importantes:** `Shoot`, `CreateBullet`, `CastRay`, `meleeCast`, `Recoil`, `Reload`, `Jammed` (cliente); `Damage`, `CalculateDMG`, `secureSettings` (servidor).
- **Variáveis relevantes:** `Ammo`, `StoredAmmo`, `BSpread`, `RecoilPower`, `shooting`, `reloading`, `mouse1down`, `GunStance`, `Stances`.
- **Regras de negócio:** headshot 150 = morte; duas armas com dano igual; AK com cadência e capacidade maiores; colete/capacete existem mas estão zerados; tiro só é validado no dano, não no acerto.
- **Limitações conhecidas:**
  1. **Alta:** acerto, distância e zona são decididos pelo cliente; o servidor não faz raycast nem checa cadência.
  2. **Alta:** `ModTable` e vários campos de `WeaponData` não são validados no servidor → dano arbitrário.
  3. **Média:** proteção balística nunca ativa (valores 0); headshot sempre letal.
  4. **Média:** dano de queda quebrado; afogamento decidido no cliente.
  5. **Média:** granadas, melee e fome/sede inoperantes.
  6. **Baixa:** balanceamento assimétrico (AK superior ao FAL).

## Estado
**Núcleo de combate por armas de fogo completo e funcional; mecânicas secundárias parcialmente removidas ou quebradas.** Granadas/melee/fome-sede/queda estão inativos; o modelo de autoridade é fortemente centrado no cliente com recálculo de dano no servidor.

## Rastreabilidade
- `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework` → `Shoot` → `wait(60/WeaponData.ShootRate)` (cadência só no cliente).
- `...ACS_Framework` → `CastRay` → `Evt.Damage:InvokeServer(...)`.
- `ServerScriptService.ACS_Server` → `CalculateDMG` → `math.max(skp_2, (skp_3 * SKP_6.DamageMod) - (SKP_2/25) * SKP_5.DamageFallOf)`.
- `ServerScriptService.ACS_Server` → `CalculateDMG` → comparação `BulletPenetration` × `VestProtect/HelmetProtect`.
- `ReplicatedStorage.Armas.FN FAL.ACS_Settings` → `HeadDamage = {150,150}`.
- `ReplicatedStorage.ACS_Engine.GameRules.Config` → `TeamKill`, `TeamDmgMult`, `EnableFallDamage`.

## Links
[[ACS Framework]] · [[ACS - Servidor]] · [[ACS - Cliente]] · [[ACS - HUD]] · [[ACS - Armas e Modelos]]
