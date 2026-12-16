---
tags: [sistema, anti-cheat, seguranca, arquitetura]
status: analisado
---

# Arquitetura do Anti-Cheat

## Identificação
- **Objetivo:** desenhar o anti-cheat do **Exército Brasileiro [EB]** como um pipeline server-authoritative em camadas, com evidência auditável, decisão por política e revisão humana - compatível com ACS, prisão, heist, torres, viagem rápida, admin/HD Admin e com 60 jogadores.
- **Localização planejada:** `ServerScriptService.AntiCheat` (servidor) + `StarterPlayer.StarterPlayerScripts.ACClientAdvisory` (cliente, advisory). Código de staging em `game-source/AntiCheat/` quando o coordenador mandar implementar.
- **Documentos base:** [[Modelo de Ameaças]] (AM-xx) e [[Política de Punição]] (N0-N5, T0-T5). [[Manual da Equipe]] define a equipe.
- **Método:** a skill `brainstorming` foi invocada antes do desenho e a skill `roblox-security` foi carregada. Como esta é uma execução delegada e não interativa, em vez de uma escolha ao vivo do coordenador, as abordagens consideradas e a escolhida ficam registradas abaixo para aprovação em revisão.
- **Nada foi editado no jogo nesta rodada.** Este documento descreve a arquitetura; não cria instâncias nem código no Studio.

## Objetivos, não-objetivos e anti-metas

**Objetivos**
1. Fechar as brechas de **fonte da verdade** (dano, portas, alvos, hack, prisão, movimento) com validação de servidor.
2. Proteger **valor persistente** (dinheiro, inventário, patente) contra duplicação, perda e adulteração.
3. Produzir **evidência** suficiente para punir quem insiste, sem depender de detecção client-side.
4. Ser **auditável e reversível**: toda ação rastreável, todo ban revisável.
5. Manter a experiência do jogador legítimo (mobile, lag, RP) intacta.

**Não-objetivos**
- Impedir aimbot/ESP por completo (impossível no cliente; mitigamos por validação de acerto e limitação de informação).
- Detectar executor de forma confiável (é advisory, N0).
- Substituir o sistema de admin ou o HD Admin (integramos).
- Reescrever o ACS (corrigimos contratos onde estão).
- Moderação de chat textual (é do `TextChatService`/Roblox).

**Anti-metas** (falhas mesmo funcionando)
- Banir por heurística única ou sinal de cliente.
- Punir o jogador legítimo por lag/celular/RP.
- Criar "anti-cheat" que só existe no cliente.
- Logar segredos ou dados pessoais.
- Adicionar latência perceptível ao combate.

## Princípios de arquitetura

1. **Autoridade primeiro, detecção depois.** Cada domínio tem um guardião que recalcula o fato no servidor; a detecção só observa o que passou.
2. **Defesa em profundidade.** Portão de entrada (`RemoteGuard`) + autoridade de domínio + invariantes + canários + advisory. Nenhuma camada é a única barreira.
3. **O cliente é advisory.** Sinais do cliente têm `trust ≤ 0,2` e nunca acionam punição sozinhos.
4. **Evidência é dado estruturado.** Eventos normalizados, com esquema versionado, sem segredos e com deduplicação.
5. **Persistir antes de punir.** Bundle gravado com sucesso é pré-requisito de ban.
6. **Fail-safe, não fail-crash.** Erro do anti-cheat não derruba o jogo; requisição suspeita é rejeitada, não o servidor.
7. **Configuração fora do alcance do cliente.** Regras, thresholds e política vivem no servidor (`ServerScriptService`/`ServerStorage`), nunca em `ReplicatedStorage`.
8. **Kill switch por regra.** Toda regra pode ser desligada sem publicar código novo (config).

## Abordagens consideradas

