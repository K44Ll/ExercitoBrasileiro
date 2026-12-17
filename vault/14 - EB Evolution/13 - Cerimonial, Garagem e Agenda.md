---
tags: [eb-evolution, cerimonial, garagem, agenda, gameplay, rp, fase-5, staging]
status: proposta-staging
autor: Mariana Castro (Equipe 5 - Gameplay e Sistemas Militares)
equipe: [Sofia Ramalho, Lucas Andrade, Mariana Castro, Pedro Siqueira]
data: 2026-12-17
studio_id: f4086611-5482-4136-b54c-4a6a44edff81
---

# 13 - Cerimonial, Garagem e Agenda

> [!info] Papel deste documento
> Design dos três sistemas institucionais da Fase 5 da OPERAÇÃO EB EVOLUTION sob responsabilidade da Equipe 5: **cerimônias e formaturas**, **garagem** e **agenda institucional**. A entrega é de **staging**: `game-source/EB-Sistemas/Cerimonial/` contém os seis módulos e as sete suítes de teste; **nada foi instalado ou alterado no jogo**.
>
> Regra herdada do [[01 - EB Core - Contratos]]: nenhum serviço novo sem dono legado ou lacuna real nomeada. Aqui as lacunas são: não existe registro do ato cerimonial nem histórico de condecorações; não existe frota com armazenamento e controle de uso; e não existe calendário institucional único (o Centro de Operações tem agenda operacional própria).

> [!success] Estado em uma linha
> `CeremonyService`, `GarageService`, `AgendaService` e os três schemas implementados em `game-source/EB-Sistemas/Cerimonial/src/`, com **96 verificações Lune verdes** em Lune 0.11.2 (6 de compilação + 90 de schema/serviço). A UI, as permissões no `Policy`, os eventos no `EventService` e o wiring no Bootstrap ficam para as fases seguintes.

## 0. Resumo executivo

| Item | Cerimonial | Garagem | Agenda |
|---|---|---|---|
| Serviço | `CeremonyService` | `GarageService` | `AgendaService` |
| Schema | `CeremonySchema` | `GarageSchema` | `AgendaSchema` |
| Namespace de perfil | `ceremony` | `garage` | `agenda` |
| Store global | `EBCeremony_v1` | `EBGarage_v1` | `EBAgenda_v1` |
| Permissões propostas | `ceremony.*` (5) | `garage.*` (6) | `agenda.*` (4) |
| Porta externa | `career:GrantDecoration` (Carreira) | `identity:Get` (divisão) | `notifications:NotifyAll` |
| Eventos de domínio | 12 | 11 | 11 |
| Limites | 8 grupos | 6 grupos | 6 grupos |
| Testes Lune | 32 (11 schema + 21 serviço) | 30 (11 schema + 19 serviço) | 28 (12 schema + 16 serviço) |

**Total:** 3 serviços, 3 schemas, 0 serviços do EB Core duplicados, 0 barramento próprio, 0 DataStore paralelo, **96 verificações verdes**.

---

## 1. Contexto, fontes e método

### 1.1 Fontes lidas

| Fonte | Uso |
|---|---|
| [[Brief da Operacao]] | fase 5, contratos entre equipes, roster (Equipe 5) |
| [[01 - EB Core - Contratos]] | APIs de `DataService`, `PermissionService`, `NotificationService`, `AuditService`, `EventService`; convenções de retorno e de ciclo de vida |
| [[08 - Carreira Militar]] | ficha oficial do militar, condecorações, cursos e certificados |
| [[09 - Centro de Operacoes]] | painel institucional, agenda operacional, comunicados, treinamentos |
| [[12 - Sistema de Formacao]] | catálogo de cursos, turmas, notas, certificação |
| `game-source/EB-Core/src/*` | contratos reais (`Policy`, `PermissionService`, `DataService`, `EventService`, `AuditService`) |
| `game-source/EB-Sistemas/{Carreira,Formacao,CentroOperacoes}` | padrão de staging, harness, fakes e estilo dos módulos |

### 1.2 Método

Cada sistema foi desenhado com o mesmo roteiro:

1. nomear a **lacuna real** e quem é o dono legado do dado (se existe);
2. definir o **modelo de dados** (namespace de perfil × store global) e a migração v0;
3. definir **autorização** por permissão do `PermissionService`, com hierarquia e fail-closed;
4. definir o **fluxo** com idempotência (`opId`/id determinístico), auditoria e evento;
5. implementar schema puro + serviço no protocolo de staging `Init → Start → Stop → Reset`;
6. provar com testes Lune usando fakes dos contratos do EB Core.

### 1.3 Estado da implementação

| Entregável | Estado |
|---|---|
| Especificação (este documento) | ✅ |
| 3 schemas + 3 serviços | ✅ implementados em staging |
| Suítes Lune | ✅ 96 verificações, 0 falhas |
| Permissões no `Policy` | ⚪ depende da Equipe 1/2 |
| Eventos no `EventService` | ⚪ depende da Equipe 1 |
| UI (Equipe 6) | ⚪ planejada (§9) |
| Wiring no `EBCoreBootstrap` | ⚪ planejado (§7.4) |

---

## 2. Escopo e não-objetivos

**Escopo**

- Cerimônias e formaturas: agendamento, abertura, muster (presença), entrega de medalhas, encerramento, cancelamento e arquivo histórico.
- Garagem: frota por divisão, armazenamento em vaga/zona, autorização de uso, retirada/devolução, devolução à força e histórico.
- Agenda: calendário institucional, entradas por tipo, RSVP, comunicados (boletim) com marca de leitura e resumo.

**Não-objetivos (de dono ou de outra equipe)**

- **Não implementa UI**, animação, som ou efeitos de cerimônia (Equipes 6 e 9).
- **Não promove patente**: a cerimônia *registra* o ato; promoção é da Carreira/Comando ([[08 - Carreira Militar]]).
- **Não avalia alunos**: notas e certificados são da Formação ([[12 - Sistema de Formacao]]); a cerimônia consome o resultado.
- **Não define economia**: custos, soldo, combustível ou multa de viatura são da Equipe 4.
- **Não define punição**: atraso na devolução de viatura é sinalizado (`overdue`), não pune.
- **Não cria** segundo `DataService`, `PermissionService`, `AuditService` ou barramento de eventos.
- **Não substitui** o Centro de Operações: a Agenda é o calendário institucional; o Centro é a sala de situação (§6.1).

---

## 3. Princípios comuns

