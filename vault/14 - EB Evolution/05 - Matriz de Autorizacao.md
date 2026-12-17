---
tags: [eb-evolution, seguranca, autorizacao, permissoes, fase-1]
status: auditado
autor: Bianca Rocha (Equipe 2 - Segurança e Anti-Exploit)
equipe: [Carla Bastos, Igor Mendonça, Bianca Rocha]
data: 2026-12-16
studio_id: f4086611-5482-4136-b54c-4a6a44edff81
---

# 05 - Matriz de Autorização

> [!info] Papel deste documento
> Auditoria de **autorização** (quem pode fazer o quê, e onde isso é decidido) do jogo **Exército Brasileiro [EB]**, feita em **somente leitura** no Studio `f4086611-5482-4136-b54c-4a6a44edff81` (modo Edit). Nada foi editado no jogo: este é o único artefato produzido. Nenhum segredo aparece aqui: senhas, webhooks e URLs de API são citados apenas por nome de variável e marcados como `<redigido>`.
>
> Par da [[04 - Matriz de Ameaças e Segurança]] (que responde "o que é atacável"); esta responde "o que cada ator consegue fazer com o que o servidor já decidiu". IDs `AM-xx`/`EB-xx` são reutilizados para rastreabilidade; achados novos de autorização recebem `AUT-xx`.

## Identificação

- **Objetivo:** auditar toda checagem de permissão/autorização do jogo - AdminService, prisão (quem prende/solta), Segurar (quem algema), Heist (quem compra/vende), gamepasses, servidor privado, times/patentes, HD Admin, armário, torres - e responder, para cada ação privilegiada: **quem pode**, **onde é validada**, **o que acontece em caso de falha** (aberto/fechado) e **se há escalada possível** (cliente forja patente, time, VIP, Preso...).
- **Estúdio:** `Exército Brasileiro [EB]` - `studio_id f4086611-5482-4136-b54c-4a6a44edff81`, place `121821352024962`, modo **Edit**.
- **Método:** leitura da árvore por `search_game_tree` e leitura de fontes inteiras de scripts por `execute_luau` somente-leitura (`Source`): `AdminService`, `AdminBarClient`, `PrisaoServer`, `SegurarService`, `TorreServer`, `MainMenuService`, `ViagemRapidaServer`, `HeistJoalheriaV2`, `GamepassesService`, `Gamepasses.Launch`, `radioconfig`, `PrivateServerService`, `PrivateServer.Config`, `ArmarioService`, `LS`, `PatenteService`, `MoneyService`, `KaliShopService`, `CodigosService`, `RecrutamentoChatService`, `BankSystemServer`, `portaconfig`, `ACS_Server` (trechos de autorização e handshake), `HD Admin.Settings`. Sem playtest, sem executar handlers, sem alterar propriedades.
- **Fontes documentais:** [[Brief da Operacao]] · [[04 - Matriz de Ameaças e Segurança]] · [[01 - EB Core - Contratos]] (§7.2 `PermissionService`) · [[Autoridade do Servidor]] · [[Modelo de Ameaças]] · [[Vulnerabilidades Potenciais]].

### Convenções

| Conceito | Valores | Significado |
|---|---|---|
| **Confiança** | Confirmado | Lido no código/DataModel nesta rodada |
| | Inferido | Dedução a partir do código, sem runtime |
| **Falha** | **Fechado** (fail-closed) | Erro/valor desconhecido nega a ação |
| | **Aberto** (fail-open) | Erro/valor desconhecido deixa passar |
| **Estado** | Mitigado / Aberto / Aceito | Mesma convenção da [[04 - Matriz de Ameaças e Segurança]] |
| **Gravidade** | Crítica / Alta / Média / Baixa | Convenção de [[Vulnerabilidades Potenciais]] |

## Resumo executivo

- **4 Altas · 13 Médias · 11 Baixas** (`AUT-01..AUT-28`). **Nenhuma Crítica** confirmada: não existe caminho em que o cliente escreva diretamente patente, time, `Preso`, `Joias`, VIP ou dinheiro.
- **O princípio "servidor decide" se mantém na maioria dos domínios.** `Team`, `leaderstats`, flags de gamepass, atributos `Preso`/`Joias` e carteira são escritos apenas por scripts de servidor; nenhuma GUI decide sozinha uma ação privilegiada.
- **Os gaps mais graves não são "cliente forja": são "quem valida confia demais em quem"**:
  1. a **patente** (raiz de prisão, algema, torre e time) vem de uma **API externa por HTTP sem TLS**, com senha compartilhada na URL e sem allowlist de ranks - um MITM ou serviço comprometido forja `[Cmdt]` (`AUT-16`/`AUT-17`);
  2. o **poder administrativo** está concentrado em 3 IDs fixos, sem auditoria persistente, convivendo com o **HD Admin** paralelo e não auditado (`AUT-01`..`AUT-04`);
  3. a **prisão não tem hierarquia**: o oficial mais baixo (`[Asp]`) pode prender o mais alto (`[Cmdt]`) (`AUT-05`);
  4. a **economia do heist/Kali** grava direto em `Dinheiro` fora do guard e sem recibo (`AUT-11`, `AUT-26`).
