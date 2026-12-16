---
tags: [revisao, rodada-2, performance]
status: concluido
---

# Performance - Otávio Fontes (Rodada 2 · Correção)

## Resumo

Nesta rodada eu corrijo diretamente o que é meu: `RopeDamper` (removida uma das duas implementações), as 13 bandeiras (lógica de escrita reduzida e `wait` → `task.wait`) e o `CastShadow` das partes invisíveis do Workspace (640 partes). O `portaconfig` foi analisado e **não editado**: o movimento por frame é o próprio mecanismo de colisão autoritativa da porta e qualquer troca por tween não reduz o custo de replicação; além disso encontrei um bug de tipo (`Porta` da Joalheria é um `Model`, e `porta.Touched` aborta o script). Para os scripts que estão com o Rui (`ACS_Framework`, `StatusUI.*`, `Stances`, `GPS`, `FomeSede`) eu escrevi patches exatos contra a versão atual do código, e P-12/P-14/P-15/P-16/P-17/P-18 foram documentados sem editar os donos. Os documentos 07 foram corrigidos.

## Correções aplicadas diretamente

| Finding | Mudança | Medição antes | Medição depois | Status |
|---|---|---|---|---|
| P-04 `RopeDamper` | Removida a 2ª implementação (linhas 130–259). Mantida a 1ª (linhas 1–129), que é a versão em português, `dt`-aware e a recomendada pela análise anterior | 259 linhas · 2 `Heartbeat:Connect` · 2 `DescendantAdded` · 2 varreduras de 39.115 descendentes a cada 5 s (≈15.646 visitas/s) · 39 parts com escrita dupla por frame | 4.706 bytes · 1 `Heartbeat:Connect` · 1 `DescendantAdded` · 1 varredura a cada 5 s (≈7.823 visitas/s) | **Aplicado e verificado** (hash 504125331 nos dois lados) |
| P-13 bandeiras | `wait`→`task.wait`; `reset()` (16 escritas por passo) substituído por "esconder só a anterior" | 13 scripts · 17 escritas/passo · ≈4.420 escritas/s replicadas | 13 scripts · 2 escritas/passo · ≈544 escritas/s (simulação de 160 passos: 2.720 → 335) | **Aplicado e verificado** (13/13 com hash novo; sequência visível idêntica em 160 passos) |
| P-11 `CastShadow` | `CastShadow = false` em toda `BasePart` com `Transparency >= 1` do Workspace, exceto descendentes de `AnimatedFlag` (a visibilidade delas alterna em runtime) | 835 invisíveis projetando sombra (195 bandeiras + 640 outras) · 23.332 partes com sombra | 195 invisíveis (todas bandeiras) · 22.692 partes com sombra · 640 alteradas | **Aplicado e verificado** |
| P-08 `portaconfig` | Nenhuma edição. O `PivotTo` por frame no servidor é o que move a colisão da porta para todos; trocar por tween não elimina a replicação por frame. Documentado com o bug de tipo encontrado | 9 Models com filho `Porta`; 1 deles (`Workspace.LADO DE FORA.Joalheria`) tem `Porta` do tipo `Model` e 683 descendentes; só 8 têm `Porta` como `BasePart` com `CanTouch` | sem alteração | **Documentado** (sem ganho seguro; precisa de decisão de design) |

### P-04 · Detalhe da remoção

