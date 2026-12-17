---
tags: [eb-evolution, carreira, gameplay, rp, fase-5, staging]
status: proposta-staging
autor: Sofia Ramalho (Equipe 5 - Gameplay e Sistemas Militares)
equipe: [Sofia Ramalho, Lucas Andrade, Mariana Castro, Pedro Siqueira]
data: 2026-12-17
studio_id: f4086611-5482-4136-b54c-4a6a44edff81
---

# 08 - Carreira Militar

> [!info] Papel deste documento
> Design do **sistema de carreira militar** (Fase 5 da OPERAÇÃO EB EVOLUTION, Equipe 5). A entrega é de **staging**: `game-source/EB-Sistemas/Carreira/` contém a proposta de módulos e testes; **nada foi instalado ou alterado no jogo**. A integração depende do EB Core (Equipes 1/2), da UI (Equipe 6) e da homologação (Equipes 11/12).
>
> Regra herdada do [[01 - EB Core - Contratos]]: nenhum serviço novo sem dono legado ou lacuna real nomeada. Aqui a lacuna é a **ficha de carreira**: hoje o jogo mostra patente/time da sessão, mas não guarda histórico de promoções, transferências, cursos, certificados, condecorações, advertências nem atividades.

## 0. Resumo executivo

| Item | Entrega |
|---|---|
| Serviço | `CareerService` (registro, consulta, histórico, autorização, auditoria, eventos) |
| Contrato de dados | `CareerSchema` (namespace `career` versionado + store global `EBCareerArchive_v1`) |
| Persistência | via `DataService` (nenhum `DataStore` é chamado pelo sistema) |
| Autorização | via `PermissionService` (`Has`/`Outranks`), com permissões `career.*` propostas ao `Policy` |
| Identidade | via `IdentityService` (`Get`): patente/divisão da sessão semeiam a ficha e divergências são sinalizadas |
| Auditoria | via `AuditService` (categoria `Admin`, tipos `career.*`) |
| Eventos | catálogo `Career.*` no `EventService` |
| UI | fora desta entrega: lista para a Equipe 6 na §10 |
| Testes | 35 verificações Lune verdes (2 compile + 11 schema + 22 serviço) |

## 1. Escopo e não-objetivos

**Escopo desta fase**

- Ficha persistente por jogador: histórico de patente, transferências, cursos, certificados, condecorações, advertências e registro de atividades.
- Fluxos de escrita privilegiada com permissão, hierarquia, idempotência (`opId`), auditoria e eventos.
- Consulta própria e de terceiros com regra de leitura explícita.
- Versionamento e migração do payload (v0 legado → v1 → v2) e retenção com archive.

**Não-objetivos (de dono ou de outra equipe)**

- **Não altera** `leaderstats.Patente`, `Player.Team` nem a API externa de patentes: a sessão continua do `IdentityService`/API (decisão de dono; ver §11, Q2).
- **Não implementa UI**, cerimônia, animação, efeitos ou som (Equipe 6 / Equipe 9).
- **Não implementa punição real** (kick/ban/prisão): advertências são registro; consequências são decisão de dono (§11, Q4).
- **Não mexe em economia** (custos de curso, soldo) - Equipe 4.
- **Não cria** segundo `DataService`, `PermissionService`, `AuditService` ou barramento de eventos.

## 2. Contexto atual (o que já existe)

| Fonte | Papel hoje | Rastreabilidade |
|---|---|---|
| API externa de patentes (`LS`) | patente/divisão/subdivisão/curso da sessão viram `leaderstats` e `Team` | [[Progressão]], AUT-16/17 da [[05 - Matriz de Autorizacao]] |
| `PatenteService` | farda, arma, auto-equip após `LoadingFinished` | [[Progressão]] |
| `RecrutamentoChatService` + Tool | roteiro de recrutamento com gate de Tool e cooldown | [[Recrutamento]] |
| `AdminService` | comandos administrativos sem trilha persistente | [[Administração]] |
| `PrisaoServer` / `TorreServer` / `SegurarService` | usam patente/time para autorizar | [[Prisão]], [[Segurar]], [[Progressão]] |

