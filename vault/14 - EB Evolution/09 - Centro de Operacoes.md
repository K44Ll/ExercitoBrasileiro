---
tags: [eb-evolution, centro-operacoes, ui, arquitetura, eb-core, fase-5]
status: especificado + protótipo em staging (jogo não editado)
autor: Thiago Carvalho (Equipe 8 - Centro de Operações)
data: 2026-12-17
studio_id: f4086611-5482-4136-b54c-4a6a44edff81
---

# 09 - Centro de Operações

> [!info] Papel deste documento
> Especifica o **Centro de Operações** institucional do Exército Brasileiro [EB] - telas, wireframes, hierarquia de permissões, dados consumidos do EB Core, eventos e estados - e registra o **protótipo em staging** dos módulos de dados/controller já implementados e testados em Lune.
> Fontes: [[Brief da Operacao]], [[01 - EB Core - Contratos]], [[03 - Arquitetura do Sistema de UI]], [[04 - Guia de Identidade Visual]], código real em `game-source/EB-Core/` e `game-source/EB-Sistemas/CentroOperacoes/`.
> **Nada foi editado no jogo.** Este documento e os arquivos de staging são os únicos artefatos produzidos.

> [!success] Estado em uma linha
> `OpsCenterSchema.lua` + `OpsCenterService.lua` implementados em `game-source/EB-Sistemas/CentroOperacoes/src/`, com **36 testes Lune verdes** (13 de schema + 23 de serviço). A GUI do cliente e a ligação no Bootstrap ficam para as fases seguintes (§11.4).

## 0. Resumo executivo

| Item | Decisão |
|---|---|
| Natureza | Painel institucional de situação, comando e administração, aberto no complexo (QG) e por menu autorizado |
| Telas | 9: Visão Geral, Mapa, Divisões, Efetivo, Treinamentos, Comunicados, Agenda, Estatísticas, Administração |
| Autoridade | Servidor. A GUI nunca decide o que exibir além do payload que o servidor mandou |
| Permissão | `PermissionService` é a única fonte; o Centro propõe o catálogo `ops.*` para a Equipe 1 codificar em `Policy` |
| Hierarquia | Praça (2-4) → Graduado (5-8) → Oficial (9-15) → Comando (16-20); sobreposições por divisão (CIE, PE, BAC, FE); staff/owner no topo |
| Dados | `IdentityService`, `PermissionService`, `InterfaceService`, `NotificationService`, `EventService`, `AuditService`, `DataService`, `EconomyService` - nenhum serviço próprio duplicado |
| Persistência | Store global `EBOpsCenter_v1` (comunicados, agenda, treinamentos) via `DataService:OpenGlobalStore`; marcas de leitura no namespace `opsCenter` do perfil |
| Estados | `ready` · `empty` · `degraded` · `denied` · `error` (envelope único, §3.2) |
| Staging | 2 módulos puros + harness + fakes + 2 suítes de teste; Lune 0.11.2 |

## 1. Escopo, método e limites

### 1.1 Objetivo

Transformar o Centro de Operações em uma instituição funcional dentro do jogo:

- **mapa interativo** do complexo com status vivo por zona;
- **situação das divisões**, efetivo online e treinamentos ativos;
- **comunicados, agenda e estatísticas** operacionais;
- **informação administrativa** (sessão, permissões, saúde do serviço, auditoria);
- tudo com autorização de servidor, texto validado, auditoria das ações privilegiadas e degradação honesta quando um serviço falha.

### 1.2 Fontes lidas

| Fonte | Uso |
|---|---|
| [[Brief da Operacao]] | fase 5, contratos entre equipes, roster (Equipe 8) |
| [[01 - EB Core - Contratos]] | APIs de `InterfaceService`, `PermissionService`, `IdentityService`, `NotificationService`, `AuditService`, `DataService`, `EconomyService`, `EventService` |
| [[03 - Arquitetura do Sistema de UI]] | `UITheme` v2, `UIComponents` v1, camadas de `DisplayOrder`, responsividade, `UIRegistry` |
| [[04 - Guia de Identidade Visual]] | paleta, tipografia, espaçamento, estados, contraste |
| `game-source/EB-Core/src/*` | implementações reais de `PermissionService`, `IdentityService`, `InterfaceService`, `DataService`, `Policy`, `Types` |
| `game-source/EB-Core/tests/*` | convenção de testes Lune (harness, fakes, módulos puros) |

### 1.3 Não-objetivos

- Não editar o jogo nem o Studio nesta rodada (sem `place` publicado, sem GUI criada).
- Não construir a GUI do cliente (Equipe 6) - o contrato de payload está pronto para ela.
- Não alterar `Policy` (Equipe 1) - o catálogo `ops.*` é uma **proposta**.
- Não definir regras de negócio de economia, punição ou patente (Equipes 2/4/5).
- Não criar barramento de eventos, validação de remote, chat ou DataStore paralelos.

### 1.4 Estado da implementação

| Entregável | Estado |
|---|---|
| Especificação (este documento) | ✅ |
| `OpsCenterSchema.lua` | ✅ implementado em staging |
| `OpsCenterService.lua` | ✅ implementado em staging |
| Testes Lune | ✅ 36 pass, 0 fail |
| GUI do cliente | ⚪ planejado (Equipe 6) |
| `ops.*` em `Policy` | ⚪ depende da Equipe 1 |
| Ligação no `EBCoreBootstrap` | ⚪ planejado (§11.4) |
| Cadastro do remote no `ACRemoteRegistry` | ⚪ depende da Equipe 2 |

## 2. Conceito e princípios

### 2.1 O que é o Centro

O Centro de Operações é a **sala de situação** do Exército: um painel único onde o militar consulta o estado do complexo, das divisões e da tropa, recebe ordens e agenda, e onde o comando administra comunicados, treinamentos e a agenda institucional. É o equivalente funcional de uma "Central de Comando" com linguagem de repartição pública, não de jogo arcade.

**Personalidade:** institucional, hierárquica, legível, sóbria (Guia de Identidade Visual §1.1). Pensa em painéis, status e permissões.

### 2.2 Princípios

1. **O servidor é a única autoridade.** A GUI abre telas via `InterfaceService`; toda ação do cliente é uma *intenção* revalidada no servidor.
2. **Um dado, uma fonte.** Efetivo vem do `IdentityService`; permissão do `PermissionService`; dinheiro do `EconomyService`; auditoria do `AuditService`; persistência do `DataService`. O Centro agrega, não duplica.
3. **Hierarquia visível.** Cada tela mostra o que o posto permite ver - e o que foi mascarado por precedência aparece mascarado, não some sem explicação.
4. **Mínimo necessário.** Nome de outro militar só com `ops.roster`; detalhe sensível só com `ops.roster.detail` e precedência; zona restrita só com autorização da zona.
5. **Degradar, nunca derrubar.** Falha de identidade, store, notificação ou auditoria vira aviso no painel - o serviço continua respondendo.
6. **Nada de texto arbitrário.** Comunicados e agenda são escritos por militares autorizados, validados e filtrados (`TextSafety` + filtro da Roblox) antes de exibir.
7. **Auditável.** Publicar, fixar, abrir/encerrar treinamento e gerenciar agenda geram trilha.

### 2.3 Pontos de acesso