| # | Abordagem | O que é | Prós | Contras | Veredito |
|---|-----------|---------|------|---------|----------|
| A | **Endurecer só o ACS** | Melhorar token, `secureSettings`, raycast no `Damage` | Barato, foco no pior exploit | Não cobre portas, segurar, heist, prisão, economia, movimento; regride quando o ACS muda | Insuficiente |
| B | **Monólito de detecção + auto-ban** | Um script grande com heurísticas e ban automático | Rápido de escrever | Caixa-preta, alto falso positivo, sem evidência, difícil de auditar, ban irreversível | Rejeitada |
| C | **Pipeline em camadas com evidência e política** | Validação → autoridade → telemetria → correlação → decisão → auditoria/revisão | Cobre o jogo, auditável, calibrável, reversível, integrável ao time de 5 | Mais trabalho de desenho e instrumentação | **Escolhida** |
| D | **Terceirizar (HD Admin/AC comercial)** | Usar pacote externo | Pronto | Client-side, caixa-preta, incompatível com regras do jogo, não resolve autoridade | Rejeitada |

A escolha é C porque o problema dominante é **falta de autoridade e de evidência**, não falta de detectores. A detecção sem autoridade gera falso positivo e punição injusta; autoridade sem evidência corrige o presente, mas não dissuade nem audita o passado.

## Visão em camadas

```mermaid
flowchart TB
  subgraph L0["L0 - Cliente (nao confiavel)"]
    CL["ACS_Client, GUIs, LocalScripts, fisica local"]
    CA["ACClientAdvisory (Bruno)"]
  end
  subgraph L1["L1 - Portao de entrada"]
    RG["ACRemoteGuard + ACValidate + ACRateLimiter (Aline)"]
  end
  subgraph L2["L2 - Autoridade de dominio"]
    MA["ACMovement (Marcos)"]
    PA["ACPhysicsOwnership (Marcos)"]
    CG["ACCombatGuard (Aline + Marcos)"]
    WG["ACWorldGuard (Aline)"]
    EG["ACEconomyLedger (Sonia)"]
    DG["ACDataIntegrity (Sonia)"]
  end
  subgraph L3["L3 - Telemetria e deteccao"]
    BUS["ACEventBus"]
    INV["ACInvariants"]
    CAN["ACCanary"]
  end
  subgraph L4["L4 - Correlacao e evidencia"]
    SC["ACSuspicionScorer"]
    EV["ACEvidenceStore (Paula)"]
  end
  subgraph L5["L5 - Decisao e resposta"]
    DE["ACDecisionEngine (Sonia)"]
    AE["ACActionExecutor"]
  end
  subgraph L6["L6 - Auditoria e revisao"]
    AU["ACAuditLog (Paula)"]
    RQ["ACReviewQueue (Paula)"]
    MT["ACMetrics (Paula)"]
  end
  CL --> RG
  CA -. "sinal advisory N0" .-> BUS
  RG --> MA
  RG --> CG
  RG --> WG
  RG --> EG
  MA --> BUS
  PA --> BUS
  CG --> BUS
  WG --> BUS
  EG --> BUS
  DG --> BUS
  BUS --> INV
  BUS --> CAN
  INV --> SC
  CAN --> SC
  SC --> DE
  EV --> DE
  DE --> AE
  AE --> AU
  SC --> EV
  EV --> RQ
  RQ --> MT
  AU --> MT
```

Leitura: o cliente só entra pela porta validada (L1) ou como sinal advisory (N0). Nenhuma seta sobe do cliente para a decisão. A decisão (L5) só vê eventos correlacionados (L4) e bundles persistidos (L4/Paula).

## Catálogo de módulos