1. **O servidor é a única autoridade.** Toda escrita é de comando do servidor; a UI só envia intenção e renderiza payload.
2. **Um dado, uma fonte.** Perfil e stores globais só pelo `DataService`; permissão só pelo `PermissionService`; auditoria só pelo `AuditService`; eventos só pelo `EventService`.
3. **Um escritor por namespace.** `ceremony`, `garage` e `agenda` têm um único dono: o serviço correspondente.
4. **Idempotência.** Comandos aceitam `opId` quando faz sentido; ids de registros históricos são determinísticos (`HON-<cerimônia>-<uid>-<medalha>`, `HS-<cerimônia>`), de modo que o retry nunca duplica.
5. **Degradar, nunca derrubar.** Carreira, notificação ou store indisponível não desfaz o ato: a falha é reportada, o evento de falha é emitido e o retry converge.
6. **Sem texto arbitrário.** Títulos, descrições e motivos são limitados e validados (`CleanText`); nenhum texto de chat entra.
7. **Nada de decisão no cliente.** A UI esconde botões; o servidor revalida permissão, estado e dono em cada chamada.
8. **Payload congelado.** Toda consulta devolve `table.freeze` em profundidade.

### 3.1 Protocolo de serviço

No staging os três serviços seguem o mesmo protocolo dos serviços da Carreira e da Formação: singleton com `Init(deps) → Start() → Stop()` e `Reset()` só para testes. Na integração ao EB Core eles serão adaptados à convenção de **fábrica por instância** (`Service.new(deps)`), sem mudança de API pública.

### 3.2 Convenção de retorno

- **Comando:** `(ok: boolean, code: string?, value: table?)` - sucesso `true, nil, registro`; idempotência `true, "DUPLICATE", registroOriginal`; falha esperada `false, "CODIGO"`.
- **Consulta:** o valor congelado ou `nil`/lista vazia.
- Nunca `error()` por falha esperada.

---

## 4. Cerimônias e formaturas

### 4.1 Conceito

A cerimônia é o **ato institucional**: a formatura que encerra um curso, a entrega de medalhas, a posse de comando. O `CeremonyService` guarda o ato (quando, onde, quem organiza, quem comparece, quem foi condecorado) e o **histórico** do militar. A condecoração oficial na ficha é da Carreira; a cerimônia é quem a *entrega*.

**Fronteiras**

| Dado | Dono |
|---|---|
| Ato cerimonial, muster, medalha entregue na cerimônia | `CeremonyService` |
| Ficha oficial de condecoração | `CareerService` (porta `GrantDecoration`) |
| Curso, turma, aprovados | `TrainingService` (a cerimônia pode referenciar `courseId`/`classId`) |
| Aviso/calendário da cerimônia | `AgendaService` (entrada com `refs.ceremonyId`) |
| Notificação e tela | `NotificationService` / `InterfaceService` |

### 4.2 Modelo de dados

**Perfil (`ceremony`, versão 1)** - histórico do militar:

```text
ceremony = {
  schemaVersion = 1,
  honors         = { HonorEntry... },       -- condecorações recebidas
  participations = { ParticipationEntry... },
  counters       = { honors, ceremonies, droppedRecords },
  lastSeq        = n,
  migratedFrom   = 0 | nil,
}

HonorEntry         = { seq, id, ceremonyId, medalId, name, citation?, at, byUid, official, careerRecordId? }
ParticipationEntry = { seq, id, ceremonyId, kind, role, at }
```

**Store global (`EBCeremony_v1`)** - chaves `ceremonies`, `history`, `meta`:

```text
Ceremony = {
  id = "CR-<clock>-<seq>", kind, title, description?,
  startsAt, durationMin, location, audience,
  status = "scheduled" | "open" | "finished" | "cancelled",
  organizerUserId, organizerName,
  graduates = { { userId, name, courseId?, classId? }... },
  participants = { ["<uid>"] = { userId, name, at, role } },
  honors = { { id, userId, name, medalId, medalName, citation, at, byUid, official, careerRecordId? }... },
  createdAt, openedAt?, finishedAt?, cancelledAt?, cancelReason?, opId?,
}

History = {
  id = "HS-<ceremonyId>", ceremonyId, kind, title, audience,
  status = "finished" | "cancelled", startsAt, at,
  participants, honors, graduates, organizerUserId, cancelReason?,
}
```

Regras:

- **Append-only por registro**: o único registro alterado depois de criado é o da cerimônia (status e muster). O histórico é imutável.
- **Máximo de 1 medalha por militar por medalha por cerimônia** (validado no schema).
- **Muster** é mapa por UserId; `role` ∈ `militar`/`formando`/`condecorado`.
- **Retenção**: listas do perfil 100/100; histórico 500; cerimônias 200.

### 4.3 Ciclo de vida

```mermaid
stateDiagram-v2
    [*] --> scheduled: ScheduleCeremony
    scheduled --> open: OpenCeremony (janela de abertura)
    scheduled --> cancelled: CancelCeremony
    open --> finished: FinishCeremony
    open --> cancelled: CancelCeremony
    finished --> [*]
    cancelled --> [*]
```

- Abrir só a partir de `startsAt - EarlyOpenMin` (padrão 60 min).
- Encerrar só de `open`; cancelar de `scheduled` ou `open`.
- O encerramento arquiva `History` **antes** de mudar o status: se o store cair no meio, o retry encontra o histórico existente e completa.

### 4.4 Fluxos

**Agendar → abrir → muster → condecorar → encerrar**

```mermaid
sequenceDiagram
    participant C as Comando
    participant S as CeremonyService
    participant P as PermissionService
    participant D as DataService
    participant K as CareerService
    participant A as AuditService
    participant E as EventService

    C->>S: ScheduleCeremony(spec)
    S->>P: Has("ceremony.manage")
    S->>S: valida data (futuro, horizonte), tipo, audiencia
    S->>E: Ceremony.Scheduled
    S-->>C: true, cerimonia

    C->>S: OpenCeremony(id)
    S->>E: Ceremony.Opened

    C->>S: EnlistParticipant(id, alvo)
    S->>E: Ceremony.Enlisted

    C->>S: DeliverHonor(id, alvo, medalha)
    S->>P: Has("ceremony.honors")
    S->>K: GrantDecoration(actor, alvo, ...)
    alt carreira rejeita
        S->>A: ceremony.honor (failed)
        S-->>C: false, "CAREER_REJECTED"
    else carreira aprova/DUPLICATE
        S->>D: Update(alvo, "ceremony", fn)
        S->>S: registra na cerimonia
        S->>E: Ceremony.HonorDelivered
        S-->>C: true, honra
    end

    C->>S: FinishCeremony(id)
    S->>S: arquiva History
    S->>D: participacao por militar resolvido
    S->>E: Ceremony.Finished
```

### 4.5 Autorização

Permissões propostas ao catálogo do `Policy`:

| Permissão | O que libera | Quem deveria ter (proposta) |
|---|---|---|
| `ceremony.read` | ver a própria ficha cerimonial | todos |
| `ceremony.read.others` | ver ficha de terceiros | staff, comando, RH |
| `ceremony.participate` | alistar-se/sair do ato | tropa+ |
| `ceremony.manage` | agendar, abrir, alistar outros, encerrar, cancelar | comando, staff |
| `ceremony.honors` | entregar condecoração | comando, staff |

Regras implementadas:

