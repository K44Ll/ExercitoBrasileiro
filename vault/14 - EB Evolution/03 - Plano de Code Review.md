---
tags: [eb-evolution, code-review, integracao, fase-0]
status: concluido
---

# 03 - Plano de Code Review e Integração

Equipe 12 (Code Review e Integração): **Alexandre Gomes** (lead), Patrícia Melo. Este documento define o **gate de homologação** que todas as entregas das 12 equipes devem cumprir, o **formato de evidência** exigido e o **protocolo de integração** no projeto **Exército Brasileiro [EB]** (Roblox Studio, studio_id `f4086611-5482-4136-b54c-4a6a44edff81`, placeId `121821352024962`).

> Baseline levantado em **2026-12-16** em modo **Edit**, **somente leitura** (consultas `execute_luau` puras + `script_read`). Nenhum script, propriedade ou instância foi alterado.

---

## 1. Resumo executivo

- O projeto tem **326 containers de código Lua** e **57.488 linhas**: 92 `Script`, 80 `LocalScript`, 154 `ModuleScript` (inclui pacotes de terceiros como Promise, TopbarPlus e HD Admin).
- Há **três camadas de código convivendo**: scripts legados no `ServerScriptService`, serviços **Knit** (`services/`) e o **anti-cheat novo** em `ServerScriptService.AntiCheat.src` (tipado, `--!strict`, modo sombra).
- **Somente 23 scripts usam `--!strict`** (15 são o anti-cheat, 2 do cliente de anti-cheat, 4 pacotes, 2 do TopbarPlus). O restante é Luau dinâmico sem tipagem.
- **APIs legadas seguem presentes**: `spawn(` em 35 scripts, `delay(` em 30, `tick(` em 13, `getfenv` em 2; `math.random` em 18 scripts (139 chamadas).
- **Persistência ainda é o ponto mais frágil**: `SetAsync` em 4 scripts (5 chamadas), `UpdateAsync` em 4 scripts (27 chamadas), `BindToClose` em 6 scripts. O relatório de revisão já registrou dois escritores em `PlayerData` e `BindToClose` que espera apenas 1 s no `Economia`.
- O **anti-cheat roda em modo sombra** (`ENFORCE = false` no `ACBootstrap`; `enforce = false` no `ACConfig`). Enforcement é decisão do dono e não pode ser ligado por uma equipe em entrega normal.
- O **baseline documental mais recente** é `12 - Revisão/Estado Final da Revisão.md` (7 playtests, 307/307 scripts compilam segundo o relatório, 0 perda de dados). Os documentos `10 - Problemas e Pendências` descrevem um estado anterior e servem como **histórico de risco**, não como estado atual - toda entrega deve re-verificar.

---

## 2. Estado real do código (baseline Fase 0)

### 2.1 Métricas medidas no DataModel

| Métrica | Valor |
|---|---|
| Containers Lua | 326 (92 Script, 80 LocalScript, 154 ModuleScript) |
| Linhas de código | 57.488 |
| Scripts com `--!strict` | 23 (15 anti-cheat, 2 anti-cheat cliente, 4 pacotes, 2 TopbarPlus) |
| Scripts com `--!nonstrict` | 2 |
| `require(` | 127 scripts / 257 chamadas |
| `WaitForChild` | 79 scripts / 417 chamadas |
| `Instance.new(` | 105 scripts / 779 chamadas |
| `:Connect(` | 169 scripts / 749 chamadas |
| `pcall(` | 58 scripts / 190 chamadas |
| `task.wait` | 65 scripts / 342 chamadas |
| `spawn(` / `delay(` / `tick(` | 35 / 30 / 13 scripts |
| `math.random` | 18 scripts / 139 chamadas |
| `while true do` | 24 scripts |
| `Knit` | 16 scripts / 196 referências |
| `DataStoreService` | 4 scripts |
| `HttpService` | 10 scripts |
| `MessagingService` | 0 scripts |
| `MemoryStoreService` | 1 script |
| `BindToClose` | 6 scripts / 9 chamadas |
| `SetAsync` / `GetAsync` / `UpdateAsync` / `RemoveAsync` | 4 / 7 / 4 / 3 scripts |
| `FireServer` / `FireClient` / `FireAllClients` / `InvokeServer` | 19 / 9 / 5 / 4 scripts |
| `Actor` / `task.desynchronize` | 0 (sem Parallel Luau) |

