---
tags: [eb-evolution, seguranca, anti-cheat, ameacas, fase-1]
status: revalidado
autor: Carla Bastos (Equipe 2 - Segurança e Anti-Exploit)
equipe: [Carla Bastos, Igor Mendonça, Bianca Rocha]
data: 2026-12-16
studio_id: f4086611-5482-4136-b54c-4a6a44edff81
---

# 04 - Matriz de Ameaças e Segurança

> [!info] Papel deste documento
> Revalidação do [[Modelo de Ameaças]] do anti-cheat **já integrado** ao DataModel, em leitura somente no Studio. Atualiza a matriz AM-01..AM-30 (IDs preservados) e registra novos achados (AM-31..AM-39), além dos riscos de projeto da superfície nova do **EB Core** (EB-01..EB-08).
>
> **Nada foi editado no jogo nesta rodada.** Este é o único artefato produzido. Nenhum segredo aparece neste documento: webhooks, URLs de API e afins são citados apenas por nome de variável/campo e marcados como `<redigido>`.

## Identificação

- **Objetivo:** responder, com evidência do DataModel atual, três perguntas: (1) o que o anti-cheat integrado realmente fecha; (2) o que continua exposto; (3) o que o EB Core (ainda inexistente) precisa proteger quando for construído.
- **Estúdio auditado:** `Exército Brasileiro [EB]` - `studio_id f4086611-5482-4136-b54c-4a6a44edff81`, place `121821352024962`, modo **Edit** (nenhum playtest, nenhuma conexão de remotes em runtime).
- **Fontes documentais:** [[Brief da Operacao]] · [[Modelo de Ameaças]] · [[Arquitetura do Anti-Cheat]] · [[Política de Punição]] · [[Validação de Remotes]] · [[Logs e Auditoria]] · [[Detecção no Cliente]] · [[Movimento e Autoridade]] · [[Manual da Equipe]] · [[Vulnerabilidades Potenciais]] · [[Validações]] · [[Autoridade do Servidor]] · [[01 - EB Core - Contratos]] · `game-source/AntiCheat/docs/Registro-de-Remotes.md`.
- **Método:** leitura da árvore do DataModel, contagem de remotes por classe e leitura de trechos de código por consulta Luau somente-leitura (`Source`), sem executar handlers, sem playtest e sem alterar propriedades.

### Convenções

| Conceito | Valores | Significado |
|---|---|---|
| **Confiança** | Confirmado | Visto no DataModel/código nesta rodada |
| | Inferido | Dedução a partir de código/documentação, sem runtime |
| | Desconhecido | Sem evidência suficiente |
| **Status** | **Fechado** | O vetor deixou de existir ou foi corrigido na origem |
| | **Mitigado** | Há controle que fecha o vetor; residual pequeno documentado |
| | **Mitigado parcial** | Controle relevante, mas a brecha ainda é explorável em alguma forma |
| | **Aberto** | Sem controle eficaz |
| | **Aceito** | Risco conhecido e assumido por desenho |
| **Gravidade** | Crítica / Alta / Média / Baixa | Convenção de [[Vulnerabilidades Potenciais]] (ver abaixo) |

Escala de gravidade: **Crítica** compromete o jogo inteiro ou a economia sem pré-requisito; **Alta** é abuso relevante ou bypass de sistema; **Média** tem impacto limitado, exige condição/rank ou afeta a experiência; **Baixa** é bug, resíduo ou risco teórico.

## Resumo executivo

Desde a primeira matriz, o quadro mudou de "anti-cheat inerte" para "anti-cheat de entrada ativo, autoridade de domínio parcial":

1. **O anti-cheat está integrado e não está inerte.** `ServerScriptService.AntiCheat` tem 15 módulos + `ACBootstrap`; o `ACRemoteGuard` é dono de 15 handlers, com **12 remotes em enforcement** e **3 em sombra** (confirmado em `ACRuntime.ENFORCED`). Ele **rejeita** chamadas inválidas e registra evidência; **não pune**.
2. **Os exploits de maior impacto foram endurecidos no próprio handler**, além do guard: `Damage` agora usa dados do servidor, distância de servidor, linha de visão, cadência e teto de modificadores; `DoorEvent` valida a porta, a distância e a chave no servidor e nega o lockpick; `Segurar` exige a Tool, distância, patente superior e tempo máximo; a prisão usa lista positiva de patentes com distância e LOS; o hack do heist é decidido por desafio do servidor.
3. **A matriz perdeu todas as ameaças críticas.** `DEVTEST` foi removido; o hack do heist e o ban por sinal de cliente (`CDA`) deixaram de existir como estavam.
4. **Continuam abertas 5 ameaças altas** - autoridade de movimento (Server Authority ainda `Automatic`), autoridade de combate completa, auditoria administrativa e cobertura incompleta do guard na economia.
5. **O EB Core ainda não existe no DataModel** (confirmado). O contrato da Equipe 1 prevê `PermissionService`, `DataService`, `EconomyService`, `AuditService`, `IdentityService`, `InterfaceService`, `NotificationService` e `EventService`; esta matriz define o que cada um não pode deixar escapar e como se conecta ao anti-cheat.

Contagem final: **0 Críticas · 5 Altas · 16 Médias · 13 Baixas · 5 Fechadas/Aceitas/Não reproduzidas** (39 ameaças AM).

## 1. Revalidação do modelo de ameaças com o anti-cheat integrado

### 1.1 O que está realmente ligado (confirmado no Studio)