- **Auto-condecoração negada** (`SELF_TARGET`), mesmo para staff.
- **Audiência é conteúdo, não autoridade**: o participante precisa do nível da audiência; um soldado não entra em cerimônia de `comando`.
- **Leitura separada**: própria × terceiros; negação gera evento `Ceremony.Denied` e auditoria `denied`.
- Staff (`admin.commands`) faz bypass de hierarquia onde o serviço permite, nunca da validação de estado.
- Cerimônia fora da audiência retorna `nil`/`DENIED` sem revelar existência.

### 4.6 Entrega de medalhas e a Carreira

A porta única é:

```lua
career:GrantDecoration(actor, target, medalId, medalName, citation, { opId })
```

Ordem de escrita (para convergência em falha parcial):

1. valida ato, alvo, muster e duplicata na cerimônia;
2. chama a Carreira - `DUPLICATE` conta como sucesso (já registrado antes);
3. grava o histórico no perfil (idempotente pelo `honorId`);
4. grava a honra na cerimônia.

Se o passo 3 falhar, nada entra na cerimônia e o retry refaz do 2; se o passo 4 falhar, o retry reconhece `DUPLICATE` da Carreira e do perfil e completa a cerimônia. Sem `CareerService`, a honra é registrada com `official = false` e o evento `Ceremony.HonorUnsynced` é emitido - a cerimônia não quebra.

### 4.7 Registros históricos e retenção

- `History` guarda um registro por ato encerrado ou cancelado (`HS-<cerimônia>`, imutável), consultável por audiência.
- O perfil guarda as últimas 100 honras e 100 participações; o excedente é descartado e contado em `droppedRecords` (os contadores preservam o total).
- A condecoração oficial continua na ficha da Carreira, que é a fonte permanente.

### 4.8 Eventos

Catálogo `CeremonySchema.Events`:

| Evento | Payload | Consumidor previsto |
|---|---|---|
| `Ceremony.Scheduled` | `{ id, kind, audience, startsAt, organizerUserId }` | agenda, notificação |
| `Ceremony.Opened` | `{ id, byUserId }` | HUD/calendário |
| `Ceremony.Enlisted` | `{ id, userId, byUserId, role }` | muster |
| `Ceremony.Left` | `{ id, userId, byUserId }` | muster |
| `Ceremony.HonorDelivered` | `{ id, userId, medalId, official, byUserId }` | ficha, feed |
| `Ceremony.HonorUnsynced` | `{ id, userId, medalId }` | operação/reconciliação |
| `Ceremony.CareerRejected` | `{ id, userId, medalId, code }` | operação |
| `Ceremony.Finished` | `{ id, byUserId, participants, honors }` | histórico, agenda |
| `Ceremony.Cancelled` | `{ id, byUserId, reason }` | agenda, notificação |
| `Ceremony.ParticipationFailed` | `{ id, userId, code }` | reconciliação |
| `Ceremony.Denied` | `{ actorUserId, targetUserId, permission, action, code }` | métrica/auditoria |
| `Ceremony.Released` | `{ userId }` | limpeza |

### 4.9 API pública (staging)

```lua
CeremonyService.Init(deps) / Start() / Stop() / Reset()

CeremonyService:ScheduleCeremony(actor, spec)
CeremonyService:OpenCeremony(actor, ceremonyId)
CeremonyService:EnlistParticipant(actor, ceremonyId, target?, role?)
CeremonyService:LeaveCeremony(actor, ceremonyId, target?)
CeremonyService:DeliverHonor(actor, ceremonyId, target, spec)
CeremonyService:FinishCeremony(actor, ceremonyId)
CeremonyService:CancelCeremony(actor, ceremonyId, reason?)

CeremonyService:GetCeremony(player, ceremonyId)
CeremonyService:GetUpcoming(player, filter?)
CeremonyService:GetHistory(player, filter?)
CeremonyService:GetHonors(player, filter?)
CeremonyService:GetView(actor, target)
CeremonyService:Release(player)
```

Códigos: `INVALID_ARG`, `NOT_FOUND`, `DENIED`, `INVALID_STATE`, `TOO_EARLY`, `TOO_FAR`, `PAST_DATE`, `ALREADY_ENLISTED`, `NOT_ENLISTED`, `HAS_HONORS`, `MUSTER_REQUIRED`, `SELF_TARGET`, `DUPLICATE`, `LIMIT_REACHED`, `CAREER_REJECTED`, `NOT_READY`, `SAVE_FAILED`, `NOT_LOADED`.

### 4.10 Limites e configuração

| Limite | Padrão |
|---|---|
| Cerimônias no store | 200 |
| Cerimônias agendadas/abertas | 50 |
| Participantes por cerimônia | 120 |
| Honras por cerimônia | 60 |
| Formandos por cerimônia | 200 |
| Histórico | 500 |
| Duração | 15..480 min |
| Janela de abertura antecipada | 60 min |
| Antecedência mínima / horizonte | 15 min / 120 dias |

---

## 5. Garagem

### 5.1 Conceito e fronteiras

A Garagem é a **frota institucional**: cada viatura pertence a uma divisão (ou lista de divisões autorizadas), fica armazenada em uma vaga/zona e é retirada por militares autorizados, com registro de uso. Não há física de veículo nem spawn de modelo nesta entrega - o mundo (Equipe 9) consome o contrato.

| Dado | Dono |
|---|---|
| Frota, vaga, status, uso ativo | `GarageService` |
| Divisão do militar | `IdentityService` |
| Nível/permissão | `PermissionService` |
| Histórico de uso no perfil | `GarageService` via `DataService` |
| Modelo físico/spawn | Equipe 9 (mundo) |

### 5.2 Modelo de dados

**Perfil (`garage`, versão 1)**:

```text
garage = {
  schemaVersion = 1,
  uses     = { ProfileUseEntry... },
  counters = { uses, completed, abandoned, droppedRecords },
  lastSeq  = n,
  migratedFrom = 0 | nil,
}

ProfileUseEntry = { seq, id, vehicleId, vehicleName, division, startedAt, endedAt?,
                    status = "returned" | "force-returned" | "abandoned", durationMin?, opId? }
```

**Store global (`EBGarage_v1`)** - `vehicles`, `uses`, `meta`:

```text
Vehicle = {
  id, name, model?, division, allowedDivisions?,
  class = "leve" | "blindado" | "aerea" | "aquatica" | "logistica",
  seats, levelMin, status = "available" | "maintenance" | "reserved" | "retired",
  slot, zone, plate?, createdByUid, createdAt, updatedAt?, version,
}

Use = {
  id = "US-<clock>-<seq>", vehicleId, vehicleName, division,
  userId, userName, startedAt, endsAt?,
  status = "active" | "returned" | "force-returned" | "abandoned",
  mileageStart?, mileageEnd?, authorizedByUid?, returnedByUid?,
  reason?, note?, opId?, unsynced?,
}
```

