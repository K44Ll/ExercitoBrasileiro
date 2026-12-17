# Registro de remotes - wiring e enforcement

Relatório da ligação dos remotes ao `ACRemoteGuard`. Complementa [[Registros-de-exemplo]] e [[Testes-manuais]].

## O que foi feito nesta rodada

| Item | Estado |
|---|---|
| `src/ACRuntime.lua` | criado - ponte entre o bootstrap e os handlers (`publish`, `getRegistration`, `awaitRegistration`, `bindEvent`, `bindFunction`, `ENFORCED`) |
| `src/ACRemoteRegistry.lua` | passou a devolver `report.registrations` (objeto de registro por chave) |
| `ACBootstrap` | publica `guard` e `report.registrations` no `ACRuntime` após instalar os schemas |
| Handlers do jogo | 15 remotes envolvidos por `ACRuntime.bindEvent`/`bindFunction` (11 em `ACS_Server`, 1 em `SegurarService`, 1 em `HeistJoalheriaV2`, 1 em `TorreServer`, 1 em `ViagemRapidaServer`) |
| Enforcement | **12 remotes ligados**, **3 em sombra**, **1 fora do wiring** |
| Flags do bootstrap | `ENABLED`, `ENABLE_GUARD`, `ENFORCE = false` e demais **inalteradas**; o enforcement por remote é feito pelo `ACRuntime.ENFORCED` em `setEnforce`, não pela flag global |

## Estados

- **Registrado:** schema existe no guard (16).
- **Conectado (bound):** o `ACRuntime` fez `registration.wrap(handler)` + `registration.attach()`, então o guard é o dono da conexão (15).
- **Enforcement:** `setEnforce(true)` no bind (12). O guard rejeita a chamada inválida antes do handler.
- **Sombra:** `setEnforce(false)` no bind (3). O guard valida e registra evidência, mas o handler roda com os argumentos originais.
- **Fora:** não conectado (1).

## Os 16 remotes

| Remote | Estado | Onde foi ligado | Contexto aplicado |
|---|---|---|---|
| `ACS_Engine.Events.Damage` (RF) | sombra | `ACS_Server` (`bindFunction`) | vivo; vítima viva |
| `ACS_Engine.Events.DoorEvent` | sombra | `ACS_Server` | vivo; ≤12 studs; breach no modo 4 (se configurado) |
| `Eventos.SegurarEvent` | sombra | `services.SegurarService` | vivo; Tool `Segurar`; ≤8 studs; não eu; alvo com Humanoid |
| `Eventos.Heist_HackSubmit` | **enforcement** | `HeistJoalheriaV2` | ladrão/assalto quando `deps.heist` existir (hoje não é passado) |
| `ACS_Engine.Events.Equip` | **enforcement** | `ACS_Server` | vivo; Tool do jogador; CFrames de animação finitos |
| `ACS_Engine.Events.Stance` | **enforcement** | `ACS_Server` | vivo; `ACS_Client` |
| `ACS_Engine.Events.Whizz` | **enforcement** | `ACS_Server` | vivo; vítima é `Player` |
| `ACS_Engine.Events.Suppression` | **enforcement** | `ACS_Server` | vivo; vítima é `Player` |
| `ACS_Engine.Events.HitEffect` | **enforcement** | `ACS_Server` | vivo; ≤1000 studs |
| `ACS_Engine.Events.ServerBullet` | **enforcement** | `ACS_Server` | vivo; origem ≤50 studs |
| `ACS_Engine.Events.SVLaser` | **enforcement** | `ACS_Server` | vivo; Tool do jogador |
| `ACS_Engine.Events.SVFlash` | **enforcement** | `ACS_Server` | vivo; Tool do jogador |
| `ReplicatedStorage.TorreEvent` | **enforcement** | `TorreServer` | vivo |
| `Eventos.ViagemRapidaEvent` | **enforcement** | `ViagemRapidaServer` | vivo; destino na allowlist |
| `ReplicatedStorage.LoadingFinished` | **fora** | - | ver justificativa abaixo |
| `ACS_Engine.Events.Refil` | **enforcement** | `ACS_Server` | honeypot (sempre rejeita) |

Total: 12 em enforcement, 3 em sombra, 1 fora.