- **Versão mantida:** a primeira (linhas 1–129, `PASSIVE_DAMPING = 0.78`, `MAX_ANGULAR_SPEED = 0.50`, `MIN_SPEED_THRESHOLD = 0.01`, `dampFactor = PASSIVE_DAMPING ^ (dt / DT_REFERENCE)`). Motivo: é a versão documentada em português, frame-rate independent, com limiar de velocidade e o hard cap mais restritivo; a própria [[Gargalos]] G-04 e a Fase 0.1 das [[Recomendações]] recomendam mantê-la.
- **Comportamento que deixa de existir (2ª versão):** quando a velocidade angular passava de 1.5 rad/s, ela aplicava `speed * 0.85` (piso 0.075). Como a 1ª versão roda na mesma etapa e já limita a ≤0.50 rad/s, a condição `> 1.5` da 2ª só teria efeito se ela executasse antes da 1ª dentro do frame; as conexões são criadas na ordem do script (1ª antes), então na prática a 2ª era um no-op. **Inferido** pela ordem de conexão — não há playtest para confirmar.
- **Risco residual:** se o autor preferia o cap de 1.5 rad/s (placa mais solta), o resultado agora é mais firme (cap 0.50). Ajustar `MAX_ANGULAR_SPEED` na versão mantida é a única alavanca necessária.
- Verificação: fonte relida do Studio após a edição → `Heartbeat:Connect=1`, `DescendantAdded:Connect=1`, `while true=1`, 4.706 bytes.

### P-13 · Detalhe das bandeiras

- Fonte nova (1.049 bytes, hash 295482645): esconde todas as mesh parts uma única vez e, a cada passo, reescreve apenas a anterior e a próxima.
- Taxa visual preservada: `task.wait(0.05)` por passo, mesma ordem 2→16→1.
- Equivalência verificada por simulação pura (fora do Studio, 160 passos = 10 ciclos): a sequência de mesh part visível é idêntica; as escritas caem de 2.720 para 335 (13 bandeiras: ≈4.420/s → ≈544/s).
- As 13 cópias foram atualizadas em lote após confirmar que todas tinham o mesmo hash antigo (3371771517).

### P-11 · Detalhe do CastShadow

- Regra aplicada: `BasePart` no Workspace, `Transparency >= 1`, `CastShadow = true`, **exceto** descendentes de `AnimatedFlag`.
- Exclusão das bandeiras: as 16 mesh parts de cada bandeira alternam visibilidade; desligar em todas removeria também a sombra da visível, e desligar só as invisíveis não é possível estaticamente.
- Distribuição das 640: `Cerca` 229, `Part` 211, `Seat` 112, `SpawnLocation` 31, `ThreeDTextBoundingBox` 21, `ThreeDTextHandle` 21, `PortaReuniao` 5, `Handle` 2, `HumanoidRootPart` 2, `Slide` 2, `AimPart` 2, `Basepart` 1, `view` 1.
- Risco residual: nenhum outro script do jogo alterna `Transparency` 0↔1 em partes estáticas do Workspace (varredura de todas as atribuições `.Transparency =` fora de pacotes); o único que esconde partes (`segmento-muro.Part.Script`) só seta `1`, nunca reexibe.

## P-08 · `portaconfig` documentado (sem edição)

- **Custo atual:** por abertura, duas conexões `Heartbeat` sequenciais; cada frame faz `objeto:PivotTo(pivotInicial * CFrame.Angles(0, angulo, 0))` no servidor, replicando o CFrame de todas as partes do modelo por ~1 s (abrir) + 2 s parado + ~1 s (fechar). `Touched` na porta dispara para qualquer parte em contato.
- **Bug encontrado (não corrigido, mudaria o comportamento):** o laço registra `porta.Touched` para todo `Model` que tenha um filho chamado `Porta`; em `Workspace.LADO DE FORA.Joalheria` esse filho é um `Model` (683 descendentes), então `porta.Touched:Connect` lança erro e **aborta o registro das portas seguintes** (ordem de varredura indefinida). Correção mínima sugerida ao dono: `if not porta:IsA("BasePart") then continue end` (ou transformar o laço em função que valida tipo e segue).
- **Por que não virei tween:** um `TweenService` em `CFrameValue` + `Changed → PivotTo` continuaria produzindo os mesmos ~60 `PivotTo`/s (mesma replicação). Só haveria ganho real movendo a animação para o cliente ou usando dobradiça física, o que muda colisão/autoridade.

## Patches para o Rui aplicar (P-01, P-02, P-03, P-05, P-06, P-07)

