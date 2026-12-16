# Registro de remotes - resultados da fase de enforcement

Relatório da implementação de `ACRemoteRegistry` e da atualização do anti-cheat no Studio. Complementa [[Registros-de-exemplo]] e [[Testes-manuais]].

## O que foi feito

| Item | Estado |
|---|---|
| `src/ACRemoteRegistry.lua` (staging) | criado |
| `tests/acregistry_test.luau` | criado - 17 testes, 0 falhas |
| `ACValidate` | ganhou `V.enumItem(expectedEnum?)` (EnumItem real, opcionalmente de um Enum específico) |
| `ACBootstrap` | carrega `ACRemoteRegistry` e chama `ACRemoteRegistry.install(guard)` depois de criar o guard |
| Flags de enforcement | **inalteradas**: `ENFORCE = false` no bootstrap e `enforce = false` forçado em cada registro |
| Studio | `ACValidate` atualizado, `ACRemoteRegistry` criado em `ServerScriptService.AntiCheat.src`, `ACBootstrap` atualizado |

## Registrado × conectado

O registry só **registra** schemas. Ele não conecta handlers (`attach`) e não substitui nenhuma conexão existente. Consequência:

- **Registrado:** o schema existe no guard, com rate limit configurado no limiter, contexto e regra de evidência.
- **Conectado:** nenhum remote ainda. A interceptação real só acontece quando o handler de cada sistema migrar para o guard (`reg:wrap(handler)` + `reg:attach()`), como descrito em [[Validação de Remotes]].
- Em modo sombra, mesmo após o attach, nada é bloqueado; só há evidência N1.

Isso é intencional: substituir as conexões atuais exigiria editar os scripts de cada sistema (ACS_Server, PrisaoServer, HeistJoalheriaV2, ...) na mesma rodada, o que não foi pedido e aumentaria o risco sem playtest.

## Remotes registrados (16)

Todos com `enforce = false` forçado pelo registry, independentemente da flag do bootstrap.

| Remote | Chave | Valida | Contexto | Rate |
|---|---|---|---|---|
| `ACS_Engine.Events.Damage` (RF) | `acs.damage` | Tool possuída, Humanoid, distância 0..5000, zona 1..3, tabelas limitadas, flag bool, auto-dano 0..100, código ≤64 | vivo; vítima viva | 12/s |
| `ACS_Engine.Events.DoorEvent` | `acs.doorEvent` | porta em `ACS_WorkSpace.Doors` (ou `PVInstance`), modo 1..4, chave ≤64 | vivo; ≤12 studs; breach no modo 4 (se `hasBreachTool`) | 2/s |
| `Eventos.SegurarEvent` | `world.segurar` | ação `Toggle`, alvo Player ou Model | vivo; Tool `Segurar`; ≤8 studs; não eu; alvo com Humanoid | 0,5/s |
| `Eventos.Heist_HackSubmit` | `heist.hackSubmit` | `boolean` (transição) | ladrão/assalto (se `deps.heist`) | 0,5/s |
| `ACS_Engine.Events.Equip` | `acs.equip` | Tool possuída, modo 1/2, tabelas limitadas | vivo; CFrames de animação finitos quando presentes | 1/s |
| `ACS_Engine.Events.Stance` | `acs.stance` | stance 0..2, virar -1/0/1 | vivo; `ACS_Client` no personagem | 4/s |
| `ACS_Engine.Events.Whizz` | `acs.whizz` | vítima Player real | vivo | 5/s |
| `ACS_Engine.Events.Suppression` | `acs.suppression` | vítima Player, modo 1, intensidade 0..1, tempo 0..5 | vivo | 5/s |
| `ACS_Engine.Events.HitEffect` | `acs.hitEffect` | posição finita, `BasePart` no Workspace, normal unitária, `Enum.Material`, tabela limitada | vivo; ≤1000 studs | 20/s |
| `ACS_Engine.Events.ServerBullet` | `acs.serverBullet` | origem finita, direção unitária, tabelas limitadas | vivo; origem ≤50 studs | 20/s |
| `ACS_Engine.Events.SVLaser` | `acs.svLaser` | posição finita/nil, modo 1/2, cor finita/nil, bool, Tool possuída | vivo | 10/s |
| `ACS_Engine.Events.SVFlash` | `acs.svFlash` | Tool possuída, bool | vivo | 2/s |
| `ReplicatedStorage.TorreEvent` | `world.torre` | ação `Start`, duração inteira 5..300 | vivo | 0,2/s |
| `Eventos.ViagemRapidaEvent` | `world.viagemRapida` | destino string ≤64 | vivo; destino na allowlist do servidor | 0,5/s |
| `ReplicatedStorage.LoadingFinished` | `remote.loadingFinished` | nenhum argumento (`maxArgs = 0`) | personagem existe | 0,2/s |
| `ACS_Engine.Events.Refil` | `acs.refil` | ValueBase opcional, número finito opcional | sempre `honeypot` | 0,5/s |

