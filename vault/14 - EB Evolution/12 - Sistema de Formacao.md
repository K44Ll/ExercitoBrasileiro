---
tags: [eb-evolution, formacao, gameplay, rp, fase-5, staging]
status: proposta-staging
autor: Lucas Andrade (Equipe 5 - Gameplay e Sistemas Militares)
equipe: [Sofia Ramalho, Lucas Andrade, Mariana Castro, Pedro Siqueira]
data: 2026-12-17
studio_id: f4086611-5482-4136-b54c-4a6a44edff81
---

# 12 - Sistema de Formação

> [!info] Papel deste documento
> Design do **Sistema de Formação** (Fase 5 da OPERAÇÃO EB EVOLUTION, Equipe 5). A entrega é de **staging**: `game-source/EB-Sistemas/Formacao/` contém a proposta de módulos e testes; **nada foi instalado ou alterado no jogo**. A integração depende do EB Core (Equipes 1/2), do CareerService (Equipe 5), do Centro de Operações (Equipe 8) e da homologação (Equipes 11/12).
>
> Regra herdada do [[01 - EB Core - Contratos]]: nenhum serviço novo sem dono legado ou lacuna real nomeada. Aqui a lacuna é a **escola do Exército**: o recrutamento existe ([[Recrutamento]]), a avaliação de recrutas é local ([[Prancheta]]), o Centro de Operações agenda treinos ([[09 - Centro de Operacoes]]) e a Carreira guarda cursos/certificados genéricos ([[08 - Carreira Militar]]), mas não existe catálogo de cursos, módulos, critérios, aprovação por média, pré-requisitos nem certificação com histórico.

## 0. Resumo executivo

| Item | Entrega |
|---|---|
| Serviço | `TrainingService` (catálogo, turmas, inscrição, avaliação, resultado, certificação, consulta) |
| Contrato de dados | `TrainingSchema` (namespace `training` versionado + store global `EBTraining_v1`) |
| Persistência | via `DataService` (nenhum `DataStore` é chamado pelo sistema) |
| Autorização | via `PermissionService` (`Has`/`GetLevel`), com permissões `training.*` propostas ao `Policy` |
| Certificados | via `CareerService` pela porta `career:Certify` (a ficha oficial é da Carreira) |
| Centro de Operações | catálogo de cursos lido da Formação; sessões vinculadas por `opsTrainingId`; eventos `Training.*` fecham o ciclo |
| UI | fora desta entrega: lista para a Equipe 6 na §13 |
| Testes | **43 verificações Lune verdes** (2 compile + 12 schema + 29 serviço) |

## 1. Escopo e não-objetivos

**Escopo desta fase**

- Catálogo de cursos teóricos: módulos com pesos e critérios, nota mínima, regra de aprovação, carga horária, vagas, nível mínimo e pré-requisitos.
- Turmas: abertura por instrutor, inscrição (própria ou por instrutor), início, avaliação módulo a módulo, resultado, encerramento, cancelamento e desistência.
- Certificação: só para aprovado, emitida pela Carreira (porta), com cópia local e histórico.
- Ficha do aluno: histórico de resultados e certificados, com retenção e versionamento.
- Permissões: quem ministra, quem avalia, quem certifica, quem consulta.
- Integração com o Centro de Operações (treinamentos) e com a Carreira (certificados).

**Não-objetivos (de dono ou de outra equipe)**

- **Não implementa UI**, animação, cerimônia ou som (Equipes 6/9).
- **Não define economia**: custo de curso, soldo ou recompensa são da Equipe 4.
- **Não promove patente**: concluir curso é registro; promoção é ato da Carreira/Comando (§15, Q11).
- **Não substitui** a Prancheta de recrutamento nem o Centro de Operações; complementa os dois.
- **Não cria** segundo `DataService`, `PermissionService`, `AuditService` ou barramento de eventos.
- **Não controla presença física** nesta versão: a avaliação dos módulos é o critério (§15, Q15).

## 2. Contexto atual (o que já existe)

| Fonte | Papel hoje | Rastreabilidade |
|---|---|---|
| [[Recrutamento]] | instrutor de recrutamento publica falas prontas no chat, com gate de Tool e cooldown de 30 s | `RecrutamentoChatService` |
| [[Prancheta]] | operador clica nos candidatos, dá notas e filtra aprovados (5.0/5.5/6.0) - **100% no cliente**, nada vai ao servidor | `StarterGui.Prancheta.PranchetaManager` |
| [[09 - Centro de Operacoes]] | abre/encerra treinamentos, alista militares, mostra no mapa - **sem notas, módulos ou certificado** | `OpsCenterService` (`Ops.Trainings`) |
| [[08 - Carreira Militar]] | ficha do militar com listas `courses`/`certificates` genéricas, sem catálogo nem módulos | `CareerService` |
| [[Progressão]] | patente/divisão da sessão vêm da API externa; `LS.DaItem` entrega as Tools por patente | `PatenteService`, `LS` |

