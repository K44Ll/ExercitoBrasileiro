---
tags: [revisao, rodada-final, rede, verificacao]
status: concluido
---

# Rede - Rodrigo Pinheiro (Rodada Final - Verificação)

## Veredito

**Não é ZERO findings.** A malha de rede está estável: o inventário continua **47 RemoteEvents + 4 RemoteFunctions + 0 UnreliableRemoteEvents** (mais 2 BindableEvents e 1 BindableFunction do jogo), idêntico à matriz da Rodada 2, sem remotes novos, renomeados ou duplicados. Os contratos corrigidos pelos donos (Damage, DoorEvent, Segurar, Heist, Torre, Prisão) foram reconferidos e estão coerentes - nenhuma regressão introduzida. Permanecem **3 findings Altos** (relays ACS sem rate limit, Breach que kicka o jogador legítimo, AntiCheatClient inoperante), **8 Médios** e **11 Baixos** no meu escopo, todos em scripts de outros donos; por isso nenhum patch foi aplicado nesta rodada (somente leitura no Studio + arquivos com outro dono).

## Reinventário dos 51 remotes (estado atual)

Contagem pura no DataModel Edit: `RemoteEvent=47`, `RemoteFunction=4`, `UnreliableRemoteEvent=0`; `BindableEvent=4` (2 são `PluginGuiService.PluginGui.Close`; do jogo: `ACS_Engine.Events.NVG` e `ACS_Engine.HUD.CombatLog.Refresh`), `BindableFunction=1` (`Workspace.Refeitório.Edvaldo.Animate.PlayEmote`).

| Grupo | Caminho | RE | RF |
|-------|---------|----|----|
| ACS | `ReplicatedStorage.ACS_Engine.Events` | 18 | 3 (`AcessId`, `Damage`, `Breach`) |
| Jogo | `ReplicatedStorage.Eventos` | 21 | 1 (`Check`) |
| Prisão | `ReplicatedStorage.PrisaoRemotes` | 6 | 0 |
| Raiz | `ReplicatedStorage.LoadingFinished`, `ReplicatedStorage.TorreEvent` | 2 | 0 |
| **Total** | | **47** | **4** |

Comparação com a matriz consolidada: **zero divergências de nome, caminho ou classe**. Os remotes de runtime também continuam os mesmos: `ResgataCode`, `CodeResult`, `CompraArmaKali`, `CompraArmaKaliResult`, `RecrutamentoChatGate`, `CreateServer`, `JoinServer` e a camada Knit/comm (`MoneyService.RF.SendPix`).

## Regressões nos handlers já corrigidos (reconferido)

| Sistema | Estado atual | Resultado |
|---------|--------------|-----------|
| Damage (`ACS_Server`) | código + `secureSettings` + linha de visão + distância + teto + `DamageMod` limitado, `ACS_Settings` do servidor | OK - residual: `minDamageMod` ainda do cliente (patch N-07 abaixo) |
| DoorEvent (`ACS_Server`) | `isValidDoor`, distância máxima e rate limit de 0,2 s | OK |
| Segurar (`SegurarService`) | tool equipada, distância 12, hierarquia de patente, cooldown 3 s, alvo Player/Model válido | OK - sem regressão |
| Heist (`HeistJoalheriaV2` + `HeistClientSystem`) | servidor gera o anagrama e decide; cliente envia a tentativa em string e exibe o anagrama recebido | OK - contrato cliente/servidor coerente |
| Torre (`TorreServer`) | minha correção intacta (7354:3846365176): clamp 180 s, rate 5 s, geração, desconexão | OK |
| Prisão (`PrisaoServer`) | distância 15 + LoS + tipo; ramo NPC separado; fila de escrita com retry e check de dono do countdown | OK - sem regressão |

## Findings remanescentes