Observações:
- `TorreEvent` é bidirecional; só o sentido cliente → servidor é registrado.
- `Refil` não tem cliente legítimo que o dispare; o contexto sempre rejeita e o evento registra a tentativa. O handler antigo de kick continua no lugar até a fase de remoção das armadilhas.
- `Heist_HackSubmit` aceita booleano porque o cliente legítimo atual ainda manda booleano. O schema alvo (resposta do anagrama validada no servidor) depende da correção de autoridade do heist.

## Remotes fora desta rodada

| Remote / grupo | Motivo |
|---|---|
| `SolicitarAlvo`, `ConfirmarPrisao`, `CancelarPrisao` | Fluxo de prisão tem estado próprio (`aguardandoConfirmacao`, celas); schema de exemplo pronto em [[Registros-de-exemplo]], migração pendente |
| `AdminEvent` | Já tem regex, whitelist, checagem de admin e cooldown de 30 s; entra na fase de auditoria/admin (falta faixa numérica em speed/jump) |
| `ArmarioEvent` | Já valida o acessório contra as pastas do time e tem debounce de 0,5 s |
| `MainMenuEvent` | Precisa de bloqueio de estado (preso/heist/algemado) que vive nos sistemas; schema sozinho não resolve o respawn forçado |
| `RadioAction` | `Play` já é validado; falta rate nas demais ações (fase rádio) |
| `Grenade` | Depende de autoridade de física (Marcos) além do schema de CFrame/força |
| `Surrender`, `Drag` | Baixo risco; `Drag` é código morto (`Collapsed` nunca setado) |
| `Squad` | Já tem whitelist e rate limit de 30 s |
| `Heist_BuyJammer`, `Heist_BuyFAL`, `Heist_SellJewels` | Economia do heist; precisam do `ACEconomyLedger` (Sônia) para idempotência antes de validar |
| `Atirar`, `GunStance`, `HeadRot` | Relays ACS não listados nesta rodada; `HeadRot` não tem emissor legítimo |
| `Eventos.Ok` | Handler quebrado (`plr.Banned` não existe); corrigir antes de registrar |
| `Eventos.ID` | Fallback legado sem emissor legítimo |
| `Eventos.Check` (RF) | Órfã, sem `OnServerInvoke` |
| `Eventos.EnviarDevice` | Whitelist simples de baixo risco |
| `PrivateServer.Events.CreateServer` / `JoinServer` (RF) | Já bem validados (tabela, time, cooldown, código) |
| `RecrutamentoChatGate` (RF) | Já bem validado (inteiro 1..70, Tool, 30 s) |
| `MoneyService.SendPix` (RF) | Depende de correção de NaN/teto e do Knit; fase de economia |
| Saídas sem handler de entrada | `AbreUIs`, `KillFeedEvent`, `JoalheriaAlarme`, `Heist_HackStart`, `Heist_BreakGlass`, `Heist_Alarm`, `Heist_HUD`, `Heist_Notification`, `AbrirGUI`, `UpdateCountdown`, `LiberarPreso`, `CombatLog` - não são entrada; honeypot só depois de um handler dedicado |
| `NVG`, `TriggerAutoEquip` | `BindableEvent`, não trafegam pelo cliente |
| HD Admin | Biblioteca de terceiros, caixa-preta |