Consequências medidas: a patente é autoridade da sessão (externa), mas **não há memória institucional** - quem promoveu quem, quando, por quê, quem concluiu qual curso, quem recebeu qual condecoração ou advertência. Toda essa informação vive fora do jogo (painel/Discord) ou se perde.

## 3. Modelo de dados

### 3.1 Visão geral

Um único namespace de perfil (`career`), escrito somente pelo `CareerService` através do `DataService`:

```text
career = {
  schemaVersion = 2,
  rank  = { current, since, changedByUid },     -- patente registrada na ficha
  unit  = { current, since, changedByUid },     -- divisão/unidade registrada
  counters = { promotions, demotions, transfers, coursesCompleted,
               certificates, decorations, warnings, activity, dropped },
  history      = { RankEntry... },              -- mais antigo primeiro
  transfers    = { TransferEntry... },
  courses      = { CourseEntry... },
  certificates = { CertificateEntry... },
  decorations  = { DecorationEntry... },
  warnings     = { WarningEntry... },
  activity     = { ActivityEntry... },
  lastSeq = n,                                 -- sequencia global monotonica
  migratedFrom = 0 | 1 | nil,
}
```

Regras do payload:

- **Append-only por registro**: cada entrada tem `seq` (global, nunca reutilizada), `id` (unico, gerado por `generateId` injetado) e `at` (relógio injetado).
- **Imutável na semântica**: o único campo alterado depois da criação é o ciclo de vida de curso (conclusão) e o reconhecimento de advertência.
- **Idempotência**: comandos aceitam `opId`; repetir o mesmo `opId` devolve o registro original sem aplicar de novo.
- **Retenção**: listas têm limite (`CareerSchema.Limits`); o excedente mais antigo é copiado para o archive (quando configurado) e contado em `counters.dropped`. Contadores preservam os totais.
- **Sem PII desnecessária**: só UserId e texto operacional redigido; nada de chat, e-mail, senha ou webhook.

### 3.2 Registros

| Lista | Campos | Quando nasce |
|---|---|---|
| `history` | `kind` (`initial`/`promotion`/`demotion`/`correction`/`migration`), `fromRank?`, `toRank`, `actorUid?`, `reason`, `source?`, `opId?` | seed da identidade, promoção, rebaixamento, correção, migração |
| `transfers` | `fromUnit?`, `toUnit`, `actorUid?`, `reason`, `opId?` | transferência de unidade/divisão |
| `courses` | `courseId`, `name`, `status` (`enrolled`/`completed`/`failed`/`dropped`), `completedAt?`, `score?`, `actorUid?`, `completedByUid?`, `note?`, `opId?` | inscrição; conclusão atualiza a mesma entrada |
| `certificates` | `certificateId`, `courseId?`, `issuedByUid?`, `expiresAt?`, `note?`, `opId?` | emissão de certificado (exige curso concluído quando vinculado) |
| `decorations` | `decorationId`, `name`, `citation`, `grantedByUid?`, `opId?` | condecoração (pode repetir como ato distinto) |
| `warnings` | `severity` (`advertencia`/`repreensao`/`suspensao`), `reason`, `actorUid?`, `expiresAt?`, `acknowledgedAt?`, `acknowledgedBy?`, `opId?` | advertência emitida; reconhecimento pelo alvo |
| `activity` | `type`, `actorUid?`, `detail?` (até 8 chaves planas) | registro de atividade (sistema ou autorizado) |

`kind = correction` cobre mudança entre patente desconhecida e a escada (ex.: resposta estranha da API); a escada canônica é a do `Policy`, injetada como `rankOrder` (fallback em `CareerSchema.RankOrder`, mesma numeração de [[Progressão]]).

### 3.3 Archive (retenção)

