---
tags: [sistema, anti-cheat, movimento, autoridade]
status: projeto
---

# Movimento e Autoridade

Validação de movimento do lado do servidor para o **Exército Brasileiro [EB]**: o que hoje é confiado ao cliente, quais são os limites reais por estado, como detectar fly/noclip/teleport/speed sem punir jogador legítimo e como integrar com os sistemas que movem ou imobilizam o personagem (ACS, Segurar, Prisão, Viagem Rápida, Admin).

> **Resumo.** O movimento hoje é 100% do cliente: `Workspace.AuthorityMode = Automatic` e nenhum script do servidor valida deslocamento. O anti-cheat de movimento existente está morto (`AntiCheatClient` espera módulos que não existem) ou é um gancho de cliente que tenta banir via remote (`CDA Revision AC` + `Eventos.Ok`). Este documento projeta (1) a arquitetura recomendada pela Roblox em 2026 - **Server Authority** - como destino, e (2) um **validador por amostragem no servidor** interino, com tabela de velocidades por estado, tolerância de lag, janelas de graça para teleportes legítimos, pontuação de evidência e mitigação suave.

## Identificação

- **Objetivo:** impedir que o cliente dite posição, velocidade, pulo, teleporte, voo ou atravessar parede; e, quando não for possível impedir, detectar com evidência acumulada e responder de forma reversível.
- **Localização (instâncias):**
  - `Workspace` (DataModel, `AuthorityMode`, assentos, mundo).
  - `StarterPlayer` (`CharacterWalkSpeed`, `CharacterJumpPower`, `CharacterUseJumpPower`, `CharacterJumpHeight`).
  - `StarterPlayer.StarterPlayerScripts.AntiCheatClient` (LocalScript - anti-cheat de cliente existente).
  - `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework` (movimento/postura do ACS no cliente).
  - `ServerScriptService.ACS_Server` (arrasto, teleporte de granada, postura).
  - `ServerScriptService.CDA Revision AC` (ban acionado por remote).
  - `ServerScriptService.services.SegurarService` (imobiliza/algema alvo).
  - `ServerScriptService.PrisaoServer` (teleporte para cela).
  - `ServerScriptService.ViagemRapidaServer` (teleporte rápido).
  - `ServerScriptService.AdminService` (teleporte, speed, jump, freeze).
  - `Workspace.HD Admin` (pacote externo de admin).
  - `ReplicatedStorage.Gd.Segurar.Segurar` (Tool que dispara o Segurar).
- **Arquivos/scripts envolvidos (lidos nesta rodada):** os acima, mais `ReplicatedStorage.ACS_Engine.GameRules.Config`, `StarterPlayer.StarterPlayerScripts.PrisaoClient`, `ServerStorage.Prisão.ToolClient`, `ServerScriptService.HeistJoalheriaV2`, `StarterPlayer.StarterPlayerScripts.HeistClientSystem`, `ServerScriptService.TorreServer`, `Workspace.LADO DE FORA.PLANALTO.teleportador.teleporter`.
- **Documentos consultados:** [[Validações]], [[Autoridade do Servidor]], [[Combate]], [[Segurar]], [[Prisão]], [[Viagem Rápida]], [[Administração]].

## Estado atual verificado

### Confiança das afirmações

| Item | Como foi verificado | Confiança |
|---|---|---|
| `Workspace.AuthorityMode = Enum.AuthorityMode.Automatic` | consulta pura no Studio (Edit) | **confirmado** |
| `Workspace.StreamingEnabled = true` | idem | **confirmado** |
| `StarterPlayer.CharacterWalkSpeed = 16` em Edit; vira 12 em runtime | consulta + `ACS_Server` linha 51 | **confirmado** |
| `CharacterUseJumpPower = false`, `JumpHeight = 7.2`, `JumpPower = 50` | consulta | **confirmado** |
| Nenhum script de servidor valida deslocamento | varredura de fontes (`WalkSpeed`, `CFrame`, `PivotTo`) | **confirmado** |
| `AntiCheatConfig`/`AntiCheatRemote` não existem no DataModel | varredura por nome | **confirmado** |
| Celas ficam em `Workspace.PRISAO.CelaN` | varredura na árvore | **confirmado** |
| 127 `Seat` (móveis), 0 `VehicleSeat` | varredura na árvore | **confirmado** |
| HD Admin carrega código externo (`require(3239236979)`) | leitura do `MainModule` | **confirmado (conteúdo desconhecido)** |

### Autoridade hoje

- O personagem é simulado pelo cliente (network ownership do jogador); o servidor só vê a posição replicada. Não há `SetNetworkOwner(nil)` no personagem em lugar nenhum - o único uso é na granada do ACS (`ACS_Server`).
- O jogador controla o próprio `Humanoid.WalkSpeed`, `JumpPower` e as juntas do corpo. O ACS escreve esses valores **no cliente** (`ACS_Framework`), e o servidor aceita.
- `StarterPlayer.CharacterWalkSpeed` é 16 no lugar salvo, mas `ACS_Server` faz `game.StarterPlayer.CharacterWalkSpeed = gameRules.NormalWalkSpeed` (12) ao iniciar. Ou seja: o valor em runtime é 12, e cada script do ACS redefine por postura.
- Não existe raycast, taxa de atualização, teto de altura ou checagem de teleporte no servidor.

### Anti-cheat de movimento existente

| Sistema | O que faz | Problema |
|---|---|---|
| `AntiCheatClient` | checa `PlayerGui`/`PlayerScripts`, ambiente de executor e `Humanoid.WalkSpeed/JumpPower` a cada 3 s e envia ao remote | **Nunca executa:** nas primeiras linhas faz `require(ReplicatedStorage:WaitForChild("AntiCheatConfig"))` e `WaitForChild("AntiCheatRemote")`; os dois não existem em nenhum lugar do DataModel, então o script fica esperando para sempre. Mesmo se existissem: é cliente, contornável, e o explorador pode simplesmente não reportar. |
| `ACS_Framework` (detector de fly) | conecta `ChildAdded` nos descendentes do personagem; se aparecer `BodyGyro`/`BodyVelocity` fora da lista `ac`, dispara `Eventos.Ok:FireServer()` | Heurística de cliente; bug de precedência (`or`/`and`) dispara para todo `BodyGyro`; pode dar falso positivo em física legítima. |
| `CDA Revision AC` | em `Eventos.Ok.OnServerEvent`, seta `plr.Banned.Value = true` e kicka; no `PlayerAdded`, se `Banned` for verdadeiro, kicka | `Player.Banned` **não existe** (varredura no DataModel) → erro `attempt to index nil`. Se existisse, qualquer cliente poderia disparar o remote e banir a si mesmo sem validação. Não detecta nada no servidor. |

### Escritores server-side de posição/CFrame (o validador precisa conhecê-los)