Maiores scripts próprios (excluindo pacotes de terceiros): `ACS_Framework` 2.865 linhas, `ACS_Server` 1.192, `UIComponents` 977, `ACClientSignals` 976, `ACMovement` 941, `ACRemoteGuard` 846, `ACAuditLog` 831, `ACReviewQueue` 790, `PranchetaManager` 788, `ACSignalReceiver` 767.

### 2.2 Padrões e convenções em uso

**Serviços de servidor (Knit)**
- `Knit.CreateService { Name = "...", Client = {} }` + `KnitStart()`; exposição ao cliente por métodos em `.Client` com o jogador como primeiro argumento.
- Retorno no padrão `(ok, mensagem)` para operações de cliente: `return false, "Você não tem saldo suficiente."` (`MoneyService.Client:SendPix`).
- Localização em `ServerScriptService.services/` (MoneyService, PatenteService, GamepassesService) e scripts avulsos na raiz do `ServerScriptService`.

**Anti-cheat (padrão de referência do projeto)**
- `--!strict`, `export type` (66 declarações em 23 arquivos), módulos puros sem serviços do Roblox (rodam em Lune), config **congelada em profundidade** (`table.freeze`), injeção de dependência e `pcall` isolando falha de módulo (`ACBootstrap.loadModule`).
- Bootstrap idempotente e reversível: flags `ENABLED`, `ENABLE_MOVEMENT`, `ENABLE_GUARD`, `ENABLE_ENGINE`, `ENABLE_SIGNALS`, `ENFORCE = false`.
- Logs com prefixo: `print("[AntiCheat] ...")`, `warn("[AntiCheat] modulo ausente: ...")`.

**UI**
- `ReplicatedStorage.UITheme` é a **fonte única de tokens** (cores, tipografia, espaçamento, raios, movimento, DisplayOrder), congelada, com contrato de compatibilidade v1→v2 **aditivo**.
- `UIComponents` (977 linhas) é a biblioteca de componentes; `UIController` mantém `managedScreens` e a tabela de `displayOrders` das ScreenGuis.

**Remotes**
- Nomeados por domínio: `ReplicatedStorage.Eventos.*` (22 filhos: 21 RemoteEvent + 1 RemoteFunction), `ACS_Engine.Events` (22: 18 RemoteEvent + 3 RemoteFunction + 1 BindableEvent), `PrisaoRemotes.*` (6 RemoteEvent), `Heist_*`.
- O anti-cheat usa nomes com ponto (`acs.damage`, `acs.doorEvent`, `world.segurar`).

**Nomenclatura**
- PascalCase para serviços/módulos/arquivos, camelCase para funções/variáveis, SCREAMING_SNAKE para constantes. Mistura PT/EN é histórica (`AcessoriesBAC` × `Accessories`, `Money2x` × `2xMoney`, `[Gd]` × `[GD]`).

**Logs e erros**
- `print`/`warn` no Output, sem telemetria persistente; `pcall` silencioso é um risco recorrente em persistência.

### 2.3 O que o código NÃO tem

- Sem `Actor`/Parallel Luau; sem `MessagingService`.
- Sem suíte de testes do jogo no repositório (só 136+ testes Lune do anti-cheat, conforme a revisão) e sem CI.
- Sem schema de contrato para remotes; sem validação centralizada de payload.
- Sem observabilidade/auditoria persistente (os webhooks do Discord são o único registro externo).

### 2.4 Divergências documento × código (a tratar no review)