`EBCareerArchive_v1` é um store global aberto por `DataService.OpenGlobalStore(name, "CareerService")` (dono único). Chave `{userId}/{lista}/{seq}`. O `CareerService` só grava nele depois de um save bem-sucedido do perfil; falha de archive emite `Career.ArchiveFailed` e **não** desfaz a carreira. Sem archive configurado, o excedente é descartado (contado em `dropped`).

## 4. Namespaces, versão e migração

| Namespace | Version atual | Dono | Uso |
|---|---|---|---|
| `career` | 2 | `CareerService` | ficha por jogador no perfil (`DataService`) |
| `EBCareerArchive_v1` | chave/valor | `CareerService` | retenção do excedente (global store) |

`CareerSchema.NamespaceSpec()` devolve `{ version = 2, default = Defaults(), migrate = Migrate, validate = Validate }` para o boot:

```lua
DataService:RegisterNamespace(CareerSchema.Namespaces.Career, CareerSchema.NamespaceSpec())
```

Migrações implementadas e testadas:

| De | Para | Regra |
|---|---|---|
| v0 (legado cru) | v2 | importa `patente`/`rank` → `rank.current` e `divisao`/`division`/`unit` → `unit.current` (ignora `N/A`), `migratedFrom = 0`. Não inventa patente se não houver dado. |
| v1 | v2 | `rank` string → `rank.current`; `promotions` → `history` com `kind = promotion`, `seq` e `id = migration-N`; `warnings` → severidade `advertencia`; `lastSeq` recalculado; `migratedFrom = 1`. |
| ≥ v2 | v2 | `Normalize` apenas (idempotente). |

`Validate` roda a cada escrita do `DataService` e rejeita payload corrompido em vez de descartar registros em silêncio: corrupção aparece como falha de save auditada, nunca como perda invisível. `Normalize` sempre devolve cópia profunda mutável (o `DataService` entrega valores congelados).

## 5. Fluxos

### 5.1 Promoção / rebaixamento

```mermaid
sequenceDiagram
    participant H as Handler (comando/cerimonia)
    participant C as CareerService
    participant P as PermissionService
    participant D as DataService
    participant A as AuditService
    participant E as EventService

    H->>C: RecordPromotion(actor, target, toRank, reason, { opId })
    C->>C: valida alvo, patente na escada, motivo
    C->>P: Has(actor, "career.promote")
    alt sem permissao
        C->>A: career.promotion (denied)
        C->>E: Career.Denied
        C-->>H: false, "DENIED"
    else autorizado
        C->>P: Has(actor,"admin.commands") ou Outranks(actor,target)
        alt nao supera o alvo (e nao e staff)
            C-->>H: false, "OUTRANKED"
        else
            C->>D: Update(target, "career", fn)  (seed + registro + retencao)
            alt save falhou
                D-->>C: false, "SAVE_FAILED"
                C->>A: career.promotion (failed)
                C-->>H: false, "SAVE_FAILED"
            else
                C->>E: Career.Promoted + Career.Changed
                C->>A: career.promotion (success)
                C-->>H: true, nil, registro
            end
        end
    end
```

Regras: auto-promoção é sempre negada (`SELF_TARGET`); staff/dono (`admin.commands`) não precisa superar o alvo, os demais precisam (`OUTRANKED`); `SAME_RANK` e `UNKNOWN_RANK` não escrevem registro; promoção e rebaixamento são classificados pela escada e contados separadamente.

### 5.2 Seed da ficha (primeiro toque)

Na primeira escrita de um jogador, se `rank.current` está vazio, a ficha é semeada com `identity.patente` (e `unit.current` com `identity.division`, exceto `N/A`) e grava uma entrada `initial`. O seed roda **somente dentro de `Update`** (nunca em leitura). Se a identidade estiver degradada (API fora), a patente de fallback é registrada como está; uma correção posterior gera entrada `correction`. Decisão de dono em §11 (Q2) se o seed deve ser bloqueado quando `degraded = true`.

### 5.3 Transferência

