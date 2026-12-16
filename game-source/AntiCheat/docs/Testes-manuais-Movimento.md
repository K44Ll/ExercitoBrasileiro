# Testes manuais - ACMovement / ACGrants

Roteiro para verificar a autoridade de movimento em um servidor de teste no Studio.

> **Nada foi executado nesta rodada.** Não houve playtest nem edição no Studio. Este documento descreve como testar quando o coordenador autorizar a instalação.
>
> **Nota de organização:** `docs/Testes-manuais.md` já é usado pela camada de validação de remotes (Aline). Este arquivo é a versão da autoridade de movimento (Marcos) e mantém o nome original da entrega com o sufixo `-Movimento`.
>
> **Modo de teste:** Studio Edit/Play normal (não Server Authority), 1-2 jogadores locais. Use o skill `rbx-network-simulator` para lag e o modo "2 Players" do Studio para cliente + servidor.
>
> **Advertência:** o harness de teste abaixo é descartável. Ele cria um remote que pode alterar estado do servidor - **nunca enviar para produção**, restringir a um atributo de testador e apagar ao final.

## 1. Instalação no servidor de teste

1. Copiar `src/ACGrants.lua` e `src/ACMovement.lua` como `ModuleScript` para `ServerScriptService.AntiCheat` (junto de `ACEvidence`, se existir).
2. Criar um `Script` de bootstrap:

```luau
-- ServerScriptService/AntiCheatTestBootstrap (Script de teste)
local Players = game:GetService("Players")
local ACMovement = require(script.Parent.AntiCheat:WaitForChild("ACMovement"))

ACMovement.configure({
	mode = "enforce",       -- trocar para "shadow" nos testes 29
	autoRespawnOnNaN = true,
})

for _, player in Players:GetPlayers() do
	ACMovement.start(player, player.Character)
end
Players.PlayerAdded:Connect(function(player)
	ACMovement.start(player, player.Character)
end)
```

3. Opcional (testes de admin): `ACGrants.setTrusted(adminPlayer, true)` (pode ser feito pelo harness abaixo).

## 2. Como observar o resultado

No servidor (console/Output):

- `MOV_SPEED`, `MOV_FLY_SUSPECT`, `MOV_NOCLIP`, `MOV_TELEPORT`, `MOV_IMPULSE`, `MOV_INTEGRITY`, `MOV_BOND`, `MOV_PRISON_ESCAPE`.
- Cada linha traz `medido`, `limite`, `estado`, `ping` e `score`.

Via harness (servidor):

```lua
local ACMovement = require(game.ServerScriptService.AntiCheat:WaitForChild("ACMovement"))
print(ACMovement.getDebugSnapshot(player))
-- { active=true, state="Normal", score=0, watch=false, ping=0.08,
--   cap=24, allowed=28.2, mitigations=0, restricted=false,
--   violations={}, evidenceCount=1 }
for _, event in ACMovement.getEvidence(player) do
	print(event.ruleId, event.severity, event.data.level, event.data.measured, event.data.allowed)
end
```

## 3. Harness descartável (pseudocódigo)

```luau
-- TESTE APENAS - NÃO ENVIAR PARA PRODUÇÃO
-- ServerScriptService/ACTestHarness (Script)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ACMovement = require(script.Parent.AntiCheat:WaitForChild("ACMovement"))
local ACGrants = require(script.Parent.AntiCheat:WaitForChild("ACGrants"))

local remote = Instance.new("RemoteEvent")
remote.Name = "ACTest"
remote.Parent = ReplicatedStorage

remote.OnServerEvent:Connect(function(player, action: string, value: any)
	if not player:GetAttribute("TestAdmin") then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid then
		return
	end

	if action == "speed" then
		humanoid.WalkSpeed = tonumber(value) or 24
	elseif action == "teleport" then
		root.CFrame += Vector3.new(tonumber(value) or 100, 0, 0)
	elseif action == "fly" then
		for _ = 1, 20 do
			root.CFrame += Vector3.new(0, 5, 0)
			task.wait(0.1)
		end
	elseif action == "impulse" then
		root.AssemblyLinearVelocity = Vector3.new(800, 200, 0)
	elseif action == "nan" then
		root.CFrame = CFrame.new(Vector3.new(0 / 0, 0, 0))
	elseif action == "grant" then
		ACGrants.fastTravel(player, root.Position + Vector3.new(0, 4, 0))
	elseif action == "state" then
		ACGrants.setState(player, tostring(value))
	elseif action == "clear" then
		ACGrants.clearState(player, tostring(value))
	elseif action == "snapshot" then
		print(ACMovement.getDebugSnapshot(player))
	end
end)
```

