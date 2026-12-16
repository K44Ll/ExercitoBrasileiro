---
tags: [revisao, rodada-2, dados]
status: concluido
---

# Dados - Débora Lima (Rodada 2 - correção)

## Resumo

Corrigi os blocos de persistência de 5 scripts: `Economia`, `CodigosService`, `ArmarioService`, `PrisaoServer` e `PrivateServerService`. O `PlayerData` passou a ter escritor único (`Economia`) com `UpdateAsync`, retry/backoff, session lock leve, schema `version` e autosave; `CodigosUsados_v1` nunca mais regrava `{}` após falha de leitura e a marcação de código é persistida antes da recompensa; `AutoEquip_v2` bloqueia gravações quando a leitura falhou; a prisão tem fila de escrita serial por jogador, retry e `BindToClose`; e o fallback do MemoryStore não devolve mais sucesso falso. Todas as chaves de DataStore existentes foram preservadas. Os 5 scripts compilam (`loadstring` no Studio) e os snapshots em `game-source/` conferem byte a byte (checksum) com o Studio. Nada foi testado em playtest nesta rodada.

## Balanço dos findings

| ID | Gravidade | Status | Onde |
|----|-----------|--------|------|
| D-01 | Crítica | **Corrigido** | `Economia` (escritor único), `CodigosService` (não escreve mais em `PlayerData`) |
| D-02 | Crítica | **Parcial** | `Economia` ganhou lock; `AutoEquip_v2`, `CodigosUsados_v1`, `PrisaoEB_v1` continuam sem lock (adiado) |
| D-03 | Crítica | **Corrigido** | `CodigosService` |
| D-04 | Alta | **Corrigido** | `Economia` (BindToClose real + autosave), `PrisaoServer` (BindToClose) |
| D-05 | Alta | **Corrigido** | `ArmarioService` |
| D-06 | Alta | **Corrigido** | `PrisaoServer` (fila por jogador + retry) |
| D-07 | Alta | **Corrigido** | `CodigosService` (marca antes de recompensar) |
| D-08 | Alta | **Adiado** | `LS` (API de patentes) - fora do escopo desta rodada |
| D-09 | Alta | **Adiado (avaliado)** | `PrivateServer/Config`, `CodigosModule` - requer decisão do dono |
| D-10 | Alta | **Parcial** | `Economia` (version + hook de migração); demais stores adiadas |
| D-11 | Média | **Justificado** | `Economia` - kick mantido, agora após 5 tentativas com backoff |
| D-12 | Média | **Corrigido** | `PrivateServerService` |
| D-13 | Média | **Parcial** | retry/coalescência por store; sem fila global de orçamento |
| D-14 | Média | **Adiado** | semântica da pena de fuga é regra de jogo (decisão do dono) |
| D-15 | Média | **Adiado** | filtragem por time é regra de jogo (decisão do dono) |
| D-16 | Baixa | **Justificado** | chaves preservadas por instrução |
| D-17 | Baixa | **Adiado** | código morto/`tick()` pertence ao escopo de qualidade de código |
| D-18 | Baixa | **Adiado** | corrida de código privado (probabilidade ínfima) |
| D-19 | Baixa | **Adiado** | RTBF exige migração de chaves (decisão do dono) |
| D-20 | Info | **Não corrigido** | por instrução |
| D-21 | Info | **Não corrigido** | por instrução |

## Detalhes das correções

### D-01 / D-02 / D-10 - `ServerScriptService.Economia`

**Antes:** `GetAsync` no join e `SetAsync` cego no leave; `CodigosService` também gravava `{Dinheiro}` em `PlayerData`; sem lock, sem retry, sem versão, sem autosave; `BindToClose` esperava 1 s.

**Depois:**
- `carregarDados` usa `UpdateAsync` para ler e reivindicar um lock (`__sessionLock = {jobId, time}`), com 5 tentativas e backoff exponencial; se outra sessão está ativa (lock fresco, 300 s), espera e, no limite, expulsa.
- `salvarDados` usa `UpdateAsync` e só grava `Dinheiro`/`version` se este servidor for dono do lock (ou se ele expirou); em falha tenta de novo (5x) e nunca sobrescreve o lock de outra sessão.
- `migrate` adiciona `version` ao schema e é o ponto de entrada das migrações futuras (D-10). Valor não-tabela ou inesperado é tratado como falha de load (não vira saldo 0 por cima do dado existente).
- Autosave: a cada 180 s e com debounce de 15 s após mudanças no `Dinheiro`.
- `BindToClose` dispara os saves e espera as threads terminarem de verdade (até 25 s), em vez de `task.wait(1)`.