`RecordTransfer(actor, target, toUnit, reason)` exige `career.transfer` + hierarquia, atualiza `unit.current` e grava `transfers`. `toUnit` igual à unidade atual → `SAME_UNIT`.

### 5.4 Curso e certificado

1. `EnrollCourse(actor, target, courseId, name)` - exige `career.courses.manage`; curso já inscrito → `DUPLICATE`.
2. `CompleteCourse(actor, target, courseId, { status, score?, note? })` - atualiza a inscrição mais recente; sem inscrição → `NOT_ENROLLED`; `completed` soma `coursesCompleted`.
3. `IssueCertificate(actor, target, certificateId, courseId?, { expiresAt?, note? })` - exige `career.certificates.issue`; certificado ativo com o mesmo id → `DUPLICATE`; se vinculado a curso, exige curso `completed` (`COURSE_NOT_COMPLETED`, configurável); certificado expirado permite reemitir.

### 5.5 Advertência e reconhecimento

`IssueWarning(actor, target, severity, reason, { expiresAt? })` exige `career.warnings.issue` + hierarquia. `AcknowledgeWarning(player, warningId)` é auto-serviço: só o próprio alvo reconhece (sem permissão extra), uma única vez (`ALREADY_ACKNOWLEDGED`); advertência de outra ficha → `NOT_FOUND`.

### 5.6 Leitura de ficha

`GetView(actor, target)` e `GetHistoryView(actor, target, filtro)`:

- própria ficha → `career.read`;
- ficha de terceiro → `career.read.others` (sem exigir hierarquia: RH/pessoal consulta superiores; decisão de dono §11 Q9);
- negado → `Career.Denied` + auditoria `denied`.

A visão inclui resumo, últimos 20 registros, advertências/certificados ativos e `divergent = { rank, unit }` comparando `IdentityService` com a ficha - sem corrigir nada automaticamente.

### 5.7 Falha de persistência

O `CareerService` propaga `SAVE_FAILED`/`THROTTLED`/`NOT_LOADED` e **não** emite evento de sucesso. Observação de integração: o `DataService` real mantém o valor novo em memória quando o save falha (só reverte em `SESSION_REPLACED`); o chamador deve tratar a falha e reenviar com o mesmo `opId` para evitar duplicata. O fake de teste reverte na falha (diferença consciente documentada no arquivo).

## 6. Permissões

Permissões propostas ao catálogo do `Policy` (o `CareerService` não edita a Policy; se a permissão não existir, `Has` = false e a ação é negada):

| Permissão | Quem deveria ter (proposta) | Ação |
|---|---|---|
| `career.read` | todos (base) | consultar a própria ficha |
| `career.read.others` | staff, RH, comando | consultar ficha de terceiros |
| `career.promote` | staff/owner e, se o dono quiser, `comando` | registrar promoção/rebaixamento |
| `career.transfer` | staff/owner, comando | transferir unidade |
| `career.courses.manage` | staff/owner, instrutores autorizados | inscrever/concluir curso |
| `career.certificates.issue` | staff/owner, escola/instrutores | emitir certificado |
| `career.decorations.grant` | staff/owner, comando | conceder condecoração |
| `career.warnings.issue` | staff/owner, comando | emitir advertência |
| `career.activity.log` | staff/owner, superiores | registrar atividade em nome de outro |

Regras de autorização implementadas:

- **Sem auto-alteração** (`SELF_TARGET`), mesmo para staff.
- **Hierarquia**: quem não tem `admin.commands` precisa `Outranks(actor, target)`; staff/dono passa sem hierarquia. A hierarquia usa `PermissionService.Outranks` (mesma escada do `SegurarService`, PERM-05).
- **Leitura** separada de escrita e **toda negação auditada**.
- **Nenhuma decisão de permissão no cliente**: a UI só esconde botões; o servidor revalida.

## 7. Eventos

Catálogo `CareerSchema.Events` (devem ser `Define` no `EventService`/`Config.Events` quando a integração for aprovada):