| Sistema | Script | Operação | Quando |
|---|---|---|---|
| Viagem rápida | `ViagemRapidaServer` (`character:PivotTo(destinoPart.CFrame * CFrame.new(0,4,0))`) | teleporte | jogador não civil, destino existe, time/exclusividade, fora de combate (15 s) |
| Prisão | `PrisaoServer` (`hrp.CFrame = cf * CFrame.new(0,3,0)`) | teleporte | oficial confirma; **hoje não alcança as celas** (procura `workspace.CelaN`) |
| Admin `to/goto` | `AdminService` (`pRoot.CFrame = tRoot.CFrame * CFrame.new(0,0,3)`) | teleporte do admin | admin autorizado |
| Admin `bring` | `AdminService` (`tRoot.CFrame = pRoot.CFrame * CFrame.new(0,0,-3)`) | teleporte do alvo | admin autorizado |
| Admin `freeze/thaw` | `AdminService` (`root.Anchored = true/false`) | âncora | admin autorizado |
| Admin `speed/jump` | `AdminService` (`hum.WalkSpeed`, `JumpPower`) | altera limite | admin autorizado |
| Segurar | `SegurarService` (`Weld` no HRP + `WalkSpeed=0`, `JumpPower=0`, `PlatformStand=true`, `Massless`, `CanCollide=false`) | imobiliza e solda o alvo ao portador | qualquer Tool Segurar; servidor confia no alvo enviado |
| ACS Drag | `ACS_Server` (`Torso.Anchored = true` + `Torso.CFrame = ...` a cada `wait()`) | ancora e move a vítima | só se a vítima estiver `Collapsed` (atributo que **ninguém seta** hoje → inócuo) |
| Prisão (porta) | `PrisaoServer` | `Tween` da porta | oficial prende/libera |
| Spawn/respawn | `Players:LoadCharacter` (engine, `MainMenuService`) | reposiciona | morte, `MainMenuEvent`, troca de time |
| Granada | `ACS_Server` | `PrimaryPart.CFrame = SKP_3` (é a granada, não o jogador) | remoto `Grenade` |

### O que o cliente escreve livremente (não confiável)

| Escrita | Onde | Observação |
|---|---|---|
| `Humanoid.WalkSpeed` / `JumpPower` | `ACS_Framework` (postura, correr, ferido, rendição) | é o próprio jogo; o servidor também vê o valor, mas ele vem do cliente |
| `Humanoid.CameraOffset` | `ACS_Framework` (agachar/deitar) | visual |
| Juntas (`RootJoint.C1`, ombros, quadris) | `Evt.Stance` → `ACS_Server` faz o Tween no servidor | a pose é server-side, mas o pedido é do cliente |
| `ACS_Client` atributos | `Collapsed`, `Injured`, `Surrender`, `Dragging`, `DragPlayer` | atributos replicados do personagem; podem ser alterados pelo cliente |
| `Stances.Algemado` (BoolValue) | lido pela HUD (`StatusUI.Main` linha 449), **nunca escrito** | estado morto |

## Modelo de autoridade proposto

```mermaid
flowchart TD
    A[Cliente: input e simulação local] -->|posição replicada| B[Servidor: amostragem 10 Hz]
    B --> C{Estado legítimo?}
    C -->|spawn, viagem, prisão, admin, assento, carregado| D[Grant / estado: rebase e segue]
    C -->|normal| E[Calcula teto do estado + tolerância de ping]
    E --> F{Dentro do teto por 2 janelas?}
    F -->|sim| G[Atualiza última posição segura]
    F -->|não| H[Evidência: evento + pontuação]
    H --> I{Pontuação}
    I -->|6-9| J[Rubber-band: volta à posição segura e zera velocidade]
    I -->|10+| K[Restrição: trava WalkSpeed no teto do estado por 10 s]
    J --> L[Log + artefato para auditoria]
    K --> L
```

### Camadas

1. **Destino estrutural - Server Authority.** Roblox recomenda hoje `Workspace.AuthorityMode = Server` em vez de checagens de velocidade/teleporte feitas à mão (best practices de 2026: "Server Authority ... Instead of ... Server-side speed and teleport checks"). O servidor simula e o cliente apenas prevê; fly/speed do personagem padrão deixam de funcionar por construção. **Avaliação:** o jogo está em `Automatic`; migrar exige pré-requisitos que o Studio liga ao mudar a propriedade (`NextGenerationReplication`, `SignalBehavior = Deferred`, `UseFixedSimulation`, Input Action System) e uma passada de compatibilidade no ACS, que hoje manipula câmera, viewmodel e juntas pelo cliente. É um projeto à parte, com risco alto de regressão; ver "Plano de implantação".
2. **Interino - validador por amostragem no servidor.** É o que este documento especifica: observa posição replicada, compara com tetos por estado, entende teleportes legítimos, acumula evidência e mitiga.
3. **Estado declarado pelos sistemas legítimos.** Os sistemas que movem ou imobilizam o jogador avisam o validador (`grant`/`setState`) em vez de o validador adivinhar.
4. **Evidência e resposta.** Nada de ban automático no primeiro pico; pontuação com decaimento e escalonamento reversível.

### Por que o `WalkSpeed` reportado não serve de teto

O valor de `Humanoid.WalkSpeed` que o servidor enxerga pode ter sido escrito pelo cliente (é assim que o próprio ACS muda de postura). Usá-lo como limite equivale a perguntar ao suspeito qual é a velocidade dele. O validador calcula o teto **de fora**: estado conhecido pelo servidor (assento, preso, carregado, atributos que só podem reduzir, grants de admin) e o máximo legítimo do contexto. O `WalkSpeed` observado entra apenas como **evidência**, nunca como permissão.

## Velocidade máxima real por estado

Valores nominais vêm de `ReplicatedStorage.ACS_Engine.GameRules.Config` (linhas 28-35), salvo indicação:

| Estado | Como o servidor reconhece | WalkSpeed nominal | Teto de validação (studs/s) | Observações |
|---|---|---|---|---|
| Andar | padrão | 12 | **12** | `NormalWalkSpeed`; base do personagem |
| Correr | sem sinal confiável (o cliente seta 24) | 24 | **24** | `RunWalkSpeed`; correr bloqueia tiro/ADS e põe `GunStance=3` |
| Mirar / Steady | não há sinal no servidor | 6 | **12** | `SlowPaceWalkSpeed`; usar o teto de andar (conservador) |
| Agachado | `Evt.Stance` (cliente) + `ACS_Client` | 6 | **6** | `CrouchWalkSpeed`; pulo desabilitado |
| Deitado | `Evt.Stance` (cliente) | 3 | **3** | `ProneWalksSpeed`; rendição deitada = 0 |
| Ferido | atributo `Injured` (cliente) | 8 | **8** | `InjuredWalksSpeed`; agachado ferido 4 |
| Caído / desmaiado (`Collapsed`) | atributo `ACS_Client` | - | **3** | permite arrasto |
| Rendição (`Surrender`) | atributo `ACS_Client` | 0 (deitado) | **3** | ver `Prone` |
| Algemado | `Stances.Algemado` existe mas ninguém escreve | desconhecido | **6 (proposta)** | sem sistema real; propor sem pulo e passo escoltado, a confirmar |
| Carregado / segurado | `SegurarService.heldBy[char]` | 0 (alvo) | **segue o portador** | não checar velocidade do alvo; checar distância ≤ 10 do portador |
| Arrastado (ACS Drag) | `Dragging` + `Torso.Anchored` | 0 (vítima) | **segue o arrastador** | hoje inócuo (`Collapsed` nunca é setado) |
| Preso | estado da prisão (quando funcionar) | 0 (projeto) | **12 dentro da cela** | hoje a prisão não teleporta (celas no caminho errado) |
| Sentado / assento | `Humanoid.SeatPart` | 0 próprio | **ignorar** | 127 `Seat`, 0 `VehicleSeat`; validar ao sair |
| Veículo | - | - | **ignorar enquanto sentado** | não há `VehicleSeat` no jogo; se aparecerem, tratar como assento com rebase ao sair |
| Nadando | `Humanoid` estado `Swimming` | 12/24 | **24** | sem regra própria no ACS |
| Admin `speed` | grant do `AdminService` | arbitrário | **valor do grant** | persistente até troca/respawn |
| Admin `jump` | grant do `AdminService` | arbitrário | **vertical do grant** | `UseJumpPower = true` |
| Congelado (`freeze`) | `HumanoidRootPart.Anchored` | 0 | **ignorar** | admin; sem timeout no comando atual |
| Morto / ragdoll | `Humanoid.Health <= 0` | - | **ignorar** | `Ragdoll` usa `PlatformStand = true` |