| Módulo | Camada | Dono | Responsabilidade | Entrada | Saída |
|--------|--------|------|------------------|---------|-------|
| `ACConfig` | Transversal | Sônia | Config versionada: regras, thresholds, flags, kill switch | - | tabela de config |
| `ACTypes` | Transversal | Sônia | Tipos `SecurityEvent`, `EvidenceLevel`, `Action`, `Bundle` | - | tipos Luau |
| `ACValidate` | L1 | Aline | Toolkit: número finito/faixa, inteiro, string UTF-8, Vector3, `Instance` sob container confiável, enum | valor `unknown` | valor tipado ou `nil` |
| `ACRateLimiter` | L1 | Aline | Token bucket por jogador/canal | (player, canal) | `boolean` |
| `ACRemoteGuard` | L1 | Aline | Envolve `OnServerEvent`/`OnServerInvoke`: schema, contexto, rate, emissão de N1 | remote + schema + opções | handler seguro |
| `ACMovement` | L2 | Marcos | Amostragem de posição, teto XZ por ping, rubber-band, allowlist de teleporte | posição server-side | N2/N4 `MOV_*` |
| `ACPhysicsOwnership` | L2 | Marcos | Partes críticas `SetNetworkOwner(nil)`, prompts ancorados, validação de `Touched` | instâncias | conformidade |
| `ACCombatGuard` | L2 | Aline + Marcos | Raycast de servidor, alcance, LOS, zona, cadência, munição, recálculo de dano | `Damage` etc. | dano válido ou 0 + N2/N3 |
| `ACWorldGuard` | L2 | Aline | Portas da lista, posse da Tool de segurar/rank/distância, estado do heist, alvo de prisão só `Player`, respawn rate | `DoorEvent`, `SegurarEvent`, `Heist_*`, `SolicitarAlvo`, `MainMenuEvent` | efeito legítimo ou cancelamento |
| `ACEconomyLedger` | L2 | Sônia | Saldo como ledger de servidor: toda mudança tem fonte, delta e recibo; invariantes (não-negativo, sem delta órfão, teto Int32) | operações de loja/código/heist/PIX | transação atômica + N2/N3 |
| `ACDataIntegrity` | L2 | Sônia | Um único escritor por chave, `UpdateAsync` versionado, session lock, snapshot antes de operação sensível, retry/backoff | saves | integridade + N2 |
| `ACEventBus` | L3 | Sônia | Normaliza, deduplica e agrega eventos; aplica caps de payload e de taxa | eventos dos guards | stream de `SecurityEvent` |
| `ACInvariants` | L3 | Sônia | Regras de correlação (ex.: dano sem LOS + ModTable acima do teto + sem `Atirar`) | stream | eventos N2/N3 |
| `ACCanary` | L3 | Sônia | Honeypots e remotes-isca, **apenas** quando não houver caminho legítimo | chamadas | N3 (ou N0 enquanto não corrigido) |
| `ACSuspicionScorer` | L4 | Sônia | Score com peso × confiança × decaimento por jogador/regra; **prioriza**, não condena | eventos | score + ranking |
| `ACEvidenceStore` | L4 | Paula | Persiste bundles com `UpdateAsync`, versionamento, TTL e índice por jogador | bundle | `bundleId` |
| `ACDecisionEngine` | L5 | Sônia | Mapeia nível de evidência + regra + histórico para ação conforme [[Política de Punição]] | eventos + bundles | `Decision` |
| `ACActionExecutor` | L5 | Sônia | Mitigar, kick, ban temporário, restringir; **persiste antes de punir**; notifica | decisão | ação + registro |
| `ACAuditLog` | L6 | Paula | Log estruturado, retenção, consulta, redação de segredos | eventos e decisões | trilha auditável |
| `ACReviewQueue` | L6 | Paula | Fila de revisão, comandos de admin (confirmar, absolver, revogar, restaurar) | bundleId + decisão | estado atualizado |
| `ACMetrics` | L6 | Paula | Contadores por regra, FP confirmado, SLA, overhead | eventos | relatório |
| `ACClientAdvisory` | L0 | Bruno | LocalScript: executor, GUI injetada, speed local. Sem segredos/thresholds | ambiente local | sinal N0 |
| `ACClientSignalReceiver` | L3 | Bruno | Recebe sinal do cliente com rate limit, validação e `trust 0,2` | sinal | N0 |
| `ACBootstrap` | Transversal | Sônia | Ordem de carga, `pcall`, kill switch, integração com sistemas | - | módulos inicializados |

## Contrato de evento

Todos os módulos emitem o mesmo tipo, nunca texto solto:

```luau
--!strict
export type EvidenceLevel = "N0" | "N1" | "N2" | "N3" | "N4" | "N5"

export type SecurityEvent = {
  id: string,             -- GUID do evento
  timestamp: number,      -- os.time
  sessionId: string,      -- GUID da sessão (não é segredo, não vai ao cliente)
  userId: number,
  category: "Movement" | "Combat" | "Remote" | "World" | "Economy"
    | "DataStore" | "Admin" | "ClientAdvisory",
  ruleId: string,         -- ex.: "COMBAT_DMG_NO_LOS"
  level: EvidenceLevel,   -- nível MÍNIMO comprovado pelo evento
  trust: number,          -- 0..1 do emissor; ClientAdvisory <= 0.2
  summary: string,        -- curto, sem segredo
  evidence: { [string]: string | number | boolean }, -- instâncias por FullName, sem segredo
  redacted: boolean,
  source: string,         -- módulo emissor
  configVersion: string,
}
```