| Evento | Payload | Consumidor previsto |
|---|---|---|
| `Career.Changed` | `{ userId, category, recordId }` | invalidação de cache da UI |
| `Career.Promoted` | `{ userId, actorUserId, fromRank, toRank, seq }` | notificação/cerimônia |
| `Career.Transferred` | `{ userId, actorUserId, fromUnit, toUnit, seq }` | notificação |
| `Career.CourseEnrolled` | `{ userId, actorUserId, courseId, seq }` | ficha |
| `Career.CourseCompleted` | `{ userId, actorUserId, courseId, status, score, seq }` | certificado/notificação |
| `Career.CertificateIssued` | `{ userId, actorUserId, certificateId, courseId, seq }` | ficha |
| `Career.DecorationGranted` | `{ userId, actorUserId, decorationId, seq }` | cerimônia |
| `Career.WarningIssued` | `{ userId, actorUserId, severity, seq }` | inbox do alvo |
| `Career.WarningAcknowledged` | `{ userId, warningId }` | comando |
| `Career.ActivityLogged` | `{ userId, actorUserId, activityType, seq }` | ficha |
| `Career.Denied` | `{ actorUserId, targetUserId, permission, action, code }` | métrica/auditoria em memória |
| `Career.Released` | `{ userId }` | limpeza |
| `Career.ArchiveFailed` | `{ userId, list, seq }` | operação |

Payload nunca carrega instância de `Player` nem segredo (padrão `Identity.*`/`Permission.*`).

## 8. Integração com o EB Core

| Serviço | O `CareerService` consome | O que ele nunca faz |
|---|---|---|
| `DataService` | `Get(player, "career")`, `Update(player, "career", fn)`; `OpenGlobalStore` (fora, injetado) | chamar `DataStore` direto, criar store paralelo, escrever outro namespace |
| `IdentityService` | `Get(player)` → patente/divisão/perks/`degraded` para seed e divergência | escrever `leaderstats`/`Team` ou alterar a identidade |
| `PermissionService` | `Has(player, "career.*")`, `Outranks(actor, target)` | manter lista própria de admins/patentes |
| `AuditService` | `Record(AuditSpec)` (categoria `Admin`, tipos `career.*`; opcional/degradável) | bloquear a carreira se a auditoria falhar |
| `EventService` | `Emit("Career.*", payload)` (opcional) | substituir o `ACEventBus` ou criar barramento próprio |

Integrações pendentes (fora do meu staging):

- **Equipe 1/2**: incluir `career.*` no `Policy.Permissions` e decidir limiares/níveis de quem pode promover, transferir, advertir (§11 Q1).
- **Equipe 1**: registrar o namespace no boot e definir os eventos no `Config.Events`.
- **Equipe 2**: validar os handlers de remote que chamarão o `CareerService` (`ACRemoteGuard`/`ACRemoteRegistry`).
- **Equipe 6**: telas da §10.
- **Equipe 11/12**: playtest e revisão.

## 9. API pública (staging)

```lua
CareerService.Init(deps) / Start() / Stop() / Reset()   -- protocolo EB Core §5.2

-- consulta
CareerService:Get(player)                              -- ficha completa (congelada) ou nil
CareerService:GetRank(player)                          -- ficha; fallback identidade
CareerService:GetSummary(player)
CareerService:GetHistory(player, filtro?)              -- linha do tempo unificada
CareerService:GetView(actor, target)                   -- (ok, código, visão)
CareerService:GetHistoryView(actor, target, filtro?)

-- autorização
CareerService:HasPermission(player, permission)
CareerService:CanRead(actor, target)
CareerService:CanModify(actor, target, permission)

-- comandos (todos auditados e com evento)
CareerService:RecordPromotion(actor, target, toRank, reason, options?)
CareerService:RecordTransfer(actor, target, toUnit, reason, options?)
CareerService:EnrollCourse(actor, target, courseId, name, options?)
CareerService:CompleteCourse(actor, target, courseId, result?, options?)
CareerService:IssueCertificate(actor, target, certificateId, courseId?, options?)
CareerService:GrantDecoration(actor, target, decorationId, name, citation, options?)
CareerService:IssueWarning(actor, target, severity, reason, options?)
CareerService:AcknowledgeWarning(player, warningId)
CareerService:LogActivity(actor|nil, target, activityType, detail?)
CareerService:Release(player)
```

