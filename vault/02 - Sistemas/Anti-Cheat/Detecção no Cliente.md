---
tags: [sistema, anti-cheat, cliente, deteccao]
status: projeto
---

# Detecção no Cliente

Documento de projeto da camada de detecção **advisory** no cliente do **Exército Brasileiro [EB]**. Autor: Bruno Sentinela (especialista em detecção no cliente). Rodada 1: somente leitura no jogo; nada foi editado no Studio.

## Identificação

- **Objetivo:** projetar uma camada de detecção no cliente que apenas **observa e reporta** sinais ao servidor, com evidência estruturada, e avaliar o `AntiCheatClient` existente.
- **Localização (instâncias):**
  - `StarterPlayer.StarterPlayerScripts.AntiCheatClient` (LocalScript existente)
  - `StarterPlayer.StarterPlayerScripts.UIController` (LocalScript; gera e altera GUIs em runtime)
  - `StarterPlayer.StarterPlayerScripts.EnviaDevice` (LocalScript; envia o tipo de dispositivo)
  - `Workspace.HD Admin.Core.Loader` (Script; carrega o HD Admin)
  - `Workspace.TopbarPlus` (Folder com módulos; `Icon` cria ScreenGuis no PlayerGui)
  - `ServerScriptService.CDA Revision AC` (Script; único "receptor" existente de um sinal de cliente)
- **Dependências referenciadas e inexistentes:** `ReplicatedStorage.AntiCheatConfig` e `ReplicatedStorage.AntiCheatRemote` são exigidas pelo `AntiCheatClient`, mas **não existem no DataModel** (confirmado por leitura da árvore de `ReplicatedStorage` e por `script_grep`, que só encontra as referências dentro do próprio `AntiCheatClient`).
- **Documentos consultados:** [[Vulnerabilidades Potenciais]], [[Autoridade do Servidor]], [[Mobile]], [[Manual da Equipe]], [[Manual da Revisão]].

## Regra de ouro: sinal, nunca prova

A premissa do time é que o **cliente é totalmente controlado pelo atacante**. Ele pode ler todo código replicado, desligar ou apagar o `AntiCheatClient`, hookar qualquer função, alterar qualquer propriedade local e disparar qualquer RemoteEvent com qualquer argumento e em qualquer taxa.

Consequências que governam este desenho:

1. **Nenhuma punição nasce de um sinal de cliente.** Nem kick, nem ban, nem dano, nem remoção de dinheiro. O máximo que um sinal de cliente pode fazer é entrar num *bundle de evidência* para revisão humana.
2. **A detecção no cliente é um acelerador de triagem, não uma barreira.** Ela enxerga o que o servidor não vê (GUIs locais, hooks locais, ambiente do executor), mas não é confiável nem está sempre presente.
3. **O desenho precisa continuar correto se a camada inteira for apagada.** A defesa real é a validação server-side ([[Autoridade do Servidor]], [[Validação de Remotes]], [[Movimento e Autoridade]]); esta camada só melhora contexto e tempo de resposta.
4. **Silêncio não é inocência.** Ausência de relatórios não prova nada; presença de relatórios também não prova nada.

## Modelo de confiança

| Ativo | Quem controla | O que o anti-cheat pode assumir |
|---|---|---|
| Física e movimento do próprio personagem | Cliente (network ownership) | Nada. Só o servidor pode validar posição/velocidade. |
| Código replicado ao cliente | Cliente pode ler e copiar | Nada é segredo. Ofuscação não é segurança. |
| `AntiCheatClient` e seus módulos | Cliente pode desligar, apagar, hookar | Pode desaparecer a qualquer momento. |
| Propriedades locais (GUI, Humanoid, Lighting, camera) | Cliente | Só o cliente as vê; o servidor vê a réplica que quiser. |
| Identidade do remetente de um remote | Servidor (`OnServerEvent` entrega o `Player` real) | Confiável: um jogador não pode enviar relatório "como" outro. |
| Conteúdo de um relatório | Cliente | Nada. Pode ser forjado, omitido ou desligado. |
| Tempo de recebimento, sequência, taxa | Servidor | Confiável (relógio e ordem do servidor). |

O valor real desta camada é **concorrência de sinais**: o servidor cruza o que o cliente diz com o que ele mesmo mediu (movimento, remotes, dano, estado de jogo). Um sinal de cliente sozinho não decide nada; três sinais independentes, persistentes e coerentes com telemetria autoritativa são um bom motivo para um humano olhar.

## Arquitetura proposta