| Estado | Quantidade | Chaves |
|---|---|---|
| Registrado no guard | 16 | as 15 ligadas + `remote.loadingFinished` |
| Conectado (`bound`) | 15 | todas exceto `remote.loadingFinished` |
| **Enforcement** (rejeita) | **12** | `acs.stance`, `acs.svFlash`, `acs.svLaser`, `acs.whizz`, `acs.suppression`, `acs.equip`, `acs.hitEffect`, `acs.serverBullet`, `heist.hackSubmit`, `world.torre`, `world.viagemRapida`, `acs.refil` |
| **Sombra** (valida e registra, não bloqueia) | **3** | `acs.damage`, `acs.doorEvent`, `world.segurar` |
| Fora do wiring | 1 | `remote.loadingFinished` |

Flags do bootstrap confirmadas: `ENABLED = true`, `ENABLE_MOVEMENT = true`, `ENABLE_GUARD = true`, `ENABLE_ENGINE = true`, `ENABLE_SIGNALS = true` e **`ENFORCE = false`** (a flag global é sombra; o enforcement efetivo é por remote, via `ACRuntime.ENFORCED`).

Leitura: o enforcement ligado é para remotes cujo **payload legítimo é conhecido e limitado** - relays visuais, postura, equipamento, bounds de supressão/whizz, duração de torre, destino de viagem rápida e o honeypot `Refil`. Os três remotes sensíveis ficam em sombra de propósito, porque schema sozinho não fecharia o vetor e poderia negar gameplay legítimo:

- **`acs.damage`** - o schema valida forma, mas a autoridade de combate (raycast, LOS, zona, cadência) tem de estar ativa; o handler já faz parte disso inline (§1.3).
- **`acs.doorEvent`** - falta confirmar que toda porta interativa está sob `ACS_WorkSpace.Doors`; o schema usa `instanceIn(doorsFolder)` quando o container é passado.
- **`world.segurar`** - o schema limita a 8 studs, mas o handler permite 12 (AM-34); promover agora bloquearia apreensão legítima entre 8 e 12 studs.

### 1.2 Modelo de ameaças revalidado

O modelo continua válido nos ativos (AT-01..AT-11) e atores (AC-01..AC-07), com três atualizações:

1. **Capacidade do atacante casual caiu** para o que não é coberto por schema/contexto: ele ainda consegue aimbot/silent aim, movement cheats, e chamar remotes não registrados (AM-32). O "kill all de qualquer lugar" deixou de ser trivial (AM-01/02).
2. **O ator insider (AC-05) ganhou peso relativo**: é a ameaça menos endereçada, porque HD Admin continua sendo autoridade paralela em `Workspace` e não há auditoria persistente de comandos (AM-12, AM-21).
3. **Surgiu um ator "alvo de erro do próprio AC"**: um jogador legítimo que pode ser negado por schema desalinhado (AM-34), expulso por caminho legado se o guard for desligado (AM-38), ou bloqueado por porta/container não catalogado. A regra do time continua: sinal não é veredito e rollback do guard não pode piorar o jogo - hoje pode (§AM-38).

### 1.3 O que mudou de fato no código (evidência desta rodada)

| Domínio | Antes | Agora (linhas confirmadas) |
|---|---|---|
| Dano | Vítima, membro, distância e `ModTable` do cliente; dano ilimitado | `ACS_Server` 368-384: distância calculada no servidor, alcance por tipo (arma 1500 / melee 15), LOS por raycast, bucket de dano, cadência por `ShootRate`, `ModTable` limitado a `MAX_DAMAGE_MOD = 1.25`, `WeaponData` trocada pela `ACS_Settings` do servidor, zona normalizada |
| Portas | Qualquer porta, modo e chave do cliente | `ACS_Server` 823-875: `isValidDoor` (estrutura Model/Door/Hinge), distância ≤ 12, rate limit, chave resolvida por `RequiresKey` do servidor, modo 4 (lockpick) negado |
| Segurar | Qualquer jogador imobiliza qualquer um | `SegurarService` 183-235: Tool `Segurar` equipada, alvo Player (ou Model de NPC), distância ≤ 12, patente estritamente superior, cooldown de 3 s, hold máximo de 30 s, preso não é algemado |
| Prisão | `Model` arbitrário, sem distância | `PrisaoServer` 297-329: só Player ou Model com Humanoid; personagem de jogador nunca pelo ramo Model; distância ≤ 15; LOS; lista **positiva** de patentes (22-51) |
| Heist hack | Cliente manda `success` booleano | `HeistJoalheriaV2` 272-296: desafio gerado no servidor, cliente manda tentativa string, comparação/tempo/tentativas no servidor; guard em enforcement |
| Ban por sinal de cliente | `CDA Revision AC` ban (quebrado) | `CDA` agora só registra `Eventos.Ok` com rate limit de 10 s; nenhuma punição |
| Economia | `SetAsync` concorrente entre 2 escritores | `Economia` com `UpdateAsync` + session lock (`__sessionLock`, `jobId`, validade 300 s, estado por sessão); `CodigosService` não escreve mais `PlayerData` (comentário de escritor único) |
| Honeypots | `Breach`/`Refil` expulsavam legítimos | `Breach` devolve `nil`; `Refil` é honeypot do guard (sempre rejeita, enforced) |
| PIX | `NaN` passava | `MoneyService.SendPix` 44-46: rejeita NaN/±inf |

### 1.4 Limitações estruturais do guard (valem para todos os AM)

- **Um dono por remote:** o guard substitui o `OnServerEvent`/`OnServerInvoke`. Um script que se conecte diretamente ao mesmo remote contorna o guard; por isso `LoadingFinished` (dois handlers independentes) ficou fora (AM-33).
- **Cobertura parcial:** 15 de 38 handlers de entrada estão no guard (AM-32). O que não está registrado não é validado.
- **Não pune por desenho:** rejeita e emite evidência; a decisão é humana (`ACDecisionEngine`/`ACReviewQueue`). Isso é correto, mas significa que nenhuma ameaça é "fechada" só pelo guard.
- **Evidência dependente de persistência:** se o store de evidência falhar, o guard continua rejeitando, mas a trilha se perde; nenhuma punição depende dela hoje.
- **Não substitui autoridade de domínio:** sem `ACCombatGuard`/`ACWorldGuard`/`ACEconomyLedger`/`ACDataIntegrity` (ausentes do DataModel), a autoridade vive (ou não) nos handlers legados.