Retorno de comando: `(ok: boolean, code: string?, record: table?)` - sucesso `true, nil, registro`; idempotência `true, "DUPLICATE", registroOriginal`; falha `false, "CODIGO"`. Códigos: `INVALID_ARG`, `NOT_LOADED`, `DENIED`, `SELF_TARGET`, `OUTRANKED`, `UNKNOWN_RANK`, `SAME_RANK`, `SAME_UNIT`, `SKIP_NOT_ALLOWED`, `DUPLICATE`, `NOT_FOUND`, `NOT_ENROLLED`, `ALREADY_ACKNOWLEDGED`, `COURSE_NOT_COMPLETED`, `SAVE_FAILED`, `THROTTLED`.

## 10. O que deve virar UI depois (Equipe 6)

Telas/componentes (via `InterfaceService`/`InterfaceClient`, `screenId` estável, sem abrir GUI por conta própria):

1. **`CareerSheet` - ficha do jogador**: patente atual + desde quando, unidade, resumo (promoções, cursos, certificados, condecorações, advertências ativas), advertências/certificados ativos, indicador de divergência identidade × ficha.
2. **`CareerTimeline` - linha do tempo**: filtros por categoria (patente, transferência, curso, certificado, condecoração, advertência, atividade), janela de datas e paginação (limite do servidor: 50 padrão/200 máximo).
3. **`CareerAdmin` - painel de RH/comando**: formulários de promoção/rebaixamento (seleção da escada, nunca texto livre de patente), transferência, inscrição/conclusão de curso, certificado, condecoração, advertência - sempre com motivo obrigatório, confirmação e `opId` gerado no cliente para reenvio seguro.
4. **`CareerWarningInbox` - advertências do jogador**: lista com severidade, motivo, validade e botão "reconhecer" (chama `AcknowledgeWarning`).
5. **Galeria de certificados/condecorações** (pode ser aba da ficha).
6. **Notificações** via `NotificationService` (templates sugeridos: `Career.Promoted`, `Career.WarningIssued`, `Career.CertificateIssued`).
7. **Gating de UI pelo snapshot de permissão** (`PermissionSnapshot`): esconder botões sem permissão; o servidor revalida sempre.
8. **Estados de erro/vazio/carregando** para cada tela (ficha ausente, perfil não carregado, save falhou → "tentar de novo" com o mesmo `opId`).

Fora da UI: motivos de texto devem passar por `TextSafety`/filtro da Roblox antes de exibir.

## 11. Decisões do dono

| # | Questão | Padrão proposto no staging |
|---|---|---|
| Q1 | Quem pode promover, transferir, advertir e conceder condecoração? Só staff, comando, oficiais? | permissões `career.*` no `Policy`; staff sempre; demais por permissão + `Outranks` |
| Q2 | A ficha deve sincronizar com a API de patentes (carreira vira fonte) ou continuar registro paralelo? | registro paralelo; divergência sinalizada; escrita na API é decisão futura |
| Q3 | Retenção: caps atuais (150/100/100/100/50/300) e archive são aceitáveis? Prazo LGPD? | caps do `CareerSchema.Limits`, archive opcional |
| Q4 | Advertência tem consequência real (bloqueia promoção, suspensão, prisão)? | hoje é registro; nenhuma consequência automática |
| Q5 | Permitir pular patentes na promoção? | `AllowSkipRanks = true` (configurável) |
| Q6 | Certificado expira e perde validade operacional? | `expiresAt` opcional; validade é só informativa |
| Q7 | Promoção exige cerimônia presencial/registro de testemunha? | não; `source` fica no registro |
| Q8 | Quem aprova rebaixamento e advertência grave? Duplo revisor? | um autorizador por enquanto |
| Q9 | Ficha de terceiros: qualquer `career.read.others` vê advertências de um superior? | sim no staging; pode ser restringido por campo |
| Q10 | Migrar algo do legado? | v0 importa apenas patente/divisão conhecidas; não há histórico antigo a recuperar |
| Q11 | Direito ao esquecimento: `EraseUser` deve apagar a carreira? | não implementado; depende do `AuditService`/RTBF (Equipe 1) |

