---
tags: [auditoria, sistemas, pendências]
status: analisado
---

# Sistemas Incompletos

O que cada sistema do EB **promete** (pelo nome, pela estrutura ou pelo framework embarcado) contra o que o código **entrega** hoje. Complementa [[Bugs Identificados]] (defeitos concretos) e [[Dívidas Técnicas]] (manutenção, duplicação e documentação). Não houve playtest: estados marcados *inferido* vêm da leitura do código.

## Legenda de estado

| Estado | Significado |
|---|---|
| **Completo com ressalvas** | Fluxo principal existe e funciona pelo código; faltam casos de borda ou robustez. |
| **Parcial** | Parte do fluxo existe; outra parte está quebrada ou ausente. |
| **Bloqueado** | Código existe, mas um caminho/`WaitForChild`/erro impede a inicialização. |
| **Inativo** | Código existe e não é acionado por ninguém (sem emissor, sem UI, sem modelo). |
| **Removido** | O framework original previa, mas o subsistema foi retirado sem limpeza completa. |
| **Experimental** | Funciona, mas com heurística ou comportamento instável. |

## Resumo

| ID | Sistema | Estado | Falta principal |
|---|---|---|---|
| S-01 | ACS - núcleo de armas | Completo com ressalvas | Validação de acerto no servidor |
| S-02 | ACS - subsistemas secundários | Removido/Parcial | Granadas, melee, médico, fome, GPS, team tags, HeadRot, queda |
| S-03 | ACS - HUD e menu de interação | Parcial | Erros de runtime, binding de teclado desativado |
| S-04 | Heist Joalheria | Bloqueado | `WaitForChild` no lugar errado; hack confiado ao cliente |
| S-05 | PIX / Banco | Bloqueado | `BankBuild` no lugar errado; Knit sem `Start` no cliente |
| S-06 | Prisão | Bloqueado | Celas procuradas na raiz do Workspace |
| S-07 | KaliShopService | Inativo | Nenhuma UI dispara `CompraArmaKali` |
| S-08 | Torres / Parkour / Obby | Parcial | Sem prêmio; 2 pistas fantasmas; duração sem clamp |
| S-09 | Gamepasses / Loja | Parcial | 2x sem efeito; botões de compra provavelmente quebrados |
| S-10 | Rádio | Parcial | `Eventos.ID` sem emissor; som global; sem persistência |
| S-11 | Anti-cheat / CDA | Inativo/Quebrado | Client-side, módulos ausentes, `plr.Banned` inexistente |
| S-12 | Administração / HD Admin | Parcial | Grupo 0 inválido; HD Admin externo e configurado no vazio |
| S-13 | Mobile / UI responsiva | Parcial | Três adaptadores concorrentes; sem navegação por gamepad |
| S-14 | Armário | Completo com ressalvas | Heurística de tipo; sem lock de sessão |
| S-15 | Recrutamento / Prancheta | Parcial | Conteúdo não validado; prancheta 100% client-side |
| S-16 | Códigos | Completo com ressalvas | Módulo público; persistência não atômica |
| S-17 | Economia / Persistência | Parcial | Sem lock, retry, autosave; dois escritores |
| S-18 | Private Server | Completo com ressalvas | Bug de time; webhook replicado; sem poderes do dono |
| S-19 | Mundo / NPCs / placeholders | Parcial | Teleportador e botões mortos; NPC entrega itens de graça |
| S-20 | Scanner de armas | Parcial | Só verifica a mochila |

---

## S-01 · ACS - núcleo de armas