**Como verificar:**
- Estático: `script_grep` por `GetDataStore("PlayerData")` → só `Economia` e a declaração morta de `MoneyService`; grep por `SetAsync` em `PlayerData` → nenhum.
- Compilação: `loadstring(Source)` → OK (feito nesta rodada).
- Runtime (pendente, sem playtest): entrar com API ligada, conferir que a chave `PlayerData` do usuário mantém `Dinheiro` após sair e reentrar, e que uma segunda sessão simultânea recebe espera/expulsão.
- Snapshot: `game-source/ServerScriptService/Economia.lua` confere por checksum com o Studio.

### D-03 / D-07 - `ServerScriptService.CodigosService`

**Antes:** em falha de `GetAsync` do `CodigosUsados_v1`, `cache[uid] = {}` e esse vazio era gravado no leave/`BindToClose`; a recompensa era aplicada antes da marcação; `PlayerData` era gravado à parte com `SetAsync`.

**Depois:**
- `carregarCodigos` só popula `cache[uid]` após leitura bem-sucedida (com 4 tentativas e backoff). Falha não vira cache vazio e nunca é gravada.
- `marcarCodigo` persiste a marcação com `UpdateAsync` (merge aditivo, nunca apaga histórico) antes de aplicar a recompensa; se falhar, o jogador recebe erro e o código não é consumido.
- Se a recompensa falhar, a marcação é desfeita (best-effort) e o código não fica consumido.
- A escrita em `PlayerData` foi **removida** (D-01): o saldo é persistido pela `Economia`.

**Como verificar:**
- Estático: `script_grep` por `ecoStore`/`"PlayerData"` em `CodigosService` → nenhum; `SetAsync` → nenhum.
- Compilação: OK.
- Runtime (pendente): resgatar `BEMVINDO`, sair e reentrar → código continua marcado; simular falha de DataStore → nenhuma marcação é apagada.

### D-05 - `ServerScriptService.ArmarioService`

**Antes:** falha de `GetAsync` cacheava `{}` e o leave gravava esse `{}` por cima do auto-equip real.

**Depois:** a leitura tenta 4x com backoff; em falha registra `{loaded = false}` e **bloqueia alterações** (`writeSaved` retorna `false`; a UI recebe `DataUnavailable`). O leave só salva entradas carregadas com sucesso, com 4 tentativas; falha de save fica em `pendingSaves` para o `BindToClose` (que espera as threads, até 20 s).

**Como verificar:** estático (grep por `loaded`/`pendingSaves`), compilação OK, checksum OK. Runtime pendente.

### D-06 / D-04 - `ServerScriptService.PrisaoServer`

**Antes:** cada save era um `task.spawn` independente (`SetAsync`/`RemoveAsync` sem ordem nem retry); sem `BindToClose`.

**Depois:** fila FIFO por jogador (`writeQueues`) com um único worker, retry (4x, backoff) e coalescência de `SetAsync` consecutivos (o valor mais recente vence). `RemoveAsync` nunca é engolido por um `SetAsync` anterior. `BindToClose` salva a pena restante dos presos e espera a fila drenar (até 25 s).

**Como verificar:** estático (leitura das funções `enqueueWrite`/`processarFila`), compilação OK, checksum OK. Runtime pendente (prender, sair, reentrar).

### D-12 - `ServerScriptService.PrivateServerService`

**Antes:** com o MemoryStore indisponível, `storeCode` gravava na tabela local e retornava `true` (o usuário recebia um código que não funcionava em outro servidor).

**Depois:** em produção, sem `codeStore`, `storeCode` retorna `false` e o usuário recebe "Falha ao registrar o servidor"; o `warn` sobre a indisponibilidade aparece uma única vez (`warnMemoryStore`). Em Studio o comportamento de teste é mantido.