```mermaid
flowchart LR
  subgraph Cliente
    D[Detectores G/E/H/P/M] --> B[Coletor + dedupe]
    B --> R[Reporter: schema, lote, token bucket, nonce+seq]
    HB[Heartbeat 15 s + contadores] --> R
  end
  R -- RemoteEvent AntiCheatReport --> S[AntiCheatService no servidor]
  S --> V[Validação: taxa, schema, limites, nonce, seq]
  V --> C[Correlação: score, decaimento, combos]
  T[Telemetria autoritativa: movimento, remotes, dano, estado] --> C
  C --> F[Finding + bundle de evidência]
  F --> Q[Fila de revisão humana / logs]
  Q --> A[Admin decide: nada, aviso, kick ou ban]
  A --> L[Auditoria reversível]
```

### Fronteira de responsabilidade

- **Cliente:** detecta, sanitiza e envia **sinais brutos** com contexto. Não conhece pesos, limiares, score nem decisões.
- **Servidor:** valida o envelope, aplica os pesos reais, correlaciona com telemetria autoritativa, guarda evidência e apresenta ao humano.
- **Admin:** decide. Toda ação é registrada e reversível ([[Política de Punição]], [[Logs e Auditoria]]).

### Módulos propostos

**Cliente** (`StarterPlayerScripts`):

| Módulo | Papel |
|---|---|
| `AntiCheatClient` | Bootstrap: espera config, inicializa detectores, inicia heartbeat; `pcall` em tudo, nunca trava o jogo. |
| `AC/Registry` | Registro de GUIs e scripts oficiais (por instância, não por nome), alimentado pelos produtores oficiais. |
| `AC/Context` | Snapshot barato: dispositivo, FPS, ping, memória, estado do personagem/ACS, zona de jogo. |
| `AC/Detectors/Gui` | Diferença contra o registro, remoção/desabilitação de GUI oficial, scripts não registrados. |
| `AC/Detectors/Executor` | Artefatos de executor e de UI de exploit (peso baixo). |
| `AC/Detectors/Hooks` | Sanidade de metatables e de funções críticas (C vs. Luau, divergência entre metatables). |
| `AC/Detectors/Properties` | Alterações locais relevantes no personagem, Backpack, PlayerGui e Workspace. |
| `AC/Detectors/Movement` | Amostragem de posição/velocidade para anomalias (corroboração apenas). |
| `AC/Reporter` | Schema, dedupe, lote, token bucket, nonce/sequência, checksum, retry limitado. |
| `AC/Redact` | Sanitização e truncamento de strings e tabelas. |

**Servidor** (`ServerScriptService`), proposto em conjunto com Sônia (arquitetura) e Paula (logs/auditoria):

| Módulo | Papel |
|---|---|
| `AntiCheatService` | Recebe, valida e encerra o envelope; mantém estado por jogador. |
| `AntiCheatSchema` | Validação estrita compartilhada (enums, tipos, limites, profundidade). |
| `AntiCheatScoring` | Pesos, decaimento, combos e tiers; **nunca replicado**. |
| `AntiCheatStore` | Retenção e consulta de findings/evidência com expiração. |
| `AntiCheatAdmin` | Comandos de revisão, decisão e auditoria (reversível). |

**Configuração:** o manifesto oficial de GUIs e os pesos ficam em `ServerStorage` (ou equivalente server-side). O cliente recebe apenas o que precisa saber para não gerar falso positivo (nomes e fingerprints esperados das GUIs oficiais) e o nonce da sessão. Nunca enviamos ao cliente pesos, limiares, listas de admins ou histórico de findings.

## Taxonomia de sinais

Força: **1** = ruído, **2** = fraco, **3** = indício moderado. Nenhum sinal de cliente recebe força 4-5: isso fica reservado para evidência server-side. Todos os sinais são contornáveis; a coluna "bypass" é parte do contrato.

### GUIs

| ID | Sinal | O que observa | Força | Falsos positivos | Bypass esperado |
|---|---|---|---|---|---|
| G-01 | ScreenGui não registrada | Novo filho direto de `PlayerGui` fora do registro/manifesto | 2 | Novas telas do próprio jogo não registradas, pacotes, plugins | Atacante nomeia a GUI como oficial |
| G-02 | Descendente não registrado | `DescendantAdded` em GUI oficial (frame/textbox/script) | 1 | `UIController` cria `UICorner`, `UIStroke`, `UISizeConstraint`, `UIScale`; `MobileGuiAdapter` cria `UIScale` | Injetar dentro de GUI não registrada |
| G-03 | GUI oficial removida/desabilitada/reparentada | `ChildRemoved`, `Enabled`/`Parent` alterados | 2 | Telas que o jogo fecha legitimamente | Atacante desliga o detector |
| G-04 | Propriedades de GUI oficial alteradas | `DisplayOrder`, `IgnoreGuiInset`, `ZIndexBehavior`, `ScreenInsets`, `ResetOnSpawn` | 1 | `UIController` força várias dessas propriedades de propósito | Mudança pequena e não observada |
| G-05 | Script não registrado em `PlayerGui`/`PlayerScripts` | Novo `LocalScript`/`ModuleScript`/`Script` | 3 | Nenhum legítimo conhecido; validar contra manifesto | Injeção sem script (executor cria GUI direto) |
| G-06 | Assinatura de ferramenta de exploit | Nome + estrutura (Dex, RemoteSpy, SimpleSpy, Infinite Yield, Hydroxide) | 2 | Nenhum legítimo | Renomear, mover para CoreGui, mudar estrutura |
| G-07 | `CoreGui` acessível | `pcall(function() return game:GetService("CoreGui") end)` | 3 | Studio (excluir explicitamente) | Executor bloqueia a chamada |