Consequências medidas:

- A nota do recruta morre no cliente (Prancheta): não há histórico de aprovação, nem auditoria, nem como um curso ser pré-requisito de outro.
- O treinamento do Centro é uma sessão operacional: não guarda nota por módulo, critério, instrutor avaliador nem certificado.
- A Carreira aceita `courseId` livre e certificado avulso: sem catálogo único, dois sistemas podem inventar cursos diferentes com o mesmo id.
- Não existe no jogo a noção de "escola": instrutor habilitado, turma com vagas, aluno aprovado/reprovado.

## 3. Conceito e princípios

A Formação é a **escola do Exército**: o curso é a ementa, a turma é a aula, o módulo é a matéria, a avaliação é a nota e o certificado é o diploma. O recrutamento (porta de entrada) e o Centro de Operações (agenda e situação) continuam donos do que já é deles.

**Princípios**

1. **O servidor é a única autoridade.** Nota, resultado e certificado só existem no servidor; o cliente só envia a intenção e recebe a visão.
2. **Um dado, uma fonte.** Catálogo e turmas são da Formação; o certificado oficial é da Carreira; a sessão operacional é do Centro; a patente é da identidade/API.
3. **Ninguém se avalia.** Instrutor não é aluno da própria turma; aluno não avalia ninguém.
4. **Tudo auditado e com evento.** Abrir turma, avaliar, finalizar e certificar geram tripla auditoria/evento/registro.
5. **Degradar, nunca derrubar.** Carreira ou store indisponível não perde a nota: falha é reportada e o retry é idempotente.
6. **Sem texto arbitrário.** Nomes, motivos e observações são limitados e validados; chat e texto de jogador não entram.

## 4. Modelo de dados

### 4.1 Visão geral

Dois dados persistidos, todos escritos via `DataService`:

```text
perfil do aluno  -> namespace "training" (DataService.RegisterNamespace)
                     enrollments, certificates, counters, lastSeq, migratedFrom

catalogo global  -> store "EBTraining_v1" (DataService.OpenGlobalStore, dono TrainingService)
                     courses  = mapa courseId -> curso
                     classes  = mapa classId  -> turma
                     meta     = { seq }       -- sequencia de ids de turma
```

O `TrainingSchema.NamespaceSpec()` devolve `{ version = 1, default, migrate, validate }` para o boot:

```lua
DataService:RegisterNamespace(TrainingSchema.Namespaces.Training, TrainingSchema.NamespaceSpec())
store = DataService:OpenGlobalStore(TrainingSchema.Namespaces.Store, "TrainingService")
```

### 4.2 Curso (catálogo)

```lua
{
  id = "curso.formacao-basica",      -- IsId, unico no catalogo
  name = "Formação Básica do Soldado",
  description = "...",              -- opcional, <= 512
  level = 2,                        -- nivel minimo (Policy.GetLevel) para se inscrever
  minScore = 6.0,                   -- nota minima de aprovacao (0..10)
  passRule = "average",             -- "average" | "all_modules"
  durationMin = 90,                 -- carga horaria prevista (15..480)
  seats = 30,                       -- vagas por turma (1..60)
  prerequisites = { "curso.recruta" }, -- cursos ja concluidos (<= 8)
  modules = {
    { id = "ordem-unida", name = "Ordem unida", weight = 2, criteria = { "formacao", "disciplina" } },
    { id = "tiro",        name = "Tiro básico", weight = 3, criteria = { "precisao" } },
  },                                -- 1..12 modulos, ids/criterios unicos
  instructors = { ["123456"] = true }, -- opcional: allowlist (staff sempre passa)
  active = true,
  createdByUid, createdAt, updatedAt, version,
}
```

### 4.3 Turma (store global)

```lua
{
  id = "TR-<clock>-<seq>",
  courseId = "curso.formacao-basica",
  courseName = "...",               -- snapshot: mudanca futura do curso nao reescreve a turma
  instructorUserId, instructorName,
  location = "academia",
  seats = 30,
  status = "scheduled",             -- scheduled | active | finished | cancelled
  startsAt, endsAt?, finishedAt?, cancelledAt?, cancelReason?,
  opsTrainingId = "TR-...",         -- vinculo com a sessao do Centro (opcional)
  opId,                             -- idempotencia da abertura
  createdByUid, createdAt,
  enrolled = {
    ["2"] = {
      userId = 2, name = "Alvo", at = ...,
      status = "enrolled",           -- enrolled | approved | failed | dropped
      assessments = {               -- por modulo
        ["ordem-unida"] = { score = 8.5, criteria = { formacao = 9 }, note = "...", at = ..., byUid = 1 },
      },
      finalScore?, result?, finalizedAt?, finalizedByUid?,
      certifiedAt?, certificateId?,
      droppedAt?, droppedByUid?, dropReason?,
    },
  },
}
```