> Base: código no Studio no momento da escrita desta rodada (hashes em "Re-medição"). Se o Rui já mudou as linhas, usar o trecho (não o número) como âncora. Vários itens da Rodada 1 já foram corrigidos por ele (FOV com `SetFOV`, `SightMarks` cacheado, `Ignore_Model` aparado, `Human` virou função, `Sis` removido, `ReadVoxels` a 5 Hz, `Camera.CFrame`); os patches abaixo cobrem o que **resta**.

### P-01 · ACS_Framework (hash 118167819)

**(a) `SetPrimaryPartCFrame` → `PivotTo` (linhas 2706–2711)**
```lua
-- ANTES
		if not AnimData.GunModelFixed then
			WeaponInHand:SetPrimaryPartCFrame(
				ViewModel.PrimaryPart.CFrame
					* guncf
			)
		end
-- DEPOIS
		if not AnimData.GunModelFixed then
			WeaponInHand:PivotTo(
				ViewModel.PrimaryPart.CFrame
					* guncf
			)
		end
```
*Equivalência:* `PivotTo` usa o pivot do Model; como `WeaponInHand.PrimaryPart = Handle` é definido no setup e não há `WorldPivot` explícito, pivot = PrimaryPart (padrão). Confirmar com `WeaponInHand:GetPivot()` se o modelo tiver pivot próprio.

**(b) Laser: cachear `LaserPoint` no setup (linha 75 e 1120–1130) e usar no render (2827–2843)**
```lua
-- linha 75
local SightMarks = {}
local LaserPoint = nil   -- NOVO
-- setup, dentro do laço de GetDescendants (1120–1130)
		if Key:IsA("BasePart") and Key.Name == "LaserPoint" then
			LaserAtt = true
			LaserPoint = Key   -- NOVO
		end
-- no unset(), junto de LaserAtt = false:
LaserPoint = nil
-- render (ANTES)
			for index, Key in pairs(WeaponInHand:GetDescendants()) do
				if Key:IsA("BasePart") and Key.Name == "LaserPoint" then
					local L_361_ = Ray.new(Key.CFrame.Position, Key.CFrame.LookVector * 1000)
					local Hit, Pos, Normal = workspace:FindPartOnRayWithIgnoreList(L_361_, Ignore_Model, false, true)
					if Hit then
						Pointer.CFrame =  CFrame.new(Pos, Pos + Normal)
					else
						Pointer.CFrame =  CFrame.new(cam.CFrame.Position + Key.CFrame.LookVector * 2000, Key.CFrame.LookVector)
					end
					if HalfStep and gameRules.ReplicatedLaser then
						Evt.SVLaser:FireServer(Pos,1,Pointer.Color,IRmode,WeaponTool)
					end
					break
				end
			end
-- render (DEPOIS)
			if LaserPoint then
				local L_361_ = Ray.new(LaserPoint.CFrame.Position, LaserPoint.CFrame.LookVector * 1000)
				local Hit, Pos, Normal = workspace:FindPartOnRayWithIgnoreList(L_361_, Ignore_Model, false, true)
				if Hit then
					Pointer.CFrame =  CFrame.new(Pos, Pos + Normal)
				else
					Pointer.CFrame =  CFrame.new(cam.CFrame.Position + LaserPoint.CFrame.LookVector * 2000, LaserPoint.CFrame.LookVector)
				end
				if HalfStep and gameRules.ReplicatedLaser then
					Evt.SVLaser:FireServer(Pos,1,Pointer.Color,IRmode,WeaponTool)
				end
			end
```