Invariantes: `active` não tem `endsAt`; status final exige `endsAt ≥ startedAt`; quilometragem final ≥ inicial; uma viatura tem no máximo 1 uso ativo; um militar tem no máximo `MaxActivePerPlayer` (padrão 1).

### 5.3 Associação às divisões e autorização

O uso é autorizado quando:

1. o militar tem `garage.drive`;
2. `level ≥ vehicle.levelMin`;
3. a divisão do militar (via `identity:Get`) está em `allowedDivisions` - ou é igual a `vehicle.division` quando não há lista - salvo `garage.requisition`/`garage.admin`;
4. a viatura está `available` e sem uso ativo;
5. o militar não tem uso ativo e está fora do cooldown.

Permissões propostas:

| Permissão | O que libera | Proposta de quem tem |
|---|---|---|
| `garage.access` | ver frota e próprio resumo | tropa+ |
| `garage.drive` | retirar/devolver | graduado+ (ou por divisão) |
| `garage.requisition` | usar viatura de outra divisão | oficial+ |
| `garage.manage` | cadastrar, mover, mudar status, devolver à força | comando, staff |
| `garage.history.others` | ver uso/histórico alheio | oficial+, PE |
| `garage.admin` | override | staff/owner |

### 5.4 Armazenamento e controle de utilização

```mermaid
stateDiagram-v2
    [*] --> available: RegisterVehicle
    available --> available: CheckOut (uso ativo criado)
    available --> maintenance: SetVehicleStatus
    maintenance --> available: SetVehicleStatus
    available --> retired: SetVehicleStatus retired
    available --> reserved: SetVehicleStatus reserved
    reserved --> available: SetVehicleStatus
```

O status da viatura é do **armazenamento**; "em uso" é derivado do uso ativo (nunca escrito na viatura). `MoveVehicle` troca a vaga/zona (evento `Garage.VehicleStored`) e é bloqueado enquanto há uso ativo. A viatura "disponível" para a UI = `status == available` **e** sem uso ativo.

### 5.5 Fluxos

**Retirar**

```mermaid
sequenceDiagram
    participant M as Militar
    participant G as GarageService
    participant P as PermissionService
    participant I as IdentityService
    participant S as Store (EBGarage_v1)
    participant A as AuditService

    M->>G: CheckOut(vehicleId, { opId })
    G->>P: Has("garage.drive") + GetLevel
    G->>I: Get(divisao)
    G->>G: nivel, divisao, disponibilidade, cooldown, uso ativo
    G->>S: Update("uses") - revalida e cria uso ativo
    G->>A: garage.use.checkout (success)
    G-->>M: true, uso
```

**Devolver / devolver à força**

- `CheckIn`: grava primeiro o desfecho no perfil (idempotente pelo id do uso), depois fecha o uso no store. Se o store falhar, o retry reconhece a ficha existente e completa - nunca duplica contador.
- `ForceReturn`: gestão encerra o uso de outro militar. Se o alvo estiver online, grava a ficha; se não, marca `unsynced = true` e `SyncProfile` reconcilia quando ele voltar.
- `overdue`: uso ativo há mais de `OverdueAfterMin` (120) aparece sinalizado nas consultas; não há punição automática.

### 5.6 Eventos

| Evento | Payload |
|---|---|
| `Garage.VehicleRegistered` | `{ vehicleId, division, class, byUserId }` |
| `Garage.VehicleUpdated` | `{ vehicleId, byUserId }` |
| `Garage.VehicleStatusChanged` | `{ vehicleId, status, byUserId, reason }` |
| `Garage.VehicleStored` | `{ vehicleId, slot, zone, byUserId }` |
| `Garage.CheckedOut` | `{ useId, vehicleId, userId, division }` |
| `Garage.Returned` | `{ useId, vehicleId, userId, byUserId, durationMin }` |
| `Garage.ForceReturned` | `{ useId, vehicleId, userId, byUserId }` |
| `Garage.RecordUnsynced` | `{ useId, userId }` |
| `Garage.RecordSynced` | `{ useId, userId }` |
| `Garage.Denied` | `{ actorUserId, targetUserId, permission, action, code }` |
| `Garage.Released` | `{ userId }` |

### 5.7 API pública (staging)

```lua
GarageService.Init(deps) / Start() / Stop() / Reset()

GarageService:RegisterVehicle(actor, spec)
GarageService:UpdateVehicle(actor, vehicleId, patch)
GarageService:SetVehicleStatus(actor, vehicleId, status, reason?)
GarageService:MoveVehicle(actor, vehicleId, slot, zone?)

GarageService:CheckOut(player, vehicleId, spec?)
GarageService:CheckIn(player, useId?, note?)
GarageService:ForceReturn(actor, useId, reason?)
GarageService:SyncProfile(player)

GarageService:GetVehicle(actor, vehicleId)
GarageService:GetVehicles(actor, filter?)
GarageService:GetActiveUse(player)
GarageService:GetActiveUses(actor, filter?)
GarageService:GetUse(actor, useId)
GarageService:GetMyHistory(player, filter?)
GarageService:GetUseHistory(actor, filter?)
GarageService:GetSummary(player)
GarageService:Release(player)
```

Códigos: `INVALID_ARG`, `NOT_FOUND`, `DENIED`, `DUPLICATE`, `VEHICLE_UNAVAILABLE`, `VEHICLE_IN_USE`, `ALREADY_IN_USE`, `LEVEL_REQUIRED`, `DIVISION_REQUIRED`, `COOLDOWN`, `SLOT_TAKEN`, `INVALID_STATE`, `LIMIT_REACHED`, `SAVE_FAILED`, `NOT_LOADED`, `UNSYNCED`.

### 5.8 Limites e configuração

| Limite | Padrão |
|---|---|
| Viaturas no store | 100 |
| Usos no store | 500 |
| Usos ativos | 50 |
| Usos no perfil | 100 |
| Assentos | 30 |
| Divisões autorizadas por viatura | 8 |
| Cooldown de retirada | 30 s |
| Uso atrasado (`overdue`) | 120 min |
| Uso ativo por militar | 1 |

---

## 6. Agenda institucional

### 6.1 Conceito e fronteira com o Centro de Operações

A Agenda é o **calendário oficial do Exército**: o que vai acontecer, para quem, onde, quem confirmou presença, e o boletim de comunicados com marca de leitura.

| Dado | Agenda (este sistema) | Centro de Operações ([[09 - Centro de Operacoes]]) |
|---|---|---|
| Natureza | calendário institucional e boletim | sala de situação e painel do comando |
| Entrada | evento, treinamento, formatura, cerimônia, reunião, operação | mesma ideia na aba `Ops.Agenda` |
| Comunicado | boletim lido por militar | mural do painel operacional |
| RSVP | sim/talvez/não por entrada | sim |
| Autorização | `agenda.*` | `ops.*` |

**Decisão de fronteira:** a Agenda deve ser a fonte única do calendário; a aba `Ops.Agenda` do Centro deve consumi-la (ou ser removida) em vez de manter uma coleção própria. Enquanto as duas existirem em staging, a diferença é de dono, não de dado - a integração é decisão do dono (§13, Q7).

