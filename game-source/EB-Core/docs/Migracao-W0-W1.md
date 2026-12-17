# Migracao de dados - ferramentas W0/W1

> Staging: `game-source/EB-Core/tools/`. Entrega W0/W1: Vinicius Teixeira;
> backup/restauracao (§5.1): Laura Pires (Equipe 3 - Data Engineering).
> Plano: `vault/14 - EB Evolution/11 - Plano de Migracao de Dados.md` (Debora Lima).
> Contrato: `vault/14 - EB Evolution/01 - EB Core - Contratos.md` §7.3.

## 0. O que esta entrega faz - e o que nao faz

Esta entrega implementa **apenas as fases W0 e W1** do plano: censo (somente
leitura) e dry-run (simulacao, nenhuma escrita). As ferramentas **nao tem
caminho de escrita**: nenhuma delas chama `SetAsync`, `UpdateAsync` ou
`RemoveAsync` em store legado, e o dry-run usa um DataStore **em memoria** como
destino.

Fora do escopo desta entrega: import real (`LoadProfile(options.legacy)`),
shims, espelho de rollback, reconciliacao, ondas W2-W5. Ver §7. Backup e
restauracao das stores legadas (§5.1) foram adicionados em seguida pela mesma
equipe.

## 1. Arquivos

| Arquivo | Papel |
|---|---|
| `tools/census.lua` | Censo das stores legadas via `ListKeysAsync`; relatorio agregado (Markdown/JSON); entrada Roblox `Census.runInRoblox()` |
| `tools/dryrun.lua` | Dry-run por jogador: le legado, monta o bundle, roda o `DataService` real contra store em memoria, imprime o diff; entrada Roblox `DryRun.runForUser(userId)` |
| `tools/legacy_reader.lua` | Leitura somente-leitura das 4 stores (PlayerData numerica+string), bundle com whitelist e sem `__sessionLock` |
| `tools/namespaces.lua` | Specs `wallet`, `codes`, `autoEquip`, `prison` (`migrate` total + idempotente e `validate`) conforme §3.1 |
| `tools/memory_store.lua` | DataStore em memoria (UpdateAsync com semantica do Roblox, `ListKeysAsync` falsa) - nunca persistente |
| `tools/backup.lua` | Backup versionado das stores legadas (JSON): paginacao + retry, hash por chave, all-or-nothing; resumo sem PII |
| `tools/restore.lua` | Restauracao controlada de um backup: dry-run por padrao, token de confirmacao, recusa se a store for mais nova, diff por store |
| `tools/cli.lua` | Runner de staging no Lune com fixtures JSON |
| `tools/tests/*.luau` | Testes Lune puros (harness do EB-Core) |
| `tools/tests/fixtures/*.json` | Fixtures anonimizadas para o CLI |

Nada do jogo foi editado; o `DataService` e os scripts legados ficaram
intactos.

## 2. Testes

```powershell
cd game-source/EB-Core
C:\Users\Dell\.local\bin\lune.exe run tools/tests/namespaces_test.luau
C:\Users\Dell\.local\bin\lune.exe run tools/tests/legacy_reader_test.luau
C:\Users\Dell\.local\bin\lune.exe run tools/tests/census_test.luau
C:\Users\Dell\.local\bin\lune.exe run tools/tests/dryrun_test.luau
C:\Users\Dell\.local\bin\lune.exe run tools/tests/backup_test.luau
C:\Users\Dell\.local\bin\lune.exe run tools/tests/restore_test.luau
```

Resultado em 2026-12-17 (Lune 0.11.2):

| Suite | Resultado |
|---|---|
| `namespaces_test.luau` | **11 pass, 0 fail** |
| `legacy_reader_test.luau` | **8 pass, 0 fail** |
| `census_test.luau` | **9 pass, 0 fail** |
| `dryrun_test.luau` | **10 pass, 0 fail** |
| `backup_test.luau` | **10 pass, 0 fail** |
| `restore_test.luau` | **10 pass, 0 fail** |