### 4.4 Ficha do aluno (namespace `training`)

```lua
{
  schemaVersion = 1,
  enrollments = {                   -- historico de resultados finais
    { seq, id, classId, courseId, courseName,
      status = "approved" | "failed" | "dropped",
      at, completedAt?, finalScore?, certificateId?, opId? },
  },
  certificates = {                  -- copia local; o certificado oficial e o da Carreira
    { seq, id, certificateId, courseId, classId, at, expiresAt?, byUid },
  },
  counters = { approved, failed, dropped, certificates, droppedRecords },
  lastSeq = 0,
  migratedFrom = nil,
}
```

Regras do payload:

- **Append-only na pratica**: o único registro alterado depois de criado é o do aluno dentro da turma (avaliações e resultado); a ficha guarda apenas desfechos finais.
- **Idempotência**: resultado e certificado são únicos por `classId`/`certificateId`; repetir o comando (retry) devolve a entrada original sem duplicar.
- **Retenção**: listas têm limite (`TrainingSchema.Limits`); o excedente mais antigo é descartado e contado em `droppedRecords`.
- **Sem PII desnecessária**: só UserId e texto operacional validado.

### 4.5 Limites e identificadores

| Limite | Valor |
|---|---|
| Cursos no catálogo | 80 |
| Turmas no store | 200 |
| Turmas ativas simultâneas | 12 (mesmo teto do Centro) |
| Vagas por turma | 60 (curso define até 60) |
| Módulos por curso | 12 |
| Critérios por módulo | 6 |
| Pré-requisitos por curso | 8 |
| Instrutores na allowlist | 50 |
| Histórico do aluno | 100 inscrições · 60 certificados |

Identificadores: `classId = TR-<clock>-<seq>` (seq vem do `meta` do store, único entre servidores); `certificateId = CERT-<classId>-<userId>` (determinístico: o retry reusa o mesmo id e a Carreira responde `DUPLICATE`).

## 5. Regras de negócio

### 5.1 Notas e aprovação

- Escala **0..10 com uma casa decimal** - a mesma faixa que a Prancheta já usa na prática (filtros 5.0/5.5/6.0).
- Cada módulo tem peso; a **média ponderada** é `soma(nota × peso) / soma(pesos)`, arredondada a uma casa.
- `passRule = "average"`: aprovado se média ≥ `minScore`.
- `passRule = "all_modules"`: além da média, **todo módulo** ≥ `minScore` (matéria eliminatória).
- Falta de qualquer módulo avaliação → `INCOMPLETE_ASSESSMENT` (não finaliza).

### 5.2 Pré-requisitos

- Ao inscrever, cada curso em `prerequisites` precisa estar **concluído** para o aluno.
- A fonte é a Carreira (`career:HasCompletedCourse` ou a ficha); fallback: certificado ativo na ficha local da Formação.
- Curso inativo não abre turma nem aceita inscrição (`COURSE_INACTIVE`).

### 5.3 Instrutor (quem ministra)

- Precisa de `training.instruct`.
- Precisa de nível ≥ `course.level` (`permissions:GetLevel`), salvo staff (`admin.commands`).
- Se o curso tem allowlist de instrutores, só os listados (ou staff) abrem turma.
- **Não pode ser aluno da própria turma** (`INSTRUCTOR_TARGET`).
- A elegibilidade é checada ao abrir a turma; o instrutor da turma é o dono da pauta.

### 5.4 Avaliação (quem avalia)

- Só o **instrutor da turma** (ou staff) com `training.assess` avalia.
- Avalia módulo a módulo, com nota e critérios opcionais do módulo; critério fora da ementa é rejeitado.
- **Não avalia a si mesmo** (`SELF_TARGET`).
- Pode **corrigir** uma nota antes de finalizar (auditado como `training.assess.corrected`); depois do resultado, a nota é imutável (`ALREADY_FINALIZED`).
- Finaliza o aluno (`Finalize`) calculando média/resultado; a turma só encerra com todos finalizados ou desistentes.

### 5.5 Certificação (quem certifica)