Cliente de teste (LocalScript descartável): dispara `remote:FireServer("speed", 60)` etc. O atributo `TestAdmin` deve ser setado no servidor para o testador (nunca aceitar do cliente).

## 4. Cenários

Legenda: **EV** = evento esperado; **SC** = pontuação aproximada depois do cenário; **MIT** = mitigação esperada com `mode = "enforce"`.

| # | Cenário | Preparação | Entrada | Saída esperada |
|---|---|---|---|---|
| 1 | Andar normal | personagem padrão | andar por 10 s | nenhum EV; SC 0; `cap=24`, `allowed≈28` |
| 2 | Correr | `WalkSpeed = 24` | correr por 10 s | nenhum EV |
| 3 | Agachado | `ACGrants.setState(player, "Agachado")` | andar a 6 por 5 s | nenhum EV; `cap=6` |
| 4 | Agachado com speed | idem | `WalkSpeed = 12` por 5 s | EV `MOV_SPEED` (limite ~9,3); SC sobe |
| 5 | Deitado | `setState("Deitado")` | `WalkSpeed = 12` por 3 s | EV `MOV_SPEED`; `cap=3` |
| 6 | Ferido | atributo `ACS_Client.Injured = true` | `WalkSpeed = 12` por 3 s | EV `MOV_SPEED`; `cap=8` |
| 7 | Speed leve | harness `speed 30` | 5 s andando | 1º EV após ~1 s; SC ~3 → `watch=true`; sem MIT imediata |
| 8 | Speed forte | harness `speed 100` | 3 s | EV `MOV_SPEED` N3; SC ≥ 10; **rubber-band** (máx. 1/2 s) + restrição por 10 s |
| 9 | Fly | harness `fly` | subir 20 × 5 studs | EV `MOV_FLY_SUSPECT` N2; SC ≥ 6 |
| 10 | Hover | plataforma invisível/CFrame parado no ar por 3 s | parado | EV `MOV_FLY_SUSPECT` (Hover) se não houver chão em 12 studs |
| 11 | Noclip | parede de teste | atravessar com `root.CFrame` para o outro lado | EV `MOV_NOCLIP`; 2 hits → SC 6 → rubber-band |
| 12 | Teleporte legítimo | integrar `ViagemRapidaServer` | tocar no ponto e viajar | **nenhum** `MOV_TELEPORT`; grant consumido |
| 13 | Teleporte com grant errado | `ACGrants.grant(player, "Teste", 2, {destination = Vector3.new(0,0,0)})` | teleportar 500 studs para longe | EV `MOV_TELEPORT` (destino não confere) |
| 14 | Teleporte hack | harness `teleport 500` | 1 vez | EV `MOV_TELEPORT` N2; SC 4 |
| 15 | Teleporte repetido | harness `teleport 500` | 3 vezes em 60 s | SC 12; nível N3 |
| 16 | Admin `to/goto` | `setTrusted(admin, true)` + integrar AdminService | `:to alvo` | nenhum `MOV_TELEPORT`; grant com destino |
| 17 | Prisão (após corrigir celas) | prender um jogador | oficial confirma | estado `Preso`; nenhum `MOV_TELEPORT`; `cap=12` |
| 18 | Fuga de prisão | preso | sair 30 studs da cela | EV `MOV_PRISON_ESCAPE`; SC 8 |
| 19 | Libertação | preso | countdown chega a 0 | grant `PrisaoLiberado`; estado limpo |
| 20 | Carregado | tool Segurar em outro jogador | portador anda 50 studs | alvo: **nenhum** EV de speed/fly/noclip; `Bond` só se distância > 10 |
| 21 | Soltar carregado | idem | soltar | estado limpo; alvo volta ao normal |
| 22 | Arrastado | setar `Collapsed = true` no alvo (harness) | usar `Evt.Drag` | estado `Arrastado`; nenhum EV de speed no alvo |
| 23 | Assento | sentar em um `Seat` | sentar/levantar | nenhum EV; grant de 2 s ao levantar |
| 24 | Impulso | harness `impulse` | velocidade 800 | EV `MOV_IMPULSE` N1 (0 pontos); **nenhum** `MOV_SPEED`/`MOV_TELEPORT`; rebase 1 s |
| 25 | NaN | harness `nan` | posição inválida | EV `MOV_INTEGRITY` N3; `LoadCharacter` se `autoRespawnOnNaN` |
| 26 | Lag 300 ms | network simulator | andar/correr | nenhum EV de speed |
| 27 | Lag 600 ms | network simulator | speed 40 | EV registrado, **sem MIT** (log-only > 400 ms) |
| 28 | Pausa do servidor | pausar 2 s e voltar | andar | rebase por `dt > 1`; nenhum EV de teleporte |
| 29 | Shadow mode | `ACMovement.configure({mode = "shadow"})` | speed 100 | EV registrados; **nenhuma** MIT |
| 30 | Admin trusted | `setTrusted(admin, true)` | speed 100 | EV registrados; **nenhuma** MIT |