- **Três regras diferentes para a mesma pergunta.** A mesma ideia de "é militar?" ou "é alto o bastante?" é decidida de formas distintas em cada sistema (lista positiva na prisão, hierarquia no Segurar, lista negativa na torre, nome de time no heist) - ver §4.

### Contagem por gravidade

| Gravidade | Quantidade | IDs |
|---|---|---|
| Crítica | 0 | - |
| Alta | 4 | AUT-01, AUT-05, AUT-11, AUT-16 |
| Média | 13 | AUT-02, AUT-04, AUT-09, AUT-10, AUT-14, AUT-17, AUT-18, AUT-19, AUT-22, AUT-23, AUT-25, AUT-26, AUT-27 |
| Baixa | 11 | AUT-03, AUT-06, AUT-07, AUT-08, AUT-12, AUT-13, AUT-15, AUT-20, AUT-21, AUT-24, AUT-28 |

## 1. Como a autorização funciona hoje

Não existe um `PermissionService`: cada sistema autoriza por conta própria a partir de uma destas fontes de identidade.

| Fonte | Quem escreve | Replicada ao cliente? | Consumidores |
|---|---|---|---|
| `leaderstats.Patente` (string) | `LS` (API HTTP externa) | Sim (leitura) | `PrisaoServer.isOficial`, `SegurarService.rankOf`, `TorreServer.forbiddenRanks`, `LS.DaItem`, `PrisaoServer.darTool` |
| `player.Team` | `LS.datime`/`dadivisao`, `AdminService` (comando `team`), HD Admin | Sim | `SegurarService` (bloqueia Civil), `ArmarioService` (pastas por time), `PrivateServerService.canCreateServer`, `Heist` (militares não assaltam), `ViagemRapidaServer`, `PatenteService` |
| `ADMIN_IDS` (3 UserIds) | Hardcoded em `AdminService` **e** em `AdminBarClient` | Sim (a cópia do cliente) | comandos de admin |
| `GetRankInGroup(0) >= 200` | Roblox | Sim | `AdminService` e `AdminBarClient` - **sempre 0; checagem morta** (`AUT-02`) |
| `VIP` / `2xMoney` / `Radio` (BoolValue no Player) | `GamepassesService` via `MarketplaceService` | Sim (leitura) | `MoneyService.AddMoney`, `radioconfig`, entrega do golden AK |
| Atributos `Preso`, `Joias` | `PrisaoServer`, `HeistJoalheriaV2` | Sim (leitura) | `SegurarService`, `ViagemRapidaServer`, `Heist_SellJewels` |
| Tools (`Prisão`, `Segurar`, `Recrutamento`, `Jammer`) | Scripts de servidor (`PrisaoServer`, `LS`, `Heist`) | Sim | handlers exigem a Tool quando o item é necessário |
| Rank do HD Admin | `HD Admin.Settings` (owner automático + gamepass VIP) | Sim (Settings em `Workspace`) | comandos do HD Admin |

Regra observada no código: o cliente envia **intenção** (nome de alvo, tentativa de hack, código, índice de fala); o servidor resolve **resultado**. Não há remote que aceite "sou admin", "minha patente é X" ou "me dá VIP" - o que é uma base boa.

## 2. Matriz de autorização

Legenda: **Onde** = validação no servidor (S) / cliente (C) / ambos. Toda linha é `Confirmado` no código salvo indicação.

### 2.1 Administração