| Modo | Onde | Regra |
|---|---|---|
| Local | Prédio do Quartel-General (`qg`) via `ProximityPrompt` | Abre `Ops.Overview` para quem tem `ops.access` |
| Menu | Entrada no menu principal (somente se autorizado) | Mesmo `screenId`; a GUI filtra abas por `screens[].available` |
| Deep link | `InterfaceService:Open(player, "Ops.<Tela>", payload)` de outro sistema | Sempre revalidado na tela |

Não existe segundo ponto de abertura fora do `InterfaceClient` (§9.3 dos contratos do EB Core).

## 3. Arquitetura de informação e navegação

### 3.1 Mapa de telas

```mermaid
flowchart LR
    HUB["Ops.Overview<br/>(hub)"] --> MAP["Ops.Map"]
    HUB --> DIV["Ops.Divisions"]
    HUB --> ROS["Ops.Roster"]
    HUB --> TRN["Ops.Trainings"]
    HUB --> ANN["Ops.Announcements"]
    HUB --> AGD["Ops.Agenda"]
    HUB --> STA["Ops.Stats"]
    HUB --> ADM["Ops.Admin"]
    MAP -. "selectZone" .-> MAP
    ROS -. "setFilter" .-> ROS
    TRN -. "start / finish / enlist" .-> TRN
    ANN -. "publish / pin / markRead" .-> ANN
    AGD -. "addEntry / removeEntry / rsvp" .-> AGD
    ADM -. "queryAudit / refresh" .-> ADM
```

- Uma `ScreenGui` (`Menu_CentroOperacoes`) com controlador de abas; cada aba é um `screenId` registrado no `InterfaceService` (autorização individual).
- Abas sem permissão **não são desenhadas**; o payload da Visão Geral entrega `screens[]` com `available`.
- A mesma tela pode ser aberta direto por deep link (ex.: ocorrência no mapa → `Ops.Map`).

### 3.2 Envelope de visão (payload único)

Todas as telas retornam o mesmo envelope (congelado em profundidade no servidor):

```lua
{
  screenId = "Ops.Overview",
  state = "ready",              -- ready | empty | degraded | denied | error
  generatedAt = 1797500000,     -- segundos Unix (clock injetado)
  schemaVersion = "0.1.0",
  serviceVersion = "0.1.0",
  viewer = {
    userId = 123, name = "Silva", patente = "[Cap]", division = "[CIE]",
    subdivision = "1ª", teamName = "[OF] Oficiais", device = "M",
    level = 12, role = "oficial", degraded = false,
  },
  notices = { { key = "store", code = "WRITE_FAILED", severity = "warning",
                text = "Persistência indisponível: alterações podem não ser salvas." } },
  data = { ... },               -- específico da tela
}
```

Regras:

- `denied` não é payload: `GetView` retorna `false, "DENIED"` e nada é enviado à GUI.
- `notices` nunca vazia ⇒ `state = "degraded"` (degradação vence `empty`).
- Nenhum payload contém tabela de `Policy`, IDs de admin de outros jogadores, segredos ou texto de chat.
- Orçamento de payload por tela (`maxPayloadBytes` no `InterfaceService`): Visão Geral/Treinamentos/Administração 4 KB; Mapa/Efetivo/Comunicados/Agenda/Estatísticas 8 KB.

### 3.3 Estados

| Estado | Quando | UI |
|---|---|---|
| `ready` | Dados completos | Conteúdo normal |
| `empty` | Consulta legítima sem itens | `EmptyState` com ícone 32 + texto do `emptyState` da tela |
| `degraded` | Uma dependência falhou (store, identidade, auditoria…) | Faixa de aviso `Warning` no topo + conteúdo disponível |
| `denied` | Sem permissão | Não abre; o cliente mostra "Acesso restrito" e não desenha a aba |
| `error` | Falha inesperada do builder | "Não foi possível carregar" + botão `Tentar novamente` (ação `refresh`) |

Estados de interação dos controles seguem o Guia de Identidade Visual §11 (default, hover, pressed, selected, focused, disabled, loading).

## 4. Telas

> Convenção dos wireframes: largura desktop ≥ 900 px. No mobile (< 900 px) vira coluna única com abas em dropdown; alturas de linha 44/56/72 px.

### 4.1 Visão Geral - `Ops.Overview`

**Permissão:** `ops.access` · **Ações:** nenhuma · **Refresh:** 30 s

```
┌──────────────────────────────────────────────────────────────────────────────┐
│ ┌EB┐ CENTRO DE OPERAÇÕES        [● NORMAL]     [Cap] Silva · [OF]   [Fechar ✕] │
│ ──────────────────────────────────────────────────────────────────────────── │
│ [Visão geral] [Mapa] [Divisões] [Efetivo] [Treinamentos] [Comunicados] ...    │
│ ┌───────────────────────────────┐ ┌───────────────────────────────┐          │
│ │ EFETIVO ONLINE            10  │ │ TREINAMENTOS               1  │          │
│ │ 3 oficiais                    │ │ 1 programado                  │          │
│ └───────────────────────────────┘ └───────────────────────────────┘          │
│ ┌───────────────────────────────┐ ┌───────────────────────────────┐          │
│ │ COMUNICADOS                2  │ │ OCORRÊNCIAS                0  │          │
│ │ não lidos                     │ │ 0 críticas                    │          │
│ └───────────────────────────────┘ └───────────────────────────────┘          │
│ SITUAÇÃO DAS DIVISÕES                                                        │
│   [CIE] 1 · [BAC] 0 · [FE] 0 · [PE] 1 · Quadro Geral 8                        │
│ PRÓXIMA AGENDA                    ┌────────────────────────────────────────┐ │
│   18:00 Formatura geral           │ Formatura geral · Pátio de Formaturas  │ │
│ ÚLTIMO COMUNICADO                 │ [formatura] 18:00                      │ │
│   [URGENTE] Ordem do dia          └────────────────────────────────────────┘ │
└──────────────────────────────────────────────────────────────────────────────┘
```

**Recebe:** `cards[4]` (online, trainings, unread, incidents), `status {code,label}`, `divisions[]`, `screens[]` (abas disponíveis), `trainings {active,scheduled}`, `incidents {open,critical}`, `announcements {unread, latest}`, `agenda {next}`, `map {zones, underTraining}`.

**Deriva:** `status.code` = `critico` se ocorrência alta/crítica; `atencao` se ocorrência aberta ou identidade degradada; senão `normal`.

### 4.2 Mapa do Complexo - `Ops.Map`

**Permissão:** `ops.map` (+ `ops.map.restricted` para detalhe de zona restrita) · **Ações:** `selectZone` · **Refresh:** 20 s

```
┌──────────────────────────────────────────────────────────────────────────────┐
│ MAPA DO COMPLEXO                                                    [Fechar ✕] │
│ ──────────────────────────────────────────────────────────────────────────── │
│ LEGENDA  ● Operacional  ◐ Treinamento  ▲ Ocorrência  ▨ Restrita  ○ Fechada  ? │
│                                                                              │
│    ┌ QG ───────────┐                              ┌ Torre ─────┐             │
│    │ ● Operacional │                              │ ● Interna   │             │
│    └───────────────┘                              └─────────────┘             │
│              ┌─────────── Pátio de Formaturas ◐ ──────────┐                  │
│    ┌ Academia ┐   ┌ Enfermaria ┐   ┌ Base do CIE ▨ ┐                         │
│    ┌ Garagem  ┐   ┌ Base PE ─┐   ┌ Comandos ▨ ┐                             │
│    ┌ Armarias ┐   ┌ Prisão  ┐   ┌ Forças Especiais ┐                        │
│              └────────── Portaria Principal ─────────┘                       │
│ ──────────────────────────────────────────────────────────────────────────── │
│ SELECIONADO: Pátio de Formaturas                                             │
│ Status: Em treinamento · Ocupação: 6   Nota: Treinamento ativo: Formação Básica│
│ [ Ver treinamento ]  [ Voltar ao mapa ]                                       │
└──────────────────────────────────────────────────────────────────────────────┘
```