**(c) Tween do bipé por frame (2683, 2693, 2699)**
```lua
-- ANTES (3 ocorrências no bloco do bipé)
TS:Create(SE_GUI.GunHUD.Att.Bipod, TweenInfo.new(.1,Enum.EasingStyle.Linear), {ImageColor3 = Color3.fromRGB(255,255,255), ImageTransparency = .123}):Play()
...
TS:Create(SE_GUI.GunHUD.Att.Bipod, TweenInfo.new(.1,Enum.EasingStyle.Linear), {ImageColor3 = Color3.fromRGB(255,255,0), ImageTransparency = .5}):Play()
...
TS:Create(SE_GUI.GunHUD.Att.Bipod, TweenInfo.new(.1,Enum.EasingStyle.Linear), {ImageColor3 = Color3.fromRGB(255,0,0), ImageTransparency = .5}):Play()
-- DEPOIS: helper acima de Run.RenderStepped
local bipodTween, bipodEstado
local function setBipodHud(cor, trans)
	local chave = cor:ToHex() .. "_" .. trans
	if bipodEstado == chave then return end
	bipodEstado = chave
	if bipodTween then bipodTween:Cancel() end
	bipodTween = TS:Create(SE_GUI.GunHUD.Att.Bipod, TweenInfo.new(.1,Enum.EasingStyle.Linear), {ImageColor3 = cor, ImageTransparency = trans})
	bipodTween:Play()
end
-- e trocar as 3 chamadas:
setBipodHud(Color3.fromRGB(255,255,255), .123)
setBipodHud(Color3.fromRGB(255,255,0), .5)
setBipodHud(Color3.fromRGB(255,0,0), .5)
```
*Nota:* hoje o tween é recriado a cada frame; com o guard ele completa em 0,1 s. Equivalência visual é **inferida**.

**(d) Ray do bipé por frame (2677–2678)**
```lua
-- ANTES
			local BipodRay = Ray.new(UnderBarrelAtt.Main.Position, Vector3.new(0,-1.75,0))
			local BipodHit, BipodPos, BipodNorm = workspace:FindPartOnRayWithIgnoreList(BipodRay, Ignore_Model, false, true)
-- DEPOIS (params criado uma vez, fora do laço)
local bipodParams = RaycastParams.new()
bipodParams.FilterType = Enum.RaycastFilterType.Exclude
bipodParams.FilterDescendantsInstances = Ignore_Model
--
			local bipodResult = workspace:Raycast(UnderBarrelAtt.Main.Position, Vector3.new(0,-1.75,0), bipodParams)
			local BipodHit, BipodPos = bipodResult and bipodResult.Instance, bipodResult and bipodResult.Position
```
*Nota:* `Ignore_Model` é a mesma tabela, então o filtro acompanha inserções/limpeza. Validar que a direção curta `(0,-1.75,0)` se comporta igual no `Raycast`.

### P-02 · StatusUI.Main (hash 2602606615)

**(a) 5 pares `Ray.new` + `FindPartOnRayWithIgnoreList` (linhas 323–324, 341–342, 372–373, 446–447, 498–499)**
```lua
-- uma vez, junto de IgnoreList (≈linha 44)
IgnoreList = {Camera,Char}
local RayParams = RaycastParams.new()
RayParams.FilterType = Enum.RaycastFilterType.Exclude
RayParams.FilterDescendantsInstances = IgnoreList
RayParams.IgnoreWater = true

-- padrão ANTES (ex.: 372–373)
			local Raio2 = Ray.new(Camera.CFrame.Position, Camera.CFrame.LookVector * 5)
			local Hit2, Pos2 = workspace:FindPartOnRayWithIgnoreList(Raio2, IgnoreList, false, true)
-- padrão DEPOIS
			local resultado = workspace:Raycast(Camera.CFrame.Position, Camera.CFrame.LookVector * 5, RayParams)
			local Hit2, Pos2 = resultado and resultado.Instance, resultado and resultado.Position
```
*Cuidado:* `IgnoreList` guarda `Char` da entrada no jogo; em respawn o personagem antigo fica no filtro e o novo não entra → atualizar no `CharacterAdded` (`IgnoreList[2] = novoChar`).

**(b) Busca de portas a 10 Hz (365–367)**
```lua
-- ANTES
game:GetService("RunService").RenderStepped:Connect(function()

	local Porta = getNearest()
-- DEPOIS
local PortaAtual = nil
local proximaBusca = 0
game:GetService("RunService").RenderStepped:Connect(function()
	local agora = time()
	if agora >= proximaBusca then
		proximaBusca = agora + 0.1
		PortaAtual = getNearest()
	end
	local Porta = PortaAtual
```
*Motivo:* `getNearest()` agora varre `ACS_WorkSpace.Doors` inteiro a cada frame (`GetChildren` + `FindFirstChild` por porta). A 10 Hz o custo cai 6×; o resto do bloco (mouse/`Yeet`) continua por frame.