### 6.2 Modelo de dados

**Perfil (`agenda`, versão 1)** - marcas de leitura do boletim:

```text
agenda = {
  schemaVersion = 1,
  reads = { ["<noticeId>"] = <at> },
  counters = { reads, droppedReads },
  migratedFrom = 0 | nil,
}
```

**Store global (`EBAgenda_v1`)** - `entries`, `notices`, `meta`:

```text
Entry = {
  id = "AG-<clock>-<seq>",
  kind = "evento" | "treinamento" | "formatura" | "cerimonia" | "reuniao" | "operacao" | "outro",
  title, description?, startsAt, durationMin (0..1440),
  audience = "todos" | "tropa" | "oficiais" | "comando",
  priority = "normal" | "important" | "urgent",
  status = "scheduled" | "cancelled" | "done", pinned,
  zoneId?, refs? = { ceremonyId?, trainingClassId?, noticeId? },
  authorUserId, authorName?, createdAt, updatedAt?,
  rsvps = { ["<uid>"] = "yes" | "no" | "maybe" },
  cancelReason?, opId?,
}

Notice = {
  id = "NO-<clock>-<seq>", title, body,
  priority, audience, pinned, expiresAt?,
  authorUserId, authorName?, createdAt, opId?,
}
```

### 6.3 Calendário, RSVP e comunicados

```mermaid
sequenceDiagram
    participant C as Comando
    participant A as AgendaService
    participant P as PermissionService
    participant S as Store (EBAgenda_v1)
    participant N as NotificationService
    participant U as Militar

    C->>A: AddEntry(spec)
    A->>P: Has("agenda.manage")
    A->>S: Update("entries")
    A-->>C: true, entrada

    U->>A: SetRsvp(id, "yes")
    A->>P: Has("agenda.access")
    A->>A: audiencia, status, prazo
    A->>S: Update("entries") - rsvps[uid] = "yes"
    A-->>U: true, contagens

    C->>A: PublishNotice(spec)
    A->>P: Has("agenda.announce")
    A->>S: Update("notices")
    A->>N: NotifyAll(title, body, tag = agenda-<id>)
    A-->>C: true, comunicado

    U->>A: MarkNoticeRead(id)
    A->>A: Update(player, "agenda") - reads[id] = agora
    A-->>U: true, { id, already = false }
```

Regras:

- Entrada no passado é recusada (`PAST_DATE`) salvo `AllowPastEntries`; RSVP fecha no fim da duração.
- Entrada cancelada não aceita RSVP nem edição.
- Comunicado expirado some das consultas e não pode ser marcado como lido.
- Leitura não é auditada (não é privilégio); publicação, fixação e remoção são.
- O boletim é a fonte; a notificação é cortesia degradável (`NotifyAll` em `pcall`).

### 6.4 Audiência × permissão

- **Permissão** decide se o militar pode executar a ação (servidor, `PermissionService`).
- **Audiência** decide para quem o conteúdo foi escrito: `todos` (nível 1+), `tropa` (2+), `oficiais` (9+), `comando` (16+).
- Entrada/comunicado fora da audiência é invisível e ações sobre ele retornam `NOT_FOUND` - sem vazar existência.

### 6.5 Permissões

| Permissão | O que libera | Proposta |
|---|---|---|
| `agenda.access` | ler calendário e boletim, RSVP, marcar lido | todos |
| `agenda.manage` | criar/editar/cancelar/fixar entradas | comando, staff |
| `agenda.announce` | publicar/fixar/remover comunicados | comando, staff |
| `agenda.admin` | override administrativo | staff/owner |

### 6.6 Eventos

| Evento | Payload |
|---|---|
| `Agenda.EntryAdded` | `{ id, kind, audience, startsAt, authorUserId }` |
| `Agenda.EntryUpdated` | `{ id, byUserId }` |
| `Agenda.EntryCancelled` | `{ id, byUserId, reason }` |
| `Agenda.EntryPinned` | `{ id, pinned, byUserId }` |
| `Agenda.RsvpChanged` | `{ id, userId, status }` |
| `Agenda.NoticePublished` | `{ id, priority, audience, authorUserId }` |
| `Agenda.NoticePinned` | `{ id, pinned, byUserId }` |
| `Agenda.NoticeRemoved` | `{ id, byUserId }` |
| `Agenda.NoticeRead` | `{ id, userId }` |
| `Agenda.Denied` | `{ actorUserId, permission, action, code }` |
| `Agenda.Released` | `{ userId }` |

### 6.7 API pública (staging)

```lua
AgendaService.Init(deps) / Start() / Stop() / Reset()

AgendaService:AddEntry(actor, spec)
AgendaService:UpdateEntry(actor, entryId, patch)
AgendaService:CancelEntry(actor, entryId, reason?)
AgendaService:PinEntry(actor, entryId, pinned?)
AgendaService:SetRsvp(player, entryId, status)

AgendaService:PublishNotice(actor, spec)
AgendaService:PinNotice(actor, noticeId, pinned?)
AgendaService:RemoveNotice(actor, noticeId)
AgendaService:MarkNoticeRead(player, noticeId)

AgendaService:GetCalendar(player, filter?)
AgendaService:GetEntry(player, entryId)
AgendaService:GetNotices(player, filter?)
AgendaService:GetNotice(player, noticeId)
AgendaService:GetSummary(player)
AgendaService:Release(player)
```

Códigos: `INVALID_ARG`, `NOT_FOUND`, `DENIED`, `DUPLICATE`, `LIMIT_REACHED`, `PAST_DATE`, `INVALID_STATE`, `SAVE_FAILED`, `NOT_LOADED`.

### 6.8 Limites

| Limite | Padrão |
|---|---|
| Entradas no store | 500 |
| Comunicados no store | 200 |
| RSVPs por entrada | 200 |
| Leituras por perfil | 200 (mais antigas descartadas e contadas) |
| Referências por entrada | 4 |
| Duração da entrada | 0..1440 min |
| Janela padrão do calendário | -7 dias .. +30 dias |

---

## 7. Integração com o EB Core

### 7.1 Serviços consumidos

| Serviço | Cerimonial | Garagem | Agenda | Nunca fazem |
|---|---|---|---|---|
| `DataService` | `Get/Update(player, "ceremony")`, `OpenGlobalStore("EBCeremony_v1")` | `Get/Update(player, "garage")`, `OpenGlobalStore("EBGarage_v1")` | `Get/Update(player, "agenda")`, `OpenGlobalStore("EBAgenda_v1")` | chamar `DataStore` direto ou criar store paralelo |
| `PermissionService` | `Has`, `GetLevel` | `Has`, `GetLevel` | `Has`, `GetLevel` | manter lista própria de admins/patentes |
| `AuditService` | `Record` (categoria `Admin`) | `Record` | `Record` | bloquear o fluxo se a auditoria falhar |
| `EventService` | `Emit("Ceremony.*")` | `Emit("Garage.*")` | `Emit("Agenda.*")` | substituir o `ACEventBus` |
| `IdentityService` | - | `Get` (divisão) | - | escrever `leaderstats`/`Team` |
| `NotificationService` | (via evento) | - | `NotifyAll` (degradável) | reimplementar dedupe/limite |
| `CareerService` | `GrantDecoration` (porta) | - | - | escrever no namespace `career` |
| `InterfaceService` | telas da §9 | telas da §9 | telas da §9 | abrir GUI por conta própria |