| ID | Ação privilegiada | Quem pode | Onde é checada | Falha | Escalada possível | Risco | Correção recomendada |
|---|---|---|---|---|---|---|---|
| AUT-01 | `AdminEvent` → kick, ban, team, kill, heal, to, goto, bring, speed, jump, freeze, thaw | 3 UserIds fixos (`ADMIN_IDS`); grupo morto | S: `AdminService.isAdmin` antes de parsear; C: `AdminBarClient` só mostra a barra | Fechado (return) | Conta de um dos 3 IDs comprometida = poder total; `team` muda `Team` sem `Patente` (autorização por time e por patente divergem); `BanAsync` dentro de `pcall` sem trilha | **Alta** (AM-12) | `PermissionService`: Policy única server-only, grant/revoke auditados; comando de time passa por `IdentityService.SetTeam`; ban com duplo revisor e `AuditService` |
| AUT-02 | Rank de grupo como admin | `GetRankInGroup(0) >= 200` | S e C | Fechado por acidente (grupo 0 = 0) | Se alguém "consertar" com o grupo real, qualquer rank ≥ 200 vira admin; hoje é código morto que parece proteção | Média | Remover a checagem ou pôr o grupo real na Policy com o rank exigido documentado |
| AUT-03 | Barra de admin no cliente | `AdminBarClient.ADMIN_IDS` | C apenas (gate de UI) | Fechado | Cliente pode criar a própria GUI, mas o servidor recheca - sem escalada; a lista expõe UserIds de staff | Baixa | Snapshot de `PermissionService`; lista local deletada (PERM-01) |
| AUT-04 | HD Admin (comandos, ban, rank) | Rank 5 = owner automático; rank 1 = gamepass VIP (só a si mesmo); `Groups = {}`, `FreeAdmin = NonAdmin` | S: código do HD Admin em `Workspace` | Depende do HD Admin | Autoridade paralela fora do modelo de permissão do jogo; sem auditoria; Settings replicado; `SaveRank = true` persiste rank | Média (AM-21, EB-08) | Mover para `ServerScriptService`, restringir a conveniência, integrar só por API pública confirmada ou aposentar |

### 2.2 Prisão

| ID | Ação privilegiada | Quem pode | Onde é checada | Falha | Escalada possível | Risco | Correção recomendada |
|---|---|---|---|---|---|---|---|
| - | `SolicitarAlvo` (clicar a Tool num alvo) | Patente na lista **positiva** `OFICIAIS` (12 ranks de `[Asp]` a `[Cmdt]`) | S: `PrisaoServer.isOficial` (leaderstats) + alvo ≠ self + Player em `Players` ou Model NPC + distância ≤ 15 + LOS | Fechado | Cliente forja `leaderstats`? Não replica; não consegue. Tool em mãos de não-oficial não funciona | Mitigado (AM-09/AM-14) | Migrar para `world.prisonar` do `PermissionService` |
| AUT-05 | Prender **quem** | Qualquer oficial, contra qualquer alvo dentro de 15 studs | S: mesma checagem - **não há comparação de hierarquia** | Fechado para não-oficial; aberto para abuso interno | `[Asp]` prende `[Cmdt]`; oficial prende outro oficial; sem consentimento nem revisão | **Alta** | `PermissionService.Outranks(actor, target)` + regra explícita (só prender Civil/praças, ou exigir superior) |
| - | `ConfirmarPrisao` (motivo + minutos) | Oficial com alvo pendente | S: `isOficial` + alvo ainda válido + distância 15 + Humanoid vivo + cela livre + `TextSafety` (motivo ≤ 100, filtro, cooldown 30 s) + clamp 1..60 min | Fechado | Não consegue prender sem `SolicitarAlvo` válido antes | Mitigado | Fila/consentimento; registrar em `AuditService` |
| AUT-06 | `SolicitarAlvo` repetido | Oficial | S: sem rate limit (cada chamada faz raycast) | - | Oficial pode floodar raycasts; DoS só por oficial | Baixa | Rate no schema/`ACRateLimiter` |
| AUT-07 | Prender NPC (`Model` + Humanoid) | Oficial | S: ramo Model rejeita personagem de jogador, exige Humanoid + root | Fechado | Qualquer NPC com Humanoid pode ser teleportado e travado; pets/quest NPCs | Baixa | Remover o ramo Model se não for necessário ao RP |
| - | Soltar preso | **Ninguém manualmente** - só o fim do countdown (e o leave libera a cela) | S | - | Não há remote de soltar; não há botão de admin | - | Manter assim; se precisar de libertação, criar com `world.prisonar` + auditoria |
| - | Pena persistida | Preso que sai | S: `PrisaoEB_v1` `SetAsync`; rejoin aplica 5 min | - | Fuga é punida com 5 min, não com a pena original | Mitigado parcial (AM-35) | `DataService` namespace `prison` com lock |

### 2.3 Segurar (algema)

| ID | Ação privilegiada | Quem pode | Onde é checada | Falha | Escalada possível | Risco | Correção recomendada |
|---|---|---|---|---|---|---|---|
| - | `SegurarEvent` `Toggle` em um jogador | Não-Civil, com Tool `Segurar` equipada, patente **estritamente superior** ao alvo | S (guard `world.segurar` em sombra): Tool no personagem, alvo Player/NPC válido, não self, vivo, não já segurado, distância ≤ 12, `PATENTE_ORDEM`, cooldown 3 s, hold ≤ 30 s, `Preso` bloqueia dos dois lados | Fechado (rank desconhecido do alvo → nega) | Cliente forja Tool? A Tool é server-side; patente vem do servidor | Mitigado (AM-06) | Alinhar schema 8↔12 e promover a enforcement (AM-34) |
| AUT-08 | Segurar **NPC** | Qualquer militar não-Civil com Tool | S: alvo Model sem Humanoid de jogador - **sem hierarquia** | Fechado para rank desconhecido; aberto para NPC | Um `[Sd]` algema um NPC-General; remove NPC de cena | Baixa | Mesma ordem de patente para NPCs de facção, se existir |