### Fórmula do teto dinâmico

```
capBase(estado) = mínimo entre o máximo legítimo do contexto e restrições que só reduzem
capEfetivo      = max(capBase, grantDeVelocidade)        -- admin speed
allowed         = capEfetivo * (1 + fatorPing) + margem  -- margem = 3 studs/s
```

- O cap nunca desce abaixo de 3 enquanto vivo e não preso (evita flag em ragdoll/transição).
- Estado "sentado", "congelado" e "morto" desligam a checagem de velocidade (rebase apenas).
- Carregado/arrastado trocam a checagem de velocidade por checagem de **vínculo** (distância ao portador).

## Tolerância a lag

O servidor recebe posições com atraso, jitter e perda de pacotes. A tolerância precisa cobrir a **variação**, não dar imunidade a quem tem ping alto.

```luau
local function getPing(player: Player): number
	local ok, ping = pcall(function() return player:GetNetworkPing() end)
	if ok and typeof(ping) == "number" and ping == ping then
		return math.clamp(ping, 0, 1) -- segundos; 0.1 = ~100 ms
	end
	return 0.15 -- padrão conservador se a API falhar
end

local function tolerance(ping: number): number
	-- 50% do ping como folga, limitado a 25% do cap.
	return math.min(0.25, ping * 0.5)
end
```

| Ping (estimado) | Fator | `allowed` para cap 24 | `allowed` para cap 6 |
|---|---|---|---|
| 50 ms | 2,5% | 27,6 | 9,15 |
| 100 ms | 5% | 28,2 | 9,3 |
| 300 ms | 15% | 30,6 | 9,9 |
| 500 ms+ | 25% (teto) | 33 | 10,5 |

Regras de lag:

- **Janela de 0,5 s** (5 amostras a 10 Hz). Só marca velocidade se **duas janelas consecutivas** passarem do teto - 1 s de excesso sustentado, não um pico.
- `GetNetworkPing` é uma estimativa (pode ser RTT ou one-way dependendo do caminho); calibrar com o skill `rbx-network-simulator` a 100/300/600 ms + perda antes de produção.
- **Ping > 400 ms:** modo "log-only" por 30 s (não mitigar), para não punir conexão ruim; ainda registra.
- **Rubber-band** zera a velocidade (`AssemblyLinearVelocity = Vector3.zero`) e devolve a posição, no máximo **1 vez a cada 2 s**. Depois de mitigar, conceder 1 s de reconciliação para não gerar uma cascata de falsos eventos.
- **Nunca** usar aceleração/velocidade instantânea de uma única amostra para punir; usar médias de janela.

## Detecções

| Detecção | Sinal server-side | Algoritmo | Limiar inicial | Falso positivo típico | Evidência |
|---|---|---|---|---|---|
| **Speed** | posição horizontal replicada | `média(horiz)/janela` vs `allowed` | 2 janelas > 1,0× | ping, rampa, plataforma móvel, empurrão | `avg`, `allowed`, `ratio`, ping |
| **Fly / hover** | `Humanoid.FloorMaterial == Air` + deslocamento vertical | soma de subida (`airUp`) e tempo no ar (`airTime`) desde o último contato com chão | `airUp ≥ 15` e `airTime ≥ 1,0 s` | pulo (máx. 7,2 studs), escada, nado, assento, elevador | `airUp`, `airTime`, `floor`, estado |
| **Hover** | idem + `abs(ΔY) < 2` por 2 s | raycast para baixo 12 studs: sem chão | 2 s parado no ar | parede/plataforma fina que o raycast erra | posição, hit do raycast |
| **Noclip** | segmento entre posições | raycast do centro do HRP na direção do deslocamento, filtrando o próprio personagem e outros personagens, `RespectCanCollide = true`; confirmar se a nova posição está atrás do plano do hit (`(pos - hit.Position):Dot(hit.Normal) < 0`) | 2 hits em 10 s | canto de parede, porta que abriu, veículo | ponto do hit, normal, parte |
| **Teleport** | salto de posição | `horiz > max(60, 600*dt)` ou `abs(ΔY) > max(60, 500*dt)` | 1 salto sem grant | grant vencido, respawn, prisão, admin, assento | destino, grant válido? |
| **Impulso / queda** | `AssemblyLinearVelocity` | se `velocidade > 2*cap` e decai por 2 amostras, tratar como física | - | explosão, colisão, fling | velocidade, decaimento |
| **Integridade** | HRP/Humanoid ausentes ou posição NaN/∞ | checar `pos == pos` e limites; se NaN, respawnar e registrar | imediato | fling malicioso | posição bruta |
| **ESP de parede** | - | **não detectável no servidor** | - | - | só sinal de cliente (advisory) ou validação de tiro/interação com linha de visão |

Sobre **ESP de parede**: é renderização no cliente (ver através de paredes). O servidor não vê a tela do jogador. O que o servidor pode ver é o **uso** impossível: acertar um alvo atrás de parede ([[Combate]]), interagir fora de alcance ([[Validação de Remotes]]) ou mirar em algo não visível. Isso pertence às áreas de combate/remotes, não ao movimento. O `AntiCheatClient` atual não detecta ESP - só checa ambiente de executor e valores.

### Detalhes de cada checagem

**Speed**

1. A cada amostra (10 Hz), acumular `windowDist += |ΔXZ|` e `windowTime += dt`.
2. A cada 0,5 s, `avg = windowDist / windowTime`; `allowed` pela fórmula.
3. `ratio > 1` incrementa `overWindows`; 2 consecutivas disparam o evento e zeram a contagem. `ratio ≤ 1` zera.
4. Guardar o maior `ratio` da janela como evidência.

**Fly**

1. Se `FloorMaterial ~= Air` (ou sentado/nadando/escalando), zerar `airUp` e `airTime`.
2. Senão, acumular `airUp += max(0, ΔY)` e `airTime += dt`.
3. Disparar se `airTime ≥ 1 s` e `airUp ≥ 15` (mais que dois pulos legítimos de 7,2 sem tocar o chão).
4. Se `airTime ≥ 2 s` e `|ΔY| < 2` na maior parte do período, fazer o raycast para baixo e classificar `Hover` se não houver chão em 12 studs.

**Noclip**