### Enforcement (12)
`acs.stance`, `acs.svFlash`, `acs.svLaser`, `acs.whizz`, `acs.suppression`, `acs.equip`, `acs.hitEffect`, `acs.serverBullet`, `heist.hackSubmit`, `world.torre`, `world.viagemRapida`, `acs.refil`.

Critério: payload legítimo conhecido e limitado no código do cliente (números/enums/bool, vítima `Player`, destino existente, duração da UI) e, para `Equip`/`HitEffect`/`ServerBullet`, limites de tabela calibrados com playtest real (AK-47) sem rejeições de schema.

### Sombra (3)
`acs.damage`, `acs.doorEvent`, `world.segurar`.

Critério de promoção (o que observar antes de marcar em `ACRuntime.ENFORCED`):
- **`acs.damage`:** uma sessão de tiro real (FAL/AK) sem nenhuma rejeição `REMOTE_DAMAGE_SCHEMA` para jogador legítimo (arg2/arg5/arg6/arg9) **e** a autoridade de combate do `ACCombatGuard` ativa (LOS, alcance, zona, cadência). Bloquear `Damage` só com schema, sem autoridade, negaria dano legítimo sem fechar a brecha.
- **`acs.doorEvent`:** abrir/fechar portas legítimas nas três formas (porta comum, porta com chave, modo 2/3) sem rejeição de `arg1` (container/distância) ou `arg2`; confirmar que todas as portas interativas estão sob `ACS_WorkSpace.Doors` (ou ajustar o container do schema).
- **`world.segurar`:** apreensão legítima por patente autorizada, com a Tool `Segurar` equipada e alvo a ≤8 studs, sem rejeição `arg2`/`tool`/`distance`; se o serviço permitir 12 studs, alinhar o schema para 12.

Promoção é sempre: marcar a chave em `ACRuntime.ENFORCED`, atualizar o REG-23 de `acregistry_test` e reiniciar o servidor. Rebaixar é remover a chave (ou `guard:setEnforce(chave, false)` em runtime).

## Por que `LoadingFinished` ficou fora

`ReplicatedStorage.LoadingFinished` tem **dois** handlers independentes em serviços diferentes: `services.PatenteService` (entrega farda/arma e dispara `TriggerAutoEquip`) e `services.GamepassesService` (aplica VIP). O guard vira o **único** dono de `OnServerEvent`, então envolver um só deixaria o outro fora (e criar duas conexões do guard não é permitido pelo registro). Mesclar os dois handlers num só muda a ordem de execução dos serviços. Sem playtest, o risco não compensa; fica fora até consolidar o handler.

## Como desligar em emergência

| Alcance | Como | Efeito |
|---|---|---|
| Global (kill switch) | `guard:setEnabled(false)` no bootstrap, ou desabilitar o Script `ACBootstrap` | o wrapper chama o handler original sem validar nada |
| Por remote (volta a sombra) | `guard:setEnforce("acs.stance", false)` | valida e registra, mas não bloqueia |
| Por remote (antes do boot) | marcar `ACRuntime.ENFORCED["acs.stance"] = false` | o bind não liga o enforcement |
| Rollback completo | remover `ACRuntime` do `src` (os handlers reconectam no caminho antigo) ou restaurar os scripts do snapshot | volta ao comportamento original |

O guard **não bane, não chuta e não aplica punição**: só rejeita a chamada, registra `SecurityEvent` N1 e deixa a decisão para o fluxo de revisão.

## Padrão de wiring

Cada handler foi convertido de conexão anônima para função nomeada:

```lua
-- antes
Evt.DoorEvent.OnServerEvent:Connect(function(Player, Door, Mode, Key)
    ...
end)

-- depois
local function handleDoorEvent(Player, Door, Mode, Key)
    ...
end
bindRemote("acs.doorEvent", Evt.DoorEvent, handleDoorEvent)
```

`bindRemote` (definido em `ACS_Server`) e o `ACRuntime` fazem:

```lua
if ACRuntime then
    ACRuntime.bindEvent(key, remote, handler) -- wrap + attach + setEnforce
else
    remote.OnServerEvent:Connect(handler)      -- jogo continua sem o anti-cheat
end
```