### 7.2 Regras de escrita

- Nenhum dos três escreve em `player.Team`, `leaderstats`, `Economia.Dinheiro` ou DataStore fora do dono.
- Cada namespace tem um escritor único (o serviço).
- O store global é escrito por `Update(chave, transform)`: a transformação roda sobre o valor real, então dois servidores não se sobrescrevem ao adicionar registros diferentes; o mesmo registro é "última escrita vence".

### 7.3 Eventos e notificações

Os catálogos dos §4.8, §5.6 e §6.6 devem ser `Define` no `EventService` (ou em `Config.Events`) quando a integração for aprovada. Templates de notificação sugeridos: `Ceremony.Scheduled`, `Ceremony.HonorDelivered`, `Garage.Overdue`, `Agenda.NoticePublished`.

### 7.4 Wiring no Bootstrap (quando aprovado)

```lua
-- dentro do EBCoreBootstrap, depois do EB Core
data:RegisterNamespace("ceremony", CeremonySchema.NamespaceSpec())
data:RegisterNamespace("garage", GarageSchema.NamespaceSpec())
data:RegisterNamespace("agenda", AgendaSchema.NamespaceSpec())

CeremonyService.Init({
  data = data, permissions = permissions, schema = CeremonySchema,
  career = careerAdapter, store = data:OpenGlobalStore("EBCeremony_v1", "CeremonyService"),
  audit = audit, events = events, resolvePlayer = resolvePlayer,
  clock = os.time, config = Config.Ceremony,
})
GarageService.Init({
  data = data, permissions = permissions, schema = GarageSchema,
  identity = identity, store = data:OpenGlobalStore("EBGarage_v1", "GarageService"),
  audit = audit, events = events, resolvePlayer = resolvePlayer,
  clock = os.time, config = Config.Garage,
})
AgendaService.Init({
  data = data, permissions = permissions, schema = AgendaSchema,
  store = data:OpenGlobalStore("EBAgenda_v1", "AgendaService"),
  notifications = notifications, audit = audit, events = events,
  clock = os.time, config = Config.Agenda,
})
CeremonyService.Start(); GarageService.Start(); AgendaService.Start()
```

---

## 8. Integração entre os três e com os vizinhos

```mermaid
flowchart LR
    TRAIN["TrainingService (Formacao)"] -- "turma aprovada" --> CER["CeremonyService"]
    CER -- "Ceremony.Finished" --> AG["AgendaService"]
    CER -- "GrantDecoration" --> CAR["CareerService (Carreira)"]
    CAR -- "decoracoes oficiais" --> CER
    AG -- "refs.ceremonyId" --> CER
    GAR["GarageService"] -- "divisao (Identity)" --> ID["IdentityService"]
    AG -- "NotifyAll" --> NT["NotificationService"]
    CER & GAR & AG -- "telas" --> UI["InterfaceService"]
    OPS["Centro de Operacoes"] -- "consome" --> AG
```

| Integração | Contrato | Estado |
|---|---|---|
| Cerimônia × Carreira | `GrantDecoration`; `DUPLICATE` = sucesso | implementado no staging via porta |
| Cerimônia × Formação | `courseId`/`classId` nos formandos; a lista de aprovados vem da turma | campo pronto; chamada é da integração |
| Cerimônia × Agenda | entrada com `refs.ceremonyId`; evento `Ceremony.Scheduled/Finished` | campo e evento prontos |
| Garagem × Identidade | divisão do militar via `identity.Get` | implementado via dependência opcional |
| Agenda × Centro de Operações | Ops.Agenda deve consumir a Agenda | decisão do dono (§13 Q7) |
| Agenda × Notificação | `NotifyAll` em `pcall` | implementado via dependência opcional |

---

## 9. O que deve virar UI (Equipe 6)

Telas/componentes via `InterfaceService`/`InterfaceClient`, `screenId` estável, sem abrir GUI por conta própria:

**Cerimonial**

1. `Ceremony.List` - próximas cerimônias (filtro por tipo e audiência), com status e horário.
2. `Ceremony.Detail` - cerimônia, participantes, medalhas, ações (`alistar`, `sair`; comando: `abrir`, `encerrar`, `cancelar`, `entregar`).
3. `Ceremony.HonorForm` - seleção de militar e medalha (catálogo fechado, nunca texto livre de medalha), citação, confirmação e `opId` gerado no cliente.
4. `Ceremony.Sheet` - ficha do militar: honras, participações, resumo e indicador de honra não oficial.
5. `Ceremony.History` - arquivo histórico com filtro por tipo/status/período.

**Garagem**

6. `Garage.Fleet` - viaturas por divisão, vaga, status, disponibilidade, filtro; detalhe mascarado sem `garage.history.others`.
7. `Garage.Checkout` - retirar/devolver, uso ativo, tempo decorrido, aviso de atraso; cooldown visível.
8. `Garage.Manage` - cadastro/edição, mudança de status, mover vaga, devolver à força.
9. `Garage.History` - usos do militar; gestão vê a fila completa.

**Agenda**

10. `Agenda.Calendar` - dia/semana/mês, seções por dia UTC (o cliente formata fuso local), filtro por tipo.
11. `Agenda.Entry` - detalhe, RSVP (sim/talvez/não), contagem; gestão edita/cancela/fixa.
12. `Agenda.Board` - boletim de comunicados, não lidos primeiro, fixados, marcar como lido; publicação protegida.
13. `Agenda.Summary` - HUD/badge: hoje, próximos 7 dias, comunicados não lidos, próxima entrada.

Estados de erro/vazio/carregando obrigatórios em todas as telas. Textos de militar passam por `TextSafety` + filtro da Roblox antes de exibir.

---

## 10. Segurança e anti-exploit

