# Registros e Testes - Bruno Sentinela

Documento da camada advisory de cliente: **schema do pacote**, **tabela de sinais com peso**, **cenários de teste** e **o que fica pendente de runtime Roblox**.

- **Staging:** `game-source/AntiCheat/` (nada foi inserido no Studio).
- **Arquivos desta entrega:**
  - `src/client/ACClientSignals.client.lua` - LocalScript de detecção e reporte.
  - `src/ACSignalReceiver.lua` - ModuleScript servidor de recepção.
  - `docs/Registros-e-Testes-Bruno.md` - este documento.
- **Contratos usados:** `ACConfig`, `ACEventBus`, `ACEvidence` (`docs/API-Contratos.md`) e `ACRateLimiter`.
- **Regra de ouro:** sinal, nunca prova. O receptor **nunca pune**; a confiança máxima de um sinal de cliente é **0,2**.

## 1. Versão e compatibilidade

| Item | Valor |
|---|---|
| `SCHEMA_VERSION` | `1` |
| `SIGNALS_VERSION` | `ac-signals-1` |
| Nome do remote | `AntiCheatReport` (RemoteEvent, criado pelo servidor em `ReplicatedStorage.AntiCheatRemotes`) |
| Enum de sinais | fechado, espelhado nos dois arquivos (22 IDs) |
| MAC | DJB2 (via `ACEvidence.Hash`) sobre a serialização canônica; **não é criptográfico** |

O cliente e o servidor **precisam** da mesma `SIGNALS_VERSION` e do mesmo enum. Mudou o enum ou o formato? Suba a versão e atualize este documento e os dois arquivos juntos.

## 2. Schema do pacote

### 2.1 Hello (cliente → servidor)

Serve para pedir a sessão quando o `FireClient` do join se perdeu (o LocalScript pode iniciar depois do servidor).

```lua
{ v = 1, ver = "ac-signals-1", hello = true }
```

- Exatamente essas três chaves; qualquer outra rejeita.
- Rate limitado; não carrega evidência.

### 2.2 Sessão (servidor → cliente)

```lua
{ kind = "session", v = 1, ver = "ac-signals-1", nonce = "<32 hex>", issuedAt = 1700000000 }
```

- O nonce é **por jogador/sessão** e rotacionado ao entrar.
- O nonce **não é segredo**: o cliente o conhece. Ele só amarra o lote à sessão e evita replay acidental.

### 2.3 Lote (cliente → servidor)

```lua
{
	v = 1,
	ver = "ac-signals-1",
	seq = 17,                 -- inteiro 1..1e9, estritamente crescente por sessão
	nonce = "<32 hex>",
	mac = "1a2b3c4d",          -- "" se ACEvidence indisponível no cliente
	t0 = 120.5,               -- uptime do cliente (os.clock)
	st0 = 4318.0,             -- workspace:GetServerTimeNow() do cliente
	dropped = 3,              -- inteiro 0..10000
	samples = { Gui = 240, Executor = 12, Hooks = 6, Properties = 120, Movement = 240 },
	events = { ... },         -- 0..32 eventos
}
```

Limites: **≤ 8 KB** (medido por `ACEvidence.SizeOf` no servidor) e **≤ 32 eventos**. O cliente reserva 64 bytes para o MAC ao montar o lote.

### 2.4 Evento

```lua
{
	s = "G-05",               -- enum fechado
	t = 123.456,              -- os.clock do cliente
	st = 4321.5,              -- GetServerTimeNow do cliente
	d = { ... },              -- detalhe: primitivos, profundidade <= 3, 16 chaves, string <= 96
	c = { ... },              -- contexto: mesmos limites
}
```

Contexto padrão produzido pelo cliente: `fps`, `ping`, `dev` (`M`/`P`/`C`), `hum` (estado do Humanoid), `ws` (WalkSpeed), `menu` (boolean).

**Tipos aceitos em `d`/`c`:** boolean, number finito, string UTF-8 válida, tabela plana (sem metatable) com chaves string ou índice inteiro. **Rejeitados:** `Instance`, função, thread, userdata, `NaN`/`±inf`, chaves mistas, profundidade acima do limite, tabela maior que o limite.