### 1.5 Módulos da arquitetura presentes × ausentes

| Camada | Presente no DataModel | Ausente |
|---|---|---|
| L1 - entrada | `ACValidate`, `ACRateLimiter`, `ACRemoteGuard`, `ACRemoteRegistry`, `ACRuntime` | - |
| L2 - autoridade | `ACMovement` | `ACCombatGuard`, `ACWorldGuard`, `ACEconomyLedger`, `ACDataIntegrity`, `ACPhysicsOwnership` |
| L3 - detecção | `ACEventBus` | `ACInvariants`, `ACCanary` |
| L4 - correlação | `ACEvidence` | `ACSuspicionScorer` |
| L5 - decisão | `ACDecisionEngine` | `ACActionExecutor` |
| L6 - auditoria | `ACAuditLog`, `ACReviewQueue`, `ACMetrics` | - |
| Transversal | `ACConfig`, `ACBootstrap` | `ACTypes` |
| Cliente (advisory) | - | `ACClientAdvisory`, `ACClientSignalReceiver` (o `ACSignalReceiver` existe no servidor) |

Consequência: a detecção client-side (AM-26) e a correlação automática ainda não existem; a defesa atual é entrada validada + autoridade inline nos handlers mais críticos.

## 2. Auditoria do DataModel atual (somente leitura)

| Métrica | Valor confirmado |
|---|---|
| Remotes no Edit | **51** = 47 `RemoteEvent` + 4 `RemoteFunction` (inalterado desde o censo anterior) |
| Handlers de entrada (cliente→servidor) | ~38 (11 ACS + 3 prisão + 4 heist + torre/viagem/menu/armário/admin/rádio/device/squad/etc.) |
| Handlers no guard | 15 (12 enforcement, 3 sombra) |
| `UnreliableRemoteEvent` | 0 |
| `Workspace.AuthorityMode` | `Enum.AuthorityMode.Automatic` (movimento do cliente) |
| `Workspace.StreamingEnabled` | `true` |
| HD Admin | presente em `Workspace` (replicado ao cliente) |
| EB Core | **ausente** do DataModel |
| AntiCheat | `ServerScriptService.AntiCheat` = `ACBootstrap` + `src` com 15 módulos |

Remotes com guard, por dono: `ACS_Server` (11: Damage, DoorEvent, Equip, Stance, Whizz, Suppression, HitEffect, ServerBullet, SVLaser, SVFlash, Refil), `SegurarService` (1), `HeistJoalheriaV2` (1), `TorreServer` (1), `ViagemRapidaServer` (1). `LoadingFinished` está registrado, mas fora do wiring.

Sem guard hoje (principais): `Grenade`, `Atirar`, `GunStance`, `Surrender`, `HeadRot`, `Drag`, `Squad`, `AcessId` (RF), `Breach` (RF), `Check` (RF), `Ok`, `ID`, `ArmarioEvent`, `AdminEvent`, `MainMenuEvent`, `RadioAction`, `EnviarDevice`, `PrisaoRemotes.SolicitarAlvo/ConfirmarPrisao/CancelarPrisao`, `Heist_BuyJammer`, `Heist_BuyFAL`, `Heist_SellJewels`, `Heist_HackStart` (saída), `LoadingFinished`. Destes, os de economia e os de prisão são os mais relevantes (AM-32).

Observação de divergência doc×código: o vault descrevia `PrisaoServer` procurando `workspace.CelaN`; o código atual usa `Workspace.PRISAO.CelaN` com fallback (Mitigado - o modelo antigo está desatualizado nesse ponto).

## 3. Superfície nova: o que o EB Core deverá proteger

O EB Core **não existe no DataModel** (confirmado por varredura). O contrato [[01 - EB Core - Contratos]] define 8 serviços. Do ponto de vista da segurança, cada um cria um ativo novo que precisa de dono único, validação e auditoria:

| Serviço | Ativo protegido | O que não pode acontecer | Requisito mínimo de segurança |
|---|---|---|---|
| `PermissionService` | AT-08 (poder administrativo), AT-02 (patente) | Lista de admin duplicada; cliente decidir permissão; `GetRankInGroup(0)`; snapshot vazar Policy | `Policy` server-only; snapshot só com permissões do próprio jogador; grant/revoke auditados; negação por padrão; `Outranks` reproduz o que Segurar/Prisão fazem hoje |
| `DataService` | AT-09 (persistência), AT-01 (dinheiro) | Dois escritores por chave; leitura falha virar "vazio" e sobrescrever; migração perder dados | Escritor único por chave; session lock (herdar o algoritmo já provado em `Economia`); `UpdateAsync`; `__imported` por namespace; nenhum `GetDataStore` fora dele |
| `EconomyService` | AT-01 (dinheiro) | Escrita direta no espelho `Dinheiro`; operação sem recibo; saldo negativo/wrap Int32; `2xMoney` em fonte indevida | Ledger com recibo e `opId` idempotente; invariante do espelho (`IllegalWrite`); cap `2^31-1`; multiplicação só em fontes `multipliable` |
| `IdentityService` | AT-02 (patente/time) | API externa lenta travar o loading; valor desconhecido virar permissão; cliente escrever team/leaderstats | Timeout duro com fallback `[C] Civil`; nenhum write fora do serviço; rank de grupo real via Policy (nunca grupo 0) |
| `InterfaceService` | Integridade de UI/fishing | Cliente abrir tela por conta própria; payload arbitrário; remote novo fora do guard | Só servidor abre tela; payload primitivo com schema; `UICommand`/`UIAction`/`PermissionSnapshot` registrados no `ACRemoteRegistry` |
| `NotificationService` | Abuso de mensagens | Texto do jogador virar notificação; flood | Templates do servidor; dedupe; limite por minuto; nenhum remote aceita texto livre |
| `AuditService` | AT-08, AT-09 | Segredo/PII no log; log sem redação; duas instâncias de `ACAuditLog` | Reutiliza `ACEvidence`/`ACAuditLog` (instância única); allowlist de campos; retenção e RTBF |
| `EventService` | Barramento de domínio | Virar segundo barramento de segurança; handler cedendo thread | Ponte unidirecional `AntiCheatBridge`; `ACEventBus` continua dono de `SecurityEvent` |

