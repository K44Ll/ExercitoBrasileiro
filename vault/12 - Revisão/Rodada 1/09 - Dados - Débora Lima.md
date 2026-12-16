---
tags: [revisao, rodada-1, dados]
status: concluido
---

# Dados - Débora Lima

## Resumo

Toda a persistência do jogo cabe em 4 DataStores (`PlayerData`, `AutoEquip_v2`, `CodigosUsados_v1`, `PrisaoEB_v1`) e 1 MemoryStore (`PrivateServerCodes_v1`), sem nenhum uso de `UpdateAsync`, `ProfileStore`, session lock, retry/backoff, schema versionado ou fila de requisições. O `PlayerData` tem dois escritores reais (`Economia` e `CodigosService`) que se sobrescrevem com `SetAsync` cego, e `CodigosService`/`ArmarioService` gravam `{}` por cima do histórico quando a leitura falha - um caminho direto para apagar dados e liberar códigos de novo. O desligamento não espera os saves (`Economia` espera 1 s; `PrisaoServer` não tem `BindToClose`). A patente vem de uma API HTTP externa chamada sem cache, retry ou timeout, com fallback silencioso para Civil. Nenhuma store tem lock de sessão, então rejoin rápido ou teleporte de shutdown pode duplicar/perder progresso. Nada foi editado no jogo; esta rodada é somente leitura.

## Findings