## 5. Evidência esperada (exemplo)

Evento de speed gerado pelo teste 8, no formato do `ACEvidence`:

```lua
{
	schemaVersion = 1, timestamp = 0, userId = 0,
	category = "Movement", source = "ACMovement",
	ruleId = "MOV_SPEED", severity = "high", confidence = 0.9,
	data = {
		level = "N3", summary = "Speed medido 101.4 limite 28.6",
		measured = 101.4, allowed = 28.6, ratio = 3.54,
		state = "Normal", ping = 0.08,
		humanoidState = "Running", floor = "Plastic",
		walkSpeed = 100, jumpPower = 50,
		position = "123.4,10.0,-50.2",
	},
	redacted = true, hash = "1a2b3c4d", ruleVersion = "acmovement-1",
}
```

## 6. Checklist de aceitação

- [ ] Nenhum cenário produz kick ou ban - o módulo não tem essa ação.
- [ ] Rubber-band no máximo 1 vez a cada 2 s.
- [ ] Restrição dura 10 s e depois o `WalkSpeed` volta a ser controlado pelo ACS.
- [ ] Grant com destino errado **não** é consumido (teste 13).
- [ ] Testes 1-3 e 12, 16-17, 20, 23, 26, 28: zero eventos.
- [ ] `mode = "shadow"` nunca mitiga (teste 29).
- [ ] Ping > 400 ms não mitiga (teste 27).
- [ ] `getDebugSnapshot().cap` corresponde ao estado (24/6/3/8/12 preso).
- [ ] Após `stop(player)`, nenhum evento novo aparece no Output.
- [ ] Nenhuma evidência contém segredo, chat ou webhook.

## 7. Limitações conhecidas

1. Speed abaixo de 24 studs/s é indistinguível de corrida legítima (o servidor não recebe a intenção de corrida).
2. Fly com subida lenta (< 15 studs em 1 s) não é detectado.
3. ESP de parede não é detectável no servidor.
4. Noclip por paredes muito finas pode escapar do raycast do centro do HRP.
5. Em `AuthorityMode = Automatic`, a mitigação é correção (rubber-band), não prevenção: o cliente pode insistir. Server Authority é o destino.
6. O harness de teste cria um remote perigoso: restringir por atributo setado no servidor e remover antes de publicar.