| Documento | Afirmação | Fonte da verdade |
|---|---|---|
| `10 - Problemas e Pendências` | Heist, PIX, Prisão, Banco "Bloqueados" | `12 - Revisão` registra correções posteriores; estado atual deve ser re-verificado na entrega |
| `10 - Problemas e Pendências` | Anti-cheat "Inativo/Quebrado" | Hoje `ACBootstrap` ativo em modo sombra (`guard=true, signals=true` no playtest final) |
| `Dívidas Técnicas` (D-07) | 74 scripts com `wait(` | Medição atual: `task.wait` em 65 scripts; `wait(` legado não foi contado isoladamente nesta passada |
| `Dívidas Técnicas` (D-04) | `RopeDamper` com duas implementações | Continua sendo o padrão de duplicação a auditar em qualquer entrega na área |
| Brief | "Repositório oficial no GitHub" | A cópia de trabalho atual **não é um repositório git**; o protocolo de integração se aplica ao repo oficial quando conectado |

---

## 3. Matriz de áreas de risco

Prioridade = chance de a entrega quebrar algo × dano. Toda equipe cuja entrega toca uma área abaixo deve citar a linha correspondente na ficha de entrega.

| # | Área | Risco | Origem | Gravidade | Equipe dona | Foco do review |
|---|---|---|---|---|---|---|
| R-01 | Persistência / Economia | `SetAsync` concorrente, sem lock/retry/autosave; `BindToClose` de 1 s; falha silenciosa | D-02, S-17, B-04/B-14 | **Crítica** | 3, 4 | Atomicidade, um dono por chave, teste de shutdown |
| R-02 | Combate / ACS | Cliente decide momento, zona, `ModTable` e munição; servidor valida parcialmente | D-16, S-01 | **Alta** | 2, 5 | Validação server-side de todo payload de dano |
| R-03 | Segredos | Webhooks e senha de API já estiveram expostos; `TrainingWebhookUrl` já foi replicado | D-03, S-18 | **Alta** | 2, 3 | Nada em `ReplicatedStorage`/`StarterPlayer`/`Workspace` |
| R-04 | Contratos de remotes | Handlers indexam tabela do cliente sem schema; relays puros; `DoorEvent` aceita qualquer porta | D-06 | **Alta** | 2, 5 | Arity, tipo, faixa, instância permitida, rate limit |
| R-05 | Acoplamento por nome | `WaitForChild` sem timeout em caminho errado bloqueia sistemas inteiros | D-01 | **Alta** | 1, 9 | Timeout + erro explícito; referência centralizada |
| R-06 | Duplicação estrutural | `RopeDamper` duplo, 13 bandeiras, 24 armários, 5 bases, pacotes em 2 versões | D-04 | **Alta** | 1, 9 | Consolidação ou justificativa registrada |
| R-07 | Autoridade do servidor | Dano, portas, movimento e heist confiam no cliente | D-16 | **Alta** | 2, 5 | Nenhum efeito crítico sem validação |
| R-08 | Performance estrutural | Tween/varredura por frame no ACS, UI re-estilizada em `DescendantAdded`, `GPS`/`Stances` por frame, `RopeDamper` roda 2× | D-17 | **Alta** | 7 | Medição antes/depois obrigatória |
| R-09 | Anti-cheat | Enforcement desligado por decisão; remotes em sombra (`acs.damage`, `acs.doorEvent`, `world.segurar`) | Riscos Aceitos | **Alta** | 2 | Não ligar enforcement; não criar falsos positivos |
| R-10 | UI concorrente | `UIController` + `MobileGuiAdapter` + `MobileOptimizer` + `UniversalHoverEffect` escrevem nas mesmas propriedades | D-08, S-13 | Média | 6 | Um dono do layout; sem regressão mobile |
| R-11 | APIs legadas | `spawn`/`delay`/`tick`/`getfenv`/`:connect` minúsculo | D-07 | Média | 5, 1 | Migrar quando tocar o arquivo; nunca piorar |
| R-12 | Código morto / remotes órfãos | Remotes invocáveis sem uso; módulos sem consumidor | D-05 | Média | 2, 5 | Remover ou marcar `-- DEPRECATED` com justificativa |
| R-13 | Overflow de dinheiro | `IntValue` (Int32) e `math.huge` de munição | D-15 | Média | 4 | Limite explícito, sem `math.huge` |
| R-14 | Testes/CI | Sem suíte do jogo nem workflow no repositório | D-13 | Média | 11 | Toda entrega com teste reproduzível |
| R-15 | Documentação | Vault com divergências e links quebrados | D-10 | Média | 10 | Atualizar junto da entrega |
| R-16 | Terceiros | HD Admin caixa-preta, TopbarPlus, assets quebrados | Riscos Aceitos | Média | 2 | Não editar pacote; isolar |
| R-17 | Mapa | M-09/M-10/M-11 dependem do dono | Riscos Aceitos | Baixa | 9 | Não decidir sozinho |