- Só aluno **aprovado** (`NOT_APPROVED`), por instrutor da turma (ou staff) com `training.certify`.
- O certificado é emitido pela **Carreira** (porta `career:Certify`); a Formação guarda cópia local e marca a turma.
- Id determinístico + retry idempotente: rejeição da Carreira não grava certificado e o retry é seguro.
- Validade opcional (`expiresAt` ou `validityDays`).

### 5.6 Ciclo de vida da turma

```mermaid
stateDiagram-v2
    [*] --> scheduled: OpenClass
    scheduled --> active: StartClass (min. alunos)
    scheduled --> cancelled: CancelClass
    active --> finished: FinishClass (todos finalizados/desistentes)
    active --> cancelled: CancelClass
    finished --> [*]
    cancelled --> [*]
```

## 6. Fluxos

### 6.1 Abrir turma e inscrever

```mermaid
sequenceDiagram
    participant I as Instrutor
    participant T as TrainingService
    participant P as PermissionService
    participant S as Store (EBTraining_v1)
    participant E as EventService

    I->>T: OpenClass(courseId, { location, seats, opsTrainingId, opId })
    T->>P: Has("training.instruct") + GetLevel >= course.level
    alt inelegivel
        T-->>I: false, "DENIED" | "LEVEL_REQUIRED"
    else elegivel
        T->>S: Update("classes") (12 ativas? opId repetido?)
        S-->>T: ok
        T->>E: Training.ClassOpened
        T-->>I: true, turma
    end
    I->>T: Enlist(aluno, classId)
    T->>T: nivel do aluno, curso ativo, prerequisitos (Carreira)
    T->>S: Update("classes") (vaga? duplicado?)
    T->>E: Training.ClassEnlisted
    T-->>I: true, inscricao
```

### 6.2 Avaliar, finalizar e certificar

```mermaid
sequenceDiagram
    participant I as Instrutor
    participant T as TrainingService
    participant S as Store
    participant D as DataService (perfil)
    participant C as CareerService (porta)

    I->>T: Assess(classId, aluno, modulo, { score, criteria })
    T->>S: Update("classes") (nota por modulo)
    T-->>I: true, avaliacao

    I->>T: Finalize(classId, aluno)
    T->>T: todos os modulos? media ponderada? regra do curso?
    T->>D: Update("training") (resultado, idempotente por classId)
    T->>S: Update("classes") (resultado, finalizado)
    T-->>I: true, aprovado | reprovado

    I->>T: Certify(classId, aluno, { validityDays })
    T->>C: Certify(actor, aluno, { certificateId, courseId, score, expiresAt })
    alt carreira rejeita
        C-->>T: false, "COURSE_NOT_COMPLETED"
        T-->>I: false, "CAREER_REJECTED"
    else carreira emite
        C-->>T: true, certificado
        T->>D: Update("training") (copia local)
        T->>S: Update("classes") (certifiedAt)
        T-->>I: true, certificado
    end
```

## 7. Permissões

### 7.1 Catálogo `training.*` proposto

| Permissão | O que libera | Onde é checada |
|---|---|---|
| `training.read` | consultar a própria ficha e turmas | `GetView` (própria) |
| `training.read.others` | ficha de terceiros e pauta completa | `GetView`, `GetClassView` |
| `training.enroll` | inscrever-se/desistir da própria turma | `Enlist`, `DropEnrollment` |
| `training.manage` | criar/editar/arquivar curso | `CreateCourse`, `UpdateCourse`, `ArchiveCourse` |
| `training.instruct` | abrir/iniciar/encerrar/cancelar turma, inscrever outros | `OpenClass`, `StartClass`, `FinishClass`, `CancelClass`, `Enlist` |
| `training.assess` | avaliar módulo e finalizar aluno | `Assess`, `Finalize` |
| `training.certify` | emitir certificado (via Carreira) | `Certify` |
| `training.admin` | override administrativo (reservado) | proposta |

### 7.2 Matriz por papel (proposta para o `Policy`)

| Permissão | Praça (2-4) | Graduado (5-8) | Oficial (9-15) | Comando (16-20) | Staff/Owner |
|---|:-:|:-:|:-:|:-:|:-:|
| `training.read` / `training.enroll` | ✓ | ✓ | ✓ | ✓ | ✓ |
| `training.read.others` | - | ✓ | ✓ | ✓ | ✓ |
| `training.instruct` | - | - | ✓ | ✓ | ✓ |
| `training.assess` | - | - | ✓ (instrutor da turma) | ✓ | ✓ |
| `training.certify` | - | - | ✓ (instrutor da turma) | ✓ | ✓ |
| `training.manage` | - | - | - | ✓ | ✓ |
| `training.admin` | - | - | - | - | ✓ |