### Executor

| ID | Sinal | O que observa | Força | Falsos positivos | Bypass esperado |
|---|---|---|---|---|---|
| E-01 | Globais de executor | `getgenv`, `syn`, `krnl`, `hookmetatable`, `checkcaller`… em `getfenv`/`_G`/`getgenv` | 1 | Nenhum no cliente normal, mas é trivial de esconder | Executor não expõe esses nomes |
| E-02 | API de identidade | `checkcaller`, `getthreadidentity`, `setthreadidentity` | 2 | Nenhum | Indisponível em alguns executores |
| E-03 | Closure Lua onde deveria haver C | `debug.info(fn, "s")` de APIs críticas retorna fonte Lua | 2 | Alterações legítimas de pacotes? Não para APIs da engine | Executor mantém wrappers em C ou mente no `debug.info` |
| E-04 | UI de executor | GUI de executor/console | 2 | Ferramenta de acessibilidade? Improvável | GUI em CoreGui ou invisível |

### Hooks / metatables

| ID | Sinal | O que observa | Força | Falsos positivos | Bypass esperado |
|---|---|---|---|---|---|
| H-01 | `__namecall`/`__index` anormais | Metatable de `game`/`workspace`: campo não é função C, ou divergem entre si | 2 | Nenhum conhecido | Hook em C ou antes do baseline |
| H-02 | APIs críticas embrulhadas | `Instance.new`, `HttpGet`, `FireServer` com wrapper Lua | 2 | Pacotes legítimos que fazem monkey patch (verificar) | Hook transparente |
| H-03 | Biblioteca `debug`/`tostring` alterada | Identidade ou comportamento mudou | 1 | Ferramentas de dev? Não no cliente final | Executor esconde a alteração |
| H-04 | Baseline envenenado | Metatable já hookada quando o script iniciou | 1 | Executor auto-executa antes | Detecção só por "C vs. Lua", não por identidade |

> Nota de projeto: a comparação mais robusta não é `fn == baseline` (o baseline pode já estar hookado), e sim **"esta função deveria ser C e é Lua?"** e **"duas metatables que deveriam ser a mesma são diferentes?"** (`rawequal(getmetatable(game).__namecall, getmetatable(workspace).__namecall)`). Mesmo assim, um executor com hooks em C derrota tudo isso - e isso é aceitável.

### Propriedades locais

| ID | Sinal | O que observa | Força | Falsos positivos | Bypass esperado |
|---|---|---|---|---|---|
| P-01 | Humanoid fora do envelope | `WalkSpeed`/`JumpPower`/`JumpHeight` fora do esperado **para o estado ACS atual** | 2 | Sprint 24, normal 12, crouch 6, prone 4, ferido 4, stun 0, admin, `SegurarService` (16/0) | Alterar dentro do envelope e mover via CFrame |
| P-02 | Personagem adulterado | `PlatformStand`, `HipHeight`, `Anchored`, `Massless`, `CanCollide`, `Transparency` | 2 | ACS/animações/efeitos legítimos | Mudança temporária entre amostras |
| P-03 | Ferramentas/instâncias não autorizadas | Tool nova em Backpack/Character fora do fluxo do servidor | 2 | Equipamentos do servidor replicam; comparar com réplica | Renomear/clonar tool oficial |
| P-04 | Alteração local do Workspace | Porta/parede de colisão destruída ou `CanCollide=false` localmente | 3 | Streaming, efeitos destrutíveis do jogo | Fazer só no momento do uso |
| P-05 | Lighting/camera | `Ambient`, `ClockTime`, `GlobalShadows`, `CameraMode`, `CurrentCamera` | 1 | Menus, morte, cutscenes, configuração legítima | Mudanças sutis |
| P-06 | `Player`/`PlayerGui` adulterados | `Character` substituído localmente, `PlayerGui` reparentada | 1 | Respawn/menu | Reparent temporário |

### Movimento (corroboração)

| ID | Sinal | O que observa | Força | Falsos positivos | Bypass esperado |
|---|---|---|---|---|---|
| M-01 | Velocidade horizontal anômala | Deslocamento XZ / dt acima do máximo do estado × tolerância de lag, por N amostras | 2 | Lag, física, veículo, empurrão, queda, teleporte do servidor | Mover em rajadas abaixo do limiar |
| M-02 | Deslocamento instantâneo | Salto de posição > limite em uma amostra | 2 | Viagem Rápida, prisão, respawn, admin (todas do servidor) | Teleporte escalonado |
| M-03 | Queda/aceleração impossível | Velocidade vertical ou aceleração fora do envelope | 1 | Plataformas, molas, fling, elevadores | Usar física normal e só subir devagar |