- **Estado:** Completo com ressalvas.
- **O que existe:** duas Tools (`FN FAL`, `golden AK-47`), viewmodel em primeira pessoa, munição/recarga, recoil/spread, posturas, ADS, zeroing, acessórios (16 modelos e 16 módulos), HUD do GunHUD, dano calculado no servidor, `creator` para o kill feed, ragdoll na morte.
- **O que falta ou está quebrado:** o servidor não reconstrói o tiro (sem raycast, distância, zona ou cadência); `ModTable` e vários campos de `WeaponData` vêm do cliente; token de acesso não é segredo; só 2 armas; `StoredAmmo = math.huge` no AK.
- **Evidência:** `ServerScriptService.ACS_Server` → `Damage`/`CalculateDMG`; `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework` → `CastRay`/`Evt.Damage:InvokeServer`.
- **Sistemas afetados:** [[Combate]], [[ACS Framework]], [[ACS - Servidor]], [[ACS - Cliente]], [[Economia]] (loja de armas).
- **Links:** [[ACS - Armas e Modelos]] · [[Vulnerabilidades Potenciais]] · [[Bugs Identificados]] (B-24)

## S-02 · ACS - subsistemas secundários

- **Estado:** Removido/Parcial.
- **O que existe:** código de granadas, melee, fome/sede, GPS, NVG, team tags, `HeadRot`, dano de queda, afogamento e inventário médico (`Kit`).
- **O que falta ou está quebrado:**
  - **Granadas:** `GrenadeModels` vazio e nenhuma Tool de granada.
  - **Melee:** nenhuma Tool melee em `ReplicatedStorage.Armas`.
  - **Médico:** `EnableMedSys = false`; atributos `Injured`/`Bleeding`/`Tourniquet` nunca são escritos; `Kit` médico fica sem consumidor.
  - **Fome/Sede e GPS:** quebram no require (ver B-09 em [[Bugs Identificados]]).
  - **Team tags:** `gameRules.TeamTags` não existe no `Config`; o ramo nunca roda.
  - **HeadRot:** RemoteEvent existe, o servidor repassa e o cliente escuta, mas nenhum cliente o dispara.
  - **Dano de queda:** quebrado (B-15).
  - **Afogamento:** calculado e aplicado no cliente (`Stances` seta `Humanoid.Health = 0`), sem validação do servidor.
  - **NVG:** só funciona com capacete que tenha `Up`; é um BindableEvent local.
  - **`Collapsed`:** nunca é setado → o arrasto (`Drag`) nunca engata.
  - **`Faction`:** atributo lido em `CalculateDMG`, mas nunca escrito em nenhum Team.
- **Evidência:** `ReplicatedStorage.ACS_Engine.GrenadeModels` (0 filhos), `ReplicatedStorage.Armas` (só 2 Tools), `ReplicatedStorage.ACS_Engine.GameRules.Config` (sem `TeamTags`/`EnableGPS`), `ReplicatedStorage.ACS_Engine.HUD.StatusUI.Stances`.
- **Sistemas afetados:** [[Combate]], [[ACS - HUD]], [[ACS - Servidor]].
- **Links:** [[ACS - Armas e Modelos]] · [[Eventos Internos]]

## S-03 · ACS - HUD e menu de interação

- **Estado:** Parcial.
- **O que existe:** GunHUD, crosshair, poses, supressão, CombatLog, botões mobile, oxigênio.
- **O que falta ou está quebrado:** `Main` tem `Human(Hit)` inexistente, `Sis` nil e `Evt.Rappel` inexistente (B-10); o binding de teclado do menu está comentado ("Menu Interaction disabled"), então no desktop o menu só abre por botão mobile; a checagem de distância da porta é só no cliente.
- **Evidência:** `ReplicatedStorage.ACS_Engine.HUD.StatusUI.Main`.
- **Sistemas afetados:** [[ACS - HUD]], [[HUD]].
- **Links:** [[Gargalos]] (G-02)

## S-04 · Heist Joalheria

- **Estado:** Bloqueado.
- **O que existe:** servidor completo (prompts, portas, alarme, joias, compras de Jammer/FAL, venda), cliente (HUD, minigame de anagrama, loja da Kali), 10 `JoiasStand`, modelos da Joalheria.
- **O que falta ou está quebrado:**
  - Servidor e cliente travam em `WaitForChild` na raiz do Workspace (B-01).
  - O servidor confia no booleano `Heist_HackSubmit` enviado pelo cliente.
  - Compras e venda não validam distância, participação ou local.
  - `jammerUsed` é global do servidor, não por jogador.
  - `COOLDOWN_TIME` é duração máxima, não cooldown entre assaltos.
  - `robbers` pode não ser limpo na saída do jogador [D].