1. No máximo 2 checagens por segundo por jogador e só se o deslocamento no intervalo > 0,5 stud.
2. Raycast de `pos - Δ` até `pos`, filtrando o personagem do próprio jogador e os demais personagens (tabela em cache, atualizada a 1 Hz).
3. Só é noclip quando a nova posição está do outro lado da superfície; raspão de parede não conta.
4. Portas abertas têm `CanCollide = false`; portas fechadas devem bloquear - atravessar é violação.
5. Custo: 60 jogadores × 2 Hz = 120 raycasts/s no pior caso; medir com `rbx-perf-profiling` antes de produção.

**Teleport**

1. Por amostra: `dt`, `Δ`.
2. Se passou dos limiares, procurar um grant válido (não expirado; destino dentro de 40 studs, se informado) e consumi-lo.
3. Sem grant: evento `Teleport` e rebase (não contar a distância no speed).
4. Três teleportes sem grant em 60 s = pontuação alta.

## Janelas de graça (grants)

| Origem | Duração | Destino esperado | Raio | Observação |
|---|---|---|---|---|
| Spawn / respawn (`CharacterAdded`) | 3 s | posição do spawn | - | cobre morte, `LoadCharacter`, troca de time |
| Viagem rápida (`PivotTo`) | 2 s | `destinoPart.Position` | 40 | conceder **antes** do `PivotTo` |
| Prisão (entrada na cela) | 3 s | `cf.Position` | 40 | estado `Preso` até `LiberarPreso` |
| Prisão (fuga/saída) | 3 s | porta/saída | 40 | se/quando o sistema liberar por teleporte |
| Admin `to/goto/bring` | 2 s | destino do teleporte | 40 | admin autorizado |
| Admin `speed` | persistente | - | - | valor vira `speedAllowance` |
| Admin `jump` | persistente | - | - | valor vira `jumpAllowance` |
| Admin `freeze` | enquanto ancorado | - | - | inferido por `HRP.Anchored` |
| Assento (`Seated`) | enquanto sentado + 2 s | assento | - | rebase ao sair |
| Segurar | enquanto soldado | posição do portador | - | distância ≤ 10 |
| ACS Drag | enquanto `Dragging` | posição do arrastador | - | distância ≤ 10 |
| Impulso (explosão/fling) | 1 s | - | - | só se a velocidade decair naturalmente |
| Reconciliação após rubber-band | 1 s | posição corrigida | 10 | evita cascata |

Heist: **nenhum teleporte foi encontrado** em `HeistJoalheriaV2`/`HeistClientSystem` (grep de `CFrame`, `PivotTo`, `TeleportAsync`). Se o heist ganhar um teleporte, ele deve chamar `MovementAuthority.grant(player, "Heist", 2, destino)`.

## Evidência e limiares

### Registro de evidência

```lua
{
	version = 1,
	player = { userId = 123, name = "Nome" },
	server = { jobId = "...", placeId = 121821352024962 },
	event = {
		kind = "Speed" | "Fly" | "Hover" | "Noclip" | "Teleport" | "Impulse" | "Integrity" | "FugaPrisao",
		at = 1234.5,               -- os.clock()
		measured = 41.2,           -- studs/s, studs, studs...
		allowed = 28.2,
		ratio = 1.46,
		state = "Normal",
		ping = 0.18,
		humanoidState = "Running",
		floor = "Plastic",
		walkSpeed = 24,            -- reportado (evidência, não permissão)
		jumpPower = 50,
		position = { x = 100.1, y = 12.0, z = -50.4 },
		grant = nil,
	},
	context = { seated = false, heldBy = nil, dragging = false, preso = false, adminGrant = nil },
}
```

- Ring buffer de 50 eventos por jogador em memória.
- Ao passar do limiar de restrição, persistir em `DataStore("MovementAC_Evidence_v1")` (chave = `jobId.."_"..userId`, retenção 30 dias) e notificar o canal de auditoria ([[Logs e Auditoria]]), **sem segredos**.
- Nunca logar conteúdo de chat, senhas ou tokens.

### Pontuação e decaimento

| Evento | Pontos | Observação |
|---|---|---|
| Speed | `min(5, floor((ratio-1)*10)+1)` | ratio 1,5 → 6 → capado em 5 |
| Fly | 6 por evento | sustentado +6 a cada 2 s |
| Hover | 6 | |
| Noclip | 3 por hit confirmado | 3 hits em 10 s = 9 |
| Teleport sem grant | 4 | 3 em 60 s = 12 |
| Impulse | 0 | só evidência |
| Integrity | 10 | NaN / parte essencial removida |
| Fuga de prisão | 8 | sair do raio da cela com estado `Preso` |

- Decaimento: **-1 ponto a cada 10 s** sem evento, até 0.
- A pontuação vale para a sessão (não zera ao morrer; zera ao trocar de servidor).

### Escada de resposta

| Pontuação | Resposta | Reversível? |
|---|---|---|
| 0-2 | log | - |
| 3-5 | marcar "watch" no registro | sim |
| 6-9 | **rubber-band** (máx. 1 a cada 2 s) | sim |
| 10+ | **restrição**: servidor trava `WalkSpeed` no teto do estado e `JumpPower` em 50 por 10 s; persiste evidência | sim (dura 10 s) |
| 20+ | fila de revisão manual; **kick/ban só por decisão de admin** | ban é reversível via Ban API |

- **Nenhum ban automático na v1.** A regra 3 do Manual da Equipe manda evitar falso positivo; a [[Política de Punição]] decide o escalonamento final.
- Admins (AdminService/HD Admin) entram em modo **log-only**: eles já têm poder de comando e um falso positivo em teleporte de admin é garantido.
- Jogador com ping > 400 ms entra em log-only por 30 s.
- Toda mitigação gera log com a pontuação antes/depois.

## Pseudocódigo de referência

> Módulo **somente do servidor**: colocar em `ServerScriptService` (ou `ServerStorage`), **nunca** em `ReplicatedStorage`. É um esboço de projeto, não código pronto para produção.