Sobreposições de divisão sugeridas (mesma lógica do Centro): `[BAC]` e `[FE]` ganham `training.instruct` para os cursos de especialização; `[CIE]` ganha `training.read.others`; `[PE]` ganha `training.read.others`. Civil (nível 1) não recebe nenhuma permissão `training.*`.

### 7.3 Regras implementadas no serviço

- **Sem auto-alteração de avaliação**: o avaliador nunca é o avaliado (`SELF_TARGET`).
- **Instrutor da turma** é revalidado em cada avaliação/certificação (não basta ter a permissão global).
- **Leitura separada**: própria ficha × terceiros; toda negação gera evento `Training.Denied` e auditoria `denied`.
- **Nenhuma decisão no cliente**: a UI só esconde botões; o servidor revalida.

## 8. Integração com o EB Core

| Serviço | O `TrainingService` consome | O que ele nunca faz |
|---|---|---|
| `DataService` | `Get(player, "training")`, `Update(player, "training", fn)`, `OpenGlobalStore("EBTraining_v1", "TrainingService")` | chamar `DataStore` direto, criar store paralelo, escrever outro namespace |
| `PermissionService` | `Has(player, "training.*")`, `GetLevel(player)` | manter lista própria de admins/patentes |
| `AuditService` | `Record(AuditSpec)` (categoria `Admin`, tipos `training.*`; opcional/degradável) | bloquear a formação se a auditoria falhar |
| `EventService` | `Emit("Training.*", payload)` (opcional) | substituir o `ACEventBus` ou criar barramento próprio |

Integrações pendentes (fora do meu staging):

- **Equipe 1/2**: incluir `training.*` no `Policy.Permissions` e decidir os papéis da §7.2; registrar o namespace e os eventos no `Config.Events`.
- **Equipe 2**: validar os handlers de remote que chamarão o `TrainingService` (`ACRemoteGuard`/`ACRemoteRegistry`).
- **Equipe 6**: telas da §13.
- **Equipe 8**: contrato da §10.
- **Equipe 11/12**: playtest e revisão.

## 9. Integração com o CareerService (certificados)

**Fronteira:** a Formação é a escola (catálogo, módulos, notas, turma); a Carreira é a ficha oficial do militar (certificado com validade, histórico de curso). A Formação **nunca** escreve no namespace `career`.

**Porta única:** `career:Certify(actor, target, spec)` com `spec = { certificateId, courseId, courseName, classId, score, expiresAt, note, opId }`.

Quem implementa a porta é o **adaptador de integração** (`CareerAdapter`, fora deste staging), composto sobre as APIs reais do `CareerService` de forma idempotente:

1. se o aluno não tem inscrição ativa no curso → `CareerService:EnrollCourse(actor, target, courseId, courseName, { opId = opId .. ":enroll" })`;
2. `CareerService:CompleteCourse(actor, target, courseId, { status = "completed", score = score, note = note }, { opId = opId .. ":complete" })`;
3. `CareerService:IssueCertificate(actor, target, certificateId, courseId, { expiresAt = expiresAt, note = note, opId = opId .. ":cert" })`.

Regras:

- Passos repetidos respondem `DUPLICATE` na Carreira - o adaptador trata como sucesso idempotente.
- Falha real da Carreira vira `CAREER_REJECTED` com detalhe `{ code = ... }`; nada é gravado localmente.
- Consulta de pré-requisito usa `career:HasCompletedCourse` (ou a ficha) - nunca um espelho paralelo de cursos.
- Se o `CareerService` não estiver presente, `Certify` responde `NOT_READY` (a formação continua; só a certificação depende dele).

## 10. Integração com o Centro de Operações (treinamentos)

**Fronteira:** o Centro é a sala de situação (sessão, agenda, mapa, efetivo); a Formação é a escola (curso, pauta, nota, certificado). O mesmo evento pode existir nos dois, mas cada dado tem um dono.

| Dado | Dono | Como o outro consome |
|---|---|---|
| Catálogo de cursos | Formação | Centro lê `TrainingService:GetCourses()` (substitui a lista estática `OpsCenterSchema.Courses`: BASIC, PRACA, CORPORAL, SERGEANT, OFFICER, COMMAND, CIE, BAC, FE, PE) |
| Turma (instrutor, local, vagas, alunos) | Formação | Centro chama `OpenClass`/`Enlist`/`FinishClass` e guarda só o `opsTrainingId` de exibição |
| Sessão operacional (mapa, ocupação, agenda) | Centro | Formação recebe o `opsTrainingId` na turma e emite eventos |
| Nota/resultado/certificado | Formação (+ Carreira) | Centro mostra "Concluído/Reprovado" pelo evento, sem notas detalhadas |