| Vetor | Mitigação |
|---|---|
| Cliente agenda cerimônia ou cria entrada | Não há decisão no cliente: handler do servidor revalida `ceremony.manage`/`agenda.manage` |
| Auto-condecoração | `SELF_TARGET` (mesmo para staff) |
| Condecoração duplicada | chave determinística + `DUPLICATE` da Carreira tratado como sucesso |
| Uso simultâneo da mesma viatura | revalidação dentro do `Update` do store (nunca no cache) |
| Uso de viatura de outra divisão | divisão da identidade + `garage.requisition`/`garage.admin` |
| Cooldown burlado | cooldown no servidor (30 s); o rate de remote continua no `ACRemoteGuard` |
| Alvo offline na devolução à força | `unsynced` + `SyncProfile` na volta; nada é perdido em silêncio |
| Texto injetado | `CleanText` com límites; nenhum texto de chat; filtro da Roblox na UI |
| Vazamento de conteúdo por audiência | item fora da audiência retorna `NOT_FOUND` |
| Vazamento de uso alheio | `inUseBy` mascarado sem `garage.history.others`/gestão |
| Abuso de leitura do boletim | leitura é limitada por perfil (200), sem auditoria de privilégio |
| Escrita externa no store | transformação no `Update` real; nada de cache sobrescrevendo o store |
| Payload mutável no cliente | `deepFreeze` em toda consulta |

---

## 11. Persistência, migração e retenção

| Namespace | Versão | Dono | Migração v0 |
|---|---|---|---|
| `ceremony` | 1 | `CeremonyService` | `medalhas`/`honors` → honras; `cerimonias`/`participations` → participações |
| `garage` | 1 | `GarageService` | `usos`/`uses` → usos com duração calculada |
| `agenda` | 1 | `AgendaService` | `lidos`/`reads` → marcas de leitura |

- `Migrate` de versão futura apenas normaliza (idempotente).
- `Validate` roda a cada escrita do `DataStore` e rejeita payload corrompido em vez de descartar registros em silêncio: corrupção aparece como falha de save auditada.
- `Normalize` sempre devolve cópia profunda mutável (o `DataService` entrega congelado).
- Carga do store global valida registro a registro e descarta inválidos com log - nunca derruba o serviço.
- Retenção: perfil 100 honras/participações ou usos; stores 200/500/500 e 200 comunicados; contadores preservam os totais.

---

## 12. Testes e critérios de aceite

### 12.1 Como rodar

```powershell
cd game-source/EB-Sistemas/Cerimonial
C:\Users\Dell\.local\bin\lune.exe run tests\compile_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\CeremonySchema_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\CeremonyService_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\GarageSchema_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\GarageService_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\AgendaSchema_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\AgendaService_test.luau
```

### 12.2 Resultado em 2026-12-17 (Lune 0.11.2)

| Suíte | Verificações | Resultado |
|---|---|---|
| Compile | 6 módulos | 6/6 |
| CeremonySchema | 11 | 11/11 |
| CeremonyService | 21 | 21/21 |
| GarageSchema | 11 | 11/11 |
| GarageService | 19 | 19/19 |
| AgendaSchema | 12 | 12/12 |
| AgendaService | 16 | 16/16 |
| **Total** | **96** | **96/96, 0 falhas** |

### 12.3 Cobertura por suíte

| Suíte | Cobre |
|---|---|
| CeremonySchema | defaults, normalize/cópia profunda, validação do perfil, migração v0, helpers, validação de cerimônia (duplicatas), validação do histórico, catálogos |
| CeremonyService | agendamento (store/evento/auditoria), negação, data passada/horizonte, `opId`, limite, abertura antecipada, muster, audiência, saída, medalha (Carreira/perfil/cerimônia), `SELF_TARGET`, `MUSTER_REQUIRED`, sem Carreira (`HonorUnsynced`), rejeição da Carreira, retry convergente, `DUPLICATE`, encerramento com participações, participante offline, cancelamento, consultas por audiência, `GetView`, payload congelado, carga inválida, `Release` |
| GarageSchema | defaults, normalize, validação, migração v0, helpers, `IsOverdue`, validação de viatura e de uso (ativa × final), catálogos |
| GarageService | cadastro/duplicata/vaga/limite, edição com versão, status e vaga bloqueados em uso, retirada (divisão/nível/permissão/requisição), indisponível/em uso/jogador em uso/cooldown, `opId`, devolução e retry sem duplicar, devolução por gestão, devolução à força online/offline + `SyncProfile`, máscara de uso, filtros, payload congelado, carga inválida, `Release` |
| AgendaSchema | defaults, normalize, validação, migração v0, helpers, validação de entrada e de comunicado, catálogos |
| AgendaService | entrada (store/evento/auditoria), negação, data passada, `opId`, limite, edição/cancelamento/fixação, RSVP (contagem/troca/audiência/prazo), comunicado (store/evento/auditoria/notificação), duplicata/limite, fixar/remover, leitura por perfil, calendário por janela/audiência/tipo/canceladas, boletim (fixados, expirados, envelope), resumo, payload congelado, carga inválida, `Release` |

### 12.4 Critérios de aceite propostos (QA)

| ID | Critério | Tipo |
|---|---|---|
| CER-01 | Sem permissão: nenhuma escrita e 1 auditoria `denied` por tentativa | unitário |
| CER-02 | Auto-condecoração sempre negada, inclusive staff | unitário |
| CER-03 | Membro fora da audiência não participa e não vê a cerimônia | unitário |
| CER-04 | Mesmo `opId` 2× = 1 cerimônia e mesmo retorno | unitário |
| CER-05 | Rejeição da Carreira não grava honra nem na cerimônia nem no perfil | unitário |
| CER-06 | `DUPLICATE` da Carreira conta como sucesso e não duplica | unitário |
| CER-07 | Falha de perfil/servidor no meio converge no retry sem duplicar | unitário |
| CER-08 | Encerramento arquiva o histórico e grava participação só de quem está resolvido | unitário |
| CER-09 | Participante offline gera `ParticipationFailed` e não perde o ato | unitário |
| CER-10 | Cancelamento arquiva `cancelled` e não grava participação | unitário |
| CER-11 | Histórico e cerimônia respeitam a audiência (sem vazar existência) | unitário |
| CER-12 | Payloads congelados; nenhum evento carrega `Player` ou segredo | estático + unitário |
| GAR-01 | Sem permissão: nenhuma escrita e auditoria `denied` | unitário |
| GAR-02 | Viatura de outra divisão nega sem `garage.requisition`/`admin` | unitário |
| GAR-03 | Nível mínimo e viatura indisponível bloqueiam | unitário |
| GAR-04 | Mesma viatura nunca tem 2 usos ativos; mesmo militar só 1 (config) | unitário |
| GAR-05 | Cooldown de retirada respeitado com `retryIn` | unitário |
| GAR-06 | Mesmo `opId` 2× = 1 uso e mesmo retorno | unitário |
| GAR-07 | Devolução com falha de store converge no retry sem dobrar contador | unitário |
| GAR-08 | Devolução à força de alvo offline fica `UNSYNCED` e `SyncProfile` reconcilia | unitário |
| GAR-09 | Uso alheio mascarado sem `garage.history.others`/gestão | unitário |
| GAR-10 | Vaga única entre viaturas não aposentadas | unitário |
| GAR-11 | Carga inválida descartada sem derrubar o serviço | unitário |
| GAR-12 | Payloads congelados em profundidade | unitário |
| AGD-01 | Sem permissão: nenhuma escrita e auditoria `denied` | unitário |
| AGD-02 | Entrada no passado recusada; cancelada não aceita RSVP/edição | unitário |
| AGD-03 | Mesmo `opId` 2× = 1 entrada/comunicado e mesmo retorno | unitário |
| AGD-04 | Conteúdo fora da audiência retorna `NOT_FOUND` (sem vazar existência) | unitário |
| AGD-05 | RSVP conta, troca e fecha no fim da duração | unitário |
| AGD-06 | Comunicado expirado some e não aceita leitura | unitário |
| AGD-07 | Marca de leitura persiste no perfil, é idempotente e não audita | unitário |
| AGD-08 | Limite de leituras no perfil descarta as mais antigas e conta `droppedReads` | unitário |
| AGD-09 | Publicar comunicado audita, emite evento e notifica (degradável) | unitário |
| AGD-10 | Calendário respeita janela, tipo e audiência | unitário |
| AGD-11 | Boletim ordena fixados primeiro e devolve envelope `items/unread/total/truncated` | unitário |
| AGD-12 | Payloads congelados; carga inválida descartada | unitário |