### 2.5 MAC canônico

1. Cliente monta o lote com `mac = ""`.
2. Copia o lote **sem** a chave `mac`.
3. `mac = ACEvidence.Hash(ACEvidence.Serialize(copia) .. nonce)`.

O servidor normaliza o lote (schema fechado), remove `mac`, repete 2-3 e compara. `mac = ""` é aceito como "não verificado"; MAC não vazio e divergente rejeita o lote.

## 3. Tabela de sinais

Peso da regra = `ACConfig.rules[regra].weight`. Confiança = teto aplicado pelo receptor (≤ 0,2). Contribuição máxima = peso × confiança (antes de saturação/combo).

| Sinal | Detector | Regra ACConfig | Peso | Confiança | Contrib. máx. | Implementado no cliente |
|---|---|---|---|---|---|---|
| `G-01` | ScreenGui não registrada no PlayerGui | `CLIENT_GUI` | 5 | 0,15 | 0,75 | sim |
| `G-02` | Descendente não registrado em GUI oficial protegida | `CLIENT_GUI` | 5 | 0,10 | 0,50 | sim (protegidas) |
| `G-03` | GUI oficial protegida removida do PlayerGui | `CLIENT_GUI` | 5 | 0,15 | 0,75 | sim (protegidas) |
| `G-04` | Propriedade de GUI protegida alterada | `CLIENT_GUI` | 5 | 0,10 | 0,50 | sim (protegidas) |
| `G-05` | Script não registrado em PlayerGui/PlayerScripts | `CLIENT_EXECUTOR` | 5 | 0,20 | 1,00 | sim |
| `G-06` | Assinatura de ferramenta de exploit | `CLIENT_GUI` | 5 | 0,15 | 0,75 | sim (nome) |
| `G-07` | CoreGui acessível fora do Studio | `CLIENT_EXECUTOR` | 5 | 0,20 | 1,00 | sim |
| `E-01` | Global de executor no ambiente | `CLIENT_EXECUTOR` | 5 | 0,05 | 0,25 | sim |
| `E-02` | API de identidade (`checkcaller`, ...) | `CLIENT_EXECUTOR` | 5 | 0,15 | 0,75 | sim |
| `E-03` | `debug.info` embrulhado | `CLIENT_EXECUTOR` | 5 | 0,15 | 0,75 | sim |
| `E-04` | UI de executor | `CLIENT_EXECUTOR` | 5 | 0,10 | 0,50 | sim |
| `H-01` | `__namecall`/`__index` não-C | `CLIENT_EXECUTOR` | 5 | 0,20 | 1,00 | sim |
| `H-02` | API crítica embrulhada | `CLIENT_EXECUTOR` | 5 | 0,20 | 1,00 | sim |
| `H-03` | Builtin embrulhado | `CLIENT_EXECUTOR` | 5 | 0,10 | 0,50 | sim |
| `H-04` | Metatables divergentes | `CLIENT_EXECUTOR` | 5 | 0,10 | 0,50 | sim |
| `P-01` | Humanoid fora do envelope (WalkSpeed > 50, pulo > 120) | `CLIENT_SPEED` | 8 | 0,10 | 0,80 | sim |
| `P-02` | Personagem adulterado (PlatformStand, HRP ancorado, noclip) | `CLIENT_SPEED` | 8 | 0,10 | 0,80 | sim |
| `P-03` | Tool no PlayerGui ou Tool duplicada | `CLIENT_EXECUTOR` | 5 | 0,10 | 0,50 | sim |
| `P-05` | Lighting alterado após baseline | `CLIENT_GUI` | 5 | 0,05 | 0,25 | sim |
| `M-01` | Velocidade horizontal acima do tolerado | `CLIENT_SPEED` | 8 | 0,10 | 0,80 | sim (2 amostras) |
| `M-02` | Deslocamento instantâneo > 80 studs | `CLIENT_SPEED` | 8 | 0,10 | 0,80 | sim |
| `M-03` | Subida vertical anômala | `CLIENT_SPEED` | 8 | 0,05 | 0,40 | sim |

- Todas as regras são `advisory = true` no `ACConfig`; o `ACDecisionEngine` marca `advisoryOnly = true` e **não encaminha** (`referral = nil`).
- Mesmo 20 sinais saturados não passam de revisão: a decisão nunca contém ação.
- `G-02`, `G-03` e `G-04` dependem de uma lista `clientProtectedGui` (decisão do dono); por padrão ficam inertes de propósito.

### 3.1 Evidência publicada no barramento

O receptor monta uma `ACEvidence` por evento:

```lua
{
  schemaVersion = 1, timestamp = 1700000000, userId = 123,
  category = "ClientAdvisory", source = "ACSignalReceiver",
  ruleId = "CLIENT_GUI", severity = "info", confidence = 0.15,
  data = {
    sinal = "G-01",
    detalhe = { caminho = "PlayerGui.Dex", classe = "ScreenGui", ... },
    contexto = { fps = 58, ping = 0.08, dev = "P", hum = "Running", ws = 24, menu = false },
    lote = 17, macVerificado = true,
  },
  redacted = true, hash = "1a2b3c4d", ruleVersion = "ac-signals-1",
}
```

Publicação: `bus:Publish(evidence)`. Encaminhamento: `decisionEngine:Observe(evidence, os.clock())`. O retorno da decisão é **ignorado**.

## 4. Receptor (servidor)

Ordem de validação em `ACSignalReceiver:handle(player, payload)`:

1. `player` real (`typeof == "Instance"` e `IsA("Player")`).
2. Hello (se for hello): chaves exatas, versão, rate limit, `issueSession`.
3. Rate limit: `ACRateLimiter` no canal `AntiCheatReport` (burst 6, 0,2/s; global 12 / 0,5/s).
4. Sessão existente.
5. Schema fechado do lote e de cada evento (tipos, enums, profundidade, cardinalidade).
6. Tamanho ≤ 8 KB.
7. `seq` estritamente maior que o último aceito.
8. Relógio: `st0` a ±60 s de `workspace:GetServerTimeNow()` (quando disponível).
9. MAC (quando não vazio).
10. Sanitização (`ACEvidence.New` com limites do `ACConfig`) → barramento → decisão.

Estatísticas expostas: `aceitos`, `rejeitados`, `rateLimit`, `hello`, `publicados`. `getCoverage(player)` responde `active`/`silent`/`unknown`; **silêncio não gera evidência**, só é registrado como perda de cobertura.

Limpeza: `PlayerRemoving` remove sessão e baldes do limitador.

### 4.1 Correção pós-playtest - `newNonce` (16/12/2026)

- **Sintoma (servidor):** `ServerScriptService.AntiCheat.src.ACSignalReceiver:510: invalid argument #2 to 'random' (interval is empty)`, em `newNonce`, chamada por `issueSession` e `handle`.
- **Causa:** `math.random(0, 0xFFFFFFFF)`. O `math.random` do Roblox usa inteiros de 32 bits com sinal; `0xFFFFFFFF` é convertido a `-1`, deixando o intervalo vazio (`max < min`). Não apareceu nos testes Lune anteriores porque todos injetavam `sessionFactory`, e `newNonce` nunca era executada.
- **Correção:** gerar 16 bits por chamada, sempre em intervalo válido - `for index = 1, 8 do parts[index] = string.format("%04x", math.random(0, 0xFFFF)) end` - mantendo 32 caracteres hex (128 bits) e a unicidade por sessão.
- **Testes:** `CLI-14` (32 hex, dois nonces distintos) e `CLI-15` (hello sem `sessionFactory` não lança e cria sessão). Harness Lune: **17 PASS, 0 FAIL**.
- **Reinstalação:** `ServerScriptService.AntiCheat.src.ACSignalReceiver` atualizado (somente essa instância). Verificação por leitura de volta: Source normalizado com **767 linhas** e hash DJB2 **2429911167**, idêntico ao arquivo local; trecho de `newNonce` conferido (linhas 507-515). O `len` em bytes difere do `len` em caracteres do PowerShell por causa dos acentos UTF-8 - o hash sobre bytes é o que vale.
- **Pendente:** repetir o playtest da integração (não autorizado nesta rodada).

## 5. Cliente

- Token bucket local: 40 eventos de burst, 2/s (120/min); 10 lotes de burst, 0,1/s (6/min).
- Fila limitada a 64 eventos; `dropped` conta descartes e vai no lote.
- Dedupe por `(sinal, chave do detalhe)` em 30 s.
- Flush a cada 15 s com eventos, ou heartbeat ocioso a cada 30 s, com intervalo mínimo de 10 s entre envios.
- `samples` por detector provam vida; um detector desligado zera o contador dele.
- Todos os detectores rodam em `pcall`; um erro não derruba o script.
- Se o `AntiCheatReport` não existir em 40 s, o script avisa e encerra (sem erro no jogo).
- Sem `wait`/`spawn`/`:connect` legados: usa `task.wait`, `task.spawn`, `:Connect`.

## 6. Cenários de teste

### 6.1 Unitários (Lune, sem runtime Roblox)

| ID | Cenário | Esperado |
|---|---|---|
| CLI-01 | Lote válido com 1 evento `G-01` | `handle` = `true`; 1 evidência publicada no bus |
| CLI-02 | `nonce` de outra sessão | `false, "nonce"`; nada publicado |
| CLI-03 | `seq` repetido | `false, "seq"` na segunda vez |
| CLI-04 | `NaN`/`inf` em `d` | `false` com motivo; nada publicado |
| CLI-05 | String de 1 KB em `d` | rejeita pela profundidade/tamanho de string |
| CLI-06 | 33 eventos | rejeita `events-demais` |
| CLI-07 | Lote > 8 KB | rejeita `tamanho` |
| CLI-08 | Chave desconhecida no lote/evento | rejeita `lote-chave`/`evento-chave` |
| CLI-09 | `mac` inválido | rejeita `mac` |
| CLI-10 | Flood de 100 lotes | limitador corta; nenhum erro; `rateLimit > 0` |
| CLI-11 | Evidência publicada tem `confidence ≤ 0.2` e `category = "ClientAdvisory"` | verdadeiro |
| CLI-12 | `decisionEngine` falso registra chamadas | `Observe` chamado; nenhuma ação executada |
| CLI-13 | Hello válido | `true`; sessão emitida |
| CLI-14 | Hello com chave extra | `false, "hello-chave"` |

### 6.2 Integração (Studio, manual)

| ID | Cenário | Esperado |
|---|---|---|
| INT-01 | Entrar no jogo | cliente recebe sessão; lote heartbeat em ≤ 45 s |
| INT-02 | Injetar ScreenGui com `Instance.new` no PlayerGui | `G-01` na evidência do servidor em ≤ 20 s |
| INT-03 | Injetar LocalScript no PlayerScripts | `G-05` |
| INT-04 | Remover/desabilitar GUI protegida | `G-03`/`G-04` |
| INT-05 | Sprint do ACS (WalkSpeed 24) por 2 min | **nenhum** `P-01` |
| INT-06 | `speed 100` do admin | `P-01` no máximo 1 vez por 30 s |
| INT-07 | Prisão/teleporte de viagem rápida | `M-02` pode aparecer; nunca vira ação |
| INT-08 | Mobile real (toque) por 15 min | taxa de sinais coletada para calibração |
| INT-09 | 60 jogadores por 10 min | banda média < 1 KB/s por jogador; sem erro no servidor |
| INT-10 | Executor real (servidor de teste privado) | medir quais sinais disparam e quais não |

### 6.3 Adversariais

| ID | Cenário | Esperado |
|---|---|---|
| ADV-01 | Payload com tabela recursiva | não estoura; rejeita por profundidade |
| ADV-02 | Payload com 10 mil chaves | rejeita em O(limite), sem travar |
| ADV-03 | `Instance` dentro de `d` | rejeita |
| ADV-04 | MAC de outra sessão | rejeita |
| ADV-05 | Lote duplicado exato | segundo rejeita por `seq` |
| ADV-06 | Desligar o `ACClientSignals` | servidor continua; cobertura vira `silent`; nenhuma punição |
| ADV-07 | Forjar relatório com sinais fortes | só afeta a própria conta; score advisory nunca pune |
| ADV-08 | Flood sustentado | descarte silencioso; servidor estável |

> **Execução real (Lune, 16/12/2026):** harness temporário rodado e removido depois - **17 asserções, 17 PASS**. Cobriu: compilação dos dois arquivos; lote válido aceito e publicado no barramento; nonce de outra sessão; `seq` repetido; `NaN` no detalhe; string longa; 33 eventos; lote > 8 KB; chave desconhecida; MAC divergente; flood cortado pelo limitador; decisão advisory sem `referral`/ação; hello válido e com chave extra; tabela com metatable; `newNonce` sem `sessionFactory` (32 hex, únicos); hello sem `sessionFactory`. A suite permanente ainda precisa ser adicionada a `tests/`.

## 7. O que fica pendente de runtime Roblox

Não foi possível executar nada na Roblox nesta rodada (sem playtest, por instrução). Fica pendente:

1. **Rodar os testes unitários** com o harness/Lune do projeto e a suite adversarial completa (os mocks de `Players`, `typeof` e `require` já existem em `tests/sandbox.luau`).
2. **Validar em Studio** a criação real do `AntiCheatReport`, o handshake hello/sessão e o heartbeat com o jogo carregado.
3. **Calibrar a allowlist de GUIs** contra os produtores reais: `UIController` (cria `UICorner`, `UIStroke`, `UISizeConstraint`, `UIScale` em runtime), `MobileGuiAdapter`, TopbarPlus (`TopbarStandard`/`TopbarCentered`/`*Clipped`), HD Admin (`HDAdminInterface`), Chat e HUDs do ACS.
4. **Medir falso positivo** de `P-01` com sprint/crouch/prone/ferido/stun, de `P-02` com algemar/ragdoll/admin freeze e de `M-02` com viagem rápida, prisão e respawn.
5. **Verificar `CoreGui`** em cliente real e em executor (em Studio é sempre acessível e por isso está excluído).
6. **Comportamento de executores reais** (hooks em C, `getgenv` escondido, `debug.info` spoofado) e a taxa de detecção resultante.
7. **Custo real** de CPU/memória/banda com 60 jogadores e no pior caso de flood.
8. **Decisões do dono:** `clientGuiAllowlist`, `clientProtectedGui`, retenção de evidência, quem revisa findings e se existe mitigação suave.
9. **Instalação no jogo:** mover `ACConfig`/`ACEvidence` (ou um subconjunto seguro) para `ReplicatedStorage`; o cliente nunca deve receber pesos, tiers ou listas de admin.

## 8. Limitações conhecidas (por desenho)

- O cliente pode desligar tudo: a camada é conveniência de triagem, não barreira.
- `P-05` (Lighting) não distingue mudança local de mudança replicada pelo servidor (dia/noite daria falso positivo).
- `M-*` não distingue teleporte autorizado sem o atributo `ACTeleportGrace` (integração futura com o servidor).
- `G-01` depende de allowlist: GUI legítima nova aparece como sinal até a calibração.
- O MAC não impede forja; só evita replay e mistura de sessões.
- Nenhum sinal de cliente tem confiança acima de 0,2.

## 9. Como rodar os testes (Lune)

```bash
lune run tests/acconfig_test.luau
lune run tests/aceventbus_test.luau
lune run tests/acevidence_test.luau
lune run tests/acratelimiter_test.luau
# suite desta entrega: deve ser adicionada em tests/ pelo coordenador
```

> Staging: os testes desta entrega ainda **não** foram adicionados a `tests/` (a atribuição pediu três arquivos). Os cenários da seção 6.1 são o roteiro para essa suite.

## 10. Links

[[Detecção no Cliente]] · [[Arquitetura do Anti-Cheat]] · [[Validação de Remotes]] · [[Autoridade do Servidor]] · [[Vulnerabilidades Potenciais]] · [[Logs e Auditoria]] · [[Política de Punição]] · [[Mobile]]