### P-03 · Stances (hash 1683744048)

```lua
-- ANTES (214–217)
				elseif air <= 0 then
					air = 0
					player.Character.Humanoid.Health = 0
				end
-- DEPOIS
				elseif air <= 0 then
					air = 0
					Evt.Drown:FireServer()
				end
```
Criar `Drown` em `ACS_Engine.Events` e no servidor:
```lua
local function aplicarAfogamento(Player)
	local char = Player.Character
	if not char or not char:FindFirstChildOfClass("Humanoid") then return end
	local hum = char.Humanoid
	if hum.Health <= 0 then return end
	if not require(game.ReplicatedStorage.ACS_Engine.GameRules.Config).CanDrown then return end
	hum.Health = 0
end
Evt.Drown.OnServerEvent:Connect(aplicarAfogamento)
```
*Motivo:* `Humanoid.Health = 0` no cliente não replica; hoje o afogamento provavelmente não mata de verdade. Ideal validar a região submersa no servidor (pode ser a 1 Hz por jogador) em vez de confiar no cliente. Também remover a variável morta `Nadando` (190–197), que nunca é lida.

### P-05 · ACS_Server + ACS_EventHandler

**(a) Broadcast por proximidade no ACS_Server (linhas 399, 403, 422, 817, 821, 869, 873)**

Inserir perto do topo (após `local Evt = ...`, linha 15):
```lua
local MAX_DIST_EVENTO = 300
local function broadcastProximo(remote, origem, raio, ...)
	local args = table.pack(...)
	for _, p in ipairs(plr:GetPlayers()) do
		local char = p.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and (root.Position - origem).Magnitude <= raio then
			remote:FireClient(p, table.unpack(args, 1, args.n))
		end
	end
end
local function origemDe(Player)
	local char = Player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	return root and root.Position or nil
end
```
```lua
-- ANTES → DEPOIS
Evt.HitEffect:FireAllClients(Player, Position, HitPart, Normal, Material, Settings)
→ broadcastProximo(Evt.HitEffect, Position, MAX_DIST_EVENTO, Player, Position, HitPart, Normal, Material, Settings)

Evt.GunStance:FireAllClients(Player,stance,Data)
→ local o = origemDe(Player); if o then broadcastProximo(Evt.GunStance, o, MAX_DIST_EVENTO, Player, stance, Data) end

Evt.ServerBullet:FireAllClients(Player,Origin,Direction,WeaponData,ModTable)
→ broadcastProximo(Evt.ServerBullet, Origin, MAX_DIST_EVENTO, Player, Origin, Direction, WeaponData, ModTable)

Evt.HeadRot:FireAllClients(Player, CF)
→ local o = origemDe(Player); if o then broadcastProximo(Evt.HeadRot, o, MAX_DIST_EVENTO, Player, CF) end

Evt.Atirar:FireAllClients(Player, Arma, Suppressor, FlashHider)
→ local o = origemDe(Player); if o then broadcastProximo(Evt.Atirar, o, MAX_DIST_EVENTO, Player, Arma, Suppressor, FlashHider) end

Evt.SVLaser:FireAllClients(Player,Position,Modo,Cor,IRmode,Arma)
→ if Position then broadcastProximo(Evt.SVLaser, Position, MAX_DIST_EVENTO, Player, Position, Modo, Cor, IRmode, Arma) end

Evt.SVFlash:FireAllClients(Player,Arma,Mode)
→ local o = origemDe(Player); if o then broadcastProximo(Evt.SVFlash, o, MAX_DIST_EVENTO, Player, Arma, Mode) end
```
*Cuidado:* sem personagem o evento deixa de ir para todos; se algum cliente precisar do som/laser de um jogador morto (ex.: corpo no chão), usar `MAX_DIST_EVENTO` baseado na posição do corpo ou fallback. O `HitEffect` usa a posição do impacto como origem, o que é melhor que o personagem.