### 3.1 Riscos de projeto do EB Core (EB-xx)

Estes não são vulnerabilidades do DataModel de hoje (o EB Core não existe); são riscos que o desenho precisa responder antes da implementação.

| ID | Risco | Gravidade de projeto | Mitigação no contrato | O que a Equipe 2 acrescenta |
|---|---|---|---|---|
| EB-01 | `PermissionService` concentra todos os poderes: um bug de resolução vira admin ou nega todo mundo | Alta | Policy server-only, negação por padrão, snapshot | Teste de matriz de papéis + auditoria de toda concessão; `Grant` nunca silencioso; revisão de mudança de Policy como código de produção |
| EB-02 | `EconomyService` convive com o espelho legado `Dinheiro`; script legado pode escrever direto | Alta | Invariante `Economy.IllegalWrite`, reversão | Grep gate `ECO-01` deve incluir o ACS/heist/Kali/códigos, não só o EB Core |
| EB-03 | Migração de `PlayerData`/`CodigosUsados_v1`/`AutoEquip_v2`/`PrisaoEB_v1` para `DataService` abre janela de duplo escritor | Alta | Stores antigos só leitura, `__imported` | Rodar com `Economia` e `DataService` em modo sombra antes do corte; teste de dois servidores na mesma conta |
| EB-04 | `IdentityService` depende da API externa de patente; cache velho ou resposta estranha vira permissão | Média | Timeout, fallback Civil, Policy | Fail-closed sempre; nenhuma permissão derivada de patente fora da Policy; logar divergência API×cache |
| EB-05 | `InterfaceService` vira canal de phishing/abertura indevida se o cliente puder pedir tela | Média | Só servidor abre, schema de payload | Revisar todo `RegisterScreen` com permissão explícita; nenhuma tela sensível com `permission = nil` |
| EB-06 | `AuditService` registrar dado demais (segredo, chat, PII) ou de menos (decisões) | Média | Allowlist, redação, retenção | Revisão de schema de log com a checklist de [[Logs e Auditoria]] §4.3; teste de redação antes do ban |
| EB-07 | Remotes novos do EB Core (`eb.*`) nascem fora do `ACRemoteRegistry` | Alta | O contrato manda registrar via `ACRuntime` | Gate: nenhum remote novo sem schema + rate + contexto; revisão da Equipe 2 no PR |
| EB-08 | HD Admin continua autoridade paralela e não auditada | Média | Documentado como paralelo | Ou restringir a comandos de conveniência, ou integrar por API pública confirmada; nunca duas fontes de verdade de ban |

### 3.2 Contratos entre o EB Core e o anti-cheat

- `Integrations.AntiCheatBridge` é o **único** ponto de contato: `EB Core -> AntiCheat` (via `ACGrants`/`ACEventBus`) e `AntiCheat -> AuditService` (eventos de segurança).
- `PermissionService` alimenta `ACGrants.setTrusted` (admin) por evento, nunca duplicando a tabela de grants.
- `EconomyService` publica eventos de domínio; o anti-cheat pontua a partir deles - **não** cria um segundo ledger (regra 12 do contrato).
- `DataService` é o dono da integridade de escrita; o anti-cheat consome conflitos - **não** cria um segundo `ACDataIntegrity` (regra 13).
- `AuditService` instancia o `ACAuditLog` **uma única vez**; o anti-cheat não instancia outra (regra 14).

## 4. Matriz de ameaças revalidada

> IDs AM-01..AM-30 preservados do [[Modelo de Ameaças]]; AM-31..AM-39 são novos desta rodada. "Gravidade" é o risco **residual** após os controles confirmados. Evidência = caminho do script + linha/trecho ou consulta.

### 4.1 Altas