> Movimento é a área em que o cliente menos pode ajudar: ele é dono da própria física. A correção real é validação no servidor ([[Movimento e Autoridade]]). O `M-*` aqui só existe para **corroborar** um `H-*` ou `G-*` no mesmo intervalo.

### Integridade da camada

| ID | Sinal | O que observa | Força | Falsos positivos | Bypass esperado |
|---|---|---|---|---|---|
| I-01 | Heartbeat ausente | Silêncio > 45 s de quem já enviava | 1 | Lag, crash, script desligado, mobile lento | Desligar tudo |
| I-02 | Lote inválido/replay/fora de ordem | Nonce errado, seq repetido, timestamp fora da janela | 0 (abuso, não cheat) | Bug do próprio reporter | - |
| I-03 | Contador de amostras zerado | Um detector parou de rodar enquanto os outros rodam | 1 | Erro no detector | Desligar seletivamente |

## Protocolo de reporte

### Evento

```lua
-- Um evento de sinal (primitivos apenas; nada de Instance, função ou string livre)
{
  v = 1,                     -- versão do schema
  s = "G-05",                -- ID do enum fechado
  t = 123.456,               -- os.clock() no cliente, para ordenação
  st = 4321.5,               -- workspace:GetServerTimeNow() no cliente (cruza com o relógio do servidor)
  d = {                      -- evidência tipada e limitada (profundidade <= 4)
    path = "PlayerGui.Loja.Frame.BotaoInjetado",
    class = "TextButton",
    count = 1,
    props = { Visible = true, Texture = "" }, -- só chaves do enum permitido
  },
  c = {                      -- contexto do momento
    fps = 58, ping = 0.08, mem = 812, dev = "Touch",
    zone = "menu", hum = "Running", ws = 24, jp = 50,
  },
}
```

### Lote

```lua
{
  v = 1,
  seq = 17,                  -- monotônico por sessão
  nonce = "…",               -- emitido pelo servidor no join
  mac = "…",                 -- checksum de integridade do payload canônico
  t0 = 120.0, st0 = 4318.0,   -- início da janela
  dropped = 3,               -- eventos descartados por rate limit local
  samples = { Gui = 240, Hooks = 48, Props = 120, Move = 240 }, -- provas de vida dos detectores
  events = { /* … */ },
}
```

Limites: **≤ 8 KB e ≤ 32 eventos por lote**; flush a cada 15 s (heartbeat) ou ao acumular 8 eventos, o que vier primeiro. O heartbeat é um lote vazio com `samples`.

### Rate limit

- **Cliente (token bucket):** 4 lotes/min sustentados, burst 8; 120 eventos/min. Dedupe por `(s, d.path)` dentro da janela de 30 s. Excesso é contado em `dropped`, nunca descartado silenciosamente.
- **Servidor (hard cap por jogador):** 8 lotes/min, 24 KB/min, 300 eventos/min; orçamento global por servidor (60 jogadores) com limite agregado. Excesso é descartado e o contador `dropped`/abuso é incrementado.
- **Nunca desconectar nem punir por rate limit** - pode ser bug do cliente ou lag. Abuso sustentado só reduz a prioridade do jogador na fila.

### Assinatura de sessão

- O servidor cria o `AntiCheatReport` (RemoteEvent) e gera um **nonce de 128 bits por sessão** (rotacionado ao entrar/respawnar). O nonce é enviado ao cliente e ligado ao `Player` no servidor.
- `mac` = checksum não criptográfico (ex.: FNV-1a 64 em payload canônico + nonce + seq). **Não é segredo** e não autentica honestidade: o cliente conhece o nonce e pode forjar.
- O que ele resolve: replay cego, mistura de lotes entre sessões e corrupção acidental. O que ele **não** resolve: um atacante forjar seus próprios relatórios - o que é aceitável, porque o pior resultado é afetar a própria conta.
- O servidor também valida: `seq` estritamente crescente, `st` dentro de ±60 s do relógio do servidor no momento do recebimento, remetente real do remote e tamanho do payload.

### Validação no servidor (ordem obrigatória)

1. Rate limit (token bucket por jogador e global).
2. `typeof(payload) == "table"`, `v == 1`, `seq` inteiro finito e crescente.
3. Schema: enums fechados (`s`), tipos primitivos, sem `Instance`/função/thread, profundidade ≤ 4, ≤ 64 chaves por tabela, strings ≤ 96 caracteres, números finitos e dentro da faixa.
4. Nonce válido para a sessão e `mac` consistente.
5. Normalização: carimbar `recebido_em`, `userId`, `jobId`; descartar `w` e qualquer peso vindo do cliente (o servidor aplica a própria tabela).
6. Persistência com orçamento (fila limitada); se a fila estiver cheia, agregar e descartar detalhe, mantendo o contador.