Contrato proposto:

- Centro → Formação: `OpenClass(actor, courseId, { location, seats, opsTrainingId, opId })`; `Enlist(actor, classId, target?)`; `FinishClass(actor, classId)`; `GetCourses()` para a aba Treinamentos.
- Formação → Centro: eventos `Training.ClassOpened`, `Training.ClassStarted`, `Training.ClassFinished`, `Training.ClassCancelled` (payload com `classId`, `courseId`, `opsTrainingId`); o Centro atualiza a sessão correspondente e o mapa.
- A avaliação acontece na Formação: a aba do Centro com botão "Avaliar" é um **deep link** para a tela da Formação (o Centro não avalia).
- Migração: enquanto o Centro mantiver sessões próprias, o vínculo é opcional (`opsTrainingId`); o dono decide se todo treinamento do Centro passa a exigir turma de curso (§15, Q14).

## 11. Eventos

Catálogo `TrainingSchema.Events` (devem ser `Define` no `EventService`/`Config.Events` quando a integração for aprovada):

| Evento | Payload | Consumidor previsto |
|---|---|---|
| `Training.CourseCreated` / `CourseUpdated` / `CourseArchived` | `{ courseId, actorUserId, version? }` | catálogo/UI |
| `Training.ClassOpened` | `{ classId, courseId, instructorUserId, location, opsTrainingId }` | Centro de Operações, notificação |
| `Training.ClassStarted` | `{ classId, courseId, instructorUserId }` | mapa/agenda |
| `Training.ClassEnlisted` | `{ classId, courseId, userId, byUserId }` | Centro, notificação |
| `Training.ClassDropped` | `{ classId, courseId, userId, byUserId }` | Centro |
| `Training.ClassFinished` / `ClassCancelled` | `{ classId, courseId, instructorUserId }` | Centro, arquivo |
| `Training.Assessed` | `{ userId, classId, courseId, moduleId, score, corrected, byUserId }` | pauta/UI |
| `Training.Approved` / `Training.Failed` | `{ userId, classId, courseId, finalScore, byUserId }` | Carreira/notificação |
| `Training.Certified` | `{ userId, classId, courseId, certificateId, expiresAt, byUserId }` | ficha/cerimônia |
| `Training.CertifyFailed` | `{ userId, classId, courseId, code }` | operação |
| `Training.RecordUnsynced` | `{ userId, classId, status }` | reconciliação |
| `Training.Denied` | `{ actorUserId, targetUserId, permission, action, code }` | métrica/auditoria em memória |
| `Training.Released` | `{ userId }` | limpeza |

Payload nunca carrega instância de `Player`, segredo ou texto bruto não limitado.

## 12. API pública (staging)

```lua
TrainingService.Init(deps) / Start() / Stop() / Reset()   -- protocolo da Equipe 5 (igual ao CareerService staging)

-- consulta do catalogo
TrainingService:GetCourse(courseId)
TrainingService:GetCourses(filter?)
TrainingService:GetClass(classId)
TrainingService:GetActiveClasses(filter?)

-- consulta do aluno
TrainingService:GetRecord(player)
TrainingService:GetSummary(player)
TrainingService:GetHistory(player, filter?)
TrainingService:GetView(actor, target)
TrainingService:GetClassView(actor, classId)

-- catalogo (training.manage)
TrainingService:CreateCourse(actor, spec)
TrainingService:UpdateCourse(actor, courseId, patch)
TrainingService:ArchiveCourse(actor, courseId)

-- turmas (training.instruct)
TrainingService:OpenClass(actor, courseId, spec?)
TrainingService:StartClass(actor, classId)
TrainingService:FinishClass(actor, classId)
TrainingService:CancelClass(actor, classId, reason?)

-- inscricao
TrainingService:Enlist(actor, classId, target?)
TrainingService:DropEnrollment(actor, classId, target?, reason?)

-- avaliacao (training.assess)
TrainingService:Assess(actor, classId, target, moduleId, spec)
TrainingService:Finalize(actor, classId, target)

-- certificacao (training.certify, via CareerService)
TrainingService:Certify(actor, classId, target, options?)
```

Retorno de comando: `(ok: boolean, code: string?, value: table?)` - sucesso `true, nil, registro`; idempotência `true, "DUPLICATE", registroOriginal`; falha `false, "CODIGO"` (nunca `error()` por falha esperada).