| ID | Gravidade | Título | Local | Evidência | Impacto | Correção proposta |
|----|-----------|--------|-------|-----------|---------|-------------------|
| N-03 | Alta | AntiCheatClient inoperante | `StarterPlayerScripts.AntiCheatClient` | `WaitForChild("AntiCheatConfig")`/`("AntiCheatRemote")`; nenhuma das duas instâncias existe (varredura) | Nenhuma detecção chega ao servidor | Criar módulos + handler servidor validado, ou remover o script |
| N-04 | Alta | Relays ACS sem rate limit/tipo | `ACS_Server` (`Atirar`, `GunStance`, `ServerBullet`, `HitEffect`, `SVLaser`, `SVFlash`, `HeadRot`) | Handlers fazem `FireAllClients` com os argumentos crus do cliente | Spam/DoS de efeitos para todos os clientes | Patch da Rodada 2 (rate limit + typeof) |
| N-06 | Alta | `Breach` kicka o jogador legítimo | `ACS_Server:991` + `StatusUI.Main:326` | `SendWebhook(...)` → `Player:Kick`; a HUD legítima chama `Evt.Breach:InvokeServer(2, ...)` | Auto-kick ao usar a funcionalidade | Não kickar; implementar breach autoritativo ou remover o botão |
| N-09 | Média | Whizz/Suppression mirando qualquer Player | `ACS_Server:824-830` | `FireClient(Victim)` com `Victim` do cliente; `Time` livre | Spam de som/efeito em qualquer um; erro com payload inválido | Patch da Rodada 2 |
| N-10 | Média | Equip confia em Settings/Anim | `ACS_Server` (`Equip`) | `loadAttachment(ServerGun, Settings)`; `Anim.SV_*` como C0 | Attachments/juntas com dados do cliente | Patch da Rodada 2 |
| N-11 | Média | AcessId não é segredo | `ACS_Server:91-98`; `ACS_Framework` (4 ocorrências de `SKP_01.."-"..UserId`) | GUID devolvido ao próprio cliente | Não impede exploit | Patch multi-arquivo da Rodada 2 |
| N-12 | Média | LoadingFinished sem debounce | `PatenteService:96`, `GamepassesService:90` | Reentrega de farda/arma a cada disparo | Reexecução a vontade | `if playerLoaded[plr.UserId] then return end` |
| N-15 | Média | `RestrictedTeams` com `[Gd]` ≠ `[GD]` | `ReplicatedStorage.PrivateServer.Config` | `"[Gd] Graduados"` (time real: `[GD] Graduados`) | Graduados criam servidor privado | Corrigir para `[GD] Graduados` |
| N-16 | Média | Webhook secreto replicado | `ReplicatedStorage.PrivateServer.Config` | `TrainingWebhookUrl` (valor redigido) em módulo replicado | Vazamento do webhook | Mover para `ServerScriptService` |
| N-17 | Média | 2xMoney sem efeito | `MoneyService.AddMoney` / `Economia.2xMoney` | `AddMoney` sem nenhum chamador; ganhos somam direto em `Dinheiro` | Passe pago não dobra nada | Funil único de crédito (ou remover o passe) |
| N-18 | Média | `Heist_BuyJammer` cobra antes de entregar | `HeistJoalheriaV2:399-411` | `money.Value -= JAMMER_PRICE` antes de `FindFirstChild("Jammer")` | Perda de dinheiro | Patch da Rodada 2 |
| N-02 | Baixa (residual) | Tabela de códigos replicada | `ReplicatedStorage.CodigosModule` | `DEVTEST` removido (ok), mas `BEMVINDO`/`MILITAR100` seguem legíveis no cliente | Jogador lê os códigos ativos | Mover a tabela para o servidor |
| N-19 | Baixa | Remotes órfãos/mortos | `ReplicatedStorage` | `AbreUIs`, `JoalheriaAlarme`, `Heist_BreakGlass`, `Check` sem referência; `CompraArmaKali` sem emissor e `CompraArmaKaliResult` sem consumidor; `ID`, `HeadRot`, `Refil` sem emissor legítimo | Superfície morta/confusa | Remover ou implementar |
| N-20 | Baixa | `Evt.Rappel.*` inexistente | `StatusUI.Main:345,351` | `Evt.Rappel.PlaceEvent:FireServer(...)`; não existe `Rappel` em `ACS_Engine.Events` | Erro ao usar Rappel | Criar remotes/handler ou remover botão |
| N-21 | Baixa | Contrato de Stance inconsistente | `StatusUI.Stances` | `Evt.Stance:FireServer(nil,nil,Valor)`; servidor ignora o 3º arg | No-op | Remover ou implementar |
| N-22 | Baixa | Drag morto | `ACS_Server` (`Drag`) | `Collapsed` nunca é setado por nenhum script | Feature inutilizável | Escrever `Collapsed` no KO/cura |
| N-23 | Baixa | Sem UnreliableRemoteEvent | DataModel | Contagem 0; efeitos contínuos no canal confiável | Bandwidth desnecessário | Migrar SVLaser/HeadRot/GunStance/Atirar |
| N-24 | Baixa | Ban temporário do ACS ineficaz | `ACS_Server` | Insere `Player` em `TempBannedPlayers` e compara com `player.Name` | Nunca aplica | Guardar `UserId` |
| N-26 | Baixa | `Faction` nunca setada | `ACS_Server.CalculateDMG` | Compara atributo de Team que ninguém escreve; `TeamKill = true` | Ramo "inimigo" inalcançável; `TeamDmgMult` vale para todos | Setar `Faction` ou simplificar a condição |
| N-27 | Baixa | Respostas ignoradas | `EconomiaGUI:359`, `PrisaoClient:339`, `ACS_Server` (`Squad`) | `CodeResult` envia 3 args e o cliente lê 2; `AbrirGUI(nome,userId)` ignora `userId`; `SquadColor` é ignorado pelo servidor | Contrato ambíguo | Alinhar payloads |
| N-28 | Baixa | Surrender de outro jogador | `ACS_Server` (`Surrender`) | `Victim` arbitrário alterna o atributo do outro | Alterar estado visual alheio | Restringir ao próprio personagem |
| N-29 | Baixa | PIX morto no cliente, RF exposta | `PixClientSystem`, `MoneyService` | `Knit.OnStart()` sem `Knit.Start()` no cliente; a RF existe em ReplicatedStorage | Assimetria: explorador acessa, jogador comum não | Iniciar Knit no cliente ou remover a UI |