**Recebe:** `zones[]` (`id, name, kind, sensitivity, division, map{x,y}, status, statusLabel, occupants, note, masked, incident{count,severity,summary?}`), `counts` por status, `legend`, `grid {columns,rows}`.

**Interação:** clicar em uma zona envia `Ops.Map:selectZone { zoneId }`; o servidor devolve a zona já mascarada conforme a autorização. A GUI só pinta o retorno - nunca infere ocupação.

### 4.3 Situação das Divisões - `Ops.Divisions`

**Permissão:** `ops.divisions` · **Ações:** nenhuma · **Refresh:** 30 s

```
┌──────────────────────────────────────────────────────────────────────────────┐
│ SITUAÇÃO DAS DIVISÕES                                              [Fechar ✕] │
│ ──────────────────────────────────────────────────────────────────────────── │
│ 10 militares online · 3 divisões com efetivo                                  │
│ ┌──────────────────────────────────────────────────────────────────────────┐ │
│ │ [CIE] Centro de Inteligência do Exército             1 online · ativa    │ │
│ │       comando 0 · oficiais 0 · graduados 1 · praças 0                     │ │
│ ├──────────────────────────────────────────────────────────────────────────┤ │
│ │ [PE] Polícia do Exército                             1 online · ativa     │ │
│ │       comando 0 · oficiais 0 · graduados 1 · praças 0                     │ │
│ ├──────────────────────────────────────────────────────────────────────────┤ │
│ │ [BAC] Comandos                                       0 online · sem efetivo│ │
│ └──────────────────────────────────────────────────────────────────────────┘ │
└──────────────────────────────────────────────────────────────────────────────┘
```

**Recebe:** `total`, `withTroops`, `divisions[]` (`code, tag, name, online, buckets{comando,oficial,graduado,praca}, degraded, status, viewerDivision`).

**Regra:** identidade degradada conta no efetivo e aparece como aviso na divisão; divisão desconhecida (`[Dev]`, `[Co-Dev]`, `N/A`) cai em **Quadro Geral**.

### 4.4 Efetivo Online - `Ops.Roster`

**Permissão:** `ops.roster` (+ `ops.roster.detail` para detalhe) · **Ações:** `setFilter` · **Refresh:** 30 s

```
┌──────────────────────────────────────────────────────────────────────────────┐
│ EFETIVO ONLINE                                                     [Fechar ✕] │
│ [ Buscar nome ou ID ]   Time: [todos ▾]   Divisão: [todas ▾]                  │
│ ──────────────────────────────────────────────────────────────────────────── │
│ PATENTE   NOME         DIVISÃO   TIME                    DETALHE              │
│ [SCmdt]   Marechal     N/A       [OF] Oficiais           ▨ mascarado          │
│ [Gen-Ex]  General      N/A       [OF] Oficiais           completo             │
│ [Cap]     Capitao      N/A       [OF] Oficiais           completo             │
│ [ST]      PolicialPE   [PE]      [PE] Polícia do Exército completo            │
│ ...                                                                          │
│ ──────────────────────────────────────────────────────────────────────────── │
│ Página 1 de 2 · 15 militares                        [◀ Anterior] [Próxima ▶]  │
└──────────────────────────────────────────────────────────────────────────────┘
```

**Recebe:** `filter {query,page,team,division,sort}`, `page`, `pageSize` (12, máx. 24), `total`, `pages`, `canSeeDetail`, `entries[]` (`userId, name, patente, level, divisionCode, divisionTag, teamName, degraded, detail = full|masked|hidden, device?, subdivision?, course?`).

**Mascaramento:** `detail` exige `ops.roster.detail` **e** precedência (`viewer.level >= member.level`), exceto a própria linha e `ops.admin`. Sem a permissão, `detail = hidden` e os campos sensíveis nunca saem do servidor.

### 4.5 Treinamentos - `Ops.Trainings`

**Permissão:** `ops.trainings` (+ `ops.trainings.manage` para abrir/encerrar) · **Ações:** `start`, `finish`, `enlist` · **Refresh:** 30 s

```
┌──────────────────────────────────────────────────────────────────────────────┐
│ TREINAMENTOS                                                  [+ Novo] [✕]   │
│ ──────────────────────────────────────────────────────────────────────────── │
│ ATIVOS (1 de 12)                                                             │
│ ┌──────────────────────────────────────────────────────────────────────────┐ │
│ │ Formação Básica · Pátio de Formaturas                      18:00 · ativo  │ │
│ │ Instrutor: Capitao · 1/12 alistados                                        │ │
│ │ [ Alistar-se ]   [ Encerrar ]                                             │ │
│ └──────────────────────────────────────────────────────────────────────────┘ │
│ PROGRAMADOS (0)                                                              │
│ ENCERRADOS (recentes)                                                        │
│   Curso de Cabo · Academia · 16/12 · 8 alistados                              │
└──────────────────────────────────────────────────────────────────────────────┘
```

**Recebe:** `canManage`, `active[]`, `scheduled[]`, `finished[]` (até 10), `courses[]`, `locations[]`, `counts {active, scheduled, maxActive}`.

**Item:** `id, course, courseName, minLevel, instructorUserId, instructorName, location, locationName, seats, enlisted, startsAt, endsAt, status, joined, canEnlist`.

**Regras:** instrutor precisa do nível mínimo do curso (ou `ops.admin`); um curso não pode ter dois treinamentos abertos ao mesmo tempo; máximo 12 ativos; alistar exige nível do curso e vaga; o mapa reflete o treinamento ativo na zona.

### 4.6 Comunicados - `Ops.Announcements`

**Permissão:** `ops.board` (+ `ops.broadcast` para publicar/fixar) · **Ações:** `publish`, `pin`, `markRead` · **Refresh:** 60 s

```
┌──────────────────────────────────────────────────────────────────────────────┐
│ COMUNICADOS                                            [+ Publicar] [Fechar ✕]│
│ ──────────────────────────────────────────────────────────────────────────── │
│ ┌─ [URGENTE] ─ Ordem do dia ────────────────────────── 17/12 14:02 ─────────┐ │
│ │ Apresentar no pátio às 18h, farda de gala.                  autor: Staff    │ │
│ │ [ ✓ Marcar como lido ]                                                    │ │
│ └──────────────────────────────────────────────────────────────────────────┘ │
│ ┌─ [IMPORTANTE] ─ Retorno ao quartel ──────────────── 16/12 09:10 ─────────┐ │
│ │ ...                                                                       │ │
│ └──────────────────────────────────────────────────────────────────────────┘ │
│ 2 comunicados não lidos · exibindo 20 de 25                                   │
└──────────────────────────────────────────────────────────────────────────────┘
```

**Recebe:** `canPublish`, `unread`, `total`, `truncated`, `items[]` (`id, title, body, priority, priorityLabel, audience, audienceLabel, authorName, createdAt, pinned, read, expiresAt`), `priorities`, `audiences`.