A espera pelo bootstrap é limitada a 5 s (`awaitRegistration`), porque a ordem de execução dos `Script`s do servidor não é garantida.

## Instâncias no Studio

| Instância | Operação | Verificação |
|---|---|---|
| `ServerScriptService.AntiCheat.src.ACRuntime` | criado (ModuleScript) | require no probe de Studio; `ENFORCED` com 9 chaves |
| `ServerScriptService.AntiCheat.src.ACRemoteRegistry` | 4 edições (report de registros, schema do hack) | linhas 57/542/554/580 idênticas ao staging |
| `ServerScriptService.AntiCheat.src.ACValidate` | `V.enumItem` (rodada anterior) | `script_grep` |
| `ServerScriptService.AntiCheat.ACBootstrap` | publica o runtime, log ajustado | `script_grep` `ACRuntime.publish` |
| `ServerScriptService.ACS_Server` | 18 edições: helper `bindRemote` + 11 handlers nomeados e ligados | `loadstring` OK; zero `:Connect` antigo nos 11 remotes; 11 `bindRemote` |
| `ServerScriptService.TorreServer` | 3 edições | `loadstring` OK |
| `ServerScriptService.ViagemRapidaServer` | 3 edições | `loadstring` OK |
| `ServerScriptService.HeistJoalheriaV2` | 3 edições | `loadstring` OK |
| `ServerScriptService.services.SegurarService` | 3 edições | `loadstring` OK |
| `ServerScriptService.AntiCheat.src.ACRemoteGuard` | sem mudança nesta rodada | já era a versão do staging |

Probe final no Studio (somente leitura, sem conectar remotes): **16 registrados, 0 ignorados, 16 objetos de registro, 12 em enforcement** (`acs.equip`, `acs.hitEffect`, `acs.serverBullet`, `acs.refil`, `acs.stance`, `acs.suppression`, `acs.svFlash`, `acs.svLaser`, `acs.whizz`, `heist.hackSubmit`, `world.torre`, `world.viagemRapida`).

## Testes (Lune)

Executado em `game-source/AntiCheat` com `lune run tests/<arquivo>`:

| Suíte | Resultado |
|---|---|
| `acvalidate_test.luau` | 22 pass, 0 fail |
| `acratelimiter_test.luau` | 13 pass, 0 fail |
| `acremoteguard_test.luau` | 12 pass, 0 fail |
| `acregistry_test.luau` | 34 pass, 0 fail (23 antes da cobertura estendida) |
| Demais 10 suítes do staging | todas 0 fail |

Total: **14 suítes, 228 testes, 0 falhas** (217 antes da cobertura estendida).

## Cobertura estendida do registry (AM-32)

Schemas novos em `ACRemoteRegistry` para handlers de entrada que ainda não passam pelo guard. **Somente registro**: nenhum handler foi migrado nesta rodada (edição restrita às instâncias do anti-cheat), então nada foi conectado e tudo continua em **sombra** - o `install` força `enforce = false` e o `ACRuntime.ENFORCED` não mudou. Promoção só depois de playtest de tráfego legítimo.