Info mantidos: N-31 (segredos hardcoded em `ACS_Server`, `KillLogService`, `SegurarService`, `radioconfig`, `PrivateServer.Config`, `LS` - todos redigidos) e N-32 (edição concorrente do DataModel durante a revisão).

## O que corrigi nesta rodada

**Nada no jogo.** A única correção do meu escopo já estava aplicada desde a Rodada 2: `ServerScriptService.TorreServer` (N-14), revalidada agora com hash `7354:3846365176` - idêntica ao snapshot `game-source/ServerScriptService/TorreServer.lua`.

Os patches ainda pendentes (N-04, N-06, N-09, N-10, N-11, N-12, N-15, N-16, N-18, N-07 residual) estão todos em scripts com outros donos e esta rodada é somente leitura no Studio; seguem documentados na Rodada 2 para aplicação pelos donos.

## Evidência da varredura

- Consultas puras via `execute_luau` no Edit DataModel (sem escrita): contagem por classe, varredura de referências por nome, hashes de fonte por script.
- Hashes do estado atual: `ACS_Server` 40015:1915299263 · `HeistJoalheriaV2` 14892:1673246643 · `SegurarService` 8458:9209565 · `PrisaoServer` 20636:2918873181 · `PrivateServer.Config` 3121:800795751 · `PatenteService` 4791:1911455330 · `GamepassesService` 3144:3909636277 · `CodigosService` 7014:3840056380 · `CodigosModule` 2121:2603424642 · `MoneyService` 3567:1346620141 · `TorreServer` 7354:3846365176.

## Balanço

| Gravidade | Abertos |
|-----------|---------|
| Crítica | 0 |
| Alta | 3 (N-03, N-04, N-06) |
| Média | 8 (N-09, N-10, N-11, N-12, N-15, N-16, N-17, N-18) |
| Baixa | 11 (N-02 residual, N-19, N-20, N-21, N-22, N-23, N-24, N-26, N-27, N-28, N-29) |
| Info | 2 (N-31, N-32) |

Resolvidos desde a Rodada 1: N-01, N-05, N-07, N-08, N-13, N-14, N-25, N-30 e o núcleo do N-02.

## Links

[[Home]] · [[Equipe de Revisão]] · [[Manual da Revisão]] · [[RemoteEvents]] · [[RemoteFunctions]] · [[Protocolos]] · [[Comunicação Cliente-Servidor]] · [[Rodada 1/08 - Rede - Rodrigo Pinheiro]] · [[Rodada 2/08 - Rede - Rodrigo Pinheiro]]