Cobertura dos criterios do plano: MIG-01 (total + idempotente no corpus
hostil), MIG-02 (falha de leitura nao semeia nada), MIG-03 (`{Dinheiro=100}` ->
`amount=100`), MIG-04 (bundle -> 4 namespaces exatos), MIG-05 (historico de
codigos preservado), MIG-06 (autoEquip <= 9 e prison clampado) e a garantia de
que o dry-run nao escreve no legado.

## 3. Ensaio offline (Lune, fixtures anonimizadas)

```powershell
cd game-source/EB-Core
# Censo
C:\Users\Dell\.local\bin\lune.exe run tools/cli.lua census --fixture tools/tests/fixtures/census_sample.json
# Censo em JSON, salvando o relatorio
C:\Users\Dell\.local\bin\lune.exe run tools/cli.lua census --fixture tools/tests/fixtures/census_sample.json --json --out census.json
# Dry-run de um jogador
C:\Users\Dell\.local\bin\lune.exe run tools/cli.lua dryrun --fixture tools/tests/fixtures/dryrun_sample.json --user 1001
```

Formato das fixtures: `{ "stores": { "<Store>": { "<chave>": valor } } }`.
O CLI usa um store em memoria; ele nao toca em nenhum DataStore.

## 4. W0 - censo em producao (Roblox Studio, SOMENTE LEITURA)

1. Abra o Studio no universo `f4086611-5482-4136-b54c-4a6a44edff81` com
   **API access** habilitado (Studio > Game Settings > Security) e **nao
   publique** nada.
2. Crie um ModuleScript TEMPORARIO (ex.: `ServerScriptService/TempCensus`) com o
   conteudo de `tools/census.lua`. O censo e auto-contido: nao depende de
   nenhum outro arquivo.
3. Na barra de comando (server):
   ```lua
   local Census = require(game.ServerScriptService.TempCensus)
   local report = Census.runInRoblox({ pageSize = 100, maxKeys = 200000 })
   print(Census.toMarkdown(report))
   print(Census.toJSON(report))
   ```
4. Copie o relatorio para o vault/relatorio da operacao. **Nunca** salve o lugar
   com o ModuleScript temporario.
5. Apague o ModuleScript temporario ao terminar.

O censo so percorre chaves com `ListKeysAsync`; ele nao le valores. O relatorio
tem apenas contagens, faixas de tamanho e mensagens de erro do motor - nenhuma
chave, nenhum nome, nenhum valor de jogador.

O que olhar no relatorio:

- `PlayerData` com "So digitos" ~= total: existem chaves fora do padrao
  (`tostring(uid)` antigo tinha prefixo? codigo gravado como codigo?).
- "Zero a esquerda" / "Risco de precisao": chaves que nao sobrevivem a
  conversao numero->string - investigar antes de qualquer escrita.
- "Duplicadas": paginacao inconsistente; repetir o censo.
- `PARTIAL`/`FAILED`/`UNAVAILABLE`: repetir em horario de baixa; nao avancar
  para W1 com leitura instavel.

### 4.1 Prova da coercao de chave (W0, item pendente do checklist)

O `PlayerData` historico tem chaves gravadas como numero (`plr.UserId`) e como
string (`tostring(uid)`). O motor pode ou nao coagir. O dry-run mostra isso por
jogador amostrado no campo "Forma/Observacao" da fonte `playerData`:

- "chave numerica aceita pelo motor" + forma `number`: o motor aceita as duas
  formas (mesma chave efetiva).
- "chave numerica recusada (usa string)": so a forma string funciona.
- "CONFLITO numerica x string (numerica venceu)": existem DOIS registros
  distintos - caso critico, reportar antes de qualquer migracao.

Repita em 3 a 5 jogadores com dados conhecidos e anexe o resultado ao relatorio
do W0.

## 5. W1 - dry-run em producao (Roblox Studio, SOMENTE LEITURA)