Regra de ouro da validação: **nunca alocar com base no cliente**. Nada de `Instance.new`, `table.clone` de payload grande, `string.rep` ou recursão sem limite antes de validar tamanho e profundidade.

### Privacidade

| Permitido na evidência | Proibido |
|---|---|
| Caminho de instância, classe, contagem, booleanos, números | Chat, texto digitado, nomes de outros jogadores |
| Estado do jogo (zona, prisão, heist), estado ACS | IP, hardware ID, dados pessoais |
| Dispositivo, FPS, ping, memória aproximada | Código-fonte completo de scripts injetados |
| Timestamps e versão do schema | Tokens, webhooks, segredos |

- **Finalidade única:** anti-cheat. Não serve para gameplay analytics nem marketing.
- **Retenção proposta (decisão do dono):** eventos brutos 14 dias; findings agregados 90 dias; ações administrativas 365 dias (auditoria).
- **Acesso:** apenas admins autorizados, via `AntiCheatAdmin`/HD Admin, com log de quem consultou.
- **LGPD:** dados técnicos + `UserId` (pseudônimo). A política de privacidade do jogo deve mencionar a detecção, a retenção e o canal de exclusão (art. 18). Nada de PII adicional.

## Correlação no servidor

### Score

```
score(p, t) = min(100, Σ_s  min(n_s, 3) · w_s · 0.5^((t - last_s) / 300) · ctx_s)
```

- `n_s`: ocorrências do sinal na janela; conta no máximo 3 por sinal (evita spam de um único detector).
- `w_s`: peso definido no **servidor** (tabela em `AntiCheatScoring`), nunca no cliente.
- `0.5^(idade/300)`: meia-vida de 5 minutos.
- `ctx_s`: fator de contexto (0,5-1,5) - dispositivo, tempo de conta, tempo no servidor, estado de jogo, coerência com telemetria.

### Combos (exemplos)

| Combinação na mesma janela de 10 min | Bônus | Racional |
|---|---|---|
| G-05 + H-01 + E-02 | +15 | Script injetado + hook + API de executor |
| G-01 + G-06 + E-04 | +10 | GUI suspeita + ferramenta de exploit + UI de executor |
| M-01 confirmado pelo servidor + H-01 | +10 | Movimento impossível medido no servidor + hook local |
| P-04 + G-05 | +10 | Alteração local do mundo + script injetado |
| I-01 repetido + G-01 | +5 | Lacuna de cobertura + GUI suspeita |

### Tiers e decisões

| Score | Ação automática | Ação humana |
|---|---|---|
| 0-19 | Nada (log agregado) | - |
| 20-39 | Registrar finding | - |
| 40-59 | Finding + bundle | Fila de revisão (não é prova) |
| 60-79 | Finding prioritário | Revisão; possível mitigação suave (ex.: restringir feature) só se o dono autorizar |
| 80-100 | Finding prioritário | Revisão com bundle completo; **decisão manual** |

**Nenhum tier executa kick ou ban automático.** O "100" significa "olhe agora", não "culpado".

### Bundle de evidência

```
Finding {
  userId, displayName?, jobId, createdAt, expiresAt,
  score, tier, breakdown = { {sinal, count, peso, idade, contribuição} },
  combos = { "G-05+H-01+E-02" },
  eventos = { últimos N eventos normalizados },
  telemetria = { janela de posições do servidor, contagem de remotes, resultados de validação },
  contexto = { dispositivo, ping médio, tempo no servidor, papel (admin/dev/tester) },
  decisão = "pendente" | "sem ação" | "aviso" | "kick" | "ban",
  justificativa = "…", autor = "…", expiraEm = "…"
}
```

### Anti-envenenamento

- Um jogador **não consegue** incriminar outro: o `Player` vem do próprio `OnServerEvent`; não há campo de identidade no payload.
- Relatórios forjados só afetam a própria conta - risco aceitável.
- Flood não derruba o servidor: orçamento por jogador e global, fila limitada, agregação.
- Um relatório "bom demais" (ex.: GUI + hook + executor em 1 s, repetido) é tratado como suspeito de teste e rebaixado por saturação (`min(n,3)` e decaimento).

### Persistência entre servidores

Rodada 1: por servidor. Se o dono quiser findings entre servidores, guardar apenas agregado + bundle mínimo com expiração em DataStore/MemoryStore, nunca eventos brutos de todos os jogadores. Decisão pendente.

## Antecipação de bypasses

A camada de cliente pode ser **100% desligada**. O desenho assume isso:

