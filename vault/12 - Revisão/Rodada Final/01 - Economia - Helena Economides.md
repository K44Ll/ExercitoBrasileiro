---
tags: [revisao, rodada-final, economia]
status: concluido
---

# Economia - Helena Economides (Rodada Final de Verificação)

## Resumo

Varredura refeita no estado atual. Conferi 19 scripts por checksum contra meus snapshots: 15 estão idênticos e 4 mudaram desde a última revisão (`Economia` e `CodigosService` - patches da Débora; `CodigosModule` - Carla removeu o `DEVTEST`; `DragScript` - reescrito por outro agente com clamp de tela). Releitura completa dos 4 alterados + de `EconomiaGUI`. **Corrigi 1 finding meu** (`EconomiaGUI` com `WaitForChild("Economia")` sem timeout - agora 30 s com saída defensiva; sintaxe verificada por `loadstring`). **Remanescentes: 2 de gravidade relevante, ambos em scripts que não são meus** - um bug de regressão no novo `Economia` (rejoin no mesmo servidor não salva e deixa o lock preso) e uma janela de duplicação em `CodigosService`. `DEVTEST` (E-05) foi eliminado pela Carla. Veredito: área **não fechada** - resta 1 finding Alta na persistência da Economia (Débora).

## Findings remanescentes

| ID | Gravidade | Título | Local | Evidência | Impacto | Correção proposta |
|----|-----------|--------|-------|-----------|---------|-------------------|
| F-01 | **Alta** | Tabelas `finalizado`/`encerrado` não são limpas no rejoin - a segunda sessão no mesmo servidor não salva e deixa o lock preso | `ServerScriptService.Economia` (Débora) | `local finalizado = {}` / `local encerrado = {}` (linhas 19-20); autosave só roda `if ... not encerrado[plr.UserId]` (194, 209); no leave: `if finalizado[plr.UserId] then return end` e `finalizado[plr.UserId] = true` (222, 237). Nada é resetado em `onPlayerAdded` | Jogador que sai e volta ao **mesmo** servidor fica com `encerrado=true`: nenhum autosave, e o save final retorna cedo - todo o progresso da segunda sessão é perdido e o lock da sessão fica com este jobId (bloqueia outros servidores por até 300 s) | Limpar `finalizado[uid]`, `encerrado[uid]` e `claimed[uid]` no início de `onPlayerAdded` (ou no fim de `onPlayerRemoving` após o save) |
| F-02 | **Média** | `marcarCodigo` não verifica se o código já está marcado no DataStore - dois servidores concorrentes podem premiar duas vezes | `ServerScriptService.CodigosService` (Débora) | `codesStore:UpdateAsync(uid, function(old) old[codigo] = true; return old end)` - não há `if old[codigo] then return nil end`; o check `cache[uid][codigo]` é local, e o cooldown de 30 s é por servidor (`TextSafety`) | Duas sessões simultâneas (multi-servidor) resgatando o mesmo código recebem a recompensa duas vezes | Dentro do `UpdateAsync`: `if type(old)=="table" and old[codigo] then return nil end` e tratar `nil` como "já usado" |
| F-03 | Baixa | Rate limit consumido antes da validade do código (residual do E-11) | `CodigosService` (linha 156) | `CheckRateLimit` antes de `CodigosModule.Codigos[codigo]` e do teste de já usado | Erro de digitação bloqueia 30 s | Mover o rate limit para depois das validações |
| F-04 | Baixa | Guarda `#codigo > 64` vs `MAX_CODE_LENGTH = 32` (residual do E-24) | `CodigosService` (linhas 11, 149) | Duas constantes de tamanho diferentes para o mesmo campo | Inconsistência, sem impacto prático | Unificar em 32 |
| F-05 | Baixa | `CodigosModule.item` continua acessando `player.Backpack` sem nil-check | `ReplicatedStorage.CodigosModule` (Carla) | `clone.Parent = player.Backpack` (linha 73) | Hoje o `CodigosService` pré-checa o Backpack, mas a função pública continua insegura se chamada direto | `local bp = player:FindFirstChild("Backpack"); if not bp then return false end` |
| F-06 | Baixa | Autosave lê o saldo antes do `UpdateAsync` - saldo antigo pode ser regravado se o valor mudar durante o yield | `ServerScriptService.Economia` (linha 86) | `local valor = dinheiro.Value` fora do callback do `UpdateAsync` | Janela estreita (o autosave roda 15 s após a mudança); se um gasto/recebimento acontecer durante o save, o DataStore pode receber o valor anterior (corrigido no save seguinte) | Ler `dinheiro.Value` dentro do callback do `UpdateAsync` |
| F-07 | Info | Loop de autosave por jogador a cada 5 s | `ServerScriptService.Economia` (linhas 202-216) | `while plr.Parent == players do task.wait(5) ... end` | Custo pequeno e proporcional a jogadores - aceitável | Nenhuma |

**Nada disso é regressão nos scripts que são meus** (`MoneyService`, `Loja`, `KaliShopService`, `BankSystemServer`, `PixClientSystem` estão byte-idênticos aos snapshots verificados na Rodada 2).