---

## 4. Checklist de homologação (o gate)

**Regra:** nenhuma entrega é homologada com item **Bloqueante** reprovado. Finding **Crítica/Alta** aberto = bloqueio. **Média** = bloqueio até aceite formal do coordenador registrado em `Riscos Aceitos`. **Baixa/Info** = registrada, não bloqueia. Todo finding recebe ID e gravidade - **"sem classificação" não é permitido** (mesma régua da revisão anterior, que fechou com 0 sem classificação).

### 4.1 Compatibilidade

| ID | Requisito | Como verificar | Bloqueante |
|---|---|---|---|
| COMP-01 | Nenhum contrato público removido/renomeado sem camada de compatibilidade (métodos `Client` do Knit, remotes, campos de `UITheme`). | Diff da API pública + grep dos consumidores. | ✅ |
| COMP-02 | Todo `require`/caminho de instância continua resolvendo; nenhum `WaitForChild` novo sem timeout. | Varredura dos caminhos citados no diff + boot em Studio. | ✅ |
| COMP-03 | Mobile, desktop e gamepad não pioram (alvos de toque ≥ 44 px, safe area, layout responsivo). | Emulação de tela pequena + screenshot. | ✅ (UI) |
| COMP-04 | Novas APIs do EB Core substituem as antigas em vez de duplicar; consumidores migrados na mesma entrega ou deprecation marcada. | Mapa de consumidores no diff. | ✅ |
| COMP-05 | Mudança compatível com cliente/servidor antigos em rollout (sem quebrar sessão existente). | Análise de payload de remote + ordem de publicação. | ✅ (se publicável) |

### 4.2 Qualidade

| ID | Requisito | Como verificar | Bloqueante |
|---|---|---|---|
| QUAL-01 | Todo script tocado (e os vizinhos que o requerem) compila. | Compile check dos arquivos do diff + dependências diretas. | ✅ |
| QUAL-02 | Sem `loadstring`/execução de string; sem código comentado "para depois" sem issue. | Grep no diff. | ✅ |
| QUAL-03 | Função com responsabilidade única; módulo novo não infla script gigante sem justificativa (`ACS_Framework` 2.865, `ACS_Server` 1.192 já são teto de fato). | Leitura do diff. | ⬜ |
| QUAL-04 | Tipos: `--!strict` para módulos puros novos; sem `any` onde há tipo; sem global acidental. | Leitura + Luau LSP quando disponível. | ⬜ |
| QUAL-05 | APIs de serviço retornam `(ok, motivo)` explícito, como `MoneyService.Client:SendPix`. | Assinatura no diff. | ⬜ |
| QUAL-06 | Sem `print` de debug em produção; logs com prefixo de área. | Grep `print(` no diff. | ⬜ |

### 4.3 Segurança