### 2.4 Heist / Joalheria / Kali

| ID | Ação privilegiada | Quem pode | Onde é checada | Falha | Escalada possível | Risco | Correção recomendada |
|---|---|---|---|---|---|---|---|
| - | Iniciar assalto (`MainPrompt`) | Qualquer um que **não** esteja em `militaryTeams` (8 nomes de time) | S: `Triggered` checa `state.isRobberyActive` e time | Aberto para time desconhecido (sem time ≠ militar) | Civil/time desconhecido assalta; militar com time renomeado passa | Média | Autorização por `PermissionService` (`world.heist`) com lista de papéis, não nome de time |
| AUT-09 | Hackear a porta (`hackPrompt`) | Qualquer jogador que alcance o prompt - é **adicionado** a `state.robbers` mesmo sem ter iniciado | S: desafio gerado e comparado no servidor (`heist.hackSubmit`, guard enforced); o prompt não exige ser ladrão | Fechado no resultado; aberto na participação | Terceiro entra no hack e recebe o desafio | Média | Exigir `state.robbers[player.UserId]` e vivo no `hackPrompt.Triggered` |
| AUT-10 | Quebrar vidro (`QuebrarPrompt`) | Qualquer não-militar **depois** que a porta foi hackeada | S: `state.isDoorHacked` + time; sem lista de ladrões | Aberto | Quem não participou pega joias (`Joias` += 1) | Média | Exigir ladrão ativo + rate por jogador |
| AUT-11 | `Heist_BuyJammer` / `Heist_BuyFAL` / `Heist_SellJewels` | Qualquer um a ≤ 35 studs da Kali, com dinheiro/backpack | S: `isNearKali` + saldo + entrega (estorno se falhar); venda lê `Joias` server-side | Fechado para saldo/entrega; **sem recibo/ledger** | Escrita direta em `Player.Economia.Dinheiro`; fora do guard (`AM-32`); sem rate; qualquer mudança futura nesses handlers vira exploit de dinheiro sem rede de proteção | **Alta** (AM-32, EB-02) | `EconomyService.Debit/Credit` com `opId` e recibo; registrar os 3 remotes no guard |
| AUT-12 | Spam dos remotes de compra/venda | Qualquer um próximo | S: sem rate limit | - | Compra repetida de FAL/Jammer (se tiver dinheiro) e criação de clones; venda só uma vez (zera `Joias`) | Baixa | Rate no `ACRateLimiter` |
| - | `Heist_HackSubmit` | Ladrão com desafio ativo | S: guard enforced + `hackChallenge.player == player` + tempo/3 tentativas/string ≤ 32 | Fechado | Não dá para forçar `isDoorHacked` sem o desafio | Mitigado (AM-07) | - |

### 2.5 Gamepasses e perks

| ID | Ação privilegiada | Quem pode | Onde é checada | Falha | Escalada possível | Risco | Correção recomendada |
|---|---|---|---|---|---|---|---|
| - | VIP / 2xDinheiro / Rádio | Dono do gamepass (MarketplaceService) | S: `UserOwnsGamePassAsync` em `pcall`; flag no Player | **Fechado** (erro → flag `false`) | Cliente não escreve a flag; não forja gamepass | Mitigado | - |
| - | Golden AK-47 (VIP) | Dono do VIP | S: `GamepassesService.VIP` entrega no Backpack/StarterGear | Fechado | Arma poderosa entregue por monetização - por desenho | Aceito | - |
| AUT-13 | Tocar qualquer áudio no rádio | Dono do rádio + Tool no personagem | S: flag `Radio`, ID numérico ≤ 20, rate 30 s | Fechado | Qualquer asset numérico (conteúdo impróprio), não só os aprovados | Baixa | Allowlist de IDs ou asset de jogo |

### 2.6 Servidor privado

| ID | Ação privilegiada | Quem pode | Onde é checada | Falha | Escalada possível | Risco | Correção recomendada |
|---|---|---|---|---|---|---|---|
| - | Criar servidor privado (`CreateServer`) | Time existente **fora** de `RestrictedTeams` (`[C] Civil`, `[PR] Praças`, `[GD] Graduados`) | S: `canCreateServer` + config válida (bloqueia se `RestrictedTeams` tem time inexistente) + cooldown 30 s + `trainingInfo.type` do catálogo | **Fechado** (sem time/desconhecido → não) | Nenhuma escrita de Team pelo cliente | Mitigado (AM-29) | Migrar para `world.privateServer` no `PermissionService` |
| AUT-14 | Entrar por código (`JoinServer`) | Qualquer jogador com o código | S: cooldown 30 s; código no MemoryStore (48 h) | Fechado para código inválido | Sem lockout: 1 tentativa a cada 30 s; espaço de 32^8 torna força bruta inviável hoje, mas não há limite de tentativas por conta/IP | Média | Contador de falhas com backoff/lockout temporário |
| AUT-15 | Base da autorização de criação | `Team` (não `Patente`) | S | Fechado | Time e patente podem divergir (ex.: comando admin de team) - quem tem time de oficial cria servidor mesmo com patente baixa | Baixa | Usar a mesma fonte única (`IdentityService`) |