| ID | Gravidade | Título | Local | Evidência | Impacto | Correção proposta |
|----|-----------|--------|-------|-----------|---------|-------------------|
| D-01 | Crítica | `PlayerData` com dois escritores reais e `SetAsync` cego | `ServerScriptService.Economia` → `onPlayerRemoving`; `ServerScriptService.CodigosService` → resgate | `store:SetAsync(plr.UserId, dadosParaSalvar)` (leave) × `ecoStore:SetAsync(player.UserId, { Dinheiro = dinheiro.Value })` (após resgate) | *Lost update*: uma escrita atrasada sobrescreve saldo mais novo com um mais antigo → rollback de gastos (duplicação aparente) ou perda de recompensa; grava o valor inteiro, então qualquer campo futuro do schema é apagado | Um único escritor de `PlayerData` (serviço de dados), com `UpdateAsync`/ProfileStore; `CodigosService` só altera o `IntValue` e deixa o salvamento para o escritor único |
| D-02 | Crítica | Nenhuma store tem *session lock* | `PlayerData`, `AutoEquip_v2`, `CodigosUsados_v1`, `PrisaoEB_v1` | grep `UpdateAsync`/`ProfileStore` = nenhum; todas fazem `GetAsync` no join + `SetAsync` no leave | Duas sessões do mesmo jogador (rejoin rápido, teleporte do SoftShutdown, servidor privado) escrevem a mesma chave sem saber uma da outra → duplicação ou rollback de dinheiro, itens e pena | ProfileStore (session-lock) por jogador, ou lock em `UpdateAsync` com timeout de sessão |
| D-03 | Crítica | Falha de leitura de códigos vira `{}` e é regravada | `ServerScriptService.CodigosService` → `PlayerAdded` / `PlayerRemoving` / `BindToClose` | `cache[uid] = {}` no erro → `codesStore:SetAsync(uid, cache[uid])` no leave | Apaga o histórico de códigos usados; todos os códigos voltam a ser resgatáveis (duplicação de recompensa) | Não gravar quando a leitura falhou; bloquear o resgate até carregar; retry com backoff |
| D-04 | Alta | Desligamento não espera os saves; prisão não tem `BindToClose` | `ServerScriptService.Economia` → `BindToClose`; `ServerScriptService.PrisaoServer` | `task.spawn(function() onPlayerRemoving(plr) end)` + `task.wait(1)`; grep `BindToClose` só acha Economia, Armario, Códigos e SoftShutdown | Shutdown pode encerrar antes do `SetAsync` terminar → perde tudo desde o join (sem autosave); pena de prisão é salva só no `PlayerRemoving`, que também roda em `task.spawn` | `BindToClose` aguardando a fila de saves (com timeout real de até 30 s) e `BindToClose` na prisão; autosave periódico |
| D-05 | Alta | Falha de leitura do armário vira `{}` e é regravada | `ServerScriptService.ArmarioService` → `readSaved` / `PlayerRemoving` | `sessionData[player.UserId] = {}` no erro → `autoEquipStore:SetAsync(tostring(player.UserId), data)` | Auto-equip apagado em qualquer hiccup de leitura | Idem D-03 |
| D-06 | Alta | Prisão: `SetAsync`/`RemoveAsync` concorrentes sem ordem nem retry | `ServerScriptService.PrisaoServer` → `salvarPendencia`, `limparPendencia`, `iniciarCountdown`, `PlayerRemoving` | `task.spawn(function() ... PrisaoStore:SetAsync(...) end)` a cada 10 s; `RemoveAsync` também em `task.spawn` | `RemoveAsync` (soltura) pode ser sobrescrito por um `SetAsync` atrasado → pena ressuscitada no próximo join; autosave atrasado sobrescreve valor mais novo → pena maior/menor que a real; falhas silenciosas | Fila serial por chave (uma escrita por vez), `UpdateAsync`, um único responsável pelo autosave, retry com backoff |
| D-07 | Alta | Código é recompensado antes de ser marcado como usado; falha de gravação engolida | `ServerScriptService.CodigosService` → handler `ResgataCode` | `CodigosModule.money(player, data.amount)` ... depois `cache[uid][codigo] = true` + `pcall(function() codesStore:SetAsync(...) end)` | Crash/throttle entre os dois passos = dinheiro recebido e código disponível de novo; `pcall` sem retry perde a marcação | Persistir a marcação antes (com rollback da recompensa) ou consolidar marcação+saldo numa operação atômica |
| D-08 | Alta | Patente depende de 4 GETs sequenciais sem cache, retry ou timeout; falha → Civil | `ServerScriptService.LS` → `puxapat`, `dadivisao`, `buscarDadoPerfil` | `http:GetAsync(url)`; em erro `return "[C]"`; sem cache por UserId | Qualquer hiccup da API rebaixa oficial para Civil (perde time, ferramentas e permissões) e o `LoadingUI` espera `Patente ~= "CARREGANDO..."` sem timeout; 4 chamadas por join sobrecarregam o eb-bot | Cache com TTL por UserId, retry/backoff, timeout explícito, estado "indisponível" (não Civil) enquanto não houver resposta boa |
| D-09 | Alta | Dados sensíveis replicados ao cliente | `ReplicatedStorage.CodigosModule`; `ReplicatedStorage.PrivateServer.Config` | módulo inteiro (catálogo `DEVTEST = 10^9`, etc.) em ReplicatedStorage; `TrainingWebhookUrl` com token no Config (valor redigido) | Clientes leem todos os códigos e o token do webhook; qualquer um pode postar/apagar no canal | Mover catálogo para `ServerScriptService`; mover o webhook para `ServerScriptService` e rotacionar o token |
| D-10 | Alta | Nenhum schema versionado nem migração nos valores | todas as stores | `{ Dinheiro = n }` sem `version`; lista crua no armário; dicionário cru de códigos | Mudança de schema futura quebra o load ou apaga campos; não há como migrar com segurança | Campo `version` + funções de migração no load + `Reconcile` de defaults |
| D-11 | Média | Economia expulsa o jogador em falha transitória de DataStore | `ServerScriptService.Economia` → `onPlayerAdded` | `plr:Kick("Problema ao carregar seus dados. Por favor, entre novamente.")` | Indisponibilidade momentânea = ninguém entra no jogo | Retry/backoff antes do kick; só expulsar após esgotar tentativas |
| D-12 | Média | MemoryStore indisponível → tabela local com "sucesso" | `ServerScriptService.PrivateServerService` → `storeCode` / `CreateServerFunc` | `if isStudio or not codeStore then localCodeStore[shortCode] = accessCode; return true` | O criador recebe um código que não resolve em outro servidor, sem aviso | Em produção, retornar erro se o MemoryStore não estiver disponível |
| D-13 | Média | Sem fila/retry/orçamento: 4 leituras no join, 4+ escritas no leave (duplicadas no `BindToClose`) e prisão a cada 10 s | várias stores | contagem de `GetAsync`/`SetAsync` por ciclo de vida | Throttle sob carga = saves falham em silêncio; `cache[uid]` pode ser populado depois do jogador sair (leak) | Fila única por jogador com backoff, checagem de orçamento e telemetria de falhas |
| D-14 | Média | Prisão: penalidade fixa de 5 min reaplicada; pendência obsoleta; thread pode ficar pendurada | `ServerScriptService.PrisaoServer` → `verificarPendencia` / `iniciarCountdown` | `task.wait(2)` + `prenderJogador(plr, ...)` sem checar `plr.Parent`; `preso.CharacterAdded:Wait()`; pendência só é limpa ao final | Punição repetida em rejoins rápidos; thread infinita se o jogador saiu durante a espera; cela ocupada por thread antiga | Checar `plr.Parent` antes de prender; consumir/limpar a pendência no início; salvar `tempo` restante real |
| D-15 | Média | Lista do auto-equip é filtrada pelo time atual e regravada | `ServerScriptService.ArmarioService` → `cleanSavedList` / `setAutoEquip` | `local saved = cleanSavedList(player, readSaved(player))` ... `writeSaved(player, saved)` | Trocar de time apaga permanentemente itens salvos dos outros times | Guardar a lista bruta e filtrar só na hora de aplicar |
| D-16 | Baixa | Chave numérica vs string na mesma API | `Economia`/`CodigosService` (`UserId`) × `ArmarioService`/`PrisaoServer` (`tostring`) | `store:GetAsync(plr.UserId)` | A API coage número para string (inferido de fonte externa, não testado aqui), então é a mesma chave - mas inconsistente e frágil | Padronizar `tostring(UserId)` |
| D-17 | Baixa | Código morto/depreciado | `ArmarioService`/`PrivateServerService` (`tick`), `PrisaoServer` (`RunService`, `pendencias`), `MoneyService` (`store`) | declarações sem uso / `tick()` | Dívida pequena, confunde leitura | Remover |
| D-18 | Baixa | Corrida check-then-set na geração de código de servidor privado | `ServerScriptService.PrivateServerService` → `generateUniqueCode` | `if not retrieveCode(code) then return code` | Dois servidores podem escolher o mesmo código e um sobrescrever o access code do outro (probabilidade ínfima: charset^8) | `UpdateAsync` no HashMap com valor único |
| D-19 | Baixa | Sem `userIds` nas escritas (direito ao esquecimento) | todas as stores | `SetAsync(chave, valor)` sem o terceiro argumento | Exclusão automatizada de dados de usuário não consegue rastrear as chaves | Passar `{ player.UserId }` no `SetAsync` |
| D-20 | Info | MemoryStore é efêmero por design; HD Admin externo não verificável | `PrivateServerCodes_v1`; `Workspace.HD Admin` | `CodeExpiry = 48 h`; `require(3239236979)` | Códigos de servidor privado expiram; dados internos do HD Admin não podem ser auditados aqui | Sem ação; documentar a limitação |
| D-21 | Info | `IntValue` é int64, não Int32 | `Economia.Dinheiro` | documentação oficial: valor int64, precisão exata até 2^53 | `DEVTEST` (10^9) **não** estoura; o risco "Int32" das docs anteriores não se confirma | Corrigir a documentação |