**Regras:** visibilidade por audiência (`tropa` = nível 2+, `oficiais` = 9+, `comando` = 16+); comunicado expirado some; fixados primeiro, depois os mais novos; marcar como lido grava no perfil e não audita (leitura não é privilégio); publicar/fixar audita, notifica e emite evento.

### 4.7 Agenda - `Ops.Agenda`

**Permissão:** `ops.board` (+ `ops.agenda.manage` para gerenciar) · **Ações:** `addEntry`, `removeEntry`, `rsvp` · **Refresh:** 60 s

```
┌──────────────────────────────────────────────────────────────────────────────┐
│ AGENDA                                                [+ Entrada] [Fechar ✕]  │
│ ──────────────────────────────────────────────────────────────────────────── │
│ HOJE                                                                         │
│   18:00  Formatura geral · Pátio de Formaturas · 90 min                       │
│          Comando · ✓ 3   ✕ 1   ? 2       [Confirmar] [Talvez] [Ausente]       │
│ PRÓXIMOS 7 DIAS                                                              │
│   19/12  Curso de Oficial · Academia de Formação · 120 min                    │
│ DEPOIS                                                                       │
│ ÚLTIMOS 7 DIAS                                                               │
└──────────────────────────────────────────────────────────────────────────────┘
```

**Recebe:** `canManage`, `sections[{id,label,items[]}]`, `kinds`, `audiences`, `rsvpStatuses`.

**Item:** `id, title, description, kind, kindLabel, startsAt, durationMin, audience, audienceLabel, zoneId, locationName, authorName, rsvp, rsvpCounts{yes,no,maybe}`.

**Regras:** só datas futuras ao criar (`CONFLICT` se passada); máx. 100 entradas; seções por dia UTC (o cliente formata fuso local); RSVP gravado na própria entrada; item invisível à audiência retorna `NOT_FOUND` (sem vazar existência).

### 4.8 Estatísticas - `Ops.Stats`

**Permissão:** `ops.stats` (+ `ops.stats.full` para economia) · **Ações:** nenhuma · **Refresh:** 60 s

```
┌──────────────────────────────────────────────────────────────────────────────┐
│ ESTATÍSTICAS                                                       [Fechar ✕] │
│ ──────────────────────────────────────────────────────────────────────────── │
│ EFETIVO        10 online · 1 identidade degradada                             │
│ POR TIME       [OF] Oficiais 6 · [GD] Graduados 2 · [PR] Praças 1 · [CIE] 1   │
│ NÍVEIS         Comando 3 · Oficiais 3 · Graduados 3 · Praças 1                │
│ TREINAMENTOS   1 ativo · 0 programados · 0 encerrados hoje · 1 vaga usada     │
│ COMUNICADOS    5 no total · 1 urgente                                         │
│ AGENDA         1 hoje · 2 nos próximos 7 dias                                 │
│ OCORRÊNCIAS    2 abertas (1 alta, 1 média)                                    │
│ ECONOMIA       indisponível para este posto  |  circulante: 123.456 · 42 ops  │
└──────────────────────────────────────────────────────────────────────────────┘
```

**Recebe:** `online {total, byTeam[], degraded}`, `levels {comando, oficial, graduado, praca, semNivel}`, `trainings {active, scheduled, finishedToday, seatsUsed}`, `announcements {total, urgent}`, `agenda {today, next7d}`, `incidents {open, bySeverity}`, `economy {available, circulating?, operations24h?}`.

**Regra:** economia só sai do servidor com `ops.stats.full` **e** `EconomyService` presente; caso contrário `available = false`. Valores são agregados - nunca saldo de outro jogador.

### 4.9 Administração - `Ops.Admin`

**Permissão:** `ops.admin` (+ `audit.read` para consultar a trilha) · **Ações:** `queryAudit`, `refresh` · **Refresh:** 120 s

```
┌──────────────────────────────────────────────────────────────────────────────┐
│ ADMINISTRAÇÃO                                                      [Fechar ✕] │
│ ──────────────────────────────────────────────────────────────────────────── │
│ SESSÃO        Papel: staff · Nível: 18 · Patente: [Cel] · Divisão: N/A       │
│               Permissões (19): ops.access, ops.admin, ops.broadcast, ...     │
│               Grants: (nenhum)                                               │
│ SERVIÇO       OpsCenterService 0.1.0 · Schema 0.1.0 · Desde 12:00 · 1234 s   │
│ DEPENDÊNCIAS  Identidade ok · Interface ok · Notificações ok · Auditoria ok   │
│               Store ok · Eventos ok · Economia off                           │
│ COLEÇÕES      Comunicados 5 · Agenda 3 · Treinamentos 2                      │
│ AUDITORIA     [ Consultar trilha ]   (requer audit.read)                     │
│ DEGRADADO     (nenhum)                                                       │
└──────────────────────────────────────────────────────────────────────────────┘
```

**Recebe:** `viewer {name, role, level, patente, division, permissions[], grants[]}`, `service {version, schemaVersion, startedAt, uptime, started}`, `dependencies {}`, `collections {announcements, agenda, trainings}`, `audit {available, canQuery}`, `degraded[]`.

**Regras:** o snapshot é o do `PermissionService` (read-only), sem a tabela de `Policy`; `queryAudit` retorna no máximo 25 registros e exige `audit.read`; a consulta em si passa a ser registrada pela trilha do EB Core.

## 5. Mapa interativo do complexo

### 5.1 Zonas

Coordenadas normalizadas (0..1) de um esquema 2D - **não** são posição no mundo 3D. `sensitivity`: `public` (todos veem), `internal` (status visível, detalhe operacional), `restricted` (detalhe mascarado sem autorização).

| Zona | Nome | Tipo | Sensibilidade | Divisão |
|---|---|---|---|---|
| `qg` | Quartel-General | comando | internal | - |
| `torre` | Torre de Observação | segurança | internal | - |
| `patio` | Pátio de Formaturas | cerimonial | public | - |
| `academia` | Academia de Formação | formação | public | - |
| `enfermaria` | Enfermaria | saúde | public | - |
| `cie` | Base do CIE | inteligência | restricted | CIE |
| `garagem` | Garagem e Logística | logística | internal | - |
| `pe` | Quartel da Polícia do Exército | segurança | restricted | PE |
| `bac` | Centro de Comandos | operações | restricted | BAC |
| `armaria` | Armarias | segurança | restricted | - |
| `prisao` | Prisão Militar | segurança | restricted | PE |
| `fe` | Base das Forças Especiais | operações | restricted | FE |
| `portaria` | Portaria Principal | acesso | public | - |

### 5.2 Estados de zona e mascaramento

| Estado | Origem | Como aparece |
|---|---|---|
| `operational` | default / fonte viva | ● verde `Success` |
| `training` | treinamento ativo na zona (sobrepõe a fonte) | ◐ acento + nota "Treinamento ativo: <curso>" |
| `incident` | ocorrência aberta na zona | ▲ `Warning`/`Danger` por severidade |
| `restricted` | zona mascarada para o observador | ▨ `TextMuted` + "Acesso restrito" |
| `closed` | fonte viva | ○ `Disabled` |
| `unknown` | fonte ausente ou valor inválido | ? `TextMuted` |