| ID | Requisito | Como verificar | Bloqueante |
|---|---|---|---|
| SEC-01 | Nenhum segredo em código replicado (`ReplicatedStorage`, `StarterPlayer`, `Workspace`); apenas em `ServerSecrets` (server-only). | Grep de URL/token/senha no diff (redigir como `<segredo>` na evidência). | ✅ |
| SEC-02 | Todo remote novo/alterado valida arity, tipo, faixa e instância permitida **no servidor**, com rate limit. | Leitura do handler + teste com payload inválido/nil/NaN. | ✅ |
| SEC-03 | O servidor não confia no cliente para dinheiro, dano, vítima, posse, teleporte, ferramenta ou texto. | Mapa de dados do cliente → servidor no diff. | ✅ |
| SEC-04 | Sem `FireAllClients` de payload do cliente; relays removidos ou validados. | Grep `FireAllClients`/`OnServerEvent` no diff. | ✅ |
| SEC-05 | Permissão via EB Core/AdminService, sem lista duplicada cliente/servidor. | Diff das listas. | ✅ |
| SEC-06 | Texto de jogador filtrado (`TextService`/`TextChatService`) e sem dado pessoal em log. | Leitura do fluxo de texto. | ✅ |
| SEC-07 | Escrita de DataStore idempotente e com dono único por chave. | Leitura do fluxo de persistência. | ✅ |
| SEC-08 | Anti-cheat permanece em sombra; nenhum kick/ban novo sem autorização; `guard` e `signals` sem falso positivo. | `ACBootstrap` + playtest. | ✅ |

### 4.4 Performance

| ID | Requisito | Como verificar | Bloqueante |
|---|---|---|---|
| PERF-01 | Nenhum trabalho novo por frame (`RenderStepped`/`Heartbeat`) sem necessidade comprovada. | Grep no diff + justificativa. | ✅ |
| PERF-02 | Medição antes/depois documentada (tempo, memória, instâncias, FPS ou MicroProfiler). | Números na ficha de entrega. | ✅ (se tocar hot path) |
| PERF-03 | Conexões e instâncias com cleanup (Trove/Disconnect), sem leak em respawn/rejoin. | Teste de respawn 3× + contagem de conexões. | ✅ |
| PERF-04 | Sem `while true do` sem yield; sem laço O(n²) em `DescendantAdded`. | Grep no diff. | ✅ |
| PERF-05 | Orçamento mobile respeitado (imagens, luzes, partículas, UIs por frame). | Teste em emulação mobile. | ⬜ |
| PERF-06 | Orçamento de replicação (remotes, atributos, bandwidth) não aumenta sem justificativa. | Contagem de remotes/chamadas no diff. | ⬜ |

### 4.5 Duplicação

| ID | Requisito | Como verificar | Bloqueante |
|---|---|---|---|
| DUP-01 | Nova lógica não duplica serviço existente do EB Core (permissão, dados, economia, notificação, auditoria, eventos). | Mapa de serviços no diff. | ✅ |
| DUP-02 | Mesma correção não fica em 2 lugares com divergência - consolidar ou registrar por que não. | Diff + busca do trecho no projeto. | ✅ |
| DUP-03 | Nenhuma cópia nova de pacote ou versão diferente da existente. | Inventário de pacotes. | ✅ |
| DUP-04 | Templates repetidos (bandeiras, portas, armários) não geram novas cópias - usar CollectionService/tag. | Contagem de cópias no diff. | ⬜ |

### 4.6 Convenções