| ID | Ameaça | Status | Evidência desta rodada | Correção proposta |
|---|---|---|---|---|
| **AM-01** | Dano de combate decidido pelo cliente (matar qualquer Humanoid) | **Mitigado parcial** | `ACS_Server` 368-384: distância/LOS/cadência/clamp no servidor; `acs.damage` em **sombra** (schema só valida forma); vítima, membro e zona ainda vêm do cliente | `ACCombatGuard`: raycast da arma, zona derivada do `HitPart`, limite de alcance por arma real, promoção do `acs.damage` só depois. Dono: Equipe 2 |
| **AM-02** | `ModTable`/campos de `WeaponData` fora do `secureSettings` | **Mitigado parcial** | `MAX_DAMAGE_MOD = 1.25` em `ACS_Server` 184/379-380; `serverData` da `ACS_Settings` do servidor; zona 1/2/3 ainda escolhida pelo cliente (382-383) | Idem AM-01; descartar `SKP_4` do cliente e derivar zona do hit real |
| **AM-08** | Movimento sem autoridade de servidor (speed, fly, teleport, noclip) | **Aberto** | `Workspace.AuthorityMode = Automatic` (consulta); `ACMovement` existe mas está em sombra global, sem grants dos sistemas legítimos; nenhum remote de movimento no `ENFORCED` | Server Authority (`AuthorityMode = Server`) como destino; validador por amostragem com grants ([[Movimento e Autoridade]]) enquanto isso. Dono: Equipe 2 |
| **AM-12** | Insider/admin abusivo ou conta de admin comprometida; ban sem auditoria | **Aberto** | `AdminService` só tem `isAdmin` (IDs fixos + `GetRankInGroup(0)` morto); `HD Admin` ainda em `Workspace`; `ACAuditLog` não recebe comandos de admin | `AuditService` registra todo comando autorizado/negado; ban com duplo revisor; revisar HD Admin. Dono: Equipes 1/2 |
| **AM-32** | Cobertura do guard incompleta: ~38 handlers de entrada, 15 no guard; economia e relays ficam fora | **Aberto** | `ACRemoteRegistry` tem 16 chaves; fora dele: `Grenade`, `Atirar`, `GunStance`, `Surrender`, `HeadRot`, `Drag`, `Squad`, `AcessId`, `Breach`, `Check`, `Ok`, `ID`, `ArmarioEvent`, `AdminEvent`, `MainMenuEvent`, `RadioAction`, `EnviarDevice`, `PrisaoRemotes.*`, `Heist_BuyJammer/BuyFAL/SellJewels`, `LoadingFinished` | Registrar os 38 com schema+rate+contexto em modo sombra; prioridade para economia (recibos) e prisão. Dono: Equipe 2 |

### 4.2 Médias

| ID | Ameaça | Status | Evidência desta rodada | Correção proposta |
|---|---|---|---|---|
| **AM-04** | Persistência sem lock → perda/duplicação de dinheiro | **Mitigado parcial** | `Economia`: `UpdateAsync` + `__sessionLock` (`jobId`, 300 s, estado por sessão); `CodigosService` não escreve mais `PlayerData`. Residual em AM-35 | `DataService` do EB Core absorve todos os namespaces; um escritor por chave |
| **AM-11** | Credenciais de API embutidas em script de servidor (`LS`); webhooks externos sem política de rotação | **Mitigado parcial** | Varredura atual: **0** scripts replicados com caminho de webhook; `PrivateServer.Config` **não** tem webhook (a única URL literal é `Config.AvatarUrlTemplate` em `www.roblox.com`, público); `ServerSecrets` usado por 5 scripts de servidor. Residual: `LS` tem `API_BASE`/`API_PASSWORD` embutidos (valores redigidos) e não referencia `ServerSecrets` | Migrar as credenciais do `LS` para `ServerSecrets`/`HttpService:GetSecret` e rotacionar; gate de revisão impedindo webhook em `ReplicatedStorage`. Dono: Equipes 1/2 |
| **AM-13** | Anti-cheat inerte | **Mitigado parcial** | 16 módulos + bootstrap; 12 enforcement. Ainda faltam guards de autoridade, invariantes, scorer, executor e advisory | Completar L2-L5 conforme [[Arquitetura do Anti-Cheat]] |
| **AM-14** | Patente externa vira permissão por lista de exclusão (fail-open) | **Mitigado parcial** | Prisão: lista **positiva** (22-35) e `isOficial`; Segurar: `PATENTE_ORDEM` fail-closed (167-177). Torre continua blacklist (AM-37) | `PermissionService` como fonte única |
| **AM-15** | Cadência/munição não controladas no servidor | **Mitigado parcial** | Cadência por `ShootRate` em `ACS_Server` 374-377; consumo de munição não validado no servidor (não alterado) | Validar munição/recarga no servidor; rate no schema |
| **AM-19** | Granada com CFrame/impulso do cliente → DoS de física | **Aberto** | `Grenade` **não** está entre as 16 chaves registradas; handler mantém CFrame/LookVector/Power sem limites | Registrar `acs.grenade` com CFrame ≤ 25 studs, direção unitária, Power 0..150; clamp no handler |
| **AM-21** | HD Admin replicado em `Workspace`, não auditável | **Aberto** | `Workspace:FindFirstChild("HD Admin") ~= nil` (consulta) | Mover para `ServerScriptService`; reduzir a comandos de conveniência; auditoria se houver API pública |
| **AM-24** | Dados de jogador para Discord via proxy externo | **Aberto** | `services.KillLogService` usa `ServerSecrets` para webhook (continua externo) | Minimizar PII, canal interno autenticado, retenção definida |
| **AM-26** | Aimbot/ESP/auto-aim | **Aberto** | Nenhum `ACClientAdvisory`/`ACClientSignalReceiver` no DataModel; ESP não é detectável no servidor | Validação de acerto no servidor (AM-01) limita o pior uso; advisory com peso N0 quando existir |
| **AM-31** | `CodigosModule` replicado ainda expõe códigos resgatáveis | **Aberto** | `ReplicatedStorage.CodigosModule`: 71 linhas, **3 entradas de código** (o `DEVTEST` foi removido, mas a tabela continua replicada) | Mover a tabela para server-only ou para `EconomyService` (`Credit(..., "Code")`) |
| **AM-33** | `LoadingFinished` fora do guard, com dois handlers e sem rate | **Aberto** | `remote.loadingFinished` registrado porém não conectado; `PatenteService` e `GamepassesService` conectam no mesmo remote | Consolidar o handler e então envolver pelo guard (1/5 s, `maxArgs 0`, exigir personagem) |
| **AM-34** | Schema do `world.segurar` (8 studs) desalinhado do handler (12 studs) | **Aberto** | `ACRemoteRegistry` `near(player, character, 8)`; `SegurarService.MAX_GRAB_DISTANCE = 12`; o próprio Registro pendente de alinhamento | Alinhar para 12 (ou reduzir o handler) antes de promover a enforcement |
| **AM-35** | Persistência residual fora do lock: `PrisaoEB_v1` e `AutoEquip_v2` com `SetAsync` | **Aberto** | `PrisaoServer`: `PrisaoStore:SetAsync` (fila por jogador, sem `UpdateAsync`/session lock); `ArmarioService`: `autoEquipStore:SetAsync` | Migrar para `DataService` (namespaces `prison`/`autoEquip`) com lock |
| **AM-36** | Lista de admins duplicada no cliente e checagem de grupo morta no servidor | **Aberto** | `AdminBarClient`: 2 linhas com `ADMIN_IDS`; `AdminService`: `GetRankInGroup(0) >= 200` | `PermissionService` + snapshot; remover lista local e grupo 0 |
| **AM-37** | `TorreServer` autoriza por lista **negativa** de patente (fail-open) | **Aberto** | `TorreServer` 15/66-67/168-169: `forbiddenRanks[pat.Value]` | Migrar para `world.torres` do `PermissionService` (lista positiva) |
| **AM-39** | ProximityPrompts sem rechecagem completa no servidor | **Aberto** | Heist `MainPrompt.Triggered` (205-210) checa estado/time mas não distância/cooldown; `hackPrompt` (259-265) cria o desafio; `TorreServer` 63-67 checa só patente | Revalidar `Enabled`, distância, vivo e cooldown em todo prompt acionável (heist, torre, Kali, banco) |