| Capacidade do atacante | Efeito | Resposta do desenho |
|---|---|---|
| Apagar/desabilitar `AntiCheatClient` | Zero sinais | Servidor continua com validação própria; `I-01` só registra "cobertura perdida", peso 1 |
| Hookar `FireServer`/o remote | Relatórios forjados ou descartados | Servidor não confia; correlação com telemetria; forjar só afeta a si |
| Renomear GUI injetada com nome oficial | Whitelist por nome falha | Registro por instância/fingerprint + evidência estrutural; nome nunca é prova |
| Injetar GUI em `CoreGui` | Fora do alcance do detector | `G-07` (se acessível); o servidor não pode ver CoreGui - aceitar |
| Esconder globais de executor | `E-01` falha | Sinais H (C vs. Lua) e server-side continuam |
| Hook em C / executor avançado | Todos os `H-*`/`E-*` falham | Esperado e aceito; defesa é server-side |
| Florear relatórios válidos | Ruído e custo | Token bucket + `min(n,3)` + orçamento global |
| Replay de lote | Duplicação | `seq` + nonce por sessão |
| Testar limiares repetidamente | Ajuste fino do atacante | Pesos/limiares nunca replicados; decisão humana |
| Desligar só um detector | Cobertura parcial | `samples` por detector no heartbeat (`I-03`) |
| Usar lag/mobile para mascarar | Falso positivo/negativo | Tolerância por ping e dispositivo; sinal nunca pune |

**Critério de sucesso arquitetural:** apagar a pasta `AntiCheatClient` não deve abrir nenhuma vulnerabilidade nova - só reduzir contexto. Se isso deixar de ser verdade, o erro está no servidor, não no cliente.

## Avaliação do `AntiCheatClient` atual

### Findings

| ID | Gravidade | Problema | Evidência | Impacto |
|---|---|---|---|---|
| D-01 | Crítica | Script inerte: exige módulos inexistentes com `WaitForChild` sem timeout | `AntiCheatClient` linhas 7-8; árvore de `ReplicatedStorage`; `script_grep` só acha referências dentro dele mesmo | Nenhuma proteção roda; o `print` final nunca chega |
| D-02 | Crítica | Nenhum receptor no servidor | `EXECUTOR_DETECTED`/`CLIENT_SPEED_HACK` só aparecem como envio, nunca como tratamento | Relatórios iriam para o vazio |
| D-03 | Crítica | O padrão existente de "recepção" pune sem validação: `Eventos.Ok` bane qualquer cliente | `CDA Revision AC`: `rmt.OnServerEvent` → `plr.Banned.Value = true` → `Kick`; `ACS_Framework` linha 190 dispara `Eventos.Ok` em BodyGyro/BodyVelocity | Remote público = ban sem evidência; acopla detecção client-side a punição irreversível |
| D-04 | Crítica | `plr.Banned` não existe no DataModel | `script_grep "Banned"`: só `CDA Revision AC` referencia `plr.Banned`; nenhum script cria | O ban sempre erra por nil; se alguém criar `Banned`, vira ban por falso positivo |
| D-05 | Alta | Falso positivo de WalkSpeed | `ACS_Framework` linhas 475, 2103-2144 e `GameRules.Config` linhas 28-35: Run = 24, normal = 12, crouch = 6, prone = 4, ferido = 4, stun = 0; admin e `SegurarService` também alteram | Qualquer sprint passaria do "máximo + 2" (16?) se a config existisse |
| D-06 | Alta | Detectores triviais e contornáveis | `checkExecutorEnvironment` linhas 68-96: `getfenv`/`_G`, nomes fixos, `FindFirstChild` direto no `PlayerGui` | Dex costuma ficar em `CoreGui`; globais podem ser escondidos; não gera evidência útil |
| D-07 | Média | Whitelist por nome, sem fonte de verdade | linhas 19-24 e 57 | Uma GUI injetada chamada `Loja` é aceita |
| D-08 | Média | Sem schema, lote, rate limit, assinatura ou evidência | `remote:FireServer(evento, string.format(...))` em vários pontos | Custo por evento, strings livres, sem correlação possível |
| D-09 | Média | Lógica de remoção inconsistente + corrida | linhas 16, 27-37, 40-52: `initialGuiElements` guarda todos os filhos no loop inicial, mas só os whitelisted no `ChildAdded`; remoção exige ambos; `task.wait(0.1)` antes de checar | Perde remoção de GUI não whitelisted e é vulnerável a rename/destroy entre eventos |
| D-10 | Baixa | `--!strict` com `getfenv` (deprecated) e `_G` | linhas 69-76 | Pode quebrar em versões futuras; estilo inconsistente |
| D-11 | Baixa | Loop de 3 s, retorno no primeiro hit, sem agregar | linhas 75-83, 99-124 | Perde sinais concorrentes e não distingue ruído de recorrência |
| D-12 | Info | `print` final enganoso | linha 126 | Diz "inicializada com sucesso" mesmo quando trava no require |

### O que salvar