| ID | Requisito | Como verificar | Bloqueante |
|---|---|---|---|
| CONV-01 | Nomes no padrão do domínio (PascalCase serviço/módulo, camelCase função, SCREAMING_SNAKE constante), sem mistura nova PT/EN no mesmo módulo. | Leitura do diff. | ⬜ |
| CONV-02 | Estrutura de pastas respeitada (`ServerScriptService`, `ReplicatedStorage`, `StarterPlayer`); nada novo na raiz do `Workspace` sem justificativa. | Caminho na ficha. | ⬜ |
| CONV-03 | Módulo novo com header de contrato (o que faz, o que retorna, dependências). | Leitura. | ⬜ |
| CONV-04 | Remote novo nomeado por domínio, sem nome genérico (`Event1`, `Remote`). | Nome na ficha. | ⬜ |
| CONV-05 | UI consome `UITheme`/`UIComponents`; nenhuma cor/fonte/raio hardcoded. | Grep de `Color3`/`Enum.Font` no diff de UI. | ✅ (UI) |
| CONV-06 | Log padronizado `[Área] mensagem`. | Grep. | ⬜ |

### 4.7 Erros e tratamento de falhas

| ID | Requisito | Como verificar | Bloqueante |
|---|---|---|---|
| ERR-01 | Todo `pcall` que engole erro loga com contexto e não deixa estado parcial. | Leitura de cada `pcall` do diff. | ✅ |
| ERR-02 | Falha explícita: sem `nil` silencioso em caminho crítico. | Leitura. | ✅ |
| ERR-03 | `WaitForChild` sempre com timeout e mensagem clara. | Grep no diff. | ✅ |
| ERR-04 | Playtest da entrega sem erro novo no Output nos sistemas tocados. | Output anexado. | ✅ |
| ERR-05 | Estado consistente após exceção (sem debitar dinheiro sem entregar item, sem dado parcial). | Teste de falha forçada. | ✅ |
| ERR-06 | NaN/∞ validados em todo número vindo de fora. | Leitura + teste com `nan`/`math.huge`. | ✅ |

### 4.8 Dependências

| ID | Requisito | Como verificar | Bloqueante |
|---|---|---|---|
| DEP-01 | Nenhuma dependência nova sem aprovação; nenhum pacote duplicado. | Inventário na ficha. | ✅ |
| DEP-02 | Pacotes de terceiros não editados (TopbarPlus, HD Admin, Promise, Knit...). | Diff restrito a código próprio. | ✅ |
| DEP-03 | Ordem de carga respeitada (Knit start, dados antes do jogador, anti-cheat antes dos remotes). | Log de boot. | ✅ |
| DEP-04 | Sem ciclo de `require`. | Grafo de requires do módulo. | ✅ |
| DEP-05 | Consumidores migrados para os contratos oficiais do EB Core. | Mapa de consumidores. | ⬜ |

### 4.9 Regressões

| ID | Requisito | Como verificar | Bloqueante |
|---|---|---|---|
| REG-01 | Playtest antes/depois com `PlayerData` íntegro (mesma comparação dos 7 playtests anteriores). | Snapshot antes/depois na ficha. | ✅ |
| REG-02 | Sistemas vizinhos da área testados (lista mínima definida na ficha). | Roteiro de teste. | ✅ |
| REG-03 | Anti-cheat sem finding novo; `guard=true`, `signals=true`, modo sombra. | Output do playtest. | ✅ |
| REG-04 | Baseline de erros do console não aumenta. | Diff de Output. | ✅ |
| REG-05 | DataStores preservados; migração com dry-run e rollback. | Script de migração + dry-run. | ✅ |
| REG-06 | GUI não quebra em mobile nem desktop. | Screenshots das duas resoluções. | ✅ (UI) |

### 4.10 Gravidade e decisão

| Gravidade | Definição (mesma da revisão) | Efeito |
|---|---|---|
| **Crítica** | Quebra o jogo, perda de dados, exploit trivial de alto impacto | Bloqueia |
| **Alta** | Funcionalidade importante quebrada ou explorável com esforço | Bloqueia |
| **Média** | Bug visível, risco moderado, inconsistência séria | Bloqueia até aceite formal |
| **Baixa** | Cosmético, código morto, dívida pequena | Não bloqueia |
| **Info** | Observação sem ação | Não bloqueia |

---

## 5. Formato de evidência exigido

### 5.1 Regra de ouro