---

## 13. Riscos, dívidas e decisões do dono

| # | Questão / risco | Padrão proposto no staging | Impacto |
|---|---|---|---|
| Q1 | Quem pode entregar medalha? | `ceremony.honors` para comando/staff | Alto |
| Q2 | A Carreira é obrigatória para a honra oficial? | não: sem ela a honra fica `official = false` + `HonorUnsynced` | Médio |
| Q3 | Retenção (100/100 no perfil, 500 no histórico) atende LGPD? | sim no staging; prazo formal é decisão do dono | Médio |
| Q4 | Uso de viatura exige divisão dona ou lista explícita? | lista `allowedDivisions`, senão a divisão dona; `requisition` libera | Alto |
| Q5 | Tempo máximo de uso e punição por atraso? | `overdue` após 120 min, sem punição | Médio |
| Q6 | Motorista precisa de "carteira" por classe? | não nesta versão: nível + divisão + permissão | Médio |
| Q7 | A Agenda substitui a aba `Ops.Agenda` do Centro? | recomendado sim; enquanto não, duas coleções | Alto |
| Q8 | Comunicado é a coleção `notices` ou uma entrada de calendário? | `notices` (boletim com leitura); entradas têm tipos próprios | Baixo |
| Q9 | Auditoria de leitura do boletim? | não: leitura não é privilégio | Baixo |
| Q10 | Devolução à força de alvo offline aguarda o retorno dele? | `unsynced` + `SyncProfile` no próximo login | Médio |
| Q11 | A UI de formaturas deve animar no pátio? | fora deste escopo (Equipes 6/9) | Baixo |
| Q12 | Migrar algo do legado? | apenas fixtures v0 conhecidas; não há histórico antigo no jogo | Médio |

> [!warning] Riscos abertos
> - Permissões `ceremony.*`, `garage.*` e `agenda.*` ainda não existem no `Policy`: sem elas, `Has` = false e todas as ações de escrita são negadas (fail-closed).
> - `IdentityService` é opcional na Garagem: sem ele, a checagem de divisão falha fechada (usa apenas `requisition`/`admin`).
> - A sobreposição de agenda com o Centro de Operações precisa de decisão do dono antes de produção.

---

## 14. Rastreabilidade

**Arquivos (staging):**

```text
game-source/EB-Sistemas/Cerimonial/
  README.md
  src/CeremonySchema.lua      src/CeremonyService.lua
  src/GarageSchema.lua        src/GarageService.lua
  src/AgendaSchema.lua        src/AgendaService.lua
  tests/harness.luau          tests/fakes.luau          tests/compile_test.luau
  tests/CeremonySchema_test.luau   tests/CeremonyService_test.luau
  tests/GarageSchema_test.luau     tests/GarageService_test.luau
  tests/AgendaSchema_test.luau     tests/AgendaService_test.luau
```

| Módulo | Funções principais |
|---|---|
| `CeremonySchema` | `VERSION`, `Namespaces`, `StoreKeys`, `Kinds`, `Statuses`, `Audiences`, `AudienceLevels`, `Limits`, `Events`, `Defaults`, `Normalize`, `Validate`, `ValidateCeremony`, `ValidateHistory`, `Migrate`, `NamespaceSpec`, `CanViewAudience` |
| `CeremonyService` | `Permissions`, `ScheduleCeremony`, `OpenCeremony`, `EnlistParticipant`, `LeaveCeremony`, `DeliverHonor`, `FinishCeremony`, `CancelCeremony`, `GetCeremony`, `GetUpcoming`, `GetHistory`, `GetHonors`, `GetView`, `Release` |
| `GarageSchema` | `VERSION`, `Namespaces`, `StoreKeys`, `Classes`, `VehicleStatuses`, `UseStatuses`, `ProfileUseStatuses`, `Limits`, `Events`, `Defaults`, `Normalize`, `Validate`, `ValidateVehicle`, `ValidateUse`, `Migrate`, `NamespaceSpec`, `IsOverdue` |
| `GarageService` | `Permissions`, `RegisterVehicle`, `UpdateVehicle`, `SetVehicleStatus`, `MoveVehicle`, `CheckOut`, `CheckIn`, `ForceReturn`, `SyncProfile`, `GetVehicle`, `GetVehicles`, `GetActiveUse`, `GetActiveUses`, `GetUse`, `GetMyHistory`, `GetUseHistory`, `GetSummary`, `Release` |
| `AgendaSchema` | `VERSION`, `Namespaces`, `StoreKeys`, `Kinds`, `Audiences`, `AudienceLevels`, `Priorities`, `EntryStatuses`, `RsvpStatuses`, `Limits`, `Events`, `Defaults`, `Normalize`, `Validate`, `ValidateEntry`, `ValidateNotice`, `Migrate`, `NamespaceSpec`, `CanViewAudience` |
| `AgendaService` | `Permissions`, `AddEntry`, `UpdateEntry`, `CancelEntry`, `PinEntry`, `SetRsvp`, `PublishNotice`, `PinNotice`, `RemoveNotice`, `MarkNoticeRead`, `GetCalendar`, `GetEntry`, `GetNotices`, `GetNotice`, `GetSummary`, `Release` |

**Contratos consumidos:** [[01 - EB Core - Contratos]] §7.1 (Identity), §7.2 (Permission), §7.3 (Data), §7.6 (Notification), §7.7 (Audit), §7.8 (Event).

**Contexto de RP:** [[08 - Carreira Militar]], [[09 - Centro de Operacoes]], [[12 - Sistema de Formacao]], [[Progressão]], [[Administração]].

---

## Links

[[Brief da Operacao]] · [[01 - EB Core - Contratos]] · [[08 - Carreira Militar]] · [[09 - Centro de Operacoes]] · [[12 - Sistema de Formacao]] · [[05 - Matriz de Autorizacao]] · [[Home]]