- **Evidência:** `ServerScriptService.HeistJoalheriaV2` l. 8; `StarterPlayer.StarterPlayerScripts.HeistClientSystem` l. 274; `r_HackSubmit.OnServerEvent:Connect(function(player, success)`.
- **Sistemas afetados:** [[Heist Joalheria]], [[Economia]], [[PIX]], [[HUD]].
- **Links:** [[Bugs Identificados]] (B-01) · [[Vulnerabilidades Potenciais]] (A-03)

## S-05 · PIX / Banco

- **Estado:** Bloqueado.
- **O que existe:** `BankSystemServer` (prompts nos caixas), `MoneyService.Client:SendPix`/`Pix` (validação de nome, cooldown, saldo, taxa), GUI do `PixClientSystem`.
- **O que falta ou está quebrado:**
  - `BankBuild` procurado na raiz (B-02) → nenhum prompt.
  - `Knit.OnStart()` no cliente nunca resolve (B-08) → botão fica em "PROCESSANDO...".
  - Sem limite máximo de valor, sem confirmação de nome/valor, sem checagem de NaN/∞.
  - Destino resolvido por `Name` ou `DisplayName` (ambíguo).
  - Taxa é descontada do receptor.
  - Transferência não é transacional com o DataStore.
- **Evidência:** `ServerScriptService.BankSystemServer` l. 22; `StarterPlayer.StarterPlayerScripts.PixClientSystem` l. 132; `ServerScriptService.services.MoneyService` l. 42-64.
- **Sistemas afetados:** [[PIX]], [[Economia]], [[HUD]].
- **Links:** [[Bugs Identificados]] (B-02, B-08) · [[DataStores]]

## S-06 · Prisão

- **Estado:** Bloqueado.
- **O que existe:** Tool `Prisão`, 6 remotes, 8 celas, GUI do oficial e do preso, validação de motivo, clamp 1-60 min, contagem, persistência em `PrisaoEB_v1`.
- **O que falta ou está quebrado:**
  - Celas procuradas na raiz do Workspace (B-03) → ninguém é preso.
  - Ramo `Model` improvisado e sem feedback ao preso (B-20).
  - Sem `BindToClose`; save a cada 10 s com `SetAsync` concorrente.
  - `darTool` não limpa o `StarterGear` no rebaixamento.
  - `isOficial` é lista de exclusão: patente desconhecida ganha a Tool.
  - Sem checagem de distância oficial→alvo.
  - GUI do preso ignora o `celaIndex`.
- **Evidência:** `ServerScriptService.PrisaoServer`; `ServerStorage.Prisão`; `Workspace.PRISAO.Cela1..8`.
- **Sistemas afetados:** [[Prisão]], [[Progressão]], [[DataStores]].
- **Links:** [[Bugs Identificados]] (B-03, B-20)

## S-07 · KaliShopService

- **Estado:** Inativo.
- **O que existe:** serviço que cria `Eventos.CompraArmaKali`/`CompraArmaKaliResult`, valida a arma em `ReplicatedStorage.Armas`, cobra 1500 pela FN FAL e entrega no `Backpack`/`StarterGear`.
- **O que falta ou está quebrado:** nenhum `LocalScript` do jogo dispara `CompraArmaKali` nem escuta `CompraArmaKaliResult` (única referência é o próprio serviço). A loja da Kali que existe é a do heist (`HeistClientSystem`), que vende Jammer/FAL por 2000 via `Heist_Buy*` - outro sistema, outro fluxo.
- **Evidência:** `ServerScriptService.KaliShopService`; varredura literal de `CompraArmaKali` → só o serviço.
- **Sistemas afetados:** [[Economia]], [[Loja e Gamepasses]], [[Heist Joalheria]].
- **Links:** [[RemoteEvents]] · [[Economia]]