- **A intenção dos sinais:** diferença de GUIs no `PlayerGui`, adição de scripts em `PlayerScripts`, artefatos de executor, amostragem periódica.
- **A estrutura de "check a cada N segundos"** - vira heartbeat com contadores de amostra.
- **A classificação por nome de GUI conhecida** - como um dos sinais (`G-06`), nunca como prova.

### O que descartar

- `FireServer` imediato por evento com mensagem em texto livre.
- Tratar globais de executor (`getfenv`/`_G`) como detecção principal.
- Checagem de `WalkSpeed` no cliente como "detecção de speed hack" - o cliente é dono do valor; no servidor isso se valida de outra forma ([[Movimento e Autoridade]]).
- Whitelist apenas por nome.
- Qualquer acoplamento entre detecção e punição (o padrão `Eventos.Ok` → ban do `CDA Revision AC` deve ser removido, não imitado).
- `getfenv`/`_G` em código `--!strict`.

### O que reescrever

1. `AntiCheatConfig`/`AntiCheatRemote` como manifesto server-side + remote criado pelo servidor (hoje inexistentes).
2. Reporter com schema, lote, rate limit, nonce/seq e sanitização.
3. Registro de GUIs por instância, com participação dos produtores oficiais (`UIController`, TopbarPlus, HD Admin, Chat).
4. Receptor + correlação no servidor, com fila de revisão humana.
5. Detectores H/E como peso baixo, com evidência de "C vs. Lua" e divergência de metatables.

## Dependências

- **Módulos utilizados (previstos):** `AC/*` no cliente; `AntiCheatSchema`/`AntiCheatScoring` no servidor; `UITheme` só indiretamente.
- **Funções chamadas:** `PlayerGui.ChildAdded/ChildRemoved/DescendantAdded`, `RunService.Heartbeat`, `UserInputService`, `workspace:GetServerTimeNow()`, `debug.info`, `getmetatable`, `Players.LocalPlayer`.
- **Eventos recebidos:** `AntiCheatReport` (cliente→servidor), `AntiCheatSession` (servidor→cliente, nonce/manifesto), `CharacterAdded`, `PlayerGui` mudanças.
- **Dados consumidos:** manifesto de GUIs oficiais, estado ACS, dispositivo (`EnviarDevice` → `leaderstats.Dispositivo`), telemetria do servidor.
- **Dados produzidos:** lotes de sinais, findings, bundles de evidência, registros de auditoria.

## Integrações

- **Sistemas relacionados:** [[Autoridade do Servidor]] (é quem realmente decide), [[Validação de Remotes]] (Aline), [[Movimento e Autoridade]] (Marcos), [[Logs e Auditoria]] (Paula), [[Arquitetura do Anti-Cheat]] e [[Política de Punição]] (Sônia).
- **Como se comunicam:** um RemoteEvent de reporte e um de sessão; o restante é telemetria server-side já existente.
- **O que acontece se a dependência falhar:**
  - Sem `AntiCheatClient`: cobertura perdida, segurança inalterada (deve ser verdade).
  - Sem manifesto: cliente não reporta GUIs (falha fechada do detector, não do jogo).
  - Sem receptor: cliente só loga localmente e para (nunca acumula memória sem limite).
  - Sem telemetria do servidor: score de cliente fica mais baixo e menos confiável - correto.

## Implementação

### Plano (fases)

1. **Fase 0 (agora):** este documento; revisão com Sônia/Marcos/Aline/Paula.
2. **Fase 1 - sombra:** criar manifesto + remote + `AntiCheatService` mínimo (validar, logar, nunca agir); reporter com schema; remover/consertar o `AntiCheatClient` morto; **remover o acoplamento `Eventos.Ok` → ban**.
3. **Fase 2 - GUIs e propriedades:** `AC/Registry` + detectores `G-*`/`P-*`; rodar 2 semanas em sombra com 60 jogadores; medir falso positivo por tela/dispositivo.
4. **Fase 3 - correlação e revisão:** score, combos, bundle, comandos de admin, retenção; calibrar tiers.
5. **Fase 4 - hooks/executor:** `H-*`/`E-*` com peso baixo; medir ruído.
6. **Fase 5 - ciclo de revisão:** repetir até zero findings médios abertos na área.

### Algoritmos-chave

- Diferença de GUI por **instância** com registro de proveniência; fingerprint como fallback.
- Dedupe por `(sinal, chave)` em janela deslizante; contagem saturante.
- Score com decaimento exponencial e combos.
- Token bucket no cliente e no servidor.
- Checksum canônico do lote (ordem determinística de chaves).

### Limitações conhecidas (por desenho)

- Um executor sofisticado derrota toda a detecção local.
- O cliente não vê `CoreGui` em condições normais.
- Movimento nunca é provado pelo cliente.
- O atacante pode desligar a camada; só a cobertura cai.

### Testes