Regras do contrato:
- **Nunca** incluir segredo, webhook, senha, conteúdo de chat ou PII fora da plataforma.
- Instâncias são referenciadas por `FullName` + `ClassName`, nunca por referência serializada.
- Payload limitado a poucos KB por evento; tabelas grandes viram resumo + contadores.
- `trust` por emissor: cliente **0,2**; `RemoteGuard` **0,5**; invariante de servidor **0,9**; admin **1,0**.
- Deduplicação: mesma `(userId, ruleId)` agregada em janela de 5 s com contador - evita flood de log e de DataStore.

## Fluxo de dados

```mermaid
sequenceDiagram
  participant C as Cliente hostil
  participant G as ACRemoteGuard (Aline)
  participant D as Guardiao de dominio (L2)
  participant B as ACEventBus
  participant I as ACInvariants
  participant S as ACSuspicionScorer
  participant E as ACEvidenceStore (Paula)
  participant P as ACDecisionEngine
  participant X as ACActionExecutor
  participant A as ACAuditLog (Paula)

  C->>G: Damage(tool, humanoid, dist, zona, WeaponData, ModTable, ..., token)
  G->>G: tipo, finito, faixa, rate, contexto
  alt argumento invalido
    G->>B: N1 REMOTE_ARG
    G-->>C: rejeita (sem efeito)
  else plausivel
    G->>D: ACCombatGuard valida LOS/alcance/zona/cadencia no servidor
    alt invalido no servidor
      D->>B: N2 COMBAT_DMG_NO_LOS (mitiga: dano 0)
    else valido
      D->>D: aplica dano recalculado
    end
    D->>B: evento de domínio
  end
  B->>I: correlaciona janelas
  I->>S: N3 se 2+ invariantes
  S->>E: bundle (se N3+)
  E-->>S: bundleId (persistido)
  S->>P: avaliar
  P->>X: Mitigate / Kick / BanTemp
  X->>A: registra antes e depois
  X-->>C: consequencia (se visivel)
```

Numeração de referência do fluxo:
1. Entrada sempre por `ACRemoteGuard` (exceto remotes internos servidor→cliente).
2. Guardião de domínio decide o efeito; nenhum handler aplica efeito antes dele.
3. Todo desvio vira evento normalizado (N1/N2/N3).
4. O scorer agrega; o `DecisionEngine` só age com bundle persistido quando a ação é T3+.
5. Auditoria fecha o ciclo e alimenta a revisão.

## Integração com os módulos dos outros 4 agentes

```mermaid
flowchart LR
  subgraph Sonia["Sonia - lider/arquitetura"]
    POL["Modelo de Ameacas + Politica de Punicacao"]
    DEC["ACDecisionEngine"]
    ECO["ACEconomyLedger / ACDataIntegrity"]
  end
  subgraph Marcos["Marcos - movimento"]
    MOV["ACMovementAuthority"]
    OWN["ACPhysicsOwnership"]
  end
  subgraph Aline["Aline - remotes/input"]
    VAL["ACValidate"]
    RAT["ACRateLimiter"]
    GRD["ACRemoteGuard"]
    WLD["ACWorldGuard"]
    CBT["ACCombatGuard (com Marcos)"]
  end
  subgraph Bruno["Bruno - deteccao advisory"]
    CLI["ACClientAdvisory"]
    REC["ACClientSignalReceiver"]
  end
  subgraph Paula["Paula - logs/auditoria"]
    AUD["ACAuditLog"]
    EVD["ACEvidenceStore"]
    REV["ACReviewQueue"]
    MET["ACMetrics"]
  end
  MOV --> BUS["ACEventBus"]
  OWN --> BUS
  VAL --> GRD
  RAT --> GRD
  GRD --> BUS
  WLD --> BUS
  CBT --> BUS
  ECO --> BUS
  CLI -. "N0" .-> REC --> BUS
  BUS --> DEC
  BUS --> AUD
  DEC --> AUD
  DEC --> REV
  EVD --> REV
  REV --> MET
  AUD --> MET
```