Códigos: `INVALID_ARG`, `NOT_LOADED`, `DENIED`, `SELF_TARGET`, `UNKNOWN_COURSE`, `COURSE_INACTIVE`, `LEVEL_REQUIRED`, `PREREQUISITE`, `CLASS_FULL`, `CLASS_CLOSED`, `CLASS_NOT_ACTIVE`, `ALREADY_ENROLLED`, `NOT_ENROLLED`, `INSTRUCTOR_TARGET`, `UNKNOWN_MODULE`, `INCOMPLETE_ASSESSMENT`, `ALREADY_FINALIZED`, `NOT_APPROVED`, `PENDING_FINALIZATION`, `DUPLICATE`, `LIMIT_REACHED`, `NOT_FOUND`, `NOT_READY`, `CAREER_REJECTED`, `SAVE_FAILED`, `THROTTLED`.

## 13. O que deve virar UI depois (Equipe 6)

Telas/componentes via `InterfaceService`/`InterfaceClient` (`screenId` estável, sem abrir GUI por conta própria):

1. **`Training.Catalog`** - cursos por nível, pré-requisitos, carga horária, vagas e botão "Inscrever-se" (turmas abertas).
2. **`Training.Class`** - turma: instrutor, local, horário, alunos, ações do instrutor (iniciar, encerrar, cancelar).
3. **`Training.Assessment`** - pauta do instrutor: lista de alunos × módulos, nota por módulo, critérios, observação, botão "Finalizar" e "Certificar".
4. **`Training.Sheet`** - ficha do aluno: resumo, histórico, certificados ativos, turmas em andamento.
5. **`Training.Admin`** - editor de cursos (módulos/pesos/critérios/pré-requisitos/allowlist), protegido por `training.manage`.
6. **Notificações** via `NotificationService` (templates sugeridos: `Training.ClassOpened`, `Training.Approved`, `Training.Certified`).
7. **Gating pelo snapshot de permissão**: esconder botões sem permissão; o servidor revalida sempre.
8. **Estados de erro/vazio/carregando** para cada tela (turma cheia, pré-requisito faltando, certificação pendente).

## 14. Segurança e anti-exploit

| Vetor | Mitigação |
|---|---|
| Cliente forja nota/resultado | Não existe remote que aceite nota como decisão final: o handler revalida permissão, instrutor da turma e faixa 0..10 |
| Aluno se auto-avalia | `SELF_TARGET` (ator = alvo) e instrutor não é aluno da própria turma |
| Instrutor avalia turma alheia | Revalidação do instrutor da turma em cada ação |
| Inscrição sem pré-requisito | Checagem no servidor na Carreira (não no cliente) |
| Duplicação de certificado | Id determinístico + idempotência + `DUPLICATE` da Carreira |
| Repetição de resultado | Ficha idempotente por `classId`; retry não dobra contador |
| Flood de ações | Rate do `InterfaceService` + `ACRemoteGuard` (o serviço não reimplementa) |
| Vazamento de notas de terceiros | `GetClassView` mascara sem permissão/precedência |
| Texto injetado | Nomes/motivos limitados e validados; chat não entra |

## 15. Decisões do dono

| # | Questão | Padrão proposto no staging |
|---|---|---|
| Q1 | Escala de notas | 0..10 com uma casa decimal (mesma faixa da Prancheta) |
| Q2 | **Nota mínima de aprovação** | 6.0 por curso (configurável); módulo eliminatório em `all_modules` |
| Q3 | Regra de aprovação padrão | média ponderada (`average`); cursos de formação crítica podem usar `all_modules` |
| Q4 | **Duração** | curso 15..480 min (`durationMin`), padrão 60; turma herda e o instrutor agenda `startsAt` |
| Q5 | **Quem pode ser instrutor** | `training.instruct` + nível ≥ nível do curso; allowlist opcional por curso; staff sempre |
| Q6 | Quem pode avaliar | instrutor da turma (`training.assess`); staff; nunca a si mesmo |
| Q7 | Quem pode certificar | instrutor da turma (`training.certify`) ou Comando/staff; certificado emitido pela Carreira |
| Q8 | Pré-requisitos | por curso concluído (certificado ativo na Carreira); definidos pelo dono/Comando |
| Q9 | Reprovado pode repetir? | sim, em nova turma; a mesma turma é final para o aluno |
| Q10 | Certificado expira? | opcional (`validityDays`/`expiresAt`); padrão sem expiração |
| Q11 | Concluir curso promove patente? | não automaticamente; a Carreira registra e a promoção é ato separado |
| Q12 | Certificado libera arma/função? | não nesta versão; pode virar pré-requisito de `LS.DaItem` depois |
| Q13 | Vagas por turma | definidas no curso (≤ 60); instrutor pode reduzir na abertura |
| Q14 | O Centro de Operações cria a turma ao abrir treinamento? | recomendado: sim, com `opsTrainingId`; sem exigir enquanto o Centro mantiver sessões próprias |
| Q15 | Controle de presença/frequência | não nesta versão; a avaliação dos módulos é o critério |
| Q16 | Instrutor pode avaliar oficial superior? | sim: a autoridade é da turma, não da patente - mas o dono pode exigir precedência |
| Q17 | Retenção do histórico | 100 inscrições/60 certificados; certificado oficial vive na Carreira |