1. Mesmo ambiente do W0, com um ModuleScript temporario por arquivo:
   `dryrun`, `legacy_reader`, `namespaces` e `memory_store` dentro de uma pasta
   `tools`, irma de uma copia de `src` (`DataService` + `Types`). A forma
   suportada pelos requires e `EB-Core/tools/` ao lado de `EB-Core/src/`.
2. Na barra de comando (server), para um jogador amostrado:
   ```lua
   local DryRun = require(game.ServerScriptService.EBCore.tools.dryrun)
   local result = DryRun.runForUser(123456789)
   print(DryRun.toMarkdown(result))
   ```
3. Repita para uma amostra (ex.: 20-50 jogadores ativos, escolhidos por
   UserId, nunca por nome) e agregue os status:
   - `SIMULATED` com todas as linhas do diff em "Divergencia: nao" e o gate.
   - `MIGRATE_FAILED` / `IMPORT_READ_FAILED`: investigar; nao e sucesso.
4. Apague os ModuleScripts temporarios e nao publique.

Gates da W1 (plano §5): >= 48 h de sombra e >= N sessoes com divergencia
< 0,1% e nenhuma falha de leitura nao tratada. O dry-run e a versao por
jogador desse gate; a agregacao fica num relatorio da equipe.

## 5.1 Backup e restauracao (W0 / R3) - Equipe 3 (Laura Pires)

Ferramentas: `tools/backup.lua` e `tools/restore.lua`. Testes:
`tools/tests/backup_test.luau` e `tools/tests/restore_test.luau`. Nada foi
executado contra DataStores reais nesta entrega.

### Backup

- Le as stores legadas com `ListKeysAsync` paginado + `GetAsync` por chave,
  com retry por operacao (`Retry = { attempts, Wait, delay }`).
- **All-or-nothing:** qualquer leitura que falhe depois dos retries derruba o
  backup inteiro (`nil, erro`). Nunca existe documento parcial, e as stores
  sao somente leitura (nenhum `SetAsync`/`UpdateAsync`/`RemoveAsync`).
- Documento JSON versionado: `format = "EB-LegacyBackup"`, `schemaVersion = 1`,
  `hashAlgorithm = "fnv1a32"`, `id`, `createdAt`/`finishedAt`, resumo agregado e,
  por store, `pages/keys/saved/absent/duplicates/hash` + `entries` com
  `{ hash, value }` por chave.
- O hash por chave (FNV-1a 32 bits sobre uma serializacao canonica) detecta
  corrupcao e alimenta a checagem de "store mais nova" no restore. Nao e hash
  criptografico.
- `Backup.summary(documento)` imprime so contagens, hashes e metadados: nunca
  chave ou valor de jogador.

Uso no Lune:

```lua
local Backup = require("./backup")
local document, failure = Backup.run({ Stores = stores })
if document == nil then
    error(failure.errors[1].code)
end
Backup.writeFile("backup.json", document)
print(Backup.summary(document))
```

No Roblox Studio (W0, leitura real): `Backup.runInRoblox({ pageSize = 100 })`.

### Restauracao

`Restore.run` e **dry-run por padrao**. So escreve com `Confirm` igual ao token
exato do backup (`Restore.confirmationToken(backup)` = `RESTORE <id>`) e
`DryRun ~= true`.

- Relatorio de diff por store: `Mesmo` (hash igual), `Criar` (ausente agora),
  `Alterar` (existe com outro valor), `Extra` (existe agora e nao no backup -
  **nunca e apagado**) e `Bloqueado` (alterada depois do backup).
- **Recusa** o restore inteiro (`REFUSED_NEWER`) se alguma chave mudou depois do
  backup: comparacao de hash + `ListVersionsAsync(...).UpdatedTime` quando a
  store expoe versoes. Sem informacao de versao, chave alterada conta como mais
  nova (conservador). `Force = true` sobrescreve - use somente depois de
  revisar o diff.
- Escrita com compare-and-set (`UpdateAsync` so grava se o valor atual ainda
  for o da analise) e retry. Conflito ou falha para a escrita e marca
  `PARTIAL`; re-executar converge, porque chaves ja iguais viram `Mesmo`.