### Contratos por agente

| Agente | Módulos | Fornece ao anti-cheat | Consome do anti-cheat | Contrato de interface |
|--------|---------|----------------------|----------------------|----------------------|
| **Marcos Freio** | `ACMovement`, `ACPhysicsOwnership` | Eventos `MOV_SPEED`, `MOV_TELEPORT`, `MOV_FLY_SUSPECT` com amostras (posição server, tempo, ping, plataforma); allowlist de teleporte legítimo | `ACConfig` (teto base, tolerância por ping), ação de rubber-band | `ACMovement.report(anomaly: MovementAnomaly): ()`; registra `TrustFlags.allowTeleport(player, motivo)` |
| **Aline Controle** | `ACValidate`, `ACRateLimiter`, `ACRemoteGuard`, `ACWorldGuard`, `ACCombatGuard` | Rejeições N1/N2 com `remoteName`, razão e digest dos argumentos; biblioteca `Validate` compartilhada; cancelamento/mitigação | `ACConfig`, `ACEventBus`, `ACDecisionEngine` (para restringir/expulsar) | `ACRemoteGuard.guard(remote, schema, options)`; `Validate.*`; emite `SecurityEvent` no bus |
| **Bruno Sentinela** | `ACClientAdvisory`, `ACClientSignalReceiver` | Sinais N0 (`CLIENT_EXECUTOR`, `CLIENT_GUI`, `CLIENT_SPEED`) com `trust ≤ 0,2` | `ACConfig` público (sem thresholds), `ACEventBus` no servidor | `ACClientSignal.submit(player, kind, payload)` - rate limit e validação de tipo no servidor; **retorno sem poder de ação** |
| **Paula Arquivo** | `ACAuditLog`, `ACEvidenceStore`, `ACReviewQueue`, `ACMetrics` | Persistência de bundle, trilha, fila de revisão, comandos de admin, métricas | Todos os `SecurityEvent`, `Decision` e ações | `ACAudit.record(event)`, `ACEvidence.bundle(player, eventIds): string?`, `ACReview.enqueue(bundleId, action)`, `ACMetrics.inc(name)` |
| **Sônia Barreira** | `ACConfig`, `ACTypes`, `ACEconomyLedger`, `ACDataIntegrity`, `ACEventBus`, `ACInvariants`, `ACCanary`, `ACSuspicionScorer`, `ACDecisionEngine`, `ACActionExecutor`, `ACBootstrap` | Política, correlação, decisão, integridade de valor | Eventos de todos | `ACSuspicionScorer.observe(event)`, `ACDecisionEngine.evaluate(player): Decision`, `ACActionExecutor.apply(player, decision)` |

Regra de ouro da integração: os guards de L1/L2 **não** decidem punição; emitem fatos. A decisão é central (L5). Isso evita que um guard erre e bana sozinho.

## Integração com os sistemas existentes

| Sistema | Brecha atual (ameaça) | Gancho do anti-cheat | Observação |
|---------|----------------------|----------------------|------------|
| ACS (`Damage`, relays) | AM-01/02/15 | `ACCombatGuard` envolve `Damage`; relays validados por `ACRemoteGuard` (vítima deve ser `Player` vivo, rate, tool do jogador) | Não reescrever o ACS inteiro; recalcular no servidor |
| Prisão | AM-09 | `ACWorldGuard` aceita só `Player`, valida rank/distância/LOS | Corrigir antes o caminho das celas ([[Prisão]]) |
| Heist | AM-07 | Estado do assalto e do anagrama no servidor; `ACWorldGuard` valida `Heist_*` | Só depois de o heist inicializar |
| Torres | Duração sem clamp | `ACRemoteGuard` schema `("Start", número finito 1..600)` + rate | Mantém a mecânica |
| Viagem rápida | `destinoName` não tipado | `ACRemoteGuard` schema string + destino na lista do servidor | Mantém time/combate |
| Admin / HD Admin | AM-12 | `ACAuditLog` registra todo comando; revisão usa a mesma autoridade | Não duplicar lista de admins: criar `AdminRegistry` único |
| Rádio | Asset arbitrário | Validação de asset permitido (allowlist) + rate em todas as ações | Conteúdo impróprio |
| Segurar | AM-06 | `ACWorldGuard`: Tool equipada, rank/time, distância, tempo máximo | Ferramenta de RP continua funcionando |
| Economia / DataStores | AM-03/04 | `ACEconomyLedger` + `ACDataIntegrity` | Requer migração cuidadosa do `SetAsync` |