### Detalhes dos findings principais

**D-01 - lost update em `PlayerData`.** `Economia` grava o saldo inteiro no `PlayerRemoving` e no `BindToClose`; `CodigosService` grava o valor inteiro de novo logo após um resgate (`ecoStore:SetAsync(player.UserId, { Dinheiro = dinheiro.Value })`). Como `SetAsync` é "última escrita ganha", uma escrita atrasada (throttle, fila, retry do motor, jogador saindo no meio) pode chegar depois do save do leave e restaurar um saldo antigo. Efeito prático: o jogador gasta dinheiro, sai, e o saldo antigo volta (duplicação aparente); ou resgata um código e perde a recompensa. O mesmo `SetAsync` grava só `Dinheiro`, então qualquer campo adicional que venha a existir em `PlayerData` seria apagado.

**D-02 - sem dono da sessão.** Nenhuma das quatro stores usa `UpdateAsync` nem lock. O cenário mais comum não é nem "dois servidores ao mesmo tempo": é rejoin/teleporte. `SoftShutdown` teleporta o jogador para um servidor reservado enquanto o servidor antigo ainda está salvando; `PrivateServerService` faz o mesmo por código. O servidor novo lê a chave antes do save antigo terminar e depois o save antigo sobrescreve o novo. Na prisão o efeito é visível: a pena pode voltar depois de cumprida.