## S-08 · Torres / Parkour / Obby

- **Estado:** Parcial.
- **O que existe:** configuração por `ProximityPrompt`, escolha de duração pela UI, cronômetro, `Touched` da linha de chegada, ranking em `SurfaceGui`, painel em `Passou-*`.
- **O que falta ou está quebrado:**
  - Nenhuma recompensa: o sistema só mostra o ranking.
  - `parkur5` e `parkour5` não existem (B-19).
  - Duração não é validada no servidor (`tonumber` sem clamp).
  - `courseEditing[player]` nunca é limpo na saída.
  - Botões `ClickDetector` são placeholders `print("Hello world!")`; quem ativa é o prompt criado em runtime.
  - Sem checagem de que o jogador partiu do botão.
- **Evidência:** `ServerScriptService.TorreServer`; `StarterGui.TorreUI.TorreClient`.
- **Sistemas afetados:** [[Torres]], [[Parkour e Obby]], [[Progressão]].
- **Links:** [[Bugs Identificados]] (B-19) · [[Vulnerabilidades Potenciais]] (M-06)

## S-09 · Gamepasses / Loja

- **Estado:** Parcial.
- **O que existe:** 3 gamepasses (VIP `1836212393`, 2x `1836554340`, Rádio `1840927349`), verificação de posse no servidor, entrega de AK dourada e rádio, muro VIP, rank VIP no HD Admin.
- **O que falta ou está quebrado:**
  - 2x Dinheiro não tem consumidor efetivo (B-07).
  - Os três botões de compra da Loja chamam `UserOwnsGamePassAsync` no cliente (B-12).
  - Não há `PromptGamePassPurchaseFinished`: benefício só no próximo join/respawn.
  - `WaitForChild` de 5 s compete com a carga do DataStore.
- **Evidência:** `ServerScriptService.services.GamepassesService`; `StarterGui.Loja.*`; `Workspace.segmento-muro.Part.Script`.
- **Sistemas afetados:** [[Loja e Gamepasses]], [[Economia]], [[Rádio]], [[Administração]].
- **Links:** [[Bugs Identificados]] (B-07, B-12) · [[DataStores]]

## S-10 · Rádio

- **Estado:** Parcial.
- **O que existe:** gamepass, BoolValue `Radio`, Tool/Accessory, `RadioAction` (Play/Pause/Volume/Speed/Show/Hide), validação de ID e rate limit de 30 s, webhook de log.
- **O que falta ou está quebrado:**
  - `Eventos.ID` é um remote legado com handler no servidor, mas **nenhum script o dispara** (a GUI só dispara `RadioAction`).
  - O som é criado no servidor e replicado: todos ouvem a mesma música, volume e velocidade.
  - Não há catálogo, playlist, fila ou persistência.
  - O webhook registra nome do jogador e música tocada.
  - `Handle.Sound` do modelo fica no grupo Master, não no de rádios.
- **Evidência:** `ServerScriptService.Gamepasses.radioconfig`; `StarterGui.RadioGUI.GUI_RADIO.LocalScript`.
- **Sistemas afetados:** [[Rádio]], [[Som e Áudio]], [[Loja e Gamepasses]], [[Configurações]].
- **Links:** [[RemoteEvents]]

## S-11 · Anti-cheat / CDA

- **Estado:** Inativo/Quebrado.
- **O que existe:** `AntiCheatClient` (detecção de GUI/executor/velocidade), detector de fly no `ACS_Framework`, `CDA Revision AC`, lista temporária do ACS.
- **O que falta ou está quebrado:**
  - `AntiCheatClient` depende de módulos inexistentes (B-13).
  - `CDA Revision AC` depende de `plr.Banned` inexistente (B-06).
  - Lista de ban temporário compara tipos diferentes (B-17).
  - Detector de fly tem falso-positivo (B-25).
  - Nenhuma validação de movimento/velocidade no servidor.