| Remote | Chave | Schema (args) | Rate (burst/s) | Contexto |
|---|---|---|---|---|
| `Eventos.Heist_BuyJammer` | `economy.heistBuyJammer` | 0 args | 2 / 0.5 | vivo; ≤35 studs da Kali; Backpack |
| `Eventos.Heist_BuyFAL` | `economy.heistBuyFAL` | 0 args | 2 / 0.5 | vivo; ≤35 studs da Kali; Backpack |
| `Eventos.Heist_SellJewels` | `economy.heistSellJewels` | 0 args | 2 / 0.5 | vivo; ≤35 studs da Kali; atributo `Joias` > 0 |
| `Knit.Services.MoneyService.__comm__.SendPix` (RF) | `economy.sendPix` | nome ≤50, valor 1..2^31-1 | 5 / 0.5 | `Economia.Dinheiro` existe e saldo ≥ valor |
| `Eventos.RadioAction` | `world.radioAction` | ação enum (`Play`/`Pause`/`Volume`/`Speed`/`Show`/`Hide`), valor opcional inteiro 0..1e9 ou dígitos ≤20 | 10 / 2 | licença `Radio` |
| `Eventos.ID` | `world.radioId` | id inteiro 0..1e9 ou dígitos ≤20 | 3 / 0.5 | licença `Radio` |
| `Eventos.ArmarioEvent` | `world.armario` | ação enum (`Equip`/`Add`/`Sync`), item opcional ≤128 | 3 / 2 | vivo e item presente em `Equip`/`Add` |
| `Eventos.MainMenuEvent` | `world.mainMenu` | `"Play"` | 1 / 0.2 | - (o menu roda antes do `LoadCharacter`) |
| `Eventos.EnviarDevice` | `world.enviarDevice` | `"M"`/`"P"`/`"C"` | 1 / 0.1 | - |
| `PrivateServer.Events.CreateServer` (RF) | `world.privateCreate` | `trainingInfo` opcional ≤8 chaves/prof 2 | 2 / 0.2 | `type` string quando presente |
| `PrivateServer.Events.JoinServer` (RF) | `world.privateJoin` | código ≤64 | 2 / 0.2 | - |
| `RecrutamentoChatGate` (RF) | `world.recruitmentChat` | índice 1..70, fala ≤1024 | 2 / 0.1 | Tool `Recrutamento` |
| `Eventos.Ok` | `remote.cdaSignal` | 0 args | 1 / 0.1 | - (o handler só registra) |
| `ACS_Engine.Events.Grenade` | `acs.grenade` | Tool, WeaponData ≤96/4, CFrame ≤50, LookVector unitário, Power 0..150, código ≤64 | 2 / 0.5 | vivo; ≤50 studs do CFrame; `Type == "Grenade"` |
| `ACS_Engine.Events.Surrender` | `acs.surrender` | Player opcional | 2 / 0.5 | vivo |
| `ACS_Engine.Events.Drag` | `acs.drag` | Player opcional | 4 / 1 | vivo; `ACS_Client`; alvo ≠ eu e com personagem |
| `ACS_Engine.Events.Squad` | `acs.squad` | time enum (`Alpha`/`Bravo`/`Charlie`/`Delta`/`""`), cor opcional | 6 / 1 | vivo; `ACS_Client` |
| `ACS_Engine.Events.Atirar` | `acs.atirar` | Tool, bool opcional, bool opcional | 40 / 20 | vivo |
| `ACS_Engine.Events.GunStance` | `acs.gunStance` | inteiro -2..3, AnimData opcional ≤48/2 | 30 / 15 | vivo; `ACS_Client` |
| `ACS_Engine.Events.HeadRot` | `acs.headRot` | CFrame finito ≤1e5 | 10 / 5 | vivo |

Notas desta rodada:

- **Remotes criados em runtime** (`SendPix`, `CreateServer`, `JoinServer`, `RecrutamentoChatGate`, `ID` do Knit/PrivateServer/Recrutamento): o registry resolve se a instância já existir quando o `ACBootstrap` roda; caso contrário ficam `ignorados` com motivo `remote ausente` (ordem de execução dos Scripts não é garantida). Não é erro de schema.
- **`Heist_BreakGlass`**: a instância existe, mas não há handler de servidor nem emissor no cliente (varredura de scripts no Studio). Ficou fora - schema de remote órfão não protege nada.
- **Ainda fora do guard**: `PrisaoRemotes.*` (próxima rodada; handlers já têm validação inline), `AcessId`, `Check`, `Breach` e `LoadingFinished` (dois handlers independentes - ver abaixo).
- **Rate limits** espelham o teto do próprio handler quando existe (`allowRelay`, `CheckRateLimit`) e são generosos o suficiente para o uso legítimo; em sombra, qualquer desalinhamento aparece como evidência, não como bloqueio.

Verificação no Studio (`f4086611-5482-4136-b54c-4a6a44edff81`, Edit):

- `ACRemoteRegistry` do Studio com hash idêntico ao arquivo testado (30925 bytes).
- Probe em clone temporário do módulo (cache de `require` não contaminado): **36 definições, 32 registrados, 4 ignorados (runtime), 0 enforcement, 0 conectados**. O clone foi destruído em seguida; nenhuma outra instância foi alterada.

## Correção pós-playtest (bug real de wiring)