## Decisão e resposta

```mermaid
stateDiagram-v2
  [*] --> Observando
  Observando --> Mitigando: N1/N2
  Mitigando --> Sinalizado: reincidencia na janela
  Sinalizado --> Expulsando: N3
  Expulsando --> BanTemporario: N4 e bundle persistido
  BanTemporario --> RevisaoHumana: recurso ou reincidencia
  RevisaoHumana --> BanPermanente: admin confirma
  RevisaoHumana --> Absolvido: falso positivo
  Absolvido --> Observando: regra recalibrada
  BanTemporario --> Observando: expira
  Sinalizado --> Observando: janela expira
```

O `ACDecisionEngine` lê a tabela de política (não código espalhado):

```luau
-- ACConfig/Policy (servidor)
{
  ruleId = "COMBAT_DMG_NO_LOS",
  category = "Combat",
  minLevel = "N2",
  windowSeconds = 30,
  threshold = 3,
  actions = { "mitigate", "flag" },
  escalate = { after = 1, minLevel = "N3", actions = { "kick" } },
  ban = { minLevel = "N4", durationSeconds = 3 * 24 * 60 * 60 },
  enabled = true,
}
```

Regras: o score **não** é limiar de ban; ele ordena e prioriza. Ban exige nível de evidência, bundle persistido e regra ativa.

## Auditoria e revisão (Paula)

- `ACAuditLog` grava toda decisão com: `eventId`, `bundleId`, regra, nível, ação, executor, configVersion, horário.
- `ACEvidenceStore`: `UpdateAsync` com versão, índice por UserId, TTL de 30 dias; bundle é imutável após criado (nova versão, não sobrescrita).
- `ACReviewQueue`: estados `pendente → confirmado | absolvido | revogado`; comandos de admin com validação e registro.
- `ACMetrics`: por regra - disparos, jogadores únicos, mitigados, kicks, bans, FP confirmados, tempo médio de revisão.
- Consulta de bundle é logada (quem viu o quê).

## Performance e orçamento (60 jogadores)

| Componente | Frequência | Custo esperado | Limite |
|-----------|------------|----------------|--------|
| `ACRemoteGuard` | por chamada de remote | O(1) validação + token bucket | < 50 µs típico; sem alocação desnecessária |
| `ACMovement` | 2 Hz por jogador | O(1) por amostra | ~120 amostras/s no servidor inteiro |
| `ACCombatGuard` | por `Damage` válido | 1 raycast + aritmética | ≤ 10/s por jogador (rate) |
| `ACEventBus` | por evento agregado | O(1) | ≤ 64 eventos/s por jogador, dedup 5 s |
| `ACSuspicionScorer` | por evento único | O(nº de regras) ~32 | irrelevante |
| `ACEvidenceStore` | só em N3+ | `UpdateAsync` com retry | ≤ 5 bundles por jogador/hora (anti-DoS de DataStore) |
| `ACAuditLog` | lote a cada 5 s | append em buffer + flush | ring de 256 eventos por jogador em memória |
| Memória | contínua | ~256 eventos × ~1 KB × 60 ≈ 15 MB no pior caso | trim por jogador |

Nada roda por frame. Nunca raycast por tick. Nenhuma escrita em DataStore por evento cru.

## Modos de falha e degradação

| Falha | Comportamento | Justificativa |
|-------|---------------|---------------|
| `ACConfig` ausente/corrompido | Defaults seguros: mitigações ligadas, bans desligados | Nunca banir sem política |
| Erro em um guard | `pcall` + log; requisição suspeita é rejeitada (fail-closed **da requisição**), servidor continua | Não derrubar o jogo |
| `ACEventBus`/scorer com erro | Loga e não age | Decisão sem evidência é proibida |
| `ACEvidenceStore` indisponível | Mitiga e registra localmente; **não** bane | Persistir antes de punir |
| `ACDataIntegrity` indisponível no save | Bloqueia operação sensível (compra/resgate), não perde o saldo | Integridade > conveniência |
| `ACClientSignalReceiver` com flood | Rate limit e descarte | Cliente não pode custar caro |
| `HD Admin`/`BanAsync` falha | Kick + fila de banimento; log | Punição não fica pendente em silêncio |
| Kill switch global | Mantém apenas validação inline (L1/L2), desliga detecção/punição | Resposta a incidente |