- **Evidência:** `StarterPlayer.StarterPlayerScripts.AntiCheatClient`; `ServerScriptService.CDA Revision AC`; `ServerScriptService.ACS_Server`.
- **Sistemas afetados:** [[Administração]], [[Autoridade do Servidor]], [[Vulnerabilidades Potenciais]].
- **Links:** [[Bugs Identificados]] (B-06, B-13, B-17, B-25)

## S-12 · Administração / HD Admin

- **Estado:** Parcial.
- **O que existe:** `AdminService` com 13 comandos, validação de texto e cooldown de 30 s; `AdminBarClient` (tecla P); pacote HD Admin embarcado.
- **O que falta ou está quebrado:**
  - `GetRankInGroup(0) >= 200` em dois scripts: grupo 0 é inválido → só os 3 IDs fixos são admins.
  - Lista de admins duplicada no cliente e no servidor.
  - Sem log persistente de comandos.
  - `ban` expulsa mesmo se `BanAsync` falhar (o `pcall` esconde o erro).
  - `freeze` ancora sem timeout.
  - HD Admin tem o núcleo externo (`require(3239236979)`), não auditável; `Ranks`/`Groups` vazios; único rank efetivo é Owner automático + VIP por gamepass.
- **Evidência:** `ServerScriptService.AdminService` l. 15-24 e 61-71; `Workspace.HD Admin.Settings`.
- **Sistemas afetados:** [[Administração]], [[Progressão]], [[Loja e Gamepasses]].
- **Links:** [[Bugs Identificados]] (B-06, B-18)

## S-13 · Mobile / UI responsiva

- **Estado:** Parcial.
- **O que existe:** `OnMobile` detectado por `Data.LocalScript`, ícones TopbarPlus (Privado/Rádio/Loja/Config), `MobileOptimizer`, `MobileGuiAdapter`, `UIController` com tema e área segura.
- **O que falta ou está quebrado:**
  - Três noções concorrentes de "mobile" e três adaptadores escrevendo nas mesmas GUIs; o último vence (ordem não determinística).
  - `MobileOptimizer` roda uma vez e não vê GUIs criadas depois.
  - `Workspace.Mobile` (botão Correr) não existe.
  - Sem navegação por gamepad.
  - Três camadas de estilo (tema por script, `UIController`, `UniversalHoverEffect`).
  - Sem persistência de preferências (Configurações).
- **Evidência:** `StarterPlayer.StarterPlayerScripts.MobileGuiAdapter`; `StarterGui.MobileOptimizer`; `StarterPlayer.StarterPlayerScripts.UIController`; `StarterGui.ConfiguracoesUI.ConfigLogic`.
- **Sistemas afetados:** [[Mobile]], [[Menus]], [[HUD]], [[Configurações]], [[Loja e Gamepasses]], [[Rádio]].
- **Links:** [[Gargalos]] (G-13)

## S-14 · Armário

- **Estado:** Completo com ressalvas.
- **O que existe:** 24 armários físicos, GUI, catálogo por time, equipar/remover, auto-equip persistido (`AutoEquip_v2`), buff de vida (+15% capacete/colete), `TriggerAutoEquip` ligado ao `PatenteService`.
- **O que falta ou está quebrado:**
  - Heurística de tipo por substring: `CAPA` vira `Head` e destrói capacete; `BONE_*` idem.
  - Buff usa base fixa 100 e sobrescreve `MaxHealth` de outros sistemas.
  - Limite de 9 conta acessórios padrão do avatar e o `Radio`.
  - Persistência só no leave/BindToClose com `SetAsync` (sem lock/autosave).
  - Civis abrem a GUI e só recebem erro ao equipar.
- **Evidência:** `ServerScriptService.ArmarioService`; `StarterGui.Armario-Armario.bg.UI.LocalScript`.
- **Sistemas afetados:** [[Armário]], [[Progressão]].
- **Links:** [[DataStores]] · [[Bugs Identificados]] (B-26)

## S-15 · Recrutamento / Prancheta