### 2.7 Times e patentes

| ID | Ação privilegiada | Quem pode | Onde é checada | Falha | Escalada possível | Risco | Correção recomendada |
|---|---|---|---|---|---|---|---|
| AUT-16 | Definir patente/time | `LS` pela API externa de patentes | S: `puxapat` via HTTP **sem TLS** (`API_BASE`), com senha compartilhada na URL (`API_PASSWORD`, `<redigido>`); resposta vira `leaderstats.Patente` e `Team` | **Fechado em erro** (falha → `[C]`), **aberto em conteúdo** (resposta arbitrária) | MITM/comprometimento do serviço responde `[Cmdt]` → Tool de prisão, torre, algemar todos abaixo, time OF → criar servidor privado. É a raiz de todas as permissões por patente | **Alta** | HTTPS + API key no header + allowlist de ranks + assinatura da resposta; ideal: `PermissionService` com Policy e `IdentityService` validando |
| AUT-17 | Validar o rank retornado | Qualquer string do `return` da API | S: nenhum schema além de `tostring` | Aberto | Rank desconhecido é gravado como está (segue o time anterior); lista positiva da prisão salva o caso, mas `Team` não | Média | Validar contra o conjunto de ranks de `Policy`; desconhecido → `[C]` |
| - | Dispositivo (M/P/C) | O próprio jogador informa | S: `EnviarDevice` com whitelist `M`/`P`/`C` | Fechado | Só muda ícone - sem privilégio | Aceito | - |
| - | Escrita de `Team` | `LS` e `AdminService` | S apenas | - | Cliente não escreve | Mitigado | Centralizar em `IdentityService.SetTeam` |

### 2.8 Armário

| ID | Ação privilegiada | Quem pode | Onde é checada | Falha | Escalada possível | Risco | Correção recomendada |
|---|---|---|---|---|---|---|---|
| AUT-18 | Equipar/auto-equipar acessório | Não-Civil; catalogado para o próprio time (`Accessories` comum + `AcessoriesBAC/PE/CIE/FE`) | S: `ArmarioEvent` handler; `resolveAccessoryForPlayer` pelo catálogo; debounce 0,5 s; máx. 9 | Fechado (nome fora do catálogo → nega) | Sem guard (`AM-32`); concede `MaxHealth` +15% capacete e +15% colete; não bloqueia `Preso` | Média | Registrar no guard; decidir se o buff vale para preso; schema de string |
| - | Acesso ao catálogo do time | Por `player.Team` | S | Fechado | Se `Team` divergir da patente, ganha acessório de outro time | Baixa | `IdentityService` como fonte única |

### 2.9 Torres

| ID | Ação privilegiada | Quem pode | Onde é checada | Falha | Escalada possível | Risco | Correção recomendada |
|---|---|---|---|---|---|---|---|
| AUT-19 | Configurar/iniciar prova | Qualquer rank **não** na lista negativa de 8 praças | S: `forbiddenRanks` no prompt e no handler; `world.torre` enforced (duração 5..300) | **Aberto** (rank desconhecido ou grafia diferente passa) | Rank renomeado/novo usa a torre; mesma lista é usada como "autorização" de painel | Média (AM-37) | Lista positiva via `PermissionService` (`world.torres`) |
| AUT-20 | Ser "aprovado" na prova | Qualquer personagem que toque `fim-<curso>` com prova ativa | S: `Touched` → `GetPlayerFromCharacter` → insere em `passedPlayers` | Aberto | Não-participante (ou praça) aparece como aprovado; o nome é exibido no painel | Baixa | Só creditar quem iniciou e está no curso |
| AUT-21 | `TorreEvent` `Start` | Jogador que abriu o painel uma vez | S: `courseEditing[plr]` + cooldown 5 s + patente; **sem distância** | Fechado sem `courseEditing` | Depois de abrir o painel, pode iniciar de qualquer lugar até sair do servidor | Baixa | Revalidar distância e limpar `courseEditing` ao fechar a GUI |

### 2.10 Portas físicas e cela