## 12. Entregáveis, testes e critérios

**Arquivos (staging):**

```text
game-source/EB-Sistemas/Carreira/
  README.md
  src/CareerSchema.lua
  src/CareerService.lua
  tests/harness.luau
  tests/fakes.luau
  tests/CareerSchema_test.luau
  tests/CareerService_test.luau
  tests/compile_test.luau
```

**Como rodar:**

```powershell
cd game-source/EB-Sistemas/Carreira
C:\Users\Dell\.local\bin\lune.exe run tests\CareerSchema_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\CareerService_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\compile_test.luau
```

**Resultado em 2026-12-17:** `Compile 2/2`, `Schema 11/11`, `Career 22/22` - 35 verificações, 0 falhas.

**Critérios de aceite propostos (para QA):**

| ID | Critério | Tipo |
|---|---|---|
| CAR-01 | Sem permissão: nenhuma escrita no namespace e 1 auditoria `denied` por tentativa | unitário |
| CAR-02 | Auto-alteração sempre negada, inclusive staff | unitário |
| CAR-03 | Quem não é staff só altera alvo que supera (`Outranks`) | unitário |
| CAR-04 | Mesmo `opId` 2× = 1 registro e mesmo retorno | unitário |
| CAR-05 | Falha de save: retorno `SAVE_FAILED`, sem evento de sucesso, sem perda silenciosa | unitário |
| CAR-06 | Migração v1→v2 preserva ordem (`seq`), promoções e advertências | unitário |
| CAR-07 | Limite de lista: estado ≤ limite, excedente no archive, `dropped` correto | unitário |
| CAR-08 | Archive indisponível não quebra o comando (`ArchiveFailed` emitido) | unitário |
| CAR-09 | Leitura de terceiro sem `career.read.others` negada e auditada | unitário |
| CAR-10 | `GetView` sinaliza divergência identidade × ficha sem corrigir | unitário |
| CAR-11 | Nenhum payload de evento contém `Player`, segredo ou texto bruto não limitado | estático |
| CAR-12 | Duas sessões do mesmo jogador: escritas concorrentes não duplicam `seq` (session lock do `DataService`) | integração |

## 13. Rastreabilidade

- `src/CareerSchema.lua` → `VERSION`, `Namespaces`, `RankOrder`, `Limits`, `Defaults`, `Normalize`, `Validate`, `Migrate`, `NamespaceSpec`.
- `src/CareerService.lua` → `Permissions`, `CanModify`, `CanRead`, `RecordPromotion`, `RecordTransfer`, `EnrollCourse`, `CompleteCourse`, `IssueCertificate`, `GrantDecoration`, `IssueWarning`, `AcknowledgeWarning`, `LogActivity`, `GetHistory`, `GetView`.
- `tests/CareerService_test.luau` → CAR-01..CAR-10 (via fakes dos contratos do EB Core).
- `tests/CareerSchema_test.luau` → migrações v0/v1, validação, escada.
- Contratos consumidos: [[01 - EB Core - Contratos]] §7.1 (Identity), §7.2 (Permission), §7.3 (Data), §7.7 (Audit), §7.8 (Event).
- Contexto de RP: [[Progressão]], [[Recrutamento]], [[Administração]].

## Links

[[Brief da Operacao]] · [[01 - EB Core - Contratos]] · [[Progressão]] · [[Recrutamento]] · [[Administração]] · [[05 - Matriz de Autorizacao]] · [[Home]]