**Sintoma:** 5× `ServerScriptService.AntiCheat.src.ACRemoteGuard:729: ACRemoteGuard: handler invalido` no Output, vindo de `wrap` via `ACRuntime.bindFunction` e `bindEvent`.

**Causa raiz:** o `Registration` devolvido por `ACRemoteGuard.register` expõe funções **DOT** (sem `self`): `registration.wrap(handler)`, `registration.attach()`, `registration.setEnforce(enabled)`. O `ACRuntime` as chamava com dois-pontos (`registration:wrap(handler)`), então o primeiro argumento real era deslocado: a tabela do registro virava `handler` e o handler de verdade era ignorado. O `assert(type(handler) == "function")` do guard disparava.

**Impacto:** cada Script que fazia o primeiro bind abortava ali. São 5 scripts com binds - `ACS_Server`, `TorreServer`, `ViagemRapidaServer`, `HeistJoalheriaV2` e `SegurarService` - daí exatamente 5 erros. Em `ACS_Server` o primeiro bind era o de `Damage`, então o restante do Script (outros 10 binds e o setup de jogador/personagem no fim) não executava.

**Por que os testes não pegaram:** o teste REG-18 usava um registro fake com `wrap = function(_self, handler)`, assinatura compatível com `:`, mascarando a diferença em relação ao registro real.

**Correção:**
- `ACRuntime` passou a chamar `registration.wrap(handler)`, `registration.attach()` e `registration.setEnforce(...)` (dot).
- Cada passo roda em `pcall`. Se `wrap` ou `attach` falhar, o handler original é reconectado (`OnServerEvent:Connect` ou `OnServerInvoke = handler`) - nenhum remote fica sem handler - e a falha vai para `ACRuntime.getFailures()` + `warn("[ACRuntime] bind falhou...")`.
- Se `setEnforce` falhar, **não** reconecta (o guard já conectou; reconectar duplicaria a execução); só registra.
- `attach` com `:` funcionava por acidente (argumento extra é ignorado em Lua), o que escondeu parte do problema; `setEnforce` com `:` seria pior: a tabela do registro (truthy) viraria `enabled` e ligaria enforcement em todos os remotes.

**Estado após a correção:** 15 binds usam o caminho corrigido; testes 20/20 na suíte ACReg e 214 no total do staging.

**Verificação no Studio:** `reg.wrap(function() end)` (dot) devolve `function`; o probe de `bindEvent` em Edit falhou apenas no `attach` (`OnServerEvent can only be used on the server`), e a falha foi registrada em `ACRuntime.getFailures()` - o que confirma o caminho de captura/registro. A conexão real será exercitada no playtest do coordenador.

## Calibração dos limites de tabela (playtest com arma real)

Playtest com a FAL equipada e disparada gerou rejeições em sombra de payloads legítimos: `acs.equip arg3`, `acs.hitEffect arg5`, `acs.serverBullet arg3` - todas "profundidade maxima".

**O que o cliente manda (confirmado em `ACS_Framework`):**
- `Equip`: `Evt.Equip:FireServer(Tool, 1, WeaponData, AnimData)` - arg3 = `require(Tool.ACS_Settings)`, arg4 = `require(Tool.ACS_Animations)`.
- `HitEffect`: `Evt.HitEffect:FireServer(Position, HitPart, Normal, Material, WeaponData)` - arg5 = `ACS_Settings`.
- `ServerBullet`: `Evt.ServerBullet:FireServer(Origin, Direction, WeaponData, ModTable)` - arg3 = `ACS_Settings`, arg4 = `ModTable`.

**Medição no DataModel (todos os `ACS_Settings`/`ACS_Animations` de `ReplicatedStorage.Armas`):**

| Payload | Profundidade máx. | Chaves máx. na raiz |
|---|---|---|
| `ACS_Settings` (FN FAL e golden AK-47) | 3 | 65 |
| `ACS_Animations` | 1 | 32 |
| `ModTable` do cliente | 2 | 18 |

`ACS_Settings` tem sub-tabelas de recuo (`camRecoil.camRecoilUp` etc.) - daí profundidade 3. `ModTable` tem `camRecoilMod`/`gunRecoilMod` - profundidade 2.

**Limites antes → depois:**