## 16. Entregáveis, testes e critérios

**Arquivos (staging):**

```text
game-source/EB-Sistemas/Formacao/
  README.md
  src/TrainingSchema.lua
  src/TrainingService.lua
  tests/harness.luau
  tests/fakes.luau
  tests/TrainingSchema_test.luau
  tests/TrainingService_test.luau
  tests/compile_test.luau
```

**Como rodar:**

```powershell
cd game-source/EB-Sistemas/Formacao
C:\Users\Dell\.local\bin\lune.exe run tests\compile_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\TrainingSchema_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\TrainingService_test.luau
```

**Resultado em 2026-12-17 (Lune 0.11.2):** `Compile 2/2`, `Schema 12/12`, `Training 29/29` - 43 verificações, 0 falhas.

**Critérios de aceite propostos (para QA):**

| ID | Critério | Tipo |
|---|---|---|
| TRN-01 | Sem permissão: nenhuma escrita e 1 auditoria `denied` por tentativa | unitário |
| TRN-02 | Auto-avaliação negada; instrutor não é aluno da própria turma | unitário |
| TRN-03 | Nível e pré-requisito bloqueiam inscrição (`LEVEL_REQUIRED`/`PREREQUISITE`) | unitário |
| TRN-04 | Mesmo `opId` 2× = 1 turma/1 certificado e mesmo retorno | unitário |
| TRN-05 | Falha de store: `SAVE_FAILED`, sem evento de sucesso; retry não duplica a ficha | unitário |
| TRN-06 | Nota fora de 0..10, módulo desconhecido e critério fora da ementa rejeitados | unitário |
| TRN-07 | Média ponderada e regra `average`/`all_modules` corretas | unitário |
| TRN-08 | Certificado só para aprovado e via porta da Carreira; rejeição não grava | unitário |
| TRN-09 | Aluno vê a si; colega mascarado; instrutor vê a pauta completa | unitário |
| TRN-10 | Limites: 12 turmas ativas, vagas, 80 cursos | unitário |
| TRN-11 | Carga inválida do store é descartada sem derrubar o serviço | unitário |
| TRN-12 | Payloads de consulta congelados em profundidade | unitário |
| TRN-13 | Suítes Lune verdes: 43/43 | CI |

## 17. Rastreabilidade

- `src/TrainingSchema.lua` → `VERSION`, `Namespaces`, `StoreKeys`, `Limits`, `Score`, `PassRules`, `ClassStatuses`, `RosterStatuses`, `RecordStatuses`, `Events`, `Defaults`, `Normalize`, `Validate`, `ValidateCourse`, `ValidateClass`, `Migrate`, `NamespaceSpec`, `WeightedScore`, `IsApproved`.
- `src/TrainingService.lua` → `Permissions`, `CreateCourse`, `UpdateCourse`, `ArchiveCourse`, `OpenClass`, `StartClass`, `FinishClass`, `CancelClass`, `Enlist`, `DropEnrollment`, `Assess`, `Finalize`, `Certify`, `GetView`, `GetClassView`, `GetCourses`, `GetActiveClasses`, `GetHistory`.
- `tests/TrainingService_test.luau` → TRN-01..TRN-10 (via fakes dos contratos do EB Core e da porta da Carreira).
- `tests/TrainingSchema_test.luau` → payload, migração v0, validação de curso/turma, média ponderada.
- Contratos consumidos: [[01 - EB Core - Contratos]] §7.2 (Permission), §7.3 (Data), §7.7 (Audit), §7.8 (Event); [[08 - Carreira Militar]] §5.4 (curso e certificado); [[09 - Centro de Operacoes]] §4.5 (Treinamentos).
- Contexto de RP: [[Recrutamento]], [[Prancheta]], [[Progressão]], [[Administração]].

## Links

[[Brief da Operacao]] · [[01 - EB Core - Contratos]] · [[08 - Carreira Militar]] · [[09 - Centro de Operacoes]] · [[Recrutamento]] · [[Prancheta]] · [[Progressão]] · [[05 - Matriz de Autorizacao]] · [[Home]]