- **Estado:** Parcial.
- **O que existe:** script de recrutamento com 68 falas e gate no servidor (índice, posse da Tool, rate limit 30 s); prancheta com lista, notas, filtros e popup de aprovados.
- **O que falta ou está quebrado:**
  - O servidor valida apenas o índice: um exploit pode enviar qualquer texto ao chat (o filtro do Roblox ainda se aplica).
  - `MAX_LINE_INDEX = 70` > número real de falas (68).
  - Prancheta é 100% client-side: notas não chegam ao servidor nem persistem.
  - UI antiga da Prancheta continua na GUI (só invisível).
- **Evidência:** `ServerScriptService.RecrutamentoChatService`; `ReplicatedStorage.Gd.Recrutamento.LocalScript`; `StarterGui.Prancheta.PranchetaManager`.
- **Sistemas afetados:** [[Recrutamento]], [[Prancheta]], [[Progressão]].
- **Links:** [[Bugs Identificados]] (B-22)

## S-16 · Códigos

- **Estado:** Completo com ressalvas.
- **O que existe:** 3 códigos de dinheiro (`BEMVINDO` 500, `MILITAR100` 1000, `DEVTEST` 1e9), uso único por conta, persistência em `CodigosUsados_v1`, popup na HUD.
- **O que falta ou está quebrado:**
  - `CodigosModule` é público em `ReplicatedStorage` → `DEVTEST` legível por qualquer cliente.
  - Recompensa aplicada antes da marcação → janela de duplicação.
  - Falha de leitura do histórico vira `{}` e é regravada por cima.
  - `SetAsync` concorrente em `PlayerData` (B-04).
  - `Dinheiro` é IntValue (Int32) e `DEVTEST` sozinho chega a 1e9.
  - Sem expiração, auditoria ou cooldown global entre servidores.
- **Evidência:** `ServerScriptService.CodigosService`; `ReplicatedStorage.CodigosModule`.
- **Sistemas afetados:** [[Códigos e Recompensas]], [[Economia]], [[DataStores]].
- **Links:** [[Bugs Identificados]] (B-04) · [[Vulnerabilidades Potenciais]] (C-03)

## S-17 · Economia / Persistência

- **Estado:** Parcial.
- **O que existe:** `Dinheiro` (IntValue), carga/save em `PlayerData`, gastos em lojas/heist/códigos, PIX no servidor, flags `VIP`/`2xMoney`/`Radio`.
- **O que falta ou está quebrado:**
  - Sem `UpdateAsync`, session lock, retry, fila, autosave ou versionamento.
  - Dois escritores em `PlayerData` (B-04).
  - `BindToClose` espera 1 s; prisão não tem `BindToClose`.
  - Falha de leitura expulsa o jogador; falha de escrita é silenciosa.
  - 2x sem efeito; PIX inacessível; KaliShop sem UI; heist bloqueado.
  - `IntValue` limita a ~2,1 bilhões.
- **Evidência:** `ServerScriptService.Economia`; `ServerScriptService.services.MoneyService`; `ServerScriptService.CodigosService`; `ServerScriptService.ArmarioService`; `ServerScriptService.PrisaoServer`.
- **Sistemas afetados:** [[Economia]], [[DataStores]], [[Salvamento e Carregamento]], [[PIX]], [[Loja e Gamepasses]].
- **Links:** [[Bugs Identificados]] (B-04, B-14) · [[Dívidas Técnicas]]

## S-18 · Private Server

- **Estado:** Completo com ressalvas.
- **O que existe:** criação/entrada com código curto, MemoryStore de 48 h, fallback local no Studio, teleporte com `ReservedServerAccessCode`, webhook de treinamento com exclusão agendada, GUI gerada por código.
- **O que falta ou está quebrado:**
  - `RestrictedTeams` usa `[Gd]` em vez de `[GD]` (B-18).
  - `TrainingWebhookUrl` fica em ModuleScript replicado ao cliente.
  - O dono do servidor privado não recebe poderes especiais.
  - Não é possível listar/gerenciar servidores criados.
  - A mensagem do webhook fica se nenhum servidor com o TeleportData continuar rodando.