**Caminho completo do script + teste/medição.** Sem isso não é evidência - é opinião. Vale para toda equipe, inclusive para correções de 1 linha.

### 5.2 Ficha de entrega (obrigatória por entrega)

Arquivo no vault: `14 - EB Evolution/Evidências/<ID> - <Equipe> - <Assunto>.md`, com:

```markdown
---
tags: [eb-evolution, evidencia, equipe-<N>]
status: entregue
---

# <ID> - <Assunto>

- **Equipe / agente:** ...
- **Data / studio_id:** ...
- **Escopo:** o que mudou e por quê (1 parágrafo)
- **Arquivos alterados (`GetFullName()` completo, um por linha):**
  - `ServerScriptService.services.MoneyService`
- **Contratos consumidos/alterados:** remote, módulo, API do EB Core
- **Antes → depois:**
  - Métrica: `<n>` → `<n>` (como foi medida)
  - Trecho relevante do diff
- **Teste executado:** tipo (compile check / Lune / playtest / dry-run), comando, resultado e output colado (redigir segredos)
- **Playtest:** duração, cenário, `PlayerData` antes/depois (chave redigida se contiver dado pessoal)
- **Checklist do gate:** tabela com cada ID do §4 (✅/⬜/N/A + motivo)
- **Riscos residuais + rollback:** como reverter
```

### 5.3 O que não vale como evidência

- "Deve funcionar", "já funcionava antes", "testei mentalmente".
- Print ou screenshot isolado sem caminho de script.
- Compile check só do arquivo editado sem as dependências que o requerem.
- Playtest em outro place/versão que não a entregue.
- Diff sem teste, ou teste sem diff.
- Texto com segredo colado (redigir como `<segredo>`).

---

## 6. Protocolo de integração

### 6.1 Regras invioláveis (do brief)

Sem force push · sem publicar produção · sem credenciais em documentos · uma equipe não sobrescreve a outra · contratos antes de implementações dependentes · nada de "concluído" sem teste.

### 6.2 Propriedade de arquivos (lock)

- **Uma equipe por vez nos mesmos arquivos.** A equipe que integra primeiro mantém o lock até o merge; a segunda espera e faz rebase em cima.
- Dono padrão por domínio: T1 EB Core/bootstrap · T2 anti-cheat, validação de remotes e segredos · T3 persistência/DataStores · T4 economia/gamepasses/lojas · T5 ACS, prisão, RP, torres, armário · T6 `StarterGui`, `UITheme`, `UIComponents`, `UIController`, mobile · T7 performance (só com handoff escrito do dono) · T8 Centro de Operações · T9 `Workspace`/mundo/NPCs/iluminação · T10 vault · T11 testes (não altera código de produção) · T12 revisão (não altera código sem autorização).
- T7 e T12 **nunca** editam arquivo de outra equipe sem handoff registrado na ficha.

### 6.3 Fluxo de integração (7 etapas)

1. **Pré-integração:** a equipe entrega a ficha de evidência completa (§5) e o diff autocontido.
2. **Review da Equipe 12:** checklist do §4 item a item; devolve aprovado / aprovado com ressalvas / reprovado (com findings numerados).
3. **Correção:** a equipe corrige e reenvia a evidência (o mesmo ID, versão incrementada).
4. **Integração:** o coordenador ou a Equipe 12 aplica na branch da operação, um time por vez.
5. **Teste pós-integração:** compile check dos arquivos integrados e vizinhos, smoke test de boot, playtest curto, `PlayerData` antes/depois, `guard`/`signals` do anti-cheat, Output comparado ao baseline.
6. **Registro:** ficha atualizada com o resultado do teste pós-integração e link para o commit.
7. **Homologação:** assinatura da Equipe 12 + coordenação; só então a entrega entra em `Riscos Aceitos` (se houver ressalva) ou é fechada.

### 6.4 Commits (protocolo da operação)