```luau
--!strict
-- ServerScriptService/AntiCheat/MovementAuthority.luau

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MovementAuthority = {}

-- ===== Config (toda no servidor) =====
local CONFIG = {
	sampleHz = 10,
	windowSeconds = 0.5,
	windowsToFlag = 2,
	baseMargin = 3,
	pingFactor = 0.5,
	pingFactorMax = 0.25,
	highPing = 0.4,
	teleportStudsPerSecond = 600,
	teleportMin = 60,
	fallStudsPerSecond = 500,
	flyUpStuds = 15,
	flyAirSeconds = 1.0,
	hoverSeconds = 2.0,
	noclipHz = 2,
	spawnGrace = 3,
	grantRadius = 40,
	maxGrantSeconds = 10,
	scoreRubber = 6,
	scoreRestrict = 10,
	decayPer10s = 1,
}

type Grant = { reason: string, expires: number, destination: Vector3? }

type PlayerState = {
	player: Player,
	character: Model?,
	humanoid: Humanoid?,
	hrp: BasePart?,
	lastPos: Vector3,
	lastSafe: Vector3,
	lastTime: number,
	lastSample: number,
	windowDist: number,
	windowTime: number,
	overWindows: number,
	airUp: number,
	airTime: number,
	lastNoclip: number,
	lastMitigation: number,
	lastEvent: { [string]: number },
	score: number,
	grants: { Grant },
	states: { [string]: any },
	speedAllowance: number?,
	jumpAllowance: number?,
	events: { any },
}

local states: { [Player]: PlayerState } = {}

local function now(): number
	return os.clock()
end

local function finiteVector(v: Vector3): boolean
	return v.X == v.X and v.Y == v.Y and v.Z == v.Z
		and math.abs(v.X) < math.huge and math.abs(v.Y) < math.huge and math.abs(v.Z) < math.huge
end

local function getPing(player: Player): number
	local ok, ping = pcall(function()
		return player:GetNetworkPing()
	end)
	if ok and typeof(ping) == "number" and ping == ping then
		return math.clamp(ping, 0, 1)
	end
	return 0.15
end

local function hasState(ps: PlayerState, name: string): boolean
	return ps.states[name] ~= nil
end

local function stateLabel(ps: PlayerState): string
	local names = {}
	for name in pairs(ps.states) do
		table.insert(names, name)
	end
	return if #names > 0 then table.concat(names, "+") else "Normal"
end

-- ===== API para os sistemas legítimos =====
function MovementAuthority.grant(player: Player, reason: string, duration: number?, destination: Vector3?)
	local ps = states[player]
	if not ps then
		return
	end
	table.insert(ps.grants, {
		reason = reason,
		expires = now() + math.min(duration or 2, CONFIG.maxGrantSeconds),
		destination = destination,
	})
end

local function resolvePlayer(target: Player | Model): Player?
	if target:IsA("Player") then
		return target
	elseif target:IsA("Model") then
		return Players:GetPlayerFromCharacter(target)
	end
	return nil
end

function MovementAuthority.setState(target: Player | Model, name: string, data: any?)
	local player = resolvePlayer(target)
	local ps = player and states[player]
	if not ps then
		return
	end
	ps.states[name] = data or true
end

function MovementAuthority.clearState(target: Player | Model, name: string)
	local player = resolvePlayer(target)
	local ps = player and states[player]
	if ps then
		ps.states[name] = nil
	end
end

function MovementAuthority.setSpeedAllowance(player: Player, speed: number?)
	local ps = states[player]
	if ps then
		ps.speedAllowance = speed
	end
end

function MovementAuthority.setJumpAllowance(player: Player, power: number?)
	local ps = states[player]
	if ps then
		ps.jumpAllowance = power
	end
end

-- ===== Utilidades internas =====
local function consumeGrant(ps: PlayerState, pos: Vector3): string?
	local t = now()
	for i = #ps.grants, 1, -1 do
		local grant = ps.grants[i]
		if grant.expires < t then
			table.remove(ps.grants, i)
		elseif grant.destination == nil or (pos - grant.destination).Magnitude <= CONFIG.grantRadius then
			table.remove(ps.grants, i)
			return grant.reason
		end
	end
	return nil
end

local function baseCap(ps: PlayerState): number
	if hasState(ps, "Congelado") or hasState(ps, "Morto") then
		return 0
	end
	local cap = 24 -- máximo legítimo de locomoção: correr
	if hasState(ps, "Deitado") then
		cap = math.min(cap, 3)
	elseif hasState(ps, "Agachado") then
		cap = math.min(cap, 6)
	elseif hasState(ps, "Ferido") then
		cap = math.min(cap, 8)
	elseif hasState(ps, "Caido") then
		cap = math.min(cap, 3)
	elseif hasState(ps, "Preso") then
		cap = math.min(cap, 12)
	end
	if ps.speedAllowance then
		cap = math.max(cap, ps.speedAllowance)
	end
	return cap
end

local function allowedSpeed(ps: PlayerState): number
	local ping = getPing(ps.player)
	local factor = math.min(CONFIG.pingFactorMax, ping * CONFIG.pingFactor)
	return baseCap(ps) * (1 + factor) + CONFIG.baseMargin
end

-- ===== Evidência e mitigação =====
local function pointsFor(kind: string, ratio: number): number
	if kind == "Speed" then
		return math.min(5, math.floor(math.max(0, ratio - 1) * 10) + 1)
	elseif kind == "Fly" or kind == "Hover" then
		return 6
	elseif kind == "Noclip" then
		return 3
	elseif kind == "Teleport" then
		return 4
	elseif kind == "Integrity" then
		return 10
	elseif kind == "FugaPrisao" then
		return 8
	end
	return 0
end

local function buildEvent(ps: PlayerState, kind: string, measured: number, allowed: number, ratio: number)
	local hum = ps.humanoid
	return {
		kind = kind,
		at = now(),
		measured = measured,
		allowed = allowed,
		ratio = ratio,
		state = stateLabel(ps),
		ping = getPing(ps.player),
		humanoidState = if hum then tostring(hum:GetState()) else "nil",
		floor = if hum then tostring(hum.FloorMaterial) else "nil",
		walkSpeed = if hum then hum.WalkSpeed else -1,
		jumpPower = if hum then hum.JumpPower else -1,
		position = ps.hrp and ps.hrp.Position or Vector3.zero,
	}
end

local function mitigate(ps: PlayerState)
	local t = now()
	if ps.score < CONFIG.scoreRubber or t - ps.lastMitigation < 2 then
		return
	end
	ps.lastMitigation = t
	local hrp = ps.hrp
	if hrp and hrp.Parent then
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.CFrame = CFrame.new(ps.lastSafe)
		MovementAuthority.grant(ps.player, "Reconcile", 1, ps.lastSafe)
	end
	if ps.score >= CONFIG.scoreRestrict then
		local hum = ps.humanoid
		if hum then
			hum.WalkSpeed = math.min(hum.WalkSpeed, baseCap(ps))
			hum.JumpPower = 50
		end
	end
end

local function record(ps: PlayerState, kind: string, measured: number, allowed: number, ratio: number)
	local t = now()
	if t - (ps.lastEvent[kind] or 0) < 0.5 then
		return
	end
	ps.lastEvent[kind] = t

	local event = buildEvent(ps, kind, measured, allowed, ratio)
	table.insert(ps.events, event)
	if #ps.events > 50 then
		table.remove(ps.events, 1)
	end
	ps.score += pointsFor(kind, ratio)

	warn(string.format(
		"[MovementAC] %s (%d) %s measured=%.1f allowed=%.1f state=%s ping=%.2f score=%d",
		ps.player.Name, ps.player.UserId, kind, measured, allowed, event.state, event.ping, ps.score
	))
	mitigate(ps)
end

-- ===== Amostragem =====
local function sample(ps: PlayerState)
	local t = now()
	local char, hum, hrp = ps.character, ps.humanoid, ps.hrp
	if not (char and char.Parent and hum and hum.Parent and hrp and hrp.Parent) then
		ps.lastTime = t
		return
	end
	if hum.Health <= 0 then
		ps.lastPos, ps.lastSafe, ps.lastTime = hrp.Position, hrp.Position, t
		return
	end

	local pos = hrp.Position
	if not finiteVector(pos) then
		record(ps, "Integrity", math.huge, 0, math.huge)
		ps.player:LoadCharacter() -- correção neutra
		return
	end

	local dt = t - ps.lastTime
	if dt <= 0 or dt > 1 then -- pausa do servidor: rebase sem julgar
		ps.lastPos, ps.lastTime = pos, t
		return
	end
	local delta = pos - ps.lastPos
	local horiz = Vector3.new(delta.X, 0, delta.Z).Magnitude
	ps.lastPos, ps.lastTime = pos, t

	-- Teleporte / grant
	if horiz > math.max(CONFIG.teleportMin, CONFIG.teleportStudsPerSecond * dt)
		or math.abs(delta.Y) > math.max(CONFIG.teleportMin, CONFIG.fallStudsPerSecond * dt) then
		local reason = consumeGrant(ps, pos)
		if reason then
			ps.windowDist, ps.windowTime, ps.overWindows = 0, 0, 0
			ps.airUp, ps.airTime = 0, 0
			ps.lastSafe = pos
		else
			record(ps, "Teleport", delta.Magnitude, 0, math.huge)
			ps.lastSafe = pos -- rebase: não somar isso à velocidade
		end
		return
	end

	-- Estados que desligam a checagem de velocidade
	if hasState(ps, "Sentado") or hasState(ps, "Congelado") or hrp.Anchored then
		ps.windowDist, ps.windowTime = 0, 0
		ps.lastSafe = pos
		return
	end

	-- Carregado / arrastado: valida vínculo, não velocidade
	local carried = ps.states["Carregado"] or ps.states["Arrastado"]
	if typeof(carried) == "table" then
		local holder = carried.holder or carried.by
		local holderChar = holder and holder.Character
		local holderHrp = holderChar and holderChar:FindFirstChild("HumanoidRootPart")
		if holderHrp and (pos - holderHrp.Position).Magnitude <= 10 then
			ps.windowDist, ps.windowTime = 0, 0
			ps.lastSafe = pos
			return
		end
		record(ps, "Vinculo", (pos - ((holderHrp and holderHrp.Position) or pos)).Magnitude, 10, math.huge)
	end

	-- Preso: valida raio da cela
	local preso = ps.states["Preso"]
	if typeof(preso) == "table" and preso.centro and (pos - preso.centro).Magnitude > (preso.raio or 25) then
		record(ps, "FugaPrisao", (pos - preso.centro).Magnitude, preso.raio or 25, math.huge)
	end

	-- Fly / hover
	if hum.FloorMaterial == Enum.Material.Air then
		ps.airTime += dt
		ps.airUp += math.max(0, delta.Y)
	else
		ps.airTime, ps.airUp = 0, 0
	end
	if not ps.jumpAllowance and ps.airTime >= CONFIG.flyAirSeconds and ps.airUp >= CONFIG.flyUpStuds then
		record(ps, "Fly", ps.airUp, CONFIG.flyUpStuds, ps.airUp / CONFIG.flyUpStuds)
	end

	-- Noclip (limitado por Hz)
	if horiz > 0.5 and t - ps.lastNoclip >= 1 / CONFIG.noclipHz then
		ps.lastNoclip = t
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { char } -- + personagens em cache, se necessário
		params.RespectCanCollide = true
		local hit = Workspace:Raycast(pos - delta, delta, params)
		if hit and (pos - hit.Position):Dot(hit.Normal) < 0 then
			record(ps, "Noclip", hit.Distance, delta.Magnitude, math.huge)
		end
	end

	-- Velocidade por janela
	ps.windowDist += horiz
	ps.windowTime += dt
	if ps.windowTime < CONFIG.windowSeconds then
		return
	end
	local avg = ps.windowDist / ps.windowTime
	local allowed = allowedSpeed(ps)
	local ratio = avg / math.max(allowed, 0.001)
	ps.windowDist, ps.windowTime = 0, 0

	if ratio > 1 then
		ps.overWindows += 1
		if ps.overWindows >= CONFIG.windowsToFlag then
			record(ps, "Speed", avg, allowed, ratio)
			ps.overWindows = 0
		end
	else
		ps.overWindows = 0
		ps.lastSafe = pos
	end
end

-- ===== Ciclo de vida =====
function MovementAuthority.onCharacterAdded(player: Player, char: Model)
	local ps = states[player]
	if not ps then
		return
	end
	ps.character = char
	ps.humanoid = char:WaitForChild("Humanoid") :: Humanoid
	ps.hrp = char:WaitForChild("HumanoidRootPart") :: BasePart
	ps.lastPos = ps.hrp.Position
	ps.lastSafe = ps.lastPos
	ps.lastTime = now()
	ps.windowDist, ps.windowTime, ps.overWindows = 0, 0, 0
	ps.airUp, ps.airTime = 0, 0
	ps.grants = {}
	MovementAuthority.grant(player, "Spawn", CONFIG.spawnGrace)

	local hum = ps.humanoid
	hum.Seated:Connect(function(active)
		if active then
			MovementAuthority.setState(player, "Sentado")
		else
			MovementAuthority.clearState(player, "Sentado")
			MovementAuthority.grant(player, "Unseat", 2)
		end
	end)
end

local function onPlayerAdded(player: Player)
	states[player] = {
		player = player,
		lastPos = Vector3.zero,
		lastSafe = Vector3.zero,
		lastTime = now(),
		lastSample = 0,
		windowDist = 0,
		windowTime = 0,
		overWindows = 0,
		airUp = 0,
		airTime = 0,
		lastNoclip = 0,
		lastMitigation = 0,
		lastEvent = {},
		score = 0,
		grants = {},
		states = {},
		events = {},
	}
	player.CharacterAdded:Connect(function(char)
		MovementAuthority.onCharacterAdded(player, char)
	end)
	if player.Character then
		MovementAuthority.onCharacterAdded(player, player.Character)
	end
end

function MovementAuthority.start()
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)

	RunService.Heartbeat:Connect(function()
		local t = now()
		for _, ps in states do
			if t - ps.lastSample >= 1 / CONFIG.sampleHz then
				ps.lastSample = t
				local ok, err = pcall(sample, ps)
				if not ok then
					warn("[MovementAC] amostra falhou:", err)
				end
			end
			if ps.score > 0 and t - (ps.lastEvent.__decay or 0) >= 10 then
				ps.lastEvent.__decay = t
				ps.score = math.max(0, ps.score - CONFIG.decayPer10s)
			end
		end
	end)
end

return MovementAuthority
```