Regra de mascaramento (`OpsCenterService:_canSeeZone`): zona `restricted` só mostra ocupação/nota se o observador tiver `ops.map.restricted` **ou** pertencer à divisão dona da zona. Mascarado ⇒ ocupação `nil`, nota "Acesso restrito", ocorrência oculta. Nunca só cor: todo estado tem rótulo textual.

### 5.3 Interação

- Toque/clique/ENTER na zona → `Ops.Map:selectZone` (cooldown 0,2 s).
- Painel de detalhe abaixo do mapa; no mobile vira bottom sheet.
- Gamepad: cada zona é um botão focável em `SelectionGroup`; anel de foco `Focus` 2 px.
- A GUI não faz zoom 3D nem mostra posição de jogador - o mapa é situacional, não tático. Uma segunda iteração pode adicionar "holo-mapa" 3D no QG (fora deste escopo).

## 6. Hierarquia de permissões

### 6.1 Catálogo proposto `ops.*`

A autorização real continua no `PermissionService`; esta tabela é a **proposta** para a Equipe 1 codificar em `Policy` (`Policy.Permissions`, `Policy.LevelPermissions`, `Policy.Roles`).

| Permissão | O que libera |
|---|---|
| `ops.access` | Abrir o Centro (Visão Geral) |
| `ops.board` | Ler comunicados e agenda |
| `ops.map` | Ver o mapa do complexo |
| `ops.map.restricted` | Ver detalhe de zonas restritas |
| `ops.roster` | Ver efetivo online nominal |
| `ops.roster.detail` | Ver detalhe sensível (subdivisão, curso, dispositivo) |
| `ops.divisions` | Ver situação das divisões |
| `ops.trainings` | Ver treinamentos |
| `ops.trainings.manage` | Abrir/encerrar treinamentos |
| `ops.stats` | Ver estatísticas agregadas |
| `ops.stats.full` | Ver estatística econômica |
| `ops.broadcast` | Publicar/fixar comunicados |
| `ops.agenda.manage` | Gerenciar a agenda |
| `ops.admin` | Painel administrativo |
| `audit.read` | Consultar a trilha (já existe no EB Core) |

### 6.2 Matriz por patente (nível do `Policy.PatenteLevels`)

| Permissão | Civil (1) | Praça (2-4) | Graduado (5-8) | Oficial (9-15) | Comando (16-20) | Staff/Owner |
|---|:-:|:-:|:-:|:-:|:-:|:-:|
| `ops.access` / `ops.board` | - | ✓ | ✓ | ✓ | ✓ | ✓ |
| `ops.map` / `ops.roster` / `ops.trainings` | - | - | ✓ | ✓ | ✓ | ✓ |
| `ops.divisions` / `ops.stats` / `ops.trainings.manage` | - | - | - | ✓ | ✓ | ✓ |
| `ops.map.restricted` / `ops.roster.detail` / `ops.stats.full` / `ops.agenda.manage` / `ops.broadcast` | - | - | - | - | ✓ | ✓ |
| `ops.admin` | - | - | - | - | - | ✓ |
| `audit.read` | - | - | - | - | - | ✓ (staff/owner; reviewer com grant) |

O Civil não acessa o Centro - é uma repartição militar. O piso é `[Rcr]`/`[Sd]` (nível 2).

### 6.3 Sobreposições por divisão

| Divisão | Ganha | Motivo |
|---|---|---|
| `[CIE]` | `ops.map.restricted` | Inteligência precisa do detalhe das zonas |
| `[PE]` | `ops.roster.detail` | Custódia/disciplina exige identificar militar |
| `[BAC]` | `ops.trainings.manage` | Instrutor de operações especiais |
| `[FE]` | `ops.trainings.manage` | Instrutor de forças especiais |

Sobreposições **não** substituem a hierarquia: um agente CIE de nível 6 ganha `ops.map.restricted`, mas continua sem `ops.stats`, `ops.admin` etc.

### 6.4 Tela → permissão

| Tela | `screenId` | Permissão | Escrita |
|---|---|---|---|
| Visão Geral | `Ops.Overview` | `ops.access` | - |
| Mapa | `Ops.Map` | `ops.map` | `selectZone` |
| Divisões | `Ops.Divisions` | `ops.divisions` | - |
| Efetivo | `Ops.Roster` | `ops.roster` | `setFilter` |
| Treinamentos | `Ops.Trainings` | `ops.trainings` | `start`, `finish`, `enlist` |
| Comunicados | `Ops.Announcements` | `ops.board` | `publish`, `pin`, `markRead` |
| Agenda | `Ops.Agenda` | `ops.board` | `addEntry`, `removeEntry`, `rsvp` |
| Estatísticas | `Ops.Stats` | `ops.stats` | - |
| Administração | `Ops.Admin` | `ops.admin` | `queryAudit`, `refresh` |

### 6.5 Ação → permissão → cooldown

| Ação | Chave | Permissão | Cooldown | Persiste | Audita |
|---|---|---|---|:-:|:-:|
| Publicar comunicado | `Ops.Announcements:publish` | `ops.broadcast` | 15 s | ✓ | ✓ |
| Fixar/desafixar | `Ops.Announcements:pin` | `ops.broadcast` | 2 s | ✓ | ✓ |
| Marcar lido | `Ops.Announcements:markRead` | `ops.board` | 0,5 s | perfil | - |
| Criar entrada na agenda | `Ops.Agenda:addEntry` | `ops.agenda.manage` | 5 s | ✓ | ✓ |
| Remover entrada | `Ops.Agenda:removeEntry` | `ops.agenda.manage` | 2 s | ✓ | ✓ |
| RSVP | `Ops.Agenda:rsvp` | `ops.board` | 1 s | ✓ | - |
| Abrir treinamento | `Ops.Trainings:start` | `ops.trainings.manage` | 5 s | ✓ | ✓ |
| Encerrar treinamento | `Ops.Trainings:finish` | `ops.trainings.manage` | 2 s | ✓ | ✓ |
| Alistar-se | `Ops.Trainings:enlist` | `ops.trainings` | 1 s | ✓ | - |
| Filtrar efetivo | `Ops.Roster:setFilter` | `ops.roster` | 0,2 s | sessão | - |
| Selecionar zona | `Ops.Map:selectZone` | `ops.map` | 0,2 s | - | - |
| Consultar auditoria | `Ops.Admin:queryAudit` | `ops.admin` + `audit.read` | 3 s | - | via EB Core |
| Atualizar painel | `Ops.Admin:refresh` | `ops.admin` | 1 s | - | - |

### 6.6 Regras de privacidade e mascaramento

1. **Efetivo:** nome/patente/divisão/time com `ops.roster`; subdivisão/curso/dispositivo só com `ops.roster.detail` **e** `viewer.level >= member.level` (ou a própria linha, ou `ops.admin`). Caso contrário: `masked`.
2. **Mapa:** zona restrita mascarada sem `ops.map.restricted`/divisão dona; ocorrência oculta em zona mascarada.
3. **Comunicados/agenda:** audiência mínima do item; item fora da audiência é invisível e ações sobre ele retornam `NOT_FOUND`.
4. **Economia:** só agregado e só com `ops.stats.full`.
5. **Administração:** snapshot de permissões do próprio jogador; nunca a tabela de `Policy`, IDs de admin de terceiros ou segredos.
6. **Auditoria:** exige `audit.read`; a consulta é registrada pelo próprio EB Core.