### 4.3 Baixas

| ID | Ameaça | Status | Evidência desta rodada | Correção proposta |
|---|---|---|---|---|
| **AM-05** | `DoorEvent` abre/destranca qualquer porta | **Mitigado parcial** | `isValidDoor` 823-833, distância ≤ 12, rate limit, chave do servidor, modo 4 negado (870-872); guard em sombra | Restringir a porta ao container de portas do ACS; promover a enforcement após o censo |
| **AM-06** | `SegurarEvent` imobiliza qualquer jogador/NPC | **Mitigado** | `SegurarService` 183-235: Tool, distância, patente superior, 30 s, cooldown, preso excluído | Alinhar schema (AM-34) e promover |
| **AM-09** | Prisão aceita `Model` arbitrário e prende sem distância/LOS | **Mitigado** | `PrisaoServer` 297-329: distância 15, LOS, personagem de jogador excluído do ramo Model, Humanoid exigido; lista positiva | Residual: NPC ainda pode ser teleportado/travado por oficial; remover ramo Model se não for necessário ao RP |
| **AM-16** | Honeypots expulsam caminho legítimo | **Mitigado** | `Breach` devolve `nil` (908-912); `Refil` é honeypot do guard (enforced) - o cliente só escuta `OnClientEvent`, não dispara | Residual em AM-38 |
| **AM-17** | `Whizz`/`Suppression` sem validação → assédio direcionado | **Mitigado parcial** | Enforcement: `Whizz` vítima `Player` (5/s); `Suppression` vítima Player, modo 1, intensidade 0..1, tempo 0..5 (5/s) | Exigir reciprocidade (quem suprime também está em combate) ou distância; rate mais baixo |
| **AM-18** | `MainMenuEvent` força respawn a cada 4 s | **Mitigado** | `MainMenuService` 16-30: `playerPlayed` limita a **uma** recarga por sessão + debounce de 4 s | Bloquear se preso/algemado/heist |
| **AM-20** | `Equip` aplica `Settings`/`Anim` do cliente | **Mitigado parcial** | `acs.equip` enforced: tabelas limitadas (96/4 e 48/2), CFrames de animação ≤ 50 studs; o handler ainda carrega attachments a partir do `Settings` do cliente | Usar `ACS_Settings` do servidor para attachments |
| **AM-23** | Evasão de ban por conta alternativa | **Aberto** | `AdminService` usa `Players:BanAsync` por UserId; `ExcludeAltAccounts` não verificado | Confirmar `ExcludeAltAccounts = false` e revisão humana da alt |
| **AM-25** | Relay `HitEffect` destrói portas/vidros na visão de todos | **Mitigado parcial** | Enforcement: `HitPart` precisa ser `BasePart` em `Workspace`, ≤ 1000 studs do atacante; handler repassa `{CanBreachDoor = false}` (409) | Confirmar no cliente que `CanBreachDoor=false` não destrói; limitar a 150 studs |
| **AM-27** | `Surrender` limpa rendição de outro jogador | **Aberto** | `Surrender` não está entre as 16 chaves registradas | Registrar schema (`Victim` Player? opcional, 1/s) ou só a própria rendição |
| **AM-28** | `HeadRot` órfão: relay de CFrame sem emissor legítimo | **Aberto** | `HeadRot` não está entre as 16 chaves registradas | Desconectar o remote ou validar CFrame finito a 10/s |
| **AM-30** | Gamepass 2x Dinheiro sem efeito | **Não revalidado** | Apenas `Gamepasses.Launch` cita `Money2x`; o efeito não foi comprovado nesta rodada | Equipe 4 valida a entrega do gamepass |
| **AM-38** | Kill switch do guard reativa kicks/honeypots legados | **Aberto** | `ACBootstrap ENABLED/ENABLE_GUARD` podem ser desligados; com guard off, `Refil` volta ao kick e `Damage` mantém `:kick("Exploit Protocol")` em 387-395 | Remover os kicks legados ou convertê-los em evidência antes de qualquer rollback |

### 4.4 Fechadas, aceitas ou não reproduzidas