**(b) ServerBullet no cliente sem laço por bala (ACS_EventHandler 345–428)**

Patch mínimo que preserva o visual (a bala continua física e com Trail; só deixa de fazer polling):
```lua
-- ANTES (426)
		CastRay(Bullet)
-- DEPOIS
		local conexao
		conexao = Bullet.Touched:Connect(function(hit)
			if hit:IsDescendantOf(plr.Character) then return end
			if conexao then conexao:Disconnect() end
			Bullet:Destroy()
		end)
```
*Ganho:* some um `Heartbeat:Wait()` + um `workspace:Raycast` por bala por frame em cada cliente. *Diferença:* a bala passa a ser destruída no primeiro toque (o `CastRay` ignorava acessórios/invisíveis); é só visual. Se quiser zero diferença, a alternativa maior é desenhar um traçante estático (`Beam`/Part ancorada de `Origin` até o hit de um único raio) e destruí-lo em 0,15 s.

### P-06 · Restante: recursão

Aparo do crescimento já feito pelo Rui (`IgnoreCount` + trim). Falta a recursão. Em **cada um dos 4 blocos** de `CastRay` (ACS_Framework 1407–1441; ACS_EventHandler 323–328):
```lua
-- ANTES
				table.insert(Ignore_Model, Hit2)   -- (ou Hit2.Parent, ou o laço de hats)
				recast = true
				CastRay(Bullet, Origin)            -- ACS_EventHandler: CastRay(Bullet)
				break
-- DEPOIS
				table.insert(Ignore_Model, Hit2)
				Bpos2 = raycastResult.Position
				continue
```
*Motivo:* `raycastParams.FilterDescendantsInstances` aponta para a mesma tabela, então o próximo passo do `while` já ignora o acerto; não abre thread nova. No bloco dos acessórios, manter o laço de hats e trocar só `CastRay(...)`/`break` por `continue`.

### P-07 · Colisão de nome de `BindToRenderStep`

```lua
-- ACS_Framework 2093
-- ANTES
game:GetService("RunService"):BindToRenderStep("Camera Update", 200, L_150_.Update)
-- DEPOIS
game:GetService("RunService"):BindToRenderStep("ACS Camera Lean", Enum.RenderPriority.Camera.Value + 1, L_150_.Update)

-- Stances 199
-- ANTES
game:GetService("RunService"):BindToRenderStep("Camera Update", 200, L_150_.Update)
-- DEPOIS
game:GetService("RunService"):BindToRenderStep("Stance Camera Shake", Enum.RenderPriority.Camera.Value + 2, L_150_.Update)
```
*Nota:* a API é indexada por nome; manter os dois com "Camera Update" e prioridade 200 deixa só um ativo. Confirmar em playtest qual efeito está sumindo hoje (inferido).

## Documentados sem edição

| Finding | Local | Estado / observação |
|---|---|---|
| P-12 Sons duplicados | DataModel | Re-medido: 341 `Sound`, 46 ids, 235 cópias do id `rbxassetid://96300853670235` (217 no `TAF-REC`). Sem edição (fora da área desta rodada). |
| P-14 `Thread` | `ReplicatedStorage.ACS_Engine.Modules.Thread` | **Resolvido pelo Davi**: o módulo virou tombstone (`error(...)`) e não há mais `BindableEvent` por chamada. Sem edição minha. |
| P-15 `Segurar` | `ReplicatedStorage.Gd.Segurar.Segurar` 44–70 | `RenderStepped` perpétuo + `mouse.Target` por frame enquanto equipado. Sem edição. |
| P-16 Armário | `StarterGui.Armario-Armario.bg.UI.LocalScript` 270–275 | Continua girando o viewport após fechar a GUI (`Enabled=false` não limpa `currentDisplayModel`). Sem edição. |
| P-17 Sirene Base-CIE | `Workspace.Base-CIE.Build-CIE.Model.Part.Script` | `while true` no servidor alternando cor/luz e tocando som. Sem edição. |
| P-18 `CoreTextureSystem` | `ReplicatedStorage...golden AK-47.Handle.Chamber.Shell.CoreTextureSystem` | `Script` legado (`RunContext = Legacy`) de 465 linhas; execução no cliente é incerta. Sem edição. |