### 6.7 Audiência ≠ permissão

- **Permissão** decide se o militar pode executar a ação (servidor, `PermissionService`).
- **Audiência** decide para quem o comunicado/agenda foi escrito (`tropa`, `oficiais`, `comando`) - é conteúdo, não autoridade. Um graduado com `ops.board` não vê comunicado de `oficiais`; um oficial vê `tropa` e `oficiais`.

## 7. Integração com o EB Core

### 7.1 Serviços consumidos

| Serviço | Uso no Centro | APIs consumidas | Obrigatório | Se ausente/degradado |
|---|---|---|:-:|---|
| `PermissionService` | autorização de telas/ações, nível, papel, snapshot | `Has`, `GetLevel`, `GetRole`, `GetSnapshot` | ✓ | Serviço não inicia (`NOT_READY`) |
| `IdentityService` | efetivo, divisões, observador | `ForEachReady`, `Get`, `IsReady` | - | Efetivo vazio + aviso `identity` (estado `degraded`) |
| `InterfaceService` | telas, ações, HUD | `RegisterScreen`, `RegisterHud`, `OnAction`, `Open`, `Close`, `CloseAll`, `SetHudState` | - | Modo somente dados (payload retornado ao chamador) |
| `NotificationService` | toast/inbox de comunicados e agenda | `RegisterTemplate`, `NotifyAll` | - | Sem notificação; conteúdo continua no painel |
| `EventService` | eventos de domínio | `Define`, `Emit` | - | Sem evento; ação continua |
| `AuditService` | trilha das ações privilegiadas | `Record`, `Query` | - | Ação continua; consulta indisponível (`NOT_READY`) |
| `DataService` | store global + marcas de leitura | `OpenGlobalStore("EBOpsCenter_v1","OpsCenterService")` → `Get/Set/Update`; `Update(player,"opsCenter",fn)` | - | Memória do processo; aviso ao falhar |
| `EconomyService` | estatística agregada | `GetSummary` (paliativo até API oficial) | - | Economia `available = false` |

> [!warning] Regra de escritor único
> O Centro nunca escreve em `player.Team`, `leaderstats`, `Economia.Dinheiro` ou DataStore direto. Tudo passa pelos donos (§4.2 dos contratos). Um grep no staging encontra `0` escritas externas.

### 7.2 Eventos de domínio

Definidos no `EventService` no boot e emitidos pelo Centro:

| Evento | Quando | Payload |
|---|---|---|
| `OpsCenter.Started` / `OpsCenter.Stopped` | ciclo de vida | `{ at }` |
| `OpsCenter.Opened` / `OpsCenter.Closed` | tela aberta/fechada | `{ userId, screenId }` |
| `OpsCenter.AnnouncementPublished` | comunicado publicado | `{ id, authorUserId, audience, priority }` |
| `OpsCenter.AnnouncementRead` | leitura marcada | `{ userId, id }` |
| `OpsCenter.AgendaChanged` | entrada criada/removida | `{ id, action, authorUserId }` |
| `OpsCenter.TrainingStarted` | treinamento aberto | `{ id, course, instructorUserId, location }` |
| `OpsCenter.TrainingEnlisted` | militar alistado | `{ id, userId }` |
| `OpsCenter.TrainingFinished` | treinamento encerrado | `{ id, byUserId }` |
| `OpsCenter.ActionDenied` | negação de tela/ação | `{ userId, screenId?, action?, permission?, reason? }` |
| `OpsCenter.Degraded` | dependência falhou | `{ key, code }` |

Nenhum evento carrega texto de chat, segredo ou PII além do `userId` necessário.

### 7.3 Notificações

| Template | Dispara em | Dados |
|---|---|---|
| `OpsCenter.Announcement` | comunicado publicado | `{ title }` (severidade `warning` se urgente) |
| `OpsCenter.Training` | treinamento aberto | `{ course, location }` |
| `OpsCenter.Agenda` | entrada adicionada | `{ title }` |

Dedupe por `tag` (`ops-announcement-<id>`, `ops-training-<id>`, `ops-agenda-<id>`) e limite de 20/min são do `NotificationService` - o Centro não reimplementa.

### 7.4 `InterfaceService` - telas e ações registradas

No `Start`, para cada tela do schema:

```lua
interface:RegisterScreen({
  id = "Ops.Overview",
  permission = "ops.access",
  maxPayloadBytes = 4096,
  rate = { burst = 10, perSecond = 2 },
  singleton = true,
  closeOnDeath = true,
  closeOnTeamChange = true,
})
```

- HUD `OpsStatus` (badge de situação) registrada com `ops.access`; atualizada ao abrir a Visão Geral.
- Todas as ações da §6.5 são ligadas com `interface:OnAction(screenId, action, handler)`.
- O cliente nunca abre tela por conta própria; o Centro também não constrói GUI - só envia comandos.

### 7.5 Auditoria

Registros (`AuditService:Record`) das ações privilegiadas: publicar comunicado, fixar, criar/remover agenda, abrir/encerrar treinamento. Formato:

```lua
{
  category = "Admin",
  type = "ops.announcement.published",  -- ops.agenda.added | ops.training.started | ...
  actor = { kind = "player", uid = 123 },
  target = { kind = "none" },
  action = "publish",
  outcome = "success",
  detail = { id = "AN-...", audience = "tropa", priority = "normal" },  -- allowlist de primitivos
}
```

A consulta administrativa usa `AuditService:Query(filter, limit)` e exige `audit.read`; a própria consulta é auditada pelo EB Core.

### 7.6 Dados persistidos

| Onde | Chave | Conteúdo | Escritor |
|---|---|---|---|
| Store global `EBOpsCenter_v1` | `announcements` | mapa `id → comunicado` | `OpsCenterService` |
| Store global `EBOpsCenter_v1` | `agenda` | mapa `id → entrada` (com `rsvps`) | `OpsCenterService` |
| Store global `EBOpsCenter_v1` | `trainings` | mapa `id → treinamento` (com `enlisted`) | `OpsCenterService` |
| Perfil `opsCenter` | `read` | mapa `id → true` (marcas de leitura) | `OpsCenterService` via `DataService:Update` |

- Escritas usam `store:Update(chave, transform)`: a transformação roda sobre o valor real do store, então dois servidores não se sobrescrevem ao adicionar/remover registros diferentes. O mesmo registro é "última escrita vence".
- Falha de `Update` ⇒ `STORE_UNAVAILABLE`, estado local revertido (sem fantasma em memória) e aviso no painel.
- Leitura falha **nunca** vira "vazio gravado por cima": a coleção fica vazia em memória, mas a próxima escrita parte do valor real do store.

## 8. Modelo de dados e limites

### 8.1 Registros

```lua
-- comunicado
{ id, title, body, priority = "normal"|"important"|"urgent",
  audience = "tropa"|"oficiais"|"comando", pinned = boolean,
  expiresAt = number?, authorUserId, authorName, createdAt }

-- entrada de agenda
{ id, title, description = string?, kind = "formatura"|"treinamento"|"cerimonia"|"operacao"|"reuniao"|"outro",
  startsAt, durationMin = 15..480, audience, zoneId = string?,
  authorUserId, authorName, createdAt, rsvps = { [userIdString] = "yes"|"no"|"maybe" } }

-- treinamento
{ id, course, location, seats = 1..60, instructorUserId, instructorName,
  startsAt, endsAt = number?, status = "scheduled"|"active"|"finished",
  createdAt, enlisted = { [userIdString] = { userId, name, at } } }
```