## Segurança do próprio anti-cheat

- Código de servidor em `ServerScriptService`, config em `ServerStorage`/`ServerScriptService` - **nunca** em `ReplicatedStorage`.
- `ACClientAdvisory` não conhece thresholds, nomes de regras internas nem segredos; assume que será lido e desabilitado.
- Sem segredos em código: webhooks via secret store do servidor (`HttpService:GetSecret`, nome a confirmar na documentação oficial). Nenhum webhook no bundle.
- Não confiar em obscuridade: o valor está em validar no servidor, não em esconder a checagem.
- Acesso à revisão limitado pela mesma autoridade de admin (lista única `AdminRegistry`, a criar).
- Bundles e logs com redação; retenção e acesso definidos em [[Política de Punição]].
- Rate limit de bundle impede atacante de esgotar DataStore gerando eventos.

## Estrutura proposta (staging, não criada nesta rodada)

```
game-source/AntiCheat/
  shared/ACTypes.luau
  server/ACBootstrap.luau
  server/ACConfig.luau
  server/validation/ACValidate.luau
  server/validation/ACRateLimiter.luau
  server/validation/ACRemoteGuard.luau
  server/authority/ACMovement.luau
  server/authority/ACPhysicsOwnership.luau
  server/authority/ACCombatGuard.luau
  server/authority/ACWorldGuard.luau
  server/authority/ACEconomyLedger.luau
  server/authority/ACDataIntegrity.luau
  server/detection/ACEventBus.luau
  server/detection/ACInvariants.luau
  server/detection/ACCanary.luau
  server/decision/ACSuspicionScorer.luau
  server/decision/ACDecisionEngine.luau
  server/decision/ACActionExecutor.luau
  server/audit/ACAuditLog.luau
  server/audit/ACEvidenceStore.luau
  server/audit/ACReviewQueue.luau
  server/audit/ACMetrics.luau
  client/ACClientAdvisory.client.luau
  server/ACClientSignalReceiver.luau
```

Instalação no DataModel: `ServerScriptService.AntiCheat` (módulos) e `StarterPlayer.StarterPlayerScripts.ACClientAdvisory` (LocalScript), quando autorizado.

## Rollout e feature flags

| Fase | O que liga | Critério para avançar |
|------|-----------|----------------------|
| F0 | Documentos (esta rodada) | aprovação do coordenador |
| F1 | Correções de autoridade e remoção de brechas triviais (DEVTEST, segredos, honeypots legítimos, porta, segurar, dano) | findings Críticos/Altos fechados por área |
| F2 | Instrumentação **modo sombra**: só T0/T1, nenhuma punição | 1-2 semanas, FP analisados, volume de log aceitável |
| F3 | T3 (kick) para N3 com revisão diária | FP confirmado < 1% das ações |
| F4 | T4 (ban temporário) para N4 | FP < 0,1%, fila de revisão com SLA |
| F5 | T5 manual e ajuste contínuo | governança de admin ativa |

Flags por regra: `enabled`, `shadowOnly`, `maxAction` (`T0`..`T4`), `killSwitch`. Mudança de flag é auditada.

## Métricas de sucesso

- Redução de eventos N3/N4 por 100 sessões (com a mesma regra).
- FP confirmado ÷ ações tomadas (meta < 0,1% para ban).
- Tempo médio de revisão (meta < 48 h).
- Overhead p95 em remotes sensíveis (< 1 ms).
- Orçamento de DataStore usado pelo AC (< 20% do total da experiência).
- Nenhum ban automático sem bundle persistido (meta 100%).

## Perguntas em aberto