**D-03/D-05 - leitura falhou, grava vazio.** Ambas as stores usam o padrão `pcall(GetAsync)` → em falha guardam `{}` na memória → no leave (`SetAsync`) gravam esse `{}` por cima do valor real. Em `CodigosUsados_v1` isso libera todos os códigos de novo; em `AutoEquip_v2` apaga a lista de acessórios.

**D-06 - prisão sem ordem de escrita.** Cada `SetAsync` roda em `task.spawn` independente; no fim da pena, `limparPendencia` (também `task.spawn`) corre contra o último `salvarPendencia`. Se o `SetAsync` antigo vencer, o jogador reentra com pena pendente e leva 5 minutos de "fuga" indevidos. Além disso, quando as 8 celas estão ocupadas, `escolherCela` devolve uma cela ocupada e `iniciarCountdown` sobrescreve o preso daquela cela - a thread antiga depois libera a cela do preso novo.

**D-08 - contrato da API de patentes.** O contrato documentado em [[API de Patentes (eb-bot)]] (`{ return = "<tag>" }`, `"0"` para não encontrado, 403 para senha errada) é respeitado na leitura, mas: `LS` chama 4 rotas em sequência por join; não há cache por UserId; qualquer erro (HTTP desligado, 403, timeout, JSON inválido) vira `[C]` Civil sem retry; e a URL é HTTP puro, então a resposta que define time e permissões trafega sem TLS. `leaderstats.Patente` é escrito só por `LS` (confirmado por grep), então tudo que depende de patente (prisão, prancheta, segurar, servidor privado) depende dessa única chamada.

**D-09 - dados no cliente.** `CodigosModule` fica em `ReplicatedStorage` (todo cliente lê `DEVTEST = 10^9` e os futuros códigos) e `PrivateServer.Config` também, incluindo `TrainingWebhookUrl` com token (valor redigido neste relatório). O snapshot preservou o código, mas o token foi removido por política.

## Inventário revisado

- **Scripts lidos (10):** `ServerScriptService.Economia`, `ServerScriptService.CodigosService`, `ServerScriptService.ArmarioService`, `ServerScriptService.PrisaoServer`, `ServerScriptService.services.MoneyService`, `ServerScriptService.PrivateServerService`, `ServerScriptService.LS`, `ServerScriptService.SoftShutdown`, `ReplicatedStorage.CodigosModule`, `ReplicatedStorage.PrivateServer.Config`.
- **Consultas de leitura em outros scripts:** `StarterPlayer.StarterPlayerScripts.LoadingUI` (espera da patente, linhas ~287-295), `ServerScriptService.Billboard`, `ServerScriptService.TorreServer`, `ServerScriptService.services.SegurarService`, `ServerScriptService.services.KillLogService`, `Workspace.segmento-muro.*` (consumidores de `leaderstats`).
- **Grep global por:** `GetDataStore`, `DataStoreService`, `MemoryStoreService`, `GetAsync`, `SetAsync`, `RemoveAsync`, `UpdateAsync`, `ProfileStore`, `OrderedDataStore`, `MessagingService`, `BindToClose`, `"PlayerData"`, `AutoEquip_v2`, `CodigosUsados`, `PrisaoEB`, `PrivateServerCodes`. Nenhum uso de persistência fora dos 10 scripts acima.
- **Instâncias inspecionadas:** árvore de `ServerScriptService` (scripts, `services` e `Gamepasses`), `ReplicatedStorage.CodigosModule`, `ReplicatedStorage.PrivateServer.Config`. `Workspace.HD Admin` tem stores próprios via pacote externo (`require(3239236979)`) - **desconhecido** por não ter código-fonte acessível.
- **Documentos do vault revisados:** [[Manual da Revisão]], [[Equipe de Revisão]], Brief de Análise, [[DataStores]], [[Salvamento e Carregamento]], [[API de Patentes (eb-bot)]], [[Economia]], [[Prisão]], [[Armário]], [[Códigos e Recompensas]], [[Private Server]].
- **Snapshot gravado em `game-source/`:**
  - `ServerScriptService/Economia.lua`
  - `ServerScriptService/CodigosService.lua`
  - `ServerScriptService/ArmarioService.lua`
  - `ServerScriptService/PrisaoServer.lua`
  - `ServerScriptService/services/MoneyService.lua`
  - `ServerScriptService/PrivateServerService.lua`
  - `ServerScriptService/LS.lua` (senha da API redigida)
  - `ServerScriptService/SoftShutdown.lua`
  - `ReplicatedStorage/CodigosModule.lua`
  - `ReplicatedStorage/PrivateServer/Config.lua` (URL do webhook redigida)
  - Fidelidade: conteúdo comparado por checksum com o retorno do `script_read` (idêntico; nos dois arquivos redigidos, idêntico exceto o segredo).