### 8.2 Limites

| Limite | Valor |
|---|---|
| Comunicados | 50 (mais antigos descartados na carga) |
| Agenda | 100 |
| Treinamentos ativos | 12 (encerrados mantidos: 20 recentes na carga) |
| Vagas por treinamento | 60 |
| Título / corpo de comunicado | 64 / 512 |
| Título / descrição de agenda | 64 / 256 |
| Página do efetivo | 12 (máx. 24) |
| Filtro | 32 caracteres |
| Consulta de auditoria | 25 registros |

### 8.3 Identificadores

`<PREFIXO>-<clock>-<seq>` (`AN-`, `AG-`, `TR-`), com sufixo de 6 caracteres do `JobId` quando o Bootstrap injeta `instanceId` - ids únicos entre servidores. Limite de 48 caracteres validado na carga.

## 9. Especificação de UI/UX

### 9.1 Tokens e componentes

- **Tokens:** `UITheme` v2 (§3 de [[03 - Arquitetura do Sistema de UI]]) - cores, tipografia, espaçamento, raios, movimento. Nenhum hex solto.
- **Componentes:** `UIComponents` v1 - `Panel` (tela), `Button` (`Primary`/`Secondary`/`Ghost`/`Danger`/`Icon`), `Card` (linhas), `Bar` (status do mapa/estatística), `Notification`, `Confirm` (publicar/remover), `Menu` (abas no mobile), `Loading`.
- **Ícones:** família única outline 24 px; símbolos institucionais só com asset autorizado (sem emoji no produto final).

### 9.2 Camadas (`DisplayOrder`)

| Elemento | Camada | Ordem |
|---|---|---|
| Centro (menu) | `Panel` | 24 |
| Mapa em tela cheia (quando aberto do QG) | `Modal` | 32 |
| Confirmação de publicação/remoção | `Modal` | 31 |
| Toast de comunicado | `Toast` | 50 |

### 9.3 Responsividade e input

- Contêiner em `Scale` + `UISizeConstraint` (mín. 300×260, máx. 960×600 - o Centro é um painel largo); conteúdo em `Offset`.
- `ScreenInsets = CoreUISafeInsets` (interativo).
- ≥ 900 px: abas laterais + 2 colunas; < 900 px: 1 coluna, abas em dropdown, mapa em lista vertical de zonas.
- Teclado/mouse: `Activated`; gamepad: foco inicial no primeiro controle, `SelectionGroup` por modal, `B` fecha; toque: alvos ≥ 44×44, ações nas thumb zones.

### 9.4 Acessibilidade

- Contraste medido do Guia (ex.: `Text` × `Surface` 15,42:1; `Danger` só como texto com `DangerText`).
- Nunca só cor: status tem rótulo (● Operacional, ◐ Treinamento…), detalhe mascarado tem rótulo.
- Texto mínimo 12 px (14 no interativo mobile); `TextScaled` só com `UITextSizeConstraint`.
- `ReducedMotionEnabled` consultado por todo tween.

### 9.5 Movimento

Entrada de painel `Base` 0,18 s `Quad Out`; troca de aba fade 0,24 s; linha selecionada `Fast`; sem bounce. Com movimento reduzido: fade 0-0,09 s.

### 9.6 Microcopy

Rótulos curtos em PT-BR institucional: "Visão Geral", "Mapa do Complexo", "Efetivo Online", "Alistar-se", "Encerrar", "Publicar", "Confirmar", "Talvez", "Ausente", "Acesso restrito", "Sem dados". Números de multidão abreviados com uma casa (`1,2 mil`). Erros: "Sem permissão para esta ação.", "Não foi possível salvar. Tente novamente."

## 10. Segurança e anti-exploit

| Vetor | Mitigação |
|---|---|
| Cliente abre tela sozinho | Não existe remote "abra"; só `UICommand` do `InterfaceService` |
| Payload forjado | Handler do servidor revalida permissão, estado e campos (`Validate*`), com limite de tamanho e enums fechados |
| Texto injetado | Comunicados/agenda são texto de militar autorizado, validado (`CleanText`) e filtrado (`textFilter` obrigatório em produção) |
| Spam/flood | Rate do `InterfaceService` + cooldown por ação (15 s para publicar, 5 s para treinar…) |
| Escalada de privilégio | `PermissionService:Has` sempre; sobreposição de divisão não eleva acima do papel |
| Vazamento no effetivo | Campos sensíveis só com `ops.roster.detail` + precedência |
| Vazamento no mapa | Zona restrita mascarada; ocorrência oculta em zona mascarada |
| Consulta de auditoria abusiva | `audit.read` + limite 25 + cooldown + trilha da própria consulta |
| Store corrompido | Carga valida e corta; nada inválido entra na memória |
| Escrita externa | Nenhuma escrita em `Team`/`leaderstats`/`Dinheiro`/DataStore fora dos donos |
| Erro do builder | `pcall` → `INTERNAL`, aviso `Degraded`, serviço continua |

## 11. Implementação em staging

### 11.1 Arquivos

```
game-source/EB-Sistemas/CentroOperacoes/
  src/
    OpsCenterSchema.lua     -- catalogo, enums, zonas, divisoes, cursos, limites, validadores
    OpsCenterService.lua    -- agregacao das 9 telas, acoes, persistencia, eventos, auditoria
  tests/
    harness.luau            -- harness minimo (PASS/FAIL/resumo)
    fakes.luau              -- PermissionService, IdentityService, EventService, InterfaceService,
                            -- NotificationService, AuditService, store, data, sources, clock, player
    opscenter_schema_test.luau   -- 13 testes
    opscenter_service_test.luau  -- 23 testes
```

Módulos **puros** (sem serviços do Roblox, sem require de irmãos): o Bootstrap injeta `schema`, serviços e fakes em Lune. Protocolo de serviço: `Init(deps) → Start() → Stop()`, `Reset()` para testes.

### 11.2 API pública do `OpsCenterService`

| Método | Params | Retorno |
|---|---|---|
| `Init(deps)` / `Start()` / `Stop()` / `Reset()` | deps | ciclo de vida |
| `GetScreens(player)` | Player | `{ {id,title,order,available} }` |
| `GetView(player, screenId)` | Player, string | `(ok, code?, payload?)` |
| `Open(player, screenId?)` | Player, string? | `(ok, code?, payload?)` - via `InterfaceService` |
| `Close(player, screenId)` | Player, string | `(ok, code?)` |
| `PublishAnnouncement(player, spec)` | Player, spec | `(ok, code?, record?)` |
| `PinAnnouncement(player, id, pinned?)` | Player, string, boolean? | `(ok, code?, result?)` |
| `MarkAnnouncementRead(player, id)` | Player, string | `(ok, code?, {id, unread}?)` |
| `AddAgendaEntry(player, spec)` / `RemoveAgendaEntry(player, id)` | Player, spec/id | `(ok, code?, record?)` |
| `SetRsvp(player, id, status)` | Player, string, string | `(ok, code?, {counts}?)` |
| `StartTraining(player, spec)` / `FinishTraining(player, id)` / `EnlistTraining(player, id)` | Player, spec/id | `(ok, code?, record?)` |
| `SetRosterFilter(player, spec)` / `SelectZone(player, zoneId)` | Player, spec/string | `(ok, code?, result?)` |
| `QueryAudit(player, filter, limit?)` / `Refresh(player)` | Player, ... | `(ok, code?, result?)` |
| `HandleAction(player, screenId, action, payload)` | ... | `(ok, code?, result?)` - roteador do cliente |
| `Release(player)` | Player | `()` |