| ID | Ameaça | Status | Evidência desta rodada |
|---|---|---|---|
| **AM-03** | `DEVTEST` = 1e9 resgatável | **Fechado** | `ReplicatedStorage.CodigosModule` só contém o comentário "DEVTEST removido na Rodada 2 (Seguranca)". Residual de exposição de códigos em AM-31 |
| **AM-07** | Resultado do hack do heist vem do cliente | **Fechado** | `HeistJoalheriaV2` 272-296: desafio/word/comparação no servidor; guard enforced |
| **AM-10** | GUID do ACS não é segredo | **Aceito** | O handshake continua existindo, mas o `Damage` agora não depende dele como única checagem (autoridade inline + guard) |
| **AM-22** | `CDA Revision AC`: ban por sinal de cliente | **Fechado** | `CDA` só registra `Eventos.Ok` com rate limit de 10 s; nenhuma punição |
| **AM-29** | Restrição de servidor privado com nome de time errado | **Não reproduzido** | `PrivateServer.Config` tem `RestrictedTeams`, mas nenhuma ocorrência de `[Gd]` foi encontrada na varredura. Confirmar com a Equipe 4 |

### 4.5 Contagem e comparação

| Gravidade | Rodada anterior (modelo original) | Agora | Delta |
|---|---|---|---|
| Crítica | 4 (AM-01..04) | **0** | -4 |
| Alta | 11 | **5** | -6 |
| Média | 11 | **16** | +5 (novos AM-31..39 + AM-11 rebaixada) |
| Baixa | 4 | **13** | +9 (fechamentos viraram residuais e novos entram) |
| Fechada/Aceita/Não reproduzida | 0 | **5** | +5 |

Leitura: as críticas foram eliminadas ou rebaixadas; o número de médias/baixas cresce porque o escopo cresceu (o anti-cheat em si e o EB Core passaram a ser auditados) e porque o que era "crítico" virou "parcial com residual" - exatamente o efeito esperado de um controle em camadas.

## 5. O que está mitigado hoje (verificado)

| Área | Controle | Evidência |
|---|---|---|
| Código de teste com 1e9 | Removido | `CodigosModule` (só comentário) |
| Hack do heist | Desafio no servidor + guard | `HeistJoalheriaV2` 272-296 |
| Ban por sinal de cliente | Desativado (log only) | `CDA Revision AC` |
| Roubo de dano em massa | Alcance/LOS/cadência/clamp/tabela do servidor | `ACS_Server` 368-384 |
| Porta destrancada por qualquer um | Validação de porta, distância, chave do servidor, lockpick negado | `ACS_Server` 823-875 |
| Sequestro via Segurar | Tool, distância, patente, tempo, cooldown | `SegurarService` 183-235 |
| Prisão à distância/Model arbitrário | Distância 15 + LOS + lista positiva + Model só NPC | `PrisaoServer` 22-51, 297-329 |
| Corrida de save do dinheiro | `UpdateAsync` + session lock | `Economia` 5-91 |
| PIX com NaN/∞ | Rejeição explícita | `MoneyService` 44-46 |
| Webhook replicado | Removido de `ReplicatedStorage`; webhooks server-side via `ServerSecrets` | Varredura: 0 scripts replicados com `/api/webhooks`; `PrivateServerService` usa `ServerSecrets` |
| Honeypot que expulsava legítimo | `Breach` inócuo; `Refil` só rejeita | `ACS_Server` 908-912; `ACRuntime.ENFORCED` |
| Relays de efeito com bounds | Schema enforced (tabelas, vetores, vítima Player, tempo/intensidade) | `ACRemoteRegistry` 332-422 |
| Respawn spam pelo menu | 1× por sessão + debounce | `MainMenuService` 16-30 |
| Duração de torre | Inteiro 5..300 + rate | `ACRemoteRegistry` 460-475 |
| Destino de viagem rápida | Allowlist do servidor | `ACRemoteRegistry` 478-497 |

## 6. Prioridades da Equipe 2 (fase 1)

| Ordem | Item | Por quê | Dono |
|---|---|---|---|
| 1 | Fechar `acs.damage` com autoridade de combate (`ACCombatGuard`) | AM-01/02 é a ameaça mais direta ao AT-06 | Equipe 2 |
| 2 | Registrar os remotes restantes (economia e prisão primeiro) | AM-32: superfície sem validação | Equipe 2 |
| 3 | Alinhar `world.segurar` 8↔12 e promover portas/segurar | AM-34/05/06: evitar bloqueio legítimo ao ligar enforcement | Equipe 2 |
| 4 | Auditoria de comandos de admin no `AuditService` | AM-12: insider é o ator menos coberto | Equipes 1/2 |
| 5 | Migrar as credenciais do `LS` para `ServerSecrets` e rotacionar | AM-11: segredo embutido exige publicação para trocar | Equipes 1/2 |
| 6 | `AuthorityMode = Server` como spike separado | AM-08 é estrutural; validador por amostragem é interino | Equipe 2 |
| 7 | Gates de revisão para `eb.*` (EB-07) | O EB Core não pode nascer fora do guard | Equipes 1/2/12 |

## Dependências

- **Módulos utilizados (leitura):** `AntiCheat.src` (`ACRuntime`, `ACRemoteRegistry`, `ACRemoteGuard`), `ServerSecrets`, `TextSafety`.
- **Sistemas auditados:** `ACS_Server`, `services.SegurarService`, `PrisaoServer`, `HeistJoalheriaV2`, `TorreServer`, `ViagemRapidaServer`, `MainMenuService`, `AdminService`, `AdminBarClient`, `CDA Revision AC`, `Economia`, `CodigosService`, `MoneyService`, `ArmarioService`, `PrivateServerService`, `LS`, `ReplicatedStorage.CodigosModule`, `ReplicatedStorage.PrivateServer.Config`.
- **Dados consumidos:** árvore do DataModel, fontes de scripts por leitura, contagens de remotes, `ACRuntime.ENFORCED`, flags do bootstrap.

## Integrações