**Como verificar:** estático (leitura de `storeCode`/`retrieveCode`), compilação OK, checksum OK.

### D-04 (complemento) - `ServerScriptService.SoftShutdown`

Não alterado: ele teleporta os jogadores no `BindToClose`, e agora a `Economia` tem um save final próprio que espera de verdade; a coordenação "só teleportar depois de salvar" continua sendo decisão de arquitetura (fora do meu bloco). Registrado como pergunta.

## Avaliação de D-09 e D-10

- **D-09 (dados no cliente):** mover `ReplicatedStorage.CodigosModule` para `ServerStorage` e o token do webhook para fora do `Config` replicado exige mover instâncias no DataModel e atualizar referências - não é seguro fazer sem a decisão do dono. **Adiado.** O token continua exposto (redigido nos snapshots) e deve ser rotacionado de qualquer forma.
- **D-10 (schema versionado):** o único ponto que pude versionar sem risco de incompatibilidade foi `PlayerData` (`version` + hook de migração), porque é um dicionário lido por chave. As stores com valor em lista crua (`AutoEquip_v2`) exigiriam um envelope `{version, items}`; um servidor antigo ainda rodando durante o rollout leria isso como lista vazia e poderia apagar os dados. **Adiado** até haver decisão sobre a janela de rollout.

## Verificações executadas nesta rodada

- **Compilação:** `loadstring(Source)` dos 5 scripts alterados no Studio → `Economia: OK`, `CodigosService: OK`, `ArmarioService: OK`, `PrisaoServer: OK`, `PrivateServerService: OK`.
- **Releitura integral** dos 5 scripts após as edições; dois casos de borda introduzidos foram encontrados e corrigidos: autosave podendo regravar o lock depois do save final (`encerrado`) e índice `nil` no cache se o jogador saísse durante a gravação de um código.
- **Snapshots:** `game-source/ServerScriptService/{Economia,CodigosService,ArmarioService,PrisaoServer,PrivateServerService}.lua` conferem byte a byte (FNV-1a) com o `script_read` do Studio.
- **Observação de processo:** o `multi_edit` reportou sucesso em um `replace_all` que não substituiu as duas linhas esperadas; a verificação por checksum do snapshot pegou a divergência e a correção foi refeita com edições separadas. Nenhuma declaração de sucesso foi feita sem essa verificação.

## Riscos residuais (novos ou não cobertos)

1. **Lock obsoleto**: se o servidor antigo crashar sem liberar o lock, o jogador pode ser expulso ao reentrar até 300 s depois. É o preço do lock leve; documentado e reversível via timeout.
2. **Rollout**: um servidor antigo (código anterior) pode sobrescrever o `PlayerData` sem o campo `__sessionLock` enquanto ainda estiver rodando. O lock só protege quando todos os servidores usam o código novo.
3. **Código consumido sem recompensa**: se o servidor cair entre a marcação persistida e o autosave do saldo (debounce de 15 s), o código fica usado sem o dinheiro. É o trade-off oposto ao atual (duplicação), escolhido por instrução ("recompensa só após marcação persistida").
4. **Prisão**: `carregarPendencia` ainda é `GetAsync` sem retry; falha de leitura apenas não aplica a pena (direção segura).
5. **Orçamento**: os retries aumentam o consumo de requisições em cenário de instabilidade; não há fila global nem telemetria.

## Perguntas em aberto

- Rotacionar o token do webhook e mover `CodigosModule`/`Config` para `ServerStorage` nesta rodada seguinte?
- A pena de 5 minutos por fuga deve ser mantida (regra de jogo)?
- O auto-equip deve manter itens de outros times na lista salva (D-15)?
- Qual o CCU esperado para dimensionar retries/autosave?
- Podemos padronizar as chaves como `User_{UserId}` (RTBF) com migração de dados?

## Links

[[Home]] · [[Equipe de Revisão]] · [[DataStores]] · [[Salvamento e Carregamento]] · [[API de Patentes (eb-bot)]] · [[Economia]] · [[Prisão]] · [[Armário]] · [[Códigos e Recompensas]] · [[Private Server]]