| ID | Ação privilegiada | Quem pode | Onde é checada | Falha | Escalada possível | Risco | Correção recomendada |
|---|---|---|---|---|---|---|---|
| AUT-22 | Abrir porta física (`portaconfig`) | Qualquer Humanoid que toque uma part de um Model com filho `Porta` | S: nenhuma autorização - `Touched` gira o **Model pai** 90° por 2 s | Aberto | Celas: o toque é desligado em runtime pelo `PrisaoServer` (`CanTouch = false`); se ele falhar, qualquer um abre a cela. Joalheria: `Porta.Paredes/Luz` estão `CanTouch = false` hoje, mas a única barreira é a propriedade | Média | Porta = estado do sistema dono; desligar por padrão e só abrir por lógica autorizada; nunca girar o Model inteiro |

### 2.11 Outras ações privilegiadas

| ID | Ação privilegiada | Quem pode | Onde é checada | Falha | Escalada possível | Risco | Correção recomendada |
|---|---|---|---|---|---|---|---|
| AUT-23 | `Drag` de jogador caído | Qualquer jogador com `ACS_Client` | S: alvo precisa estar `Collapsed`; sem patente, distância ou consentimento | Aberto | Ancorar o Torso de outro jogador e arrastá-lo (griefing/kidnap) | Média | Exigir rank/consentimento e distância; rate |
| AUT-24 | `MainMenuEvent` `Play` (respawn) | Qualquer jogador carregado | S: 1× por sessão + debounce 4 s | Fechado ao repetir | Não checa `Preso`/algemado; a prisão re-impõe a cela no respawn | Baixa (AM-18) | Bloquear se preso/algemado/em heist |
| - | `Pix` (`SendPix`) | Qualquer jogador | S: alvo existe e é único, ≠ self, valor inteiro > 0, finito, saldo, cooldown 30 s, taxa 10-30% | Fechado | Escrita direta em `Dinheiro` (não é ledger) - ver EB-02 | Mitigado | Migrar para `EconomyService.Transfer` |
| AUT-25 | Resgatar código | Qualquer jogador | S: código existe, 1× por conta (`UpdateAsync`), rate 30 s | Fechado | A tabela de códigos está em `ReplicatedStorage.CodigosModule` - todos leem todos os códigos (AM-31) | Média | Mover a tabela para server-only ou `EconomyService` |
| - | `RecrutamentoChatGate` | Quem tem a Tool Recrutamento | S: Tool + fala canônica exata + 30 s | Fechado | Não dá para enviar texto livre | Mitigado | - |
| - | `Ok` (sinal do ACS no cliente) | Qualquer cliente | S: `CDA Revision AC` só registra com rate 10 s; **não pune** | - | Cliente pode disparar/silenciar o sinal; não é prova | Aceito (AM-22) | - |
| AUT-26 | `CompraArmaKali` | Qualquer jogador | S: arma do catálogo, saldo, backpack; **sem proximidade** (o heist exige 35 studs para o mesmo NPC) | Fechado para arma inválida | Compra de FAL de qualquer lugar; escrita direta em `Dinheiro`; fora do guard | Média | Mesma checagem de proximidade do heist; `EconomyService` |
| AUT-27 | Consistência Team × Patente | - | Sistemas decidem por fontes diferentes (ver §4) | - | Mesmo jogador autorizado em um sistema e negado em outro | Média | `PermissionService` como fonte única |
| AUT-28 | `AcessId` (RF) | Qualquer cliente | S: só confere que o UserId enviado é o do chamador; devolve o GUID do servidor | Fechado para spoof de outro jogador (kick) | O GUID não é segredo: qualquer cliente o obtém - é usado em checagens de relay | Aceito (AM-10) | Não usar o GUID como autenticação |

## 3. Caminhos de escalada concretos

1. **Patente (AUT-16/17):** a raiz de autorização mais poderosa do jogo é alimentada por uma resposta HTTP externa. Um atacante na rede (HTTP puro) ou com acesso ao serviço devolve `[Cmdt]` → `PrisaoServer` entrega a Tool, `TorreServer` libera tudo, `SegurarService` permite algemar todos abaixo, `Team` vira oficial e `PrivateServerService` libera criação. **Não há revalidação independente** (grupo Roblox, assinatura ou cache assinado). É a escalada de maior impacto.
2. **Admin (AUT-01):** conta de um dos 3 IDs comprometida = kick/ban/team/kill/teleport/speed em qualquer jogador, sem auditoria. O `team` também permite forjar o benefício de time sem tocar na patente.
3. **HD Admin (AUT-04):** conta do owner do lugar comprometida = comandos paralelos fora do `AdminService`, também sem auditoria.
4. **Abuso interno da prisão (AUT-05):** `[Asp]` prende `[Cmdt]`; o cliente não forja nada - o servidor autoriza.
5. **Drag (AUT-23):** qualquer jogador controla o Torso de outro jogador caído.
6. **Torre (AUT-19):** rank com grafia fora da lista negra acessa a torre (fail-open).
7. **Divergência de identidade (AUT-27):** onde a decisão é por `Team` (heist "militar", servidor privado, armário), um jogador com time trocado por admin tem privilégio diferente de onde é por `Patente` (prisão, algema, torre).

O que **não** foi encontrado: nenhum remote aceita patente, time, VIP, admin ou `Preso` vindos do cliente; nenhum `RemoteFunction` devolve a tabela de política; `Preso` e `Joias` só são escritos por scripts de servidor.

## 4. Divergências de decisão (mesma pergunta, regras diferentes)

| Pergunta | Sistema A | Sistema B | Sistema C |
|---|---|---|---|
| "Quem pode prender?" | Prisão: lista positiva de 12 ranks, fail-closed | Segurar: hierarquia estrita, fail-closed | Torre: lista negativa de 8 ranks, fail-open |
| "Quem é militar?" | Heist: 8 nomes de time | Armário: substring do time (BAC/PE/CIE/FE) | `LS`: mapa patente→time |
| "Quem pode criar servidor privado?" | `Team` fora de 3 nomes | - | - |
| "Distância máxima?" | Prisão 15 | Segurar 12 | Kali heist 35 / Kali shop **sem** limite / Torres **sem** limite |
| "Onde a lista de admin mora?" | `AdminService` (S) | `AdminBarClient` (C, cópia) | `HD Admin.Settings` (paralelo) |
| "Preso bloqueia o quê?" | Segurar: sim | Viagem rápida: sim | Armário/respawn: **não** |
| "Rank ou time decide?" | Prisão/algema/torre: `Patente` | Heist/servidor privado/armário: `Team` | Admin: IDs fixos |

## 5. O que já está correto (verificado)

- Escritas de `Team`, `leaderstats`, flags de gamepass, `Preso`, `Joias` e `Dinheiro` são feitas apenas no servidor; o cliente é leitor.
- Gamepasses: falha da consulta ⇒ flag `false` (fail-closed).
- Servidor privado: configuração inválida bloqueia a criação (fail-closed); tipos de treino validados.
- Prisão: lista positiva, distância, LOS, revalidação na confirmação, cela livre, texto filtrado e com cooldown.
- Segurar: Tool, distância, hierarquia fail-closed, cooldown, tempo máximo e exclusão de presos.
- Hack do heist: desafio e comparação no servidor, sob guard enforced.
- Conteúdo de texto: `TextSafety` no admin, prisão, recrutamento, rádio, PIX e códigos.
- `Surrender` agora só afeta o próprio jogador; `Squad` é auto-serviço; o `/acslog` é restrito ao criador/grupo do jogo.

## 6. Prioridades e mapeamento para o EB Core

| Ordem | Item | Permissão futura (`PermissionService`) | Dono |
|---|---|---|---|
| 1 | AUT-16/17 - confiar na API de patente só com HTTPS, assinatura e allowlist | `identity.rank` (Policy) | Equipes 1/2 |
| 2 | AUT-01/02/03 - lista única de admin, remover `GetRankInGroup(0)`, auditar comandos | `admin.commands`, `admin.ban`, `economy.grant` | Equipes 1/2 |
| 3 | AUT-05 - hierarquia na prisão | `world.prisonar` + `Outranks` | Equipe 2 |
| 4 | AUT-11/26 - economia do heist/Kali com recibo e no guard | `world.heist`, `economy.transfer` | Equipes 2/4 |
| 5 | AUT-19/20/21 - torre com lista positiva e distância | `world.torres` | Equipe 2 |
| 6 | AUT-04 - HD Admin restringido/auditado | - (autoridade paralela) | Equipes 1/2 |
| 7 | AUT-22/23 - portas e Drag com dono explícito | `world.*` | Equipe 2 |

Critérios de aceite sugeridos para a matriz (a serem herdados do PERM-01..07 do [[01 - EB Core - Contratos]]): nenhuma decisão de permissão fora de `PermissionService`; toda negação auditada; `Outranks` reproduz a matriz de pares da prisão e do Segurar; nenhum rank desconhecido vira permissão.

## Dependências

- **Módulos/serviços lidos (somente leitura):** `AdminService`, `AdminBarClient`, `PrisaoServer`, `SegurarService`, `TorreServer`, `ViagemRapidaServer`, `MainMenuService`, `HeistJoalheriaV2`, `GamepassesService`, `Gamepasses.Launch`, `radioconfig`, `PrivateServerService`, `PrivateServer.Config`, `ArmarioService`, `LS`, `PatenteService`, `MoneyService`, `KaliShopService`, `CodigosService`, `RecrutamentoChatService`, `BankSystemServer`, `portaconfig`, `ACS_Server`, `HD Admin.Settings`.
- **Dependência externa crítica:** API de patentes (`LS`) - HTTP sem TLS, senha na URL. Se falhar, todos viram Civil (seguro); se for comprometida, todos podem virar `[Cmdt]` (inseguro).

## Integrações

- **Sistemas relacionados:** [[04 - Matriz de Ameaças e Segurança]] (ameaças AM/EB de onde cada AUT deriva) · [[01 - EB Core - Contratos]] (§7.2 `PermissionService`) · [[Autoridade do Servidor]] · [[Modelo de Ameaças]] · [[Vulnerabilidades Potenciais]] · [[Validações]].
- **Como se comunicam:** cada linha `AUT-xx` é insumo da matriz de permissões do `Policy` e dos critérios de aceite `PERM-xx`; as ameaças `AM-xx` continuam donas da exploração técnica.
- **O que acontece se a dependência falhar:** se a API de patente cair, todo mundo vira Civil e nenhuma autorização elevada é concedida (fail-closed). Se o `PermissionService` futuro falhar, o legado continua rodando (migração aditiva do contrato).

## Implementação

- **Regras de negócio confirmadas:** o cliente envia intenção; o servidor decide; identidade (patente/time/gamepass) nunca vem do cliente; toda lista de exceção deve ser positiva.
- **Correções aplicadas nesta rodada:** **nenhuma.** A rodada é somente leitura no Studio e nenhum achado é "trivialmente seguro" de corrigir sem decisão de dono (Equipes 1, 2 e 4) - todos foram documentados com correção proposta.
- **Limitações conhecidas:** auditoria estática, sem playtest; comportamento interno do HD Admin é caixa-preta; a cadeia HTTP da API de patente foi lida, não exercitada.
- **Próxima rodada:** implementar `PermissionService` (Equipe 1) e migrar os consumidores na ordem da §6, com testes de matriz de papéis e de negação.

## Estado

Auditado em 2026-12-16 (Fase 1). A autorização do jogo é **majoritariamente server-side e fail-closed**, mas fragmentada em 5+ fontes de identidade, com um elo externo (API de patente) que carrega o maior poder do jogo. 4 Altas, 13 Médias e 11 Baixas documentadas; nenhuma correção aplicada (rodada somente leitura).

## Rastreabilidade

- `ServerScriptService.AdminService` → `ADMIN_IDS`, `isAdmin`, `ALLOWED_COMMANDS`, `AdminEvent.OnServerEvent`.
- `StarterPlayer.StarterPlayerScripts.AdminBarClient` → cópia de `ADMIN_IDS`, `isAdmin`.
- `ServerScriptService.PrisaoServer` → `OFICIAIS`, `isOficial`, `MAX_PRISON_DISTANCE`, `SolicitarAlvo`, `ConfirmarPrisao`, `darTool`, `PrisaoStore`.
- `ServerScriptService.services.SegurarService` → `PATENTE_ORDEM`, `rankOf`, `isAllowedToGrab`, `handleSegurar`, `MAX_GRAB_DISTANCE`.
- `ServerScriptService.HeistJoalheriaV2` → `militaryTeams`, `isNearKali`, `hackChallenge`, handlers `Heist_BuyJammer/BuyFAL/SellJewels`.
- `ServerScriptService.TorreServer` → `forbiddenRanks`, `courseEditing`, `handleTorre`, `fim.Touched`.
- `ServerScriptService.LS` → `puxapat`, `datime`, `dadivisao`, `API_BASE`, `API_PASSWORD` (`<redigido>`), `Evt_device`.
- `ServerScriptService.services.GamepassesService` → `VIPID`/`MNY2xID`/`RADIOID`, `UserOwnsGamePassAsync`.
- `ServerScriptService.PrivateServerService` → `canCreateServer`, `checkCooldown`, `CreateServerFunc`, `JoinServerFunc`.
- `ServerScriptService.ArmarioService` → `TEAM_FOLDERS`, `resolveAccessoryForPlayer`, `applyBuffs`, `ArmarioEvent.OnServerEvent`.
- `ServerScriptService.KaliShopService` → `compraEvent.OnServerEvent` (sem proximidade).
- `ServerScriptService.portaconfig` → `Touched` sem autorização; `Workspace.PRISAO.CelaN.Porta.CanTouch` desligado em runtime pelo `PrisaoServer`.
- `Workspace.HD Admin.Settings` → `Ranks`, `Groups = {}`, `Gamepasses`, `SaveRank`.
- `ServerScriptService.ACS_Server` → `AccessID` (`AcessId.OnServerInvoke`), `Drag`, `Squad`, `Surrender`, `Grenade`.
- `ReplicatedStorage.Eventos` (22 remotes) e `PrisaoRemotes` (6).

## Links

[[Brief da Operacao]] · [[04 - Matriz de Ameaças e Segurança]] · [[01 - EB Core - Contratos]] · [[Autoridade do Servidor]] · [[Modelo de Ameaças]] · [[Vulnerabilidades Potenciais]] · [[Validações]] · [[Home]]