- **Commits pequenos:** 1 commit = 1 mudança lógica revisável (não misturar refactor com comportamento, nem áreas diferentes).
- Mensagem: `[T<N>] <área>: <descrição no imperativo>` (ex.: `[T4] economia: valida NaN e limite no Pix`).
- Nunca `amend`/squash depois do review - o histórico revisado é a trilha.
- **Sem force push**, sem rebase de branch compartilhada, sem reescrever histórico alheio.
- Branch por equipe; merge na branch da operação só com review aprovado.
- Sem publicar produção nesta operação.

> A cópia de trabalho atual não é um repositório git; estas regras se aplicam ao repositório oficial `K44Ll/ExercitoBrasileiro` quando conectado - nada de git foi executado nesta fase.

### 6.5 Teste após integração (mínimo obrigatório)

- Compile check de **todos** os scripts integrados + os que os requerem.
- Boot em Studio sem erro novo no Output.
- Playtest curto no cenário da entrega.
- `PlayerData` do jogador de teste antes/depois: **nenhuma perda**.
- Anti-cheat: `guard=true`, `signals=true`, `enforce=false`.
- Se qualquer item falhar: **reverter** (não "corrigir na frente" no merge) e devolver à equipe.

### 6.6 Rollback

- Antes de integrar, guardar o estado anterior em `game-source/` (snapshot por caminho) e o hash do commit base.
- Rollback = reverter o commit de integração (nunca reescrever histórico) + restaurar snapshot + repetir o smoke test.
- Migrações de dados só entram com dry-run, backup lógico e script de volta.

### 6.7 Ordem de integração (ondas)

| Onda | Equipes | Motivo |
|---|---|---|
| 0 | T12 (gate) + T11 (QA) | Baseline e critérios antes de qualquer merge |
| 1 | T2, T3, T4 | Fechar segurança/persistência/economia primeiro |
| 2 | T1 | Contratos do EB Core, depois dos fixes que os tocam |
| 3 | T5, T8 | Gameplay e Centro de Operações consomem o Core |
| 4 | T6 | UI consome `UITheme`/`UIComponents` e os serviços estabilizados |
| 5 | T9 | Mundo/NPCs por último entre os funcionais |
| 6 | T7 | Performance mede o que já está integrado |
| 7 | T10 + T11 + T12 | Vault sincronizado, regressão final, homologação |

### 6.8 Conflitos e escalada

- Dois times no mesmo arquivo: o lock decide; o segundo espera ou negocia escopo com o coordenador.
- Divergência técnica sobre um finding: o coordenador decide; a decisão vai para a ficha.
- Item que depende do dono (webhook, API de patentes, M-09/M-10/M-11, enforcement): registrar em `Riscos Aceitos`, não decidir sozinho.

---

## 7. Critério de saída (homologação final)

Uma entrega é **homologada** quando: todos os itens bloqueantes do gate estão ✅ · evidência completa (caminho + teste/medição) · QA validou · nenhum finding Crítica/Alta aberto · Médias aceitas formalmente · regressão e `PlayerData` verdes · anti-cheat em sombra sem finding novo.

A operação é **concluída** quando todas as entregas homologadas estiverem registradas e o vault (T10) refletir o código real.

---

## 8. Fase 0 - o que foi feito e o que não foi feito

**Feito (somente leitura):** leitura do brief, do estado final da revisão, dos riscos aceitos, do manual da revisão e das dívidas técnicas/sistemas incompletos; inspeção do DataModel via Studio MCP (`search_game_tree`, `script_read`, `execute_luau` com consultas puras); contagem de scripts, linhas, padrões legados, remotes e APIs de persistência.

**Não feito:** nenhuma edição no jogo, nenhum playtest, nenhuma alteração de propriedade/instância, nenhum comando git. O documento é a única escrita desta tarefa.

---

## Links

[[Brief da Operacao]] · [[Estado Final da Revisão]] · [[Riscos Aceitos]] · [[Manual da Revisão]] · [[Dívidas Técnicas]] · [[Sistemas Incompletos]]