- **Evidência:** `ReplicatedStorage.PrivateServer.Config`; `ServerScriptService.PrivateServerService`; `StarterPlayer.StarterPlayerScripts.PrivateServerClient`.
- **Sistemas afetados:** [[Private Server]], [[Menus]], [[Progressão]].
- **Links:** [[Bugs Identificados]] (B-18) · [[Vulnerabilidades Potenciais]] (M-12, M-16)

## S-19 · Mundo / NPCs / placeholders

- **Estado:** Parcial.
- **O que existe:** mundo construído (bases, cidade, Casa Civil, prisão, refeitório, torres, parkours, viagem rápida), 13 bandeiras animadas, portões de base com tween, partes letais, scanner, NPC Edvaldo.
- **O que falta ou está quebrado:**
  - Teleportador do Planalto é `print("Hello world!")`.
  - Oito botões de torre/parkour/Kit-Obby são placeholders `Hello world!`.
  - `Workspace.FE_BASE` é uma Part órfã com `ExclusiveTeam`.
  - NPC Edvaldo entrega comidas de graça por `InsertService`, sem custo/cooldown; `Edvaldo.Animate` é `LocalScript` dentro do Workspace e provavelmente não executa [I].
  - Scanner só olha a mochila (S-20).
  - Interiores da Casa Civil vazios [D] ([[Mundo]]).
- **Evidência:** `Workspace.LADO DE FORA.PLANALTO.teleportador.teleporter`; `Workspace.Torre 1.botao-torre1.ClickDetector.Script`; `Workspace.Refeitório.Edvaldo.Head.Script`.
- **Sistemas afetados:** [[Mundo]], [[Portas e Interações do Mundo]], [[Torres]], [[Parkour e Obby]].
- **Links:** [[Catálogo de Arquivos]]

## S-20 · Scanner de armas

- **Estado:** Parcial.
- **O que existe:** `Workspace.Scanner.view.Script`: para `[C] Civil`, destrói Tools `FN FAL`/`golden AK-47` do `Backpack`, pisca a luz e toca som.
- **O que falta ou está quebrado:** não verifica a arma equipada na mão, nem Tools renomeadas; a luz sempre volta a verde; não há prisão ou outra consequência.
- **Evidência:** `Workspace.Scanner.view.Script` [D para o detalhe; a estrutura foi confirmada na árvore].
- **Sistemas afetados:** [[Portas e Interações do Mundo]], [[Heist Joalheria]] (arma comprada por civil é destruída).
- **Links:** [[Bugs Identificados]]

---

## Observações gerais

- Os estados "Ativo" do [[Catálogo de Arquivos]] descrevem a existência do script, não o funcionamento do sistema; por isso divergem de [[Bugs Identificados]] em vários pontos (heist, prisão, banco, `portaconfig`, fome/sede, GPS, anti-cheat).
- Há três camadas de "incompleto": sistemas **bloqueados** por um único caminho errado (heist, PIX, prisão, banco), **inativos** por falta de acionador (KaliShop, `Eventos.ID`, `HeadRot`, `Check`, `AbreUIs`) e **removidos sem limpeza** (médico, granadas, melee, fome/sede, GPS, team tags).
- Nenhuma funcionalidade abaixo depende de playtest para provar o bloqueio: todos os `WaitForChild`/`FindFirstChild` acima foram conferidos na hierarquia do DataModel.

## Links

[[Bugs Identificados]] · [[Dívidas Técnicas]] · [[Catálogo de Arquivos]] · [[ACS Framework]] · [[ACS - Servidor]] · [[ACS - Cliente]] · [[ACS - HUD]] · [[Heist Joalheria]] · [[PIX]] · [[Prisão]] · [[Torres]] · [[Loja e Gamepasses]] · [[Rádio]] · [[Administração]] · [[Mobile]] · [[Armário]] · [[Recrutamento]] · [[Prancheta]] · [[Códigos e Recompensas]] · [[Economia]] · [[Private Server]] · [[Mundo]] · [[Portas e Interações do Mundo]] · [[Home]]