- **Sistemas relacionados:** [[Modelo de Ameaças]] · [[Arquitetura do Anti-Cheat]] · [[Política de Punição]] · [[Validação de Remotes]] · [[Logs e Auditoria]] · [[Detecção no Cliente]] · [[Movimento e Autoridade]] · [[01 - EB Core - Contratos]] · [[Vulnerabilidades Potenciais]] · [[Validações]] · [[Autoridade do Servidor]].
- **Como se comunicam:** as ameaças AM-xx são consumidas pela Política de Punição e pelos contratos dos guards; os riscos EB-xx são consumidos pelas Equipes 1, 4 e 12 no desenho e revisão do EB Core.
- **O que acontece se a dependência falhar:** se o guard for desligado, os handlers endurecidos continuam; se os handlers forem revertidos, o guard de entrada continua nos 12 remotes com enforcement; se ambos falharem, o jogo volta ao estado do modelo original - documentado e não recomendado.

## Implementação

- **Regras de negócio:** o cliente envia intenção, nunca resultado; nenhuma permissão vem de valor replicado; toda rejeição é evidência, não punição; rollback de segurança nunca piora o jogo para o jogador legítimo.
- **Limitações conhecidas:** auditoria estática (sem playtest); taxas e impactos residuais são priorização, não prova de exploração; o comportamento interno do HD Admin é caixa-preta; `ExcludeAltAccounts` e o efeito do 2xMoney não foram verificados.
- **Próxima rodada:** promoção de `acs.damage`/`acs.doorEvent`/`world.segurar` a enforcement **somente** depois dos itens 1-4 da §6 e de playtest do coordenador; criação dos guards de domínio faltantes; revisão dos schemas `eb.*` quando o EB Core existir.

## Estado

Revalidado em 2026-12-16 (Fase 0/1). O anti-cheat de entrada está integrado (12 enforcement, 3 sombra) e os handlers de maior impacto foram endurecidos; as 4 ameaças críticas do modelo original deixaram de existir. Permanecem 6 altas - todas com correção endereçada e dono definido neste documento. Nada foi editado no jogo.

## Rastreabilidade

- `ServerScriptService.AntiCheat.src.ACRuntime` → `ENFORCED` com 12 chaves.
- `ServerScriptService.AntiCheat.ACBootstrap` → flags `ENABLED`, `ENFORCE = false`, carga de `ACMovement`.
- `ServerScriptService.AntiCheat.src.ACRemoteRegistry` → 16 definições confirmadas no DataModel; números de linha citados (damage 135, doorEvent 169, segurar 202, hackSubmit 248, equip 270, whizz 332, suppression 347, hitEffect 367, serverBullet 396, torre 460, viagemRapida 478, refil 519) são do snapshot de staging `game-source/AntiCheat/src/ACRemoteRegistry.lua`, idêntico ao Studio nos trechos verificados pelo Registro de Remotes.
- `ServerScriptService.ACS_Server` → `MAX_GUN_RANGE`/`MAX_MELEE_RANGE`/`MAX_DAMAGE_MOD` (182-184), `hasLineOfSight` (148), `allowDamageSpike` (209), `Damage` (275-397), `handleDoorEvent` (841-875), `handleRefil` (762), `handleWhizz`/`handleSuppression` (752-761), `Breach` (908-912).
- `ServerScriptService.services.SegurarService` → `MAX_GRAB_DISTANCE`/`MAX_HOLD_SECONDS`/`GRAB_COOLDOWN` (151-153), `PATENTE_ORDEM`/`rankOf` (164-167), `isAllowedToGrab` (169-180), `handleSegurar` (183-235).
- `ServerScriptService.PrisaoServer` → `OFICIAIS` (22-35), `isOficial` (45-51), `getCela` (54-59), `SolicitarAlvo` (297-329).
- `ServerScriptService.HeistJoalheriaV2` → `handleHackSubmit` (272-296), bind (320).
- `ServerScriptService.Economia` → `__sessionLock`, `SESSION_LOCK_TIMEOUT`, `UpdateAsync` (5-91).
- `ServerScriptService.CodigosService` → `UpdateAsync` do store de códigos; sem escrita em `PlayerData`.
- `ServerScriptService.services.MoneyService` → `SendPix` (40-46).
- `ServerScriptService.CDA Revision AC` → log-only de `Eventos.Ok`.
- `ReplicatedStorage.CodigosModule` → comentário de remoção do `DEVTEST`; 3 entradas de código.
- `ReplicatedStorage.PrivateServer.Config` → `RestrictedTeams`, `WebhookDeleteDelay`, `RoleId`, `AvatarUrlTemplate` (URL pública `www.roblox.com`); **sem URL de webhook** - varredura de `ReplicatedStorage`/`StarterPlayer`/`StarterGui`: 0 scripts replicados com `/api/webhooks`.
- `ServerScriptService.ServerSecrets` → cofre server-only referenciado por `ACS_Server`, `PrivateServerService`, `SegurarService`, `KillLogService` e `Gamepasses.radioconfig`.
- `ServerScriptService.LS` → `API_BASE`, `API_PASSWORD` (valores redigidos).
- `Workspace.AuthorityMode` → `Enum.AuthorityMode.Automatic` (consulta); `Workspace.HD Admin` presente.
- `ServerScriptService.EBCore` → inexistente (varredura).

## Links

[[Brief da Operacao]] · [[01 - EB Core - Contratos]] · [[Modelo de Ameaças]] · [[Arquitetura do Anti-Cheat]] · [[Política de Punição]] · [[Validação de Remotes]] · [[Logs e Auditoria]] · [[Detecção no Cliente]] · [[Movimento e Autoridade]] · [[Manual da Equipe]] · [[Vulnerabilidades Potenciais]] · [[Validações]] · [[Autoridade do Servidor]] · [[Home]]