### Integrações (trechos de referência)

```luau
-- ViagemRapidaServer (antes do PivotTo)
MovementAuthority.grant(player, "ViagemRapida", 2, destinoPart.Position)
character:PivotTo(destinoPart.CFrame * CFrame.new(0, 4, 0))

-- PrisaoServer (antes de mover)
MovementAuthority.setState(preso, "Preso", { cela = celaIndex, centro = cf.Position, raio = 25 })
MovementAuthority.grant(preso, "Prisao", 3, cf.Position)
hrp.CFrame = cf * CFrame.new(0, 3, 0)
-- ao liberar:
MovementAuthority.clearState(preso, "Preso")

-- SegurarService
MovementAuthority.setState(targetChar, "Carregado", { holder = player })
-- release:
MovementAuthority.clearState(targetChar, "Carregado")

-- ACS_Server (arrasto)
MovementAuthority.setState(player2, "Arrastado", { by = player })
-- fim do loop:
MovementAuthority.clearState(player2, "Arrastado")

-- AdminService
MovementAuthority.grant(target, "AdminTeleport", 2, destino)
MovementAuthority.setSpeedAllowance(target, spd)
MovementAuthority.setJumpAllowance(target, jmp)
```

- Todas as chamadas devem ser `pcall` ou `if MovementAuthority then ...` para que o jogo continue funcionando se o anti-cheat falhar (regra de "silent mitigation", não de dependência dura).
- O estado `Carregado`/`Arrastado` deve ser limpo também em `CharacterRemoving` e `PlayerRemoving`.