- Servidores devem estar drenados: `__sessionLock` muda a cada sessao e conta
  como "mais nova" - restaurar com jogadores online exige `Force`.

```lua
local Restore = require("./restore")
local result = Restore.run({ Backup = document, Stores = stores })
print(Restore.toMarkdown(result)) -- dry-run: nada escrito
-- depois de revisar o diff:
Restore.run({
    Backup = document,
    Stores = stores,
    Confirm = Restore.confirmationToken(document),
})
```

O relatorio do restore tambem nao imprime chaves nem valores: so contagens e
hashes curtos.

**Guarde o arquivo de backup com acesso restrito**: ele contem os dados dos
jogadores por definicao. O resumo e o relatorio sao seguros; o arquivo nao.

## 6. Travas de seguranca

1. **Somente leitura no legado (censo e dry-run).** Essas ferramentas so
   chamam `GetAsync`/`ListKeysAsync`; qualquer `SetAsync`/`UpdateAsync`/
   `RemoveAsync` nelas e regressao de teste (`dryrun_test` conta as chamadas e
   falha). A unica ferramenta com escrita e o `restore` (§5.1): so roda com
   confirmacao explicita, nunca apaga chaves e recusa store mais nova que o
   backup sem `Force`.
2. **Destino em memoria.** O dry-run nunca abre `profile_v2` real: o
   `ProfileStore` e um `MemoryStore` do processo. Nada sobrevive ao fim da
   sessao.
3. **Sem PII no relatorio.** Censo: so agregados. Dry-run: UserId, saldo, pena
   e contagens; codigos e itens nunca sao impressos.
4. **Bundle atomico.** So e montado quando as 4 leituras tem sucesso; caso
   contrario o jogador fica em modo legado e o log recebe
   `IMPORT_READ_FAILED` (MIG-02/R-01).
5. **Um escritor por estado.** O import real (W2) deve passar pelo
   `DataService`, nunca por um script paralelo gravando `profile_v2`.
6. **Nunca rodar isto em servidor ao vivo.** Sao ferramentas de Studio/CLI,
   nao scripts de producao. O censo em volume alto consome orcamento de
   requisicoes: rode em horario de baixa, com `pageSize`/`maxKeys` limitados.

## 7. O que ainda falta (W2 em diante)

| Item | Depende de | Observacao |
|---|---|---|
| `LoadProfile(player, options.legacy)` no `DataService` | Equipe 1 (Gabriel Nunes) | decisao 12.2 do plano; sem isso o import real nao e atomico |
| Shims legados com write-off por jogador | Equipes 3/5 | `Economia`, `CodigosService`, `ArmarioService`, `PrisaoServer` desligam a persistencia no modo `Core` |
| Espelho de rollback (Core -> legado) | Equipe 3 | a cada save; nunca grava `__sessionLock` |
| Ferramenta de `Reconcile` pos-rollback | Equipes 3/12 | admin auditado, politica do plano §7 |
| Backup/restauracao dos stores | Coordenador (execucao) | ferramentas prontas: `tools/backup.lua` + `tools/restore.lua` (§5.1); backup real do W0 + `ListVersionsAsync`/`GetVersionAsync` (R3) |
| Rollout por ondas + allowlist | Equipe 3 | `hash(userId) % 100 < onda`, gates da §8.3 |
| Universo de teste (50-200 contas) | Coordenador | copia via Open Cloud; DataStore e por universo |
| `MAX_PENA` e limites de normalizacao | Equipe 5 (Sofia Ramalho) | hoje provisorio: 604800 s em `tools/namespaces.lua` |
| Politica de retencao das stores apos W5 | Coordenador | decisao 12.3 |
| Credencial Open Cloud somente leitura | Coordenador | separada, nunca no repositorio |
| Playtest W2 + ensaio de rollback (MIG-07..MIG-12) | Equipes 3/11 | exige servidor real com o `DataService` integrado |

Enquanto esses itens nao existirem, esta entrega para no ensaio: **nenhum dado
real e migrado por estas ferramentas**.