| Remote/arg | Payload | Antes | Depois |
|---|---|---|---|
| `acs.damage` arg5 | `WeaponData` | 64 chaves, prof. 2 | **96 chaves, prof. 4** |
| `acs.damage` arg6 | `ModTable` | 16 chaves, prof. 2 | **32 chaves, prof. 3** |
| `acs.equip` arg3 | `Settings` | 64 chaves, prof. 2 | **96 chaves, prof. 4** |
| `acs.equip` arg4 | `Anim` | 16 chaves, prof. 2 | **48 chaves, prof. 2** |
| `acs.hitEffect` arg5 | `Settings` | 32 chaves, prof. 2 | **96 chaves, prof. 4** |
| `acs.serverBullet` arg3 | `WeaponData` | 64 chaves, prof. 2 | **96 chaves, prof. 4** |
| `acs.serverBullet` arg4 | `ModTable` | 16 chaves, prof. 2 | **32 chaves, prof. 3** |

**Justificativa:** valores medidos + margem (não um chute): profundidade 4 permite uma camada futura de recuo/attachment sem quebrar arma nova; 96 chaves cobrem as 65 atuais com folga. O validador continua rejeitando tabela com metatable, chave não string/número, função/thread/userdata, profundidade acima do limite e tabela gigante. `tableOf` com whitelist continua nos campos em que o schema é conhecido; os handlers continuam validando os campos específicos (`Anim.SV_*` CFrame, `secureSettings` do ACS). A fronteira não virou "aceita qualquer coisa": 10.000 chaves e profundidade 5 continuam rejeitadas (testes REG-21/REG-22).

## Allowlist do P-05 para o ciclo dia/noite (WorldAmbienceClient)

O `StarterPlayerScripts.WorldAmbienceClient` (Equipe 9) escreve `Lighting.ClockTime` a cada atualização do ciclo (intervalo de 1..30 s, default do `WorldTheme`) enquanto `Workspace.WorldClockEnabled ~= false`. O `ACClientSignals` vigia `ClockTime` no P-05; sem allowlist, cada tick do ciclo viraria um evento advisory - ruído e falso positivo.

Mudança em `StarterPlayer.StarterPlayerScripts.ACClientSignals` (`setupLightingWatcher`):

- `CYCLE_PROPERTIES = { ClockTime = true }` - propriedades escritas pelo ciclo.
- Toda mudança atualiza o baseline **antes** da decisão; se a propriedade é do ciclo e `Workspace:GetAttribute("WorldClockEnabled") ~= false`, retorna sem reportar.
- Com `WorldClockEnabled == false`, a detecção continua: mudança abrupta de `ClockTime` (ou de qualquer outra propriedade vigiada) segue gerando P-05.

Notas:

- Baseline atualizado durante o ciclo: ao desligar a flag, a próxima mudança é comparada com o último valor legítimo, não com o baseline do settle.
- Residual conhecido: ao desligar a flag, o `WorldAmbienceClient` restaura a iluminação original (`restoreAll`) e pode gerar um P-05 único de desligamento - advisory N0, deduplicado por 30 s, sem ação. Se incomodar, a próxima rodada sincroniza o baseline na transição enabled→disabled.
- Outras propriedades alteradas pelo ciclo (`ColorShift_Top/Bottom`, Atmosphere, Bloom, ColorCorrection) não estão na lista vigiada do P-05; se entrarem, precisam do mesmo tratamento.
- Sem suíte automatizada para `ACClientSignals` (pré-existente): verificação por read-back (Source do Studio idêntico ao arquivo local, 29838 bytes) e execução das 14 suítes (228 testes, 0 falhas).

## Limitações e próximos passos

1. Nada foi validado com jogadores reais: os limites de sombra (distância, tabelas, arity) precisam de playtest.
2. `Heist_HackSubmit` está em enforcement, mas o contexto de estado do assalto ainda não é passado ao registry (`deps.heist`); a checagem de estado continua no handler.
3. `LoadingFinished` segue fora até consolidar os dois handlers.
4. `Damage` continua sem autoridade de tiro completa; o schema não substitui o `ACCombatGuard`.
5. O `ACRuntime.ENFORCED` é a fonte única do que está bloqueando; mudanças ali são auditáveis no diff.