Convenção de retorno dos contratos (`§4.3`): `(ok, valor)` no sucesso, `(false, "CODIGO", detalhe?)` na falha esperada; nunca `error()` por falha esperada.

Códigos: `INVALID_ARG`, `DENIED`, `NOT_FOUND`, `LIMIT_REACHED`, `DUPLICATE`, `CONFLICT`, `COOLDOWN`, `NOT_READY`, `STORE_UNAVAILABLE`, `UNKNOWN_SCREEN`, `UNKNOWN_ACTION`, `INTERNAL`.

### 11.3 Testes

```powershell
C:\Users\Dell\.local\bin\lune.exe run game-source/EB-Sistemas/CentroOperacoes/tests/opscenter_schema_test.luau
C:\Users\Dell\.local\bin\lune.exe run game-source/EB-Sistemas/CentroOperacoes/tests/opscenter_service_test.luau
```

**Resultado (2026-12-17, Lune 0.11.2):** `RESUMO OpsSchema: 13 pass, 0 fail` · `RESUMO OpsService: 23 pass, 0 fail`.

| Suíte | Cobre |
|---|---|
| Schema (SC-01…13) | ids únicos, catálogo, zonas, hierarquia monotônica, sobreposições, validadores de comunicado/agenda/treinamento/filtro/consulta, `CleanText`, audiências, divisões |
| Serviço (SV-01…23) | ciclo de vida, negação sem permissão, agregação da visão geral, publicação com auditoria/evento/notificação/cooldown, audiência e leitura, filtro de texto, falha de store, carga inválida e limites, agenda (seções, RSVP, audiência), treinamentos (duplicata, nível, vagas, mapa), efetivo (paginação, filtros, mascaramento por precedência), mapa (mascaramento e ocorrência), estatísticas e economia com gate, administração e auditoria, interface, payload congelado, `Release`, identidade degradada, ids com salt, eventos definidos |

### 11.4 O que falta para entrar no jogo

1. **Equipe 1 (`Policy`):** adicionar o catálogo `ops.*` e a matriz da §6.2/§6.3 em `LevelPermissions`/`Roles`/sobreposições de divisão.
2. **Equipe 1 (`EBCoreBootstrap`):** instanciar o serviço com `schema`, `permissions`, `identity`, `events`, `interface`, `notifications`, `audit`, `store = data:OpenGlobalStore("EBOpsCenter_v1", "OpsCenterService")`, `data`, `economy`, `sources`, `clock = os.time`, `textFilter` (TextSafety + filtro da Roblox), `instanceId = game.JobId`.
3. **Equipe 6 (UI):** construir `Menu_CentroOperacoes` com um controller por `screenId` (`show/hide/update/onAction`) registrado no `InterfaceClient`; abas por `screens[].available`; mapa como grade de botões normalizados.
4. **Equipe 2 (Anti-Cheat):** validar o schema do remote `UIAction` no `ACRemoteRegistry` (o `InterfaceService` já é o portão).
5. **Mundo (Equipe 9):** `ProximityPrompt` no QG abrindo `Ops.Overview`; fonte viva de ocupação das zonas (`CollectionService`/atributos) para `sources.getZoneStatus`/`getIncidents`.
6. **QA (Equipe 11):** playtest do checklist da §12 em telefone, tablet, desktop e TV, nos 3 inputs.

## 12. Critérios de aceite

| ID | Critério | Tipo |
|---|---|---|
| OPS-01 | Sem permissão, `GetView` retorna `DENIED` e nenhum comando chega à GUI | unitário |
| OPS-02 | Hierarquia monotônica: nível maior nunca perde permissão do menor | unitário |
| OPS-03 | Efetivo mascara detalhe sem `ops.roster.detail` ou sem precedência (exceto self/admin) | unitário |
| OPS-04 | Zona restrita não expõe ocupação/nota/ocorrência sem `ops.map.restricted` ou divisão dona | unitário |
| OPS-05 | Publicar exige `ops.broadcast`, texto válido/filtrado, gera auditoria, evento e notificação | unitário |
| OPS-06 | Cooldowns por ação respeitados (`COOLDOWN` com `retryIn`) | unitário |
| OPS-07 | Limites (50/100/12/60) bloqueiam com `LIMIT_REACHED` | unitário |
| OPS-08 | Falha de store ⇒ `STORE_UNAVAILABLE`, nenhum fantasma em memória, visão `degraded` | unitário |
| OPS-09 | Carga inválida é descartada; coleção cortada ao limite | unitário |
| OPS-10 | Payloads são congelados em profundidade (mutação no cliente falha) | unitário |
| OPS-11 | Nenhum caminho aceita texto arbitrário do cliente como comunicado | estático + unitário |
| OPS-12 | Economia só com `ops.stats.full` e `EconomyService`; valores agregados | unitário |
| OPS-13 | Consulta de auditoria exige `audit.read`; sem serviço ⇒ `NOT_READY` | unitário |
| OPS-14 | Zero escrita em `Team`/`leaderstats`/`Dinheiro`/DataStore fora dos donos (grep) | estático |
| OPS-15 | Suítes Lune verdes: 36/36 | CI |
| OPS-16 | 9 telas registradas; ações roteadas; HUD `OpsStatus` atualizada | integração |

## 13. Riscos, dívidas e questões abertas

| # | Risco / questão | Impacto | Próximo passo |
|---|---|---|---|
| 1 | Permissões `ops.*` ainda não existem em `Policy` | Alto - Centro fechado em produção | Equipe 1 aprova §6.2/§6.3 |
| 2 | `InterfaceService` limita payload (padrão 1 KB; o Centro registra 4-8 KB) | Médio | Confirmar o campo `maxPayloadBytes` na integração real |
| 3 | Store global não tem session lock (é global, não por jogador) | Médio | `Update` por registro mitiga; documentar "última escrita vence" no mesmo registro |
| 4 | Marcas de leitura dependem do namespace `opsCenter` no perfil | Baixo | Data Engineering registra o namespace com migração |
| 5 | Ocupação/ocorrência das zonas dependem de fonte viva do mundo | Médio | Equipe 9 expõe `getZoneStatus`/`getIncidents` por CollectionService |
| 6 | `EconomyService.GetSummary` não está no contrato (uso paliativo) | Baixo | Equipe 4 oficializa a API de agregados |
| 7 | GUI ainda não existe | Alto para o jogador | Equipe 6 constrói sobre o envelope (§3.2) |
| 8 | Texto de militar exige filtro da Roblox | Alto (política) | Bootstrap injeta `textFilter` obrigatório |
| 9 | Dados da agenda em dia UTC | Baixo | Cliente formata fuso local |
| 10 | Auditoria de leitura não registra quem abriu a tela | Baixo | `Interface` já registra abertura; avaliar se basta |

## 14. Links

[[Brief da Operacao]] · [[01 - EB Core - Contratos]] · [[03 - Arquitetura do Sistema de UI]] · [[04 - Guia de Identidade Visual]] · [[05 - Matriz de Autorizacao]] · [[07 - Integracao do EB Core]] · [[Home]]