## Integração com os sistemas legítimos

| Sistema | O que o validador precisa saber | Como |
|---|---|---|
| Viagem rápida | teleporte para destino conhecido | grant com destino |
| Prisão | teleporte para cela + permanência | estado `Preso` com centro/raio + grant |
| Segurar | alvo soldado ao portador, sem colisão | estado `Carregado` (holder) |
| ACS Drag | vítima ancorada e movida pelo arrastador | estado `Arrastado` (by) |
| AdminService | teleporta, muda speed/jump, ancora | grants/allowances/inferência de `Anchored` |
| HD Admin | **desconhecido** (código externo) | tratar admins como log-only; catalogar comandos em teste controlado |
| Assentos | personagem preso ao assento | estado `Sentado` automático |
| ACS posturas | agachar/deitar/ferido/rendição | derivar de `Evt.Stance` + atributos (só para reduzir teto) |
| Spawn/respawn | reposicionamento | grant automático em `CharacterAdded` |
| Heist | nenhum teleporte identificado | hook pronto (`Heist`) se aparecer |
| Torres/Parkour | nenhum teleporte identificado | hook pronto se aparecer |

### Regras para não quebrar o legítimo

1. Um grant nunca é "imunidade cega": quando há destino, a posição final precisa estar perto dele.
2. Estado de imobilização (carregado, sentado, preso) substitui a checagem de velocidade, não a desliga por completo - o vínculo/raio continua sendo checado.
3. O validador nunca escreve `WalkSpeed` para cima, só para baixo; nunca ancora o HRP de um jogador vivo por mais de 0,2 s.
4. Mitigação só depois de 1 s de excesso sustentado e nunca em jogador com ping alto em modo log-only.
5. Se o validador falhar (`pcall`), o jogo segue normalmente; a falha vira log, não kick.

## O que está quebrado hoje e afeta esta área

| # | Gravidade | Achado | Evidência | Correção proposta |
|---|---|---|---|---|
| M-01 | **Alta** | Não há validação de movimento no servidor; `AuthorityMode = Automatic` | consulta ao Workspace + varredura de fontes | implementar este projeto (fases 1-3) |
| M-02 | **Alta** | `AntiCheatClient` nunca roda: `AntiCheatConfig`/`AntiCheatRemote` não existem | `AntiCheatClient` linhas 7-8; varredura no DataModel | aposentar o script e mover a checagem para o servidor; se mantiver o cliente, criar os módulos e tratar o relato como sinal advisory |
| M-03 | **Alta** | `CDA Revision AC` bane por sinal de cliente (`Eventos.Ok`) sem validação; `Player.Banned` não existe | `CDA Revision AC` linhas 1-15; `ACS_Framework` linhas 187-193 | remover o ban por sinal de cliente; substituir por evidência de servidor |
| M-04 | Média | `PrisaoServer` procura `workspace.CelaN`, mas as celas estão em `Workspace.PRISAO` → prisão não teleporta nem inicia contagem | `PrisaoServer` linhas 62-66, 98-102, 210-229 | corrigir o caminho (fora desta área; [[Prisão]]) e então integrar grant |
| M-05 | Média | Arrasto do ACS ancora o `Torso` da vítima e escreve `CFrame` a cada frame; se o loop quebrar, o `Torso` fica ancorado | `ACS_Server` linhas 860-864 | `pcall`/`defer` de desancoragem + estado `Arrastado` no validador |
| M-06 | Média | `SegurarService.release` restaura `WalkSpeed = 16` (não o 12 do ACS) e `JumpPower = 50` | `SegurarService` linhas 88-93 | restaurar valores salvos, não constantes |
| M-07 | Média | HD Admin carrega código externo; não é auditável | `Workspace.HD Admin.Core.MainModule` → `require(3239236979)` | manter log-only para admins; substituir/wrapar no futuro |
| M-08 | Baixa | `Stances.Algemado` existe mas nada escreve | grep `Algemado` | remover ou implementar algema real |
| M-09 | Baixa | `StarterPlayer.CharacterWalkSpeed = 16` no arquivo, 12 em runtime | consulta + `ACS_Server` linha 51 | alinhar o valor salvo |
| M-10 | Info | 127 `Seat`, nenhum `VehicleSeat` | consulta à árvore | não há estado "veículo" hoje; preparar para assentos |

## Riscos e falsos positivos conhecidos

| Risco | Quando | Mitigação |
|---|---|---|
| Lag spike / jitter | ping alto, mobile | janela de 0,5 s, 2 janelas, tolerância por ping, log-only > 400 ms |
| Plataforma móvel / elevador | torres, parkour | `Humanoid.FloorMaterial` + grant ao sair; checar raycast antes de fly |
| Escada / nado | vertical legítimo | estados `Climbing`/`Swimming` zeram a contagem de fly |
| Empurrão / colisão / fling | velocidade acima do cap por 1-2 frames | janela de impulso (1 s) se a velocidade decair |
| Assento | 127 assentos | `Sentado` desliga a checagem; rebase ao sair |
| Admin/HD Admin | teleporte e speed legítimos | grants + log-only para admins |
| Viagem rápida | teleporte grande | grant com destino |
| Prisão | teleporte + cela | estado `Preso` + grant |
| Carregado/arrastado | posição segue outro jogador | estado de vínculo em vez de velocidade |
| Porta abrindo | `CanCollide = false` após o tween | raycast `RespectCanCollide` vê porta aberta como não sólida |
| Respawn | reposicionamento | grant de spawn |

## Plano de implantação

1. **Fase 0 - correções de base (fora do anti-cheat):** corrigir o caminho das celas ([[Prisão]]), remover o ban por `Eventos.Ok` ([[Administração]]), alinhar `CharacterWalkSpeed`.
2. **Fase 1 - log-only (2 semanas):** módulo instalado, sem mitigação; calibrar com dados reais e com o `rbx-network-simulator` (100/300/600 ms, perda). Nenhuma punição.
3. **Fase 2 - rubber-band:** ligar só a mitigação de 6 pontos; medir reclamações e reincidência.
4. **Fase 3 - restrição + revisão manual:** ligar 10 pontos e a fila de evidência; kick/ban continuam manuais.
5. **Fase 4 - spike de Server Authority:** avaliar `AuthorityMode = Server` num branch separado, com o ACS adaptado (movimento/postura) e o mesmo plano de testes. Se viável, a validação por amostragem vira só defesa em profundidade.

### Calibração (métricas)

- Eventos por 1000 jogadores-hora, por tipo.
- Taxa de mitigação e de reincidência após mitigação.
- Falsos positivos revisados / total de eventos.
- Diferença entre plataformas (PC, mobile, console) e faixa de ping.
- Impacto de frame time do validador (alvo < 0,2 ms por frame com 60 jogadores).

## Dependências