## Correções aplicadas nesta rodada

| ID | Script | Mudança | Verificação |
|----|--------|---------|-------------|
| E-27 | `StarterGui.EconomiaGUI.MainScript` | `plr:WaitForChild("Economia")` e `eco:WaitForChild("Dinheiro")` sem timeout (yield infinito visto em playtest) → `WaitForChild(..., 30)` + `warn` + `return` defensivo quando a Economia não carrega (os 30 s cobrem os 5 retries da nova Economia da Débora, que somam ~24-28 s antes do kick) | `loadstring` = sintaxe OK; snapshot conferido: 12253 bytes / soma 1000974 |
| F-08 | `ServerScriptService.HeistJoalheriaV2` | `Heist_BuyJammer`/`Heist_BuyFAL`/`Heist_SellJewels` agora validam proximidade da Kali (≤35 studs), existência de item/economia/Backpack **antes** de debitar, e débito+entrega atômicos com **estorno** em falha; `SellJewels` não zera mais as joias antes de confirmar que há onde pagar | `loadstring` = sintaxe OK; snapshot conferido: 16681 bytes / soma 1422404 |

### Detalhe do F-08 (Heist)

- `isNearKali(player)`: distância entre o `HumanoidRootPart` do jogador e a raiz do modelo Kali ≤ **35 studs** (o prompt usa 30; 35 cobre lag/movimento). Se a Kali não existir, nega a operação sem erro. Garante que a negociação acontece junto ao NPC - não é proteção anti-teleporte (quem chega ao NPC negocia, como no fluxo normal); a proteção real é a validação de preço/item no servidor.
- `Heist_BuyJammer`: antes **cobrava e só depois** verificava o Jammer no `ServerStorage` (podia debitar sem entregar nada). Agora exige `Economia.Dinheiro`, `Backpack` e o template do Jammer antes; debita, tenta clonar em `pcall` e **estorna** o valor se a entrega falhar.
- `Heist_BuyFAL`: mesma estrutura; a arma precisa existir como `Tool` antes do débito; estorno em falha.
- `Heist_SellJewels`: valida proximidade e o atributo `Joias` (número > 0), confirma `Economia.Dinheiro` **antes** de zerar as joias - antes, sem economia, as joias eram apagadas sem pagamento.
- **Fluxo de hack não foi tocado**: as três edições começam na linha 399, depois de todo o bloco de hack (verificado por leitura do trecho).

## Confirmações sobre os patches de persistência (Débora)

- `PlayerData` agora tem **escritor único** (`Economia`) - o `ecoStore:SetAsync` do `CodigosService` foi removido. **E-06 corrigido.**
- Falha de leitura de `CodigosUsados_v1` não grava mais cache vazio. **E-07 corrigido.**
- Código é marcado (`UpdateAsync`) **antes** da recompensa, com desmarcação em caso de erro. **E-08 corrigido.**
- `createValue` agora testa `val:IsA("ValueBase")`. **E-01 corrigido.**
- `migrate` valida o saldo e `UpdateAsync` recusa valor não-tabela. **E-15 corrigido.**
- `BindToClose` espera as threads (até 25 s). **E-09 corrigido.**
- ⚠️ Regressão nova: F-01 (acima).

## Outros scripts alterados por outros agentes (revisados)

- `ReplicatedStorage.CodigosModule` (Carla): `DEVTEST` removido - **E-05 corrigido**.
- `StarterGui.Loja.Frame.DragScript` (UI): reescrito com clamp para manter o painel na tela (`math.clamp` com `AbsolutePosition`); lógica correta, sem `WaitForChild`, sem regressão.

## WaitForChild sem timeout (estado final)

Varredura completa da área (15 scripts). Restam apenas casos **aceitos** - todos apontam para instâncias que existem ou são criadas pelo servidor:
`TextSafety`/`CodigosModule`/`PlayerGui`/`Eventos`/`Frame` (existem); `ResgataCode`/`CodeResult` (criados pelo `CodigosService` no boot); `RadioAction`/`ID`/`Character.Radio` (existem); `MoneyService.AddMoney` → `Economia` (existe após a carga; API interna sem chamadores). **Nenhum caminho inexistente restante** (`Kali` e `Joalheria` foram corrigidos na rodada anterior).

## Verificação

- 19 scripts conferidos por comprimento em bytes + soma de bytes contra os snapshots: **15 idênticos, 4 alterados por outros agentes** (releitura completa dos 4).
- 11 snapshots meus (10 da rodada anterior + `EconomiaGUI` atualizado) conferem com o `Source` atual: **0 divergências**.
- `loadstring` usado para checar a sintaxe do script que editei: **OK**.
- Playtest: **não executado** nesta rodada.

## Links

[[Home]] · [[Equipe de Revisão]] · [[01 - Economia - Helena Economides]] · [[Economia]] · [[Códigos e Recompensas]] · [[Loja e Gamepasses]] · [[PIX]] · [[DataStores]] · [[Salvamento e Carregamento]]