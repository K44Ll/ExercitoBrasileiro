# API - Contratos dos módulos (Sônia Barreira)

Contrato público dos módulos puros em `game-source/AntiCheat/src/`:
`ACConfig`, `ACEvidence`, `ACEventBus`, `ACDecisionEngine`.

Regras gerais:
- **Puro:** nenhum módulo usa serviço do Roblox (`game`, `Players`, `DataStoreService`, ...). Podem rodar em Lune/Luau CLI.
- **Sem dependência cruzada:** um módulo não faz `require` de outro. `ACDecisionEngine` recebe a config por parâmetro; o bootstrap passa `ACConfig`.
- **Sem yield:** nenhuma função cede o thread. Handlers do barramento também não podem.
- **Erro de programador × erro de runtime:** entrada estruturalmente inválida em construtor/fábrica **lança** erro; payload de evento em runtime é **ignorado** (retorna estado neutro) ou rejeitado com `false`.
- **Imutabilidade:** config e evidência são congeladas em profundidade (`table.freeze`).
- **Versão:** mudanças incompatíveis exigem nova `version`/`schemaVersion` e atualização deste documento.

---

## 1. `ACConfig`

Configuração central congelada. Valores padrão em modo sombra (`enforce = false`).

### Campos

| Campo | Tipo | Descrição |
|-------|------|-----------|
| `version` | `string` | versão do conjunto de regras (`"ac-config-1"`) |
| `enforce` | `boolean` | `false` = sombra (nenhuma punição automática) |
| `scoring` | `ScoringConfig` | saturação, meia-vida, combos, janelas, mínimos |
| `tiers` | `{ TierConfig }` | faixas 0..100 → veredito/encaminhamento |
| `rules` | `{ [string]: RuleConfig }` | catálogo `RULE_ID` → peso/categoria/nível/advisory |
| `evidence` | `EvidenceLimits` | limites de sanitização (2 KB, profundidade, chaves, string) |
| `limits` | tabela | tetos operacionais (eventos/s, dedup, entradas, bundles/h) |
| `retention` | tabela | retenção de evidência e auditoria em dias |

### Tipos

```luau
export type RuleConfig = {
	category: string, level: string, weight: number, maxScore: number,
	advisory: boolean, decayHalfLife: number?, description: string,
}
export type TierConfig = { min: number, name: string, verdict: string, referral: string? }
```

### Funções

#### `ACConfig.GetRule(ruleId: string): RuleConfig?`
- Retorna a regra ou `nil` para id desconhecido/não-string.
- Aceita também a forma de método `cfg:GetRule(id)`, que consulta a configuração derivada.
- Nunca lança.

#### `ACConfig.WithOverrides(overrides: any): Config`
- Cópia profunda da base com `overrides` mesclados; retorna tabela congelada.
- Tabelas normais são mescladas; **arrays e tabela vazia substituem** (ex.: `tiers = {}` serve para testar validação).
- Não muta `ACConfig`.
- Erros: ciclo em `overrides` não é suportado (recursão infinita do merge) - passar apenas dados acíclicos.

#### `ACConfig.Validate(self: Config?): (boolean, { string })`
- Aceita `ACConfig.Validate()` (valida a base) ou `cfg:Validate()` (valida derivada).
- `true, {}` se válida; `false, { "campo: motivo", ... }` caso contrário.
- Nunca lança.

### Imutabilidade
Qualquer atribuição em `ACConfig`/derivada lança erro de tabela congelada.

---

## 2. `ACEvidence`

Evidência estruturada, imutável e sanitizada. É o formato único consumido por logs, bundles e decisão.

### Constantes

| Nome | Valor | Descrição |
|------|-------|-----------|
| `ACEvidence.MAX_BYTES` | `2048` | teto dos dados sanitizados |
| `ACEvidence.SCHEMA_VERSION` | `1` | versão do schema |
| `ACEvidence.CATEGORIES` | conjunto congelado | `Movement`, `Combat`, `Remote`, `World`, `Economy`, `DataStore`, `Admin`, `ClientAdvisory` |
| `ACEvidence.SEVERITIES` | conjunto congelado | `info`, `low`, `medium`, `high`, `critical` |
| `ACEvidence.DEFAULT_LIMITS` | tabela congelada | limites padrão de sanitização |

### Tipos

```luau
export type Evidence = {
	schemaVersion: number, timestamp: number, userId: number, category: string,
	source: string, ruleId: string, severity: string, confidence: number,
	data: { [any]: any }, redacted: boolean, hash: string, ruleVersion: string,
}
export type EvidenceSpec = {
	timestamp: number?, userId: number, category: string, source: string,
	ruleId: string, severity: string, confidence: number?,
	data: { [any]: any }?, ruleVersion: string?,
}
export type Limits = { [string]: number }
```

`Limits` aceita: `maxBytes`, `maxDepth`, `maxKeys`, `maxArray`, `maxString`, `maxKeyLength`.

### `ACEvidence.New(spec: EvidenceSpec, limits: Limits?): Evidence`
- Cria a evidência, sanitiza `data`, calcula `hash` e congela tudo (inclusive `data`).
- Defaults: `timestamp = os.time()`, `confidence = 1`, `data = {}`, `ruleVersion = "v0"`.
- Lança `[ACEvidence] campo invalido: <campo>` para: `spec` não-tabela; `userId` não inteiro ≥ 0; `category` fora do conjunto; `source` não-string/vazia/> 120; `ruleId` vazio/> 80; `severity` fora do conjunto; `timestamp` não finito/≤ 0; `confidence` fora de 0..1 ou não finito; `data` não-tabela; `ruleVersion` vazio/> 40.

### `ACEvidence.TryNew(spec: EvidenceSpec, limits: Limits?): (Evidence?, string?)`
- Igual a `New`, mas retorna `nil, mensagem` em vez de lançar.

### `ACEvidence.Sanitize(value: any, limits: Limits?): (any, boolean)`
- Retorna `(valorSanitizado, redigido)`.
- Regras: strings com caracteres de controle trocados por `?`, UTF-8 inválido vira `"<utf8-invalido>"`, truncamento em `maxString` + `...`; números `NaN`/`±inf` viram `"<numero-invalido>"`; funções/threads/userdata viram `"<function>"` etc.; tabelas limitadas por profundidade/chaves/array; chaves ordenadas antes de cortar (determinístico); chaves sensíveis (`token`, `session`, `*secret*`, `*password*`, `*webhook*`, `*apikey*`, `*api_key*`, `*authorization*`, `*cookie*`, `*credential*`) têm o valor trocado por `"<redigido>"`.
- Se ainda passar de `maxBytes`, os limites caem pela metade até 8 vezes; persistindo, vira `{ ["<truncado>"] = true, bytesOriginais = n }`.
- Nunca lança para valores arbitrários.

### `ACEvidence.Serialize(value: any): string`
- Serialização canônica e determinística (mapas com chaves ordenadas; arrays preservados; ciclos viram `"<ciclo>"`).
- Usada por tamanho e hash. Instâncias do Roblox devem ser convertidas em string antes.

### `ACEvidence.SizeOf(value: any): number`
- `#Serialize(value)` em bytes.

### `ACEvidence.Hash(value: any): string`
- DJB2 32-bit em hexadecimal (8 caracteres). **Não é hash criptográfico:** serve para integridade/deduplicação de evidência, não para assinatura.

### `ACEvidence.IsValid(value: any): boolean`
- Verifica schema, tipos, limites e se `hash` confere com o conteúdo. Retorna `false` para lixo, sem lançar.

---

## 3. `ACEventBus`

Barramento pub/sub server-side com `Signal` próprio. Sem pacote externo.

### Tipos

```luau
export type Handler = (...any) -> ()
export type Connection = { Connected: boolean, Disconnect: (self: Connection) -> () }
```

### `ACEventBus.New(options: { strictYields: boolean? }?): Bus`
- `strictYields = true` roda handlers em corrotina e avisa se tentarem yield (modo teste). Default `false` (execução síncrona direta).

### Métodos do `Bus`

| Método | Assinatura | Contrato |
|--------|-----------|----------|
| `Subscribe` | `(category: string, handler: Handler): Connection` | Cria/usa o signal da categoria. Lança se categoria inválida (vazia ou > 40) ou handler não-função. |
| `SubscribeAll` | `(handler: Handler): Connection` | Assina todos os eventos válidos. |
| `Publish` | `(event: any): boolean` | Exige tabela com `category` string não vazia (≤ 40). Dispara categoria e assinantes globais. Retorna `false` para payload inválido - nunca lança por payload. |
| `HandlerCount` | `(category: string?): number` | Sem argumento: total (categoria + global). Com: só da categoria. |
| `Clear` | `(): ()` | Desconecta tudo. |

### `Connection`
- `Connected: boolean` - fica `false` após `Disconnect`.
- `Connection:Disconnect()` - idempotente; remove o handler.

### `Signal` (avançado, reutilizável)
- `ACEventBus.Signal.new(strictYields?)` → signal.
- `signal:Connect(handler)` → `Connection`; `signal:Fire(...)`; `signal:DisconnectAll()`.

### Erros de handler
- Isolados por `xpcall`: nunca derrubam o `Publish`.
- Logger padrão: `print("[ACEventBus] ...")`. Substituível por `ACEventBus.SetErrorHandler(fn)` (no jogo, passar `warn`).

### Reentrância
- `Fire` itera um snapshot: conectar no meio só vale no próximo disparo; desconectar no meio impede a chamada do handler desconectado.

---

## 4. `ACDecisionEngine`

Score por jogador com **decaimento**, **saturação**, **combos** e tiers 0-4.
**Nenhum tier pune:** a saída é veredito + encaminhamento. Kick/ban pertencem ao `ACActionExecutor`.

### Tipos

```luau
export type EngineConfig = {
	rules: { [string]: RuleConfig }, scoring: ScoringConfig?, tiers: { TierConfig },
	limits: { maxEntriesPerPlayer: number? }?,
}
export type Contribution = { ruleId: string, category: string, score: number, hits: number, advisory: boolean }
export type Decision = {
	userId: number, score: number, tier: number, tierName: string, verdict: string,
	referral: string?, advisoryOnly: boolean, comboMultiplier: number,
	contributions: { Contribution }, reasons: { string },
}
```

`RuleConfig`/`TierConfig` são os mesmos de `ACConfig`.

### `ACDecisionEngine.New(config: EngineConfig, clock: (() -> number)?): Engine`
- Lança `[ACDecisionEngine] config invalida: rules` (ou `tiers`, `tiers[i]`, `clock`) se faltar seção obrigatória ou um campo for inválido.
- `scoring` ausente usa defaults internos compatíveis com `ACConfig`.
- `tiers` é ordenado por `min`; o primeiro tier é forçado a `min = 0`.
- `clock` default `os.clock`; injetável para testes.

### Métodos do `Engine`

| Método | Assinatura | Contrato |
|--------|-----------|----------|
| `Observe` | `(event: { userId: number, ruleId: string, confidence: number? }, now: number?): Decision` | Registra o evento e devolve a decisão atualizada. Evento inválido ou regra desconhecida **não altera estado**. `confidence` é clampada em 0..1; ausente = 1. |
| `Decide` | `(userId: number, now: number?): Decision` | Leitura sem mutação (projeta o decaimento). Jogador sem estado = score 0. |
| `Reset` | `(userId: number): ()` | Apaga o estado do jogador. |
| `ResetAll` | `(): ()` | Apaga todos. |
| `Prune` | `(now: number?): ()` | Remove estados ociosos além de `stateTtlSeconds`. |
| `StateCount` | `(): number` | Quantos jogadores têm estado. |

### Fórmula (documentada)

```
entrada(regra)   = min(maxScore, decair(entrada) + peso × confiança × combo)
decair(entrada)  = entrada × 0.5 ^ (Δt / meiaVida)
combo            = comboMultiplier ^ min(hits - 1, comboMax - 1)
bruto            = Σ entradas ativas
saturado         = saturation × (1 - e ^ (-bruto / saturation))
total            = clamp(saturado × comboEntreRegras, 0, 100)
tier             = maior faixa com min ≤ total
```

- `comboEntreRegras` = `crossRuleMultiplier` quando há ≥ `crossRuleThreshold` regras ativas na janela; senão 1.
- Entradas abaixo de `minEntryScore` ou mais velhas que `entryMaxAgeSeconds` não contam (e são removidas no próximo `Observe`).
- Se todas as contribuições ativas forem `advisory = true`, `advisoryOnly = true` e `referral = nil` (política N0: sinal de cliente não encaminha).

### Garantias
- `score` sempre 0..100 inteiro (arredondado).
- `Decision` **não** contém campos de ação (`action`, `kick`, `ban`).
- Nenhuma função do módulo chama serviço, yielda ou pune.

---

## 5. Ligação recomendada (bootstrap)

```luau
local ACConfig = require(script.ACConfig)
local ACEvidence = require(script.ACEvidence)
local ACEventBus = require(script.ACEventBus)
local ACDecisionEngine = require(script.ACDecisionEngine)

local bus = ACEventBus.New()
local engine = ACDecisionEngine.New(ACConfig)

bus:SubscribeAll(function(event)
	-- event já é uma ACEvidence válida (ou descartado pelo publicador)
	engine:Observe(event, os.clock())
end)

local event = ACEvidence.New({
	userId = 123,
	category = "Combat",
	source = "ServerScriptService.ACS_Server.Damage",
	ruleId = "COMBAT_DMG_NO_LOS",
	severity = "high",
	data = { distancia = 300, arma = "FN FAL" },
})
bus:Publish(event)
```

## 6. Versionamento e compatibilidade

| Módulo | Versão | Regra de mudança |
|--------|--------|------------------|
| `ACConfig` | `version = "ac-config-1"` | nova regra/campo = subir versão; renomear `RULE_ID` = quebra |
| `ACEvidence` | `schemaVersion = 1` | campo obrigatório novo ou mudança de tipo = subir schema |
| `ACEventBus` | API estável | remover/renomear método = quebra |
| `ACDecisionEngine` | API estável | mudar `Decision` = quebra |

Consumidores devem tolerar campos extras em `Decision`/`Evidence` (evolução compatível).