| Tipo | Casos |
|---|---|
| Unitário (Jest Lua) | Schema aceita/rejeita; token bucket; decaimento do score; dedupe; sanitização de strings e profundidade |
| Integração (Studio, sem playtest nesta rodada) | GUI falsa injetada; remoção de GUI oficial; hook simulado em metatable; WalkSpeed dentro/fora do envelope ACS |
| Adversarial | Payload com NaN/∞, tabela recursiva, string de 1 MB, 10 mil chaves, `Instance` no payload, seq repetido, nonce de outra sessão |
| Carga | 60 clientes simulados enviando o pior caso de rate limit; medir CPU/memória/banda do servidor |
| Falso positivo | 15 min de jogo normal por fluxo: menu, spawn, combate, prisão, heist, mobile, admin, respawn |

Métricas de sucesso: taxa de falso positivo revisada < 10% dos findings; nenhum lote acima de 8 KB; custo médio < 1% de CPU por jogador no cliente; nenhuma punição automática; zero erros no servidor por payload malformado (fuzz).

## Estado

**Projeto (Rodada 1).** O `AntiCheatClient` existente está **inativo/inerte** (dependências inexistentes, sem receptor) e o único mecanismo de punição ligado a sinal de cliente (`CDA Revision AC`) é perigoso e quebrado. A camada proposta é um redesenho completo em modo advisory, com implementação futura condicionada ao coordenador.

## Confirmações, inferências e desconhecidos

- **Confirmado pelo código:** dependências inexistentes; ausência de receptor; `Eventos.Ok` disparado por `ACS_Framework` e consumido por `CDA Revision AC`; `plr.Banned` inexistente; valores legítimos de WalkSpeed no ACS; TopbarPlus cria `TopbarStandard`/`TopbarCentered` no PlayerGui; `UIController` cria descendentes em GUIs oficiais; HD Admin carrega de `Workspace`.
- **Inferido:** comportamento de executores específicos (Dex em CoreGui, hooks em C), efetividade de cada bypass, taxas reais de abuso. Não foi possível executar nada (Rodada 1, sem playtest).
- **Desconhecido:** proporção real de mobile/PC/console; prevalência de executores no jogo; se HD Admin cria `HDAdminInterface` no PlayerGui em runtime; se há BodyGyro legítimo que dispare o detector de fly do ACS; decisões do dono sobre retenção, revisão e mitigação suave.

## Rastreabilidade

- `StarterPlayer.StarterPlayerScripts.AntiCheatClient` → linhas 7-8 (requires), 19-24 (whitelist por nome), 27-52 (GUI diff), 55-65 (PlayerScripts), 68-96 (executor), 99-124 (loop 3 s / WalkSpeed), 126 (print).
- `StarterPlayer.StarterPlayerScripts.UIController` → `managedScreens`, `ignoredAncestors` (`HDAdminInterface`, `TopbarStandard`, `Chat`), `styleObject`, `ensureCorner`, `ensurePanelStroke`, `ensureMaxSize`, `ensureTouchTarget`, `ensureScale`.
- `StarterPlayer.StarterPlayerScripts.EnviaDevice` → `detectDevice` → `Eventos.EnviarDevice:FireServer`.
- `Workspace.HD Admin.Core.Loader` → `require(core:WaitForChild("MainModule")); mainModule.initialize(loader)`.
- `Workspace.TopbarPlus.Icon` → `Icon.container`, linha 172 (`screenGui.Parent = playerGui`); `Icon.Elements.Container` → `screenGui.Name = "TopbarStandard"`; `Icon.Utility` → variantes `*Clipped`.
- `ServerScriptService.CDA Revision AC` → `rmt = Eventos.Ok`; `rmt.OnServerEvent` → `Banned.Value = true` → `Kick`.
- `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework` → linha 190 (`Eventos.Ok:FireServer()`), 475 e 2103-2144 (WalkSpeed).
- `ReplicatedStorage.ACS_Engine.GameRules.Config` → linhas 28-35 (velocidades).
- `ServerScriptService.ACS_Server` / `AdminService` / `services.SegurarService` → escritas legítimas de WalkSpeed.
- `ReplicatedStorage` → árvore lida; `AntiCheatConfig`/`AntiCheatRemote` ausentes.
- Nota: o snapshot em `game-source/` exigido pelo [[Manual da Revisão]] não foi gravado nesta rodada porque a atribuição restringe a escrita a este único documento; a evidência está citada acima e pode ser re-snapshotada na fase de implementação.

## Links

[[Manual da Equipe]] · [[Modelo de Ameaças]] · [[Arquitetura do Anti-Cheat]] · [[Política de Punição]] · [[Movimento e Autoridade]] · [[Validação de Remotes]] · [[Logs e Auditoria]] · [[Vulnerabilidades Potenciais]] · [[Autoridade do Servidor]] · [[Mobile]] · [[RemoteEvents]] · [[Protocolos]]