## Documentação 07 corrigida

- **[[Análise Geral]]:** `AnimatedFlag.Animate x16` → **x13**; linha do GPS marcada como **inerte hoje**; "927 partes invisíveis" separado em 927 (DataModel) / 867 (Workspace) com nota de que a maioria é funcional; descendentes 44.314 com a remedição 44.318; linhas/caracteres com a remedição (46.450 / 1.356.499); "76 são pacotes" → **70**; linha de luzes com **39 sombras**; linha de sons com **235 duplicadas**.
- **[[Gargalos]]:** G-03 marcado como **não ocorre hoje** (`ServerConfigs` inexistente, `GPSdistance`/`EnableGPS` indefinidos); G-08 com a nota de que **`SVLaser` não dispara hoje** (`HalfStep` fixo, `ReplicatedLaser` indefinido); G-05 com `CanDrown = true` confirmado; G-09 "16 threads" → **13 threads** + ≈4.420 escritas/s; G-11 com o escopo das invisíveis corrigido e aviso para **auditar em vez de apagar**, e a solução reescrita nesse sentido.
- **[[Recomendações]]:** meta "7 + 1 BindToRenderStep" → **7 `RenderStepped` + 2 `BindToRenderStep` + 2 `while wait()`**; Fase 3 item 3 reescrito (auditar, não apagar; CastShadow já ajustado em 640 partes).

## Re-medição e regressões

Verificado após as edições (tudo relido do Studio):

| Item | Antes | Depois | Regressão? |
|---|---|---|---|
| `RopeDamper` conexões/varreduras | 2/2 | 1/1 | não — 1ª implementação byte-idêntica |
| Bandeiras com hash novo | 0 | 13 de 13 | não — sequência visível idêntica (simulação) |
| Invisíveis com sombra | 835 | 195 (todas bandeiras) | não — 640 partes ajustadas, nenhuma removida |
| Partes com sombra | 23.332 | 22.692 | não |
| Scripts/instâncias alterados | — | 1 script (`RopeDamper`), 13 scripts (`Animate`), 640 `BasePart.CastShadow` | nenhuma outra escrita |

Hashes do estado do código no momento da escrita dos patches (podem mudar com o trabalho do Rui): `ACS_Framework` 86.000 bytes / 118167819 · `StatusUI.Main` 16.822 / 2602606615 · `Stances` 7.796 / 1683744048 · `ACS_EventHandler` 19.215 / 2660258007 · `ACS_Server` 40.015 / 132174179 · `GPS` 5.157 / 3354239815.

## Inventário

- **Scripts editados diretamente:** `ServerScriptService.RopeDamper` (2→1 implementação) e as 13 cópias de `Workspace.*.Flag.AnimatedFlag.Animate`.
- **Propriedades editadas:** `CastShadow` em 640 `BasePart` invisíveis do Workspace.
- **Scripts lidos nesta rodada:** `RopeDamper`, `portas` (amostra), `Animate`, `Config`, `Thread`, `Main` (trechos 47–100/348–470), `Stances` (190–240), `GPS` (1–55), `ACS_Framework` (blocos 2652–2860, 1362–1512, 1108–1140), `ACS_EventHandler` (297–430), `ACS_Server` (1–18, 390–430, 808–878), `segmento-muro.Part.Script`, `Base-CIE.Model.Part.Script` (Rodada 1).
- **Snapshots atualizados:** `game-source/ServerScriptService/RopeDamper.lua` (4.706 bytes, hash 504125331) e `game-source/Workspace/LADO DE FORA/PLANALTO/Flag/AnimatedFlag/Animate.lua` (1.049 bytes, hash 295482645). Os demais snapshots da Rodada 1 permanecem válidos.

## Links

[[Home]] · [[Equipe de Revisão]] · [[Análise Geral]] · [[Gargalos]] · [[Recomendações]] · [[10 - Performance - Otávio Fontes]]