- **Módulos utilizados (propostos):** `MovementAuthority` (novo, servidor), `TextSafety` (só para logs de texto, se houver), `GameRules.Config` (leitura dos tetos), `Logs e Auditoria` (destino dos eventos).
- **Funções chamadas:** `Players:GetPlayers`, `Player:GetNetworkPing`, `Workspace:Raycast`, `RunService.Heartbeat`, `BasePart.AssemblyLinearVelocity`, `Humanoid:GetState`, `Humanoid.FloorMaterial`, `Player:LoadCharacter`.
- **Eventos recebidos:** `Players.PlayerAdded/PlayerRemoving`, `Player.CharacterAdded/CharacterRemoving`, `Humanoid.Seated`, `Humanoid.Died`, grants dos sistemas legítimos.
- **Eventos enviados:** nenhum ao cliente. Logs para console/DataStore/canal de auditoria.
- **Dados consumidos:** posição do HRP, estado do Humanoid, atributos do `ACS_Client`, estados dos sistemas (prisão, segurar, admin), ping.
- **Dados produzidos:** eventos de evidência, pontuação de sessão, mitigações, rebases.

## Integrações

- **Sistemas relacionados:** [[Segurar]], [[Prisão]], [[Viagem Rápida]], [[Administração]], [[Combate]], [[ACS Framework]], [[Autoridade do Servidor]], [[Validações]].
- **Como se comunicam:** API `MovementAuthority` (grants/estados) chamada pelos scripts de servidor; evidência vai para auditoria.
- **O que acontece se a dependência falhar:** o jogo continua (validador é opcional, `pcall`); sem os grants, teleportes legítimos viram falso positivo de teleporte - por isso a Fase 1 é log-only.

## Implementação

- **Funções importantes (propostas):** `MovementAuthority.start`, `grant`, `setState`, `clearState`, `setSpeedAllowance`, `setJumpAllowance`, `onCharacterAdded`; internas `sample`, `baseCap`, `allowedSpeed`, `record`, `mitigate`, `consumeGrant`.
- **Variáveis relevantes:** `CONFIG`, `states`, `score`, `grants`, `lastSafe`, `windowDist/windowTime`, `airUp/airTime`.
- **Estruturas de dados:** dicionário `Player -> PlayerState`; fila de grants; ring buffer de eventos.
- **Algoritmos:** média móvel por janela fixa; teste de plano do raycast para noclip; soma vertical desde o último contato com o chão; pontuação com decaimento.
- **Regras de negócio:** nenhum ban automático; mitigação só após excesso sustentado; grant com destino precisa conferir a posição final; admin e alto ping são log-only.
- **Limitações conhecidas:**
  1. **Não detecta speed hack abaixo de 24 studs/s** (o máximo legítimo de corrida) sem um sinal de corrida vindo do servidor. É uma limitação fundamental da validação por amostragem - o Server Authority resolve.
  2. O cliente pode adulterar `Evt.Stance` e atributos para **baixar** o próprio teto - sem vantagem; nunca para subir.
  3. `GetNetworkPing` é estimativa; a fórmula precisa de calibração real.
  4. O personagem é do cliente: a mitigação (CFrame/velocidade) é correção, não prevenção - o cliente pode insistir. Server Authority é a única prevenção estrutural.
  5. Noclip por paredes finas (< 1 stud) pode passar do raycast do centro do HRP; usar espessura/overlap como segunda opinião.
  6. ESP de parede não é detectável no servidor.

## Estado

**Projeto (não implementado).** O jogo está sem validação de movimento no servidor; o anti-cheat de movimento existente está morto ou é inseguro. A tabela de velocidades e os tetos são derivados do código atual (ACS 2.0.1 - R6) e valem até o ACS mudar. A implementação depende das fases 0-3 e da decisão sobre Server Authority.

## Rastreabilidade

- `Workspace.AuthorityMode` → consulta pura no Studio: `Enum.AuthorityMode.Automatic` (não `Server`).
- `StarterPlayer.CharacterWalkSpeed` → 16 em Edit; `ServerScriptService.ACS_Server` linha 51 → `= gameRules.NormalWalkSpeed` (12).
- `ReplicatedStorage.ACS_Engine.GameRules.Config` linhas 28-35 → `RunWalkSpeed 24`, `NormalWalkSpeed 12`, `SlowPaceWalkSpeed 6`, `CrouchWalkSpeed 6`, `ProneWalksSpeed 3`, `InjuredWalksSpeed 8`, `InjuredCrouchWalkSpeed 4`.
- `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework` linha 475 → `WalkSpeed = gameRules.RunWalkSpeed`; linhas 2103-2148 → tetos por postura; linhas 187-193 → detector de fly que dispara `Eventos.Ok`; linhas 2395-2402 → `Humanoid.Running`; linha 2611 → `Collapsed`.
- `ServerScriptService.CDA Revision AC` linhas 1-15 → `Eventos.Ok.OnServerEvent` → `plr.Banned.Value = true` + kick.
- `StarterPlayer.StarterPlayerScripts.AntiCheatClient` linhas 7-8 → `WaitForChild("AntiCheatConfig")`/`("AntiCheatRemote")`; linha 109 → comparação com `MaxWalkSpeed`.
- `ServerScriptService.services.SegurarService` linhas 105-128 → weld + `WalkSpeed=0` + `PlatformStand=true`; linhas 88-93 → restaura 16/50.
- `ServerScriptService.ACS_Server` linhas 831-865 → `Evt.Drag` ancora `Torso` e escreve `CFrame` em loop.
- `ServerScriptService.PrisaoServer` linhas 62-66/98-102 → `workspace:FindFirstChild("Cela"..i)`; linhas 210-229 → `hrp.CFrame`.
- `ServerScriptService.ViagemRapidaServer` linhas 58-62 → `character:PivotTo`.
- `ServerScriptService.AdminService` linhas 143-164 → `to/goto/bring`; 169-191 → `speed/jump`; 196-214 → `freeze/thaw`.
- `Workspace.HD Admin.Core.MainModule` → `return require(3239236979)` (externo).
- `Workspace.PRISAO.Cela1..8` → consulta à árvore; `workspace.CelaN` inexistente.
- `ReplicatedStorage` sem `AntiCheatConfig`/`AntiCheatRemote` → consulta à árvore.

## Perguntas em aberto

1. O jogo quer manter o modelo de personagem R6 do ACS ou migrar para o Character Controller Library / Server Authority? (muda a arquitetura do movimento)
2. Os comandos do HD Admin que movem jogadores (`:to`, `:bring`, `:speed`, `:fly`?) são usados? Quais? Sem catálogo, admins ficam em log-only.
3. O `Segurar` deve continuar sem checagem de permissão/distância? (segurança de remotes - [[Validação de Remotes]])
4. O que é "algemado" no jogo hoje: o `Stances.Algemado` morto, o `Segurar`, ou vai existir uma algema nova? (define o estado e o teto)
5. A prisão deve ser corrigida (caminho das celas) e passará a teleportar? Com qual tempo de graça?
6. Existe teleporte de heist/torre planejado que eu não encontrei no código atual?
7. Qual é o ping típico do público (mobile brasileiro) para calibrar a tolerância? Medir em produção na Fase 1.

## Links

[[Manual da Equipe]] · [[Validações]] · [[Autoridade do Servidor]] · [[Combate]] · [[Segurar]] · [[Prisão]] · [[Viagem Rápida]] · [[Administração]] · [[ACS Framework]]