1. Quem opera a revisão de bans e em que horário? (sem isso, T4 não liga)
2. Qual o canal de recurso (Discord, formulário, interno)?
3. O ban deve valer para a experiência toda (`ApplyToUniverse`)?
4. Retenção de 30 dias de bundle é aceitável? HD Admin será removido ou mantido?
5. Existe lugar de staging para testar regras sem afetar produção?
6. O dono aceita bans automáticos temporários ou quer tudo manual?
7. ProfileStore (pacote) ou implementação própria de session lock com `UpdateAsync`?
8. A API de patente `eb-bot` pode ser mudada para devolver permissões explícitas em vez de lista de exclusão?
9. `Players:UnbanAsync` e o secret store têm API exata verificável na documentação atual - **a confirmar via Context7/documentação oficial antes de implementar**.

## Dependências
- **Módulos existentes utilizados:** `TextSafety` (validação de texto em Admin/Prisão/Códigos/Rádio), `Players:BanAsync` (AdminService), HD Admin (revisão manual).
- **Módulos novos:** os do catálogo acima.
- **Dados consumidos:** `ACS_Settings`, `leaderstats.Patente`, `Player.Economia`, `PlayerData`, instâncias do mundo (portas, celas, vitrines).

## Integrações
- **Sistemas relacionados:** [[ACS Framework]] · [[Prisão]] · [[Heist Joalheria]] · [[Torres]] · [[Viagem Rápida]] · [[Administração]] · [[Economia]] · [[DataStores]] · [[Segurar]] · [[Portas e Interações do Mundo]].
- **Como se comunicam:** remotes existentes (sem trocar contratos públicos), eventos internos do bus e autoridade de servidor sobre estado. O anti-cheat envolve os handlers existentes em vez de criar caminhos paralelos.
- **O que acontece se a dependência falhar:** ver "Modos de falha"; em resumo, a validação inline continua, a detecção para e o jogo não cai.

## Implementação (definições de desenho)
- **Padrão de erro:** `pcall` por módulo no bootstrap; evento sempre validado antes de indexado.
- **Config:** tabela única versionada (`configVersion`), com `Policy` por regra.
- **Concorrência:** um escritor por chave de dado; fila por jogador para saves; `UpdateAsync` com retry e backoff.
- **Observabilidade:** métricas por regra; log de mudança de config; trilha de quem consultou bundle.
- **Compatibilidade:** módulos não mudam nomes públicos de remotes; guards são wrappers; desligar o AC volta o handler ao comportamento original (menos seguro, não quebrado).
- **Limitações conhecidas:** autoridade de movimento plena depende de Server Authority (`Workspace.AuthorityMode`) ou de checagens server-side robustas; detecção de executor no cliente é sempre advisory; HD Admin é caixa-preta.

## Estado
Projeto aprovado tecnicamente pela arquiteta; em rodada de desenho (F0). Nenhum código foi criado. O desenho precisa da aprovação do coordenador e das correções de autoridade da F1 antes de instrumentar.

## Rastreabilidade
- `ServerScriptService.ACS_Server` → `Damage`/`CalculateDMG` (L2 `ACCombatGuard`), relays (L1).
- `ServerScriptService.services.SegurarService` → `SegurarEvent` (L2 `ACWorldGuard`).
- `ServerScriptService.HeistJoalheriaV2` → `r_HackSubmit` (L2 `ACWorldGuard`).
- `ServerScriptService.PrisaoServer` → `SolicitarAlvo` (L2 `ACWorldGuard`).
- `ServerScriptService.Economia` / `CodigosService` → `SetAsync` (L2 `ACDataIntegrity`).
- `ServerScriptService.AdminService` → `AdminEvent`/`BanAsync` (L6 auditoria).
- `ReplicatedStorage.CodigosModule` → `DEVTEST` (F1, remoção).
- `StarterPlayer.StarterPlayerScripts.AntiCheatClient` → legado advisory (substituído por `ACClientAdvisory`).
- `Workspace.HD Admin` → integração de revisão (caixa-preta, documentada).

## Links
[[Modelo de Ameaças]] · [[Política de Punição]] · [[Manual da Equipe]] · [[Vulnerabilidades Potenciais]] · [[Validações]] · [[Autoridade do Servidor]] · [[RemoteEvents]] · [[Administração]] · [[ACS - Servidor]] · [[DataStores]] · [[Home]]