## Integração no bootstrap

```lua
local ACRemoteRegistry = loadModule("ACRemoteRegistry")
-- depois de criar o guard:
if guard and ACRemoteRegistry then
	local ok, report = pcall(ACRemoteRegistry.install, guard)
	-- loga: N registrados, M ignorados
end
```

As flags `ENABLED`, `ENABLE_GUARD`, `ENFORCE` e as demais continuam exatamente como estavam. `ENFORCE = false` permanece.

## Instâncias no Studio

| Instância | Operação | Verificação |
|---|---|---|
| `ServerScriptService.AntiCheat.src.ACValidate` | atualizado com `V.enumItem` | `script_grep` achou `function V.enumItem` na linha 116 |
| `ServerScriptService.AntiCheat.src.ACRemoteRegistry` | criado (ModuleScript) | `script_read` da parte final confere com o staging; `script_grep` achou `function ACRemoteRegistry.install` |
| `ServerScriptService.AntiCheat.ACBootstrap` | 2 edições: loadModule + install | `script_grep` achou `local ACRemoteRegistry = loadModule` (linha 68) e `pcall(ACRemoteRegistry.install, guard)` (linha 194); `ENFORCE = false` continua na linha 25 |
| `ServerScriptService.AntiCheat.src.ACRemoteGuard` | sem mudança | já continha a versão do staging (`sanitizeEvidence`, validação de aridade, `Context`) |

Verificação de execução (somente leitura, via `execute_luau` no Edit): require de `ACRemoteGuard` e `ACRemoteRegistry`, criação de um guard em memória e `install` contra o DataModel real. Resultado: **16 registrados, 0 ignorados**; `Damage` com 9 validadores; `TorreEvent` com burst 1; `enforce` do `Damage` = `false`. Nenhum remote foi conectado ou disparado, nenhuma instância foi alterada.

## Testes (Lune)

Executado em `game-source/AntiCheat` com `lune run tests/<arquivo>`:

| Suíte | Resultado |
|---|---|
| `acvalidate_test.luau` | 22 pass, 0 fail |
| `acratelimiter_test.luau` | 13 pass, 0 fail |
| `acremoteguard_test.luau` | 12 pass, 0 fail |
| `acregistry_test.luau` (novo) | 17 pass, 0 fail |
| Demais 10 suítes do staging | todas 0 fail |

Total do staging: **14 suítes, 211 testes, 0 falhas**.

O `acregistry_test.luau` cobre:
- `ACValidate` com datatypes reais de `@lune/roblox`: `Vector3` (válido, NaN, magnitude), `CFrame` (válido, longe), `Color3`, `EnumItem` (Enum certo e errado), `Instance` real e classe errada;
- registry com guard fake: os 16 schemas registram, nenhum liga enforcement, `Damage` tem `maxArgs = 9` e burst 12, `TorreEvent` rejeita duração fora de 5..300, `Refil` é honeypot, contexto de `Damage` exige personagem, remote ausente é ignorado, erro de um registro não interrompe os outros.

## Limitações e próximos passos

1. Nenhum remote está conectado: não há mitigação nem observação em jogo até a migração por sistema.
2. Os schemas de tabela (`WeaponData`, `ModTable`, `Settings`, `Anim`) são validação de **forma**, não de confiança; o domínio deve ignorá-los/recalculá-los.
3. `Damage` continua sem autoridade de tiro; o schema só fecha DoS e argumento malformado. A correção real é do `ACCombatGuard` (L2).
4. Distância usa tolerância de ping; calibrar com jogadores reais (mobile/lag) antes de qualquer `enforce = true`.
5. Próximo passo natural: migrar um sistema por vez para `reg:wrap` + `attach`, começando pelos relays ACS e depois portas/segurar/prisão, com o modo sombra ligado.