## Erros na documentação existente

1. **[[DataStores]], tabela linha 1b:** diz que `CodigosService` grava em `PlayerData` com chave `tostring(uid)` (string). O código usa `ecoStore:SetAsync(player.UserId, ...)` - **número**. Correção: a chave é numérica, como em `Economia`.
2. **[[DataStores]], risco 7 (chave numérica vs string, "Alto"):** a API de DataStore coage a chave numérica para string internamente (fonte externa: thread oficial do DevForum; **inferido**, não testado nesta sessão). Portanto não há dois registros distintos - o risco é de consistência/legibilidade, não de separação de dados. Reclassificar como Baixo.
3. **[[DataStores]], risco 8 e [[Economia]] ("IntValue, Int32, limite ~2.147.483.647"):** a documentação oficial da Roblox diz que `IntValue.Value` é **int64** (máx. 2^63-1, precisão exata até 2^53). `DEVTEST = 10^9` não estoura. O risco real é perda de precisão acima de 2^53, não Int32.
4. **[[DataStores]], observação sobre a chave:** registra que "não foi possível verificar" a coerção; esta rodada resolve a questão com a fonte externa acima (mantendo o status inferido).
5. **[[DataStores]], recomendação "limitar Dinheiro ao Int32":** consequência do item 3 - se houver limite, deve ser por regra de negócio, não por Int32.

Os demais pontos que conferi nas docs antigas (inventário de stores, ausência de `UpdateAsync`/ProfileStore, `BindToClose` ausente na prisão, `storeCode` retornando sucesso no fallback local, `MoneyService` com store morta, duplo salvamento no shutdown) estão **corretos**.

## Perguntas em aberto

- Qual a latência e a disponibilidade típicas do eb-bot? Há cache/rate limit do lado do bot para 4 chamadas por join?
- O token do webhook de treinamento já foi rotacionado depois de ficar exposto em `ReplicatedStorage`?
- `DEVTEST` (10^9) deve existir em produção?
- A pena fixa de 5 minutos por "fuga" é regra de negócio intencional (o código ignora o tempo restante real)?
- Qual o CCU esperado? Isso define se o orçamento atual de DataStore é suficiente mesmo sem fila.
- Existe processo de backup/restauração de versões (`ListVersionsAsync`) para `PlayerData`?
- O HD Admin é a única fonte de ranks/banimentos administrativos? Qual versão?
- `PlayerData` é usado por mais de um lugar do universo (multi-place)? Isso aumentaria a frequência do cenário de dois escritores.

## Links

[[Home]] · [[Equipe de Revisão]] · [[DataStores]] · [[Salvamento e Carregamento]] · [[API de Patentes (eb-bot)]] · [[Economia]] · [[Prisão]] · [[Armário]] · [[Códigos e Recompensas]] · [[Private Server]]