---
tags: [eb-evolution, economia, monetizacao, integracao, fase-2]
status: plano-proposto
autor: Helena Economides (Equipe 4 - Economia e Monetização)
data: 2026-12-17
studio_id: f4086611-5482-4136-b54c-4a6a44edff81
---

# 15 - Integração da Economia

> [!info] Papel deste documento
> Plano de migração das escritas de dinheiro do legado para o `EconomyService` do EB Core, com os adaptadores correspondentes implementados **em staging** (`game-source/EB-Sistemas/Economia/`) e testados em Lune contra o `EconomyService` real. **Nada foi alterado no jogo, no Studio ou no `EB-Core`** nesta rodada; a execução é uma rodada futura, após aprovação do coordenador.
>
> Contrato de destino: [[01 - EB Core - Contratos]] §7.4 · Persistência: [[11 - Plano de Migracao de Dados]] · Staging: `game-source/EB-Sistemas/Economia/`

## 0. Resumo executivo

| # | Escritor legado | Operação | Destino no EconomyService | Onda |
|---|---|---|---|---|
| 1 | `Economia` (Script) | carrega/salva `PlayerData.Dinheiro`; preenche o espelho | `DataService` (namespace `wallet`) + espelho `Dinheiro` | E1 / E6 |
| 2 | `MoneyService:AddMoney` | lê `2xMoney` e soma em `Dinheiro` | `Credit` (multiplicador vira `MULTIPLIABLE`) | E1 |
| 3 | `MoneyService:Pix` / `Client:SendPix` | debita emissor, credita receptor com taxa aleatória | `Transfer` + taxa (`PixFlow`) | E2 |
| 4 | `KaliShopService` | `din.Value = din.Value - price` | `Purchase` (`PurchaseFlow`) | E3 |
| 5 | `HeistJoalheriaV2` (Jammer/FAL) | debita com estorno manual em `pcall` | `Purchase` + entrega idempotente | E3 |
| 6 | `HeistJoalheriaV2` (venda de joias) | `money.Value = money.Value + total` | `Credit(..., "Heist")` | E4 |
| 7 | `CodigosModule.money` + `CodigosService` | `din.Value += amount` depois de marcar usado | `Credit(..., "Code", { opId = "code:<CODIGO>" })` | E4 |
| 8 | `GamepassesService` / `Loja` / muro VIP | não escreve dinheiro: flags `VIP/2xMoney/Radio` e prompt de compra | `IdentityService` (perks) + `MarketplaceAdapter` | E5 |

Estado do staging nesta rodada:

| Suite | Arquivo | Resultado |
|---|---|---|
| `MoneyAdapter` | `tests/MoneyAdapter_test.luau` | 8/8 |
| `PurchaseFlow` | `tests/PurchaseFlow_test.luau` | 11/11 |
| `PixFlow` | `tests/PixFlow_test.luau` | 9/9 |
| **Total** | | **28 pass, 0 fail** (Lune 0.11.2) |

## 1. Escopo, fontes e limites

### 1.1 Fontes consultadas

| Fonte | Uso |
|---|---|
| [[Brief da Operacao]] | fases, contratos entre equipes, roster |
| [[01 - EB Core - Contratos]] §7.3/§7.4 | contrato do `DataService` e do `EconomyService`; `Source`, `Receipt`, invariantes, ECO-01..08 |
| [[Economia]] · [[Loja e Gamepasses]] · [[PIX]] · [[DataStores]] | donos legados, fluxos e limitações reais |
| [[11 - Plano de Migracao de Dados]] | `PlayerData` -> `wallet`, espelho de rollback, W0-W5 |
| `game-source/EB-Core/src/EconomyService.lua` | comportamento real do serviço de destino |
| `game-source/ServerScriptService/{Economia,MoneyService,KaliShopService,HeistJoalheriaV2,CodigosService}.lua`, `ReplicatedStorage/CodigosModule.lua` | escritas reais de dinheiro (linhas citadas na §2) |
| `game-source/EB-Sistemas/Economia/` | staging desta entrega (adaptadores + testes) |

### 1.2 Não-objetivos

- Não editar o jogo, o Studio, o `EB-Core` ou os scripts legados.
- Não definir preço, balanceamento, economia do heist nem a lista `MULTIPLIABLE`.
- Não processar recibo de Developer Product: **não existe nenhum no jogo** (grep `ProcessReceipt` = 0 resultados).
- Não redesenhar a UI da loja, do HUD ou do PIX.
- Não executar playtest nem tocar DataStore real.

## 2. Inventário real das escritas de dinheiro

| Script | Evidência | O que faz hoje | Problema |
|---|---|---|---|
| `ServerScriptService.Economia` | `dinheiro.Value = dados.Dinheiro or 0`; `old.Dinheiro = dinheiro.Value`; `SetAsync/UpdateAsync` | persistência da moeda + criação do espelho | escritor de `PlayerData`; sem lock antigo (já corrigido pela Equipe 3); é a fonte do espelho |
| `services.MoneyService` | `AddMoney` (`dinheiro.Value += q * 2` ou `+= q`) | crédito genérico | lê `2xMoney` do BoolValue e escreve o espelho; **sem chamadores** hoje |
| `services.MoneyService` | `Pix` (`dinheiroemissor.Value -= q`; `dinheiroremetente.Value += q - floor(taxa)`) | transferência com taxa 10-30% | sem recibo, sem journal, taxa não rastreável; altera dois jogadores sem transação |
| `services.MoneyService` | `Client:SendPix` | validação, rate limit 30 s, resolução de destino | mantém a assinatura; vira fachada do `PixFlow` |
| `KaliShopService` | `din.Value = din.Value - price` | compra de arma | checa saldo, mas debita sem recibo; sem idempotência |
| `HeistJoalheriaV2` | `money.Value = money.Value - JAMMER_PRICE` / `+ JAMMER_PRICE` (estorno); idem FAL | compra de itens | débito + entrega + estorno manual em `pcall`; dois cliques cobram duas vezes |
| `HeistJoalheriaV2` | `money.Value = money.Value + totalGanhos` | venda de joias | credita sem recibo; joias zeradas antes |
| `ReplicatedStorage.CodigosModule` | `din.Value = din.Value + amount` | recompensa de código | módulo replicado ao cliente executa escrita de dinheiro |
| `CodigosService` | `marcarCodigo` antes da recompensa; desmarca em erro | resgate de código | já corrigido: marcação antes + desmarcação; falta o recibo/idempotência financeira |
| `GamepassesService` / `Loja` / muro VIP | `2xMoney.Value = true`, `PromptGamePassPurchase` | perks e venda de passe | **não escreve dinheiro**; compra promovida em `LocalScript` (provável script quebrado); sem `PromptGamePassPurchaseFinished` |

Conclusão: existem **6 pontos reais de escrita de dinheiro** (Economia, MoneyService x2, Kali, Heist x2, Codigos) e **1 área de perks** (gamepasses). Todos passam a ter um único dono: o `EconomyService`.

## 3. Arquitetura-alvo

```mermaid
flowchart TB
    subgraph LEG["Legado (migrado por ondas)"]
        ECON["Economia (espelho/save)"]
        MS["MoneyService<br/>AddMoney · Pix · SendPix"]
        KALI["KaliShopService"]
        HEIST["HeistJoalheriaV2"]
        COD["CodigosModule.money"]
        GP["GamepassesService / Loja"]
    end

    subgraph AD["Adaptadores (staging desta entrega)"]
        MA["MoneyAdapter<br/>AddMoney/RemoveMoney"]
        PF["PurchaseFlow<br/>requestId -> opId"]
        PXF["PixFlow<br/>Transfer + taxa"]
    end

    subgraph CORE["EB Core"]
        ES["EconomyService<br/>ledger · recibo · opId · limite"]
        DS["DataService<br/>profile_v2 · wallet"]
        ID["IdentityService<br/>perks"]
        EV["EventService"]
    end

    MIR["Player.Economia.Dinheiro<br/>(espelho somente leitura)"]
    EVT["Economy.Changed / Rejected / IllegalWrite"]
    AC["AntiCheatBridge / AuditService"]

    MS --> MA
    KALI --> PF
    HEIST --> PF
    HEIST --> MA
    COD --> MA
    MS --> PXF
    GP --> ID
    MA --> ES
    PF --> ES
    PXF --> ES
    ES --> DS
    ES --> MIR
    ES --> EV
    EV --> EVT
    EVT --> AC
    ECON -. "espelho de rollback (W2-W4 do doc 11)" .-> MIR
```

Regras:
- O `EconomyService` é o **único** escritor do saldo e do espelho; o resto do jogo só lê `Economia.Dinheiro`.
- Nenhum adaptador lê o espelho ou o BoolValue `2xMoney`: multiplicador é decisão do `EconomyService`.
- Toda mutação tem fonte (`Shop`, `Code`, `Heist`, `Pix`, `Admin`, `Reward`, `Refund`, `Migration`), recibo e `opId` quando a operação é repetível.

## 4. Mapa de migração por escritor

| Fluxo legado | Chamada nova | Fonte | `opId` | Idempotência durável |
|---|---|---|---|---|
| `MoneyService:AddMoney(plr, q)` | `MoneyAdapter:AddMoney(plr, q)` | `Reward` (default) | opcional | recibo no wallet (janela de 200 opIds) |
| `MoneyService:RemoveMoney(plr, q)` | `MoneyAdapter:RemoveMoney(plr, q)` | `Shop` (default) | opcional | idem |
| `MoneyService:Pix` | `PixFlow:Send(plr, destino, q, requestId)` | `Pix` | `pix:<requestId>` + `:fee` | cache de sessão + recibo; taxa separada |
| `Client:SendPix` | mesma assinatura: `PixFlow:Send` | `Pix` | idem | idem |
| `KaliShopService` | `PurchaseFlow:Purchase(plr, { requestId, itemId, price })` | `Shop` | `buy:<item>:<requestId>` | `DeliveryLedger` (namespace `purchases`) |
| Heist Jammer/FAL | `PurchaseFlow:Purchase` | `Heist` | `buy:<item>:<sessionId>` | `DeliveryLedger` |
| Heist venda de joias | `MoneyAdapter:AddMoney(plr, total, { source = "Heist", opId = "heist:sell:<sessionId>:<nonce>" })` | `Heist` | nonce do servidor | atributo `Joias` zerado só após o recibo |
| Código resgatado | `MoneyAdapter:AddMoney(plr, amount, { source = "Code", opId = "code:<CODIGO>" })` | `Code` | determinístico | namespace `codes` (marcação antes da recompensa) |
| Admin (futuro) | `EconomyService:Grant` | `Admin` | `admin:<commandId>` | permissão + auditoria |
| Import da migração | `EconomyService` recebe `wallet.amount` | `Migration` | `migration:<userId>:wallet` | W0-W5 do doc 11 |

Regras de `opId`:
1. Estável entre retries da **mesma** operação e nunca reutilizado para outra (item/preço/fonte entram no `opId` ou são conferidos no recibo).
2. O wallet guarda apenas os **200 opIds mais recentes** (`OPID_LIMIT`). Para operações que podem ser repetidas dias depois (compra, código), a idempotência não pode depender só do wallet: `DeliveryLedger` para entregas e o namespace `codes` para códigos.
3. `requestId` de compra deve ser **emitido pelo servidor** por tentativa (nonce) ou a entrega precisa de marcador durável - ver risco R-01.

## 5. Ondas, período de espelho e rollback

```mermaid
flowchart LR
    E0["E0 Preparacao<br/>sombra + backup"] --> E1["E1 Espelho + shim<br/>MoneyService"]
    E1 --> E2["E2 PIX<br/>Transfer"]
    E2 --> E3["E3 Compras<br/>Kali + Heist"]
    E3 --> E4["E4 Recompensas<br/>codigos + joias"]
    E4 --> E5["E5 Gamepasses<br/>perks"]
    E5 --> E6["E6 Corte<br/>desligar espelho"]
    E2 -. "incidente" .-> R["Rollback da onda<br/>flag off"]
    E3 -. "incidente" .-> R
    E4 -. "incidente" .-> R
    R -. "reconciliar" .-> E3
```

| Onda | O que muda | Início / saída | Rollback | Perda máxima |
|---|---|---|---|---|
| **E0** | `EconomyService` carrega `wallet` (modo sombra), compara com `PlayerData`; backup dos stores; fixtures; flags por escritor | aprovado [[11 - Plano de Migracao de Dados]] W1 | nada escrito | nenhuma |
| **E1** | `EconomyService` passa a ser dono do espelho; `MoneyService:AddMoney` delega ao `MoneyAdapter`; `Economia` continua salvando o espelho em `PlayerData` (caminho de rollback) | 7 dias sem divergência de espelho e sem `Economy.IllegalWrite` inexplicado | flag `Writers.MoneyService = false`; legado volta a escrever | nenhuma (espelho bidirecional controlado) |
| **E2** | `Pix`/`SendPix` -> `PixFlow` (mesmas mensagens) | ECO-07 verde: cooldown 30 s + taxa; 48 h sem saldo negativo | flag `Writers.Pix = false` | nenhuma; transferências pendentes reconciliam |
| **E3** | Kali e Heist (bens) -> `PurchaseFlow` + `DeliveryLedger` | caos: clique duplo, retry, rejoin, falha de entrega | flag por script | item já entregue não é re-cobrado |
| **E4** | Códigos e venda de joias -> `Credit` com `opId` | união de códigos preservada; nenhuma joia paga em dobro | flag por fluxo | código já marcado permanece marcado |
| **E5** | `2xMoney`/`VIP`/`Radio` -> `IdentityService`; compra no servidor com `PromptGamePassPurchaseFinished` | perks batem com posse; nenhum prompt em `LocalScript` | flags antigas continuam escritas | nenhuma |
| **E6** | Nenhuma escrita direta; `MoneyService` e Knit da economia removidos; `Economia` aposentado (com doc 11 W5) | grep gates + 14 dias sem incidente | **ponto de não retorno**: restauração de backup (doc 11 R3) | progresso pós-corte |

### 5.1 Período de espelho

- O espelho `Player.Economia.Dinheiro` (e o `PlayerData` de rollback) fica ligado de **E1 até 7-14 dias após E6**, com retenção dos stores de **30-90 dias** (sugestão; aprovação do coordenador).
- Critérios para desligar o espelho: 14 dias com **0 divergência** na reconciliação diária, **0** escrita direta em `Dinheiro` fora do `EconomyService` (grep), soma `wallet` == soma `PlayerData` na coorte, ensaio de rollback aprovado e nenhum `Economy.IllegalWrite` aberto.
- Durante o espelho, o sentido é único: Core -> `Dinheiro` -> `PlayerData`. O legado nunca sobrescreve o Core (regra do escritor único do doc 11 §7).

## 6. Adaptadores no staging

`game-source/EB-Sistemas/Economia/` (nada instalado no jogo):

| Módulo | API | Decisões |
|---|---|---|
| `MoneyAdapter` | `new({ Economy, CreditSource?, DebitSource? })`; `AddMoney(player, amount, { source?, opId? })`; `RemoveMoney(...)`; `GetBalance(player)` | normaliza para inteiro positivo (`floor`), rejeita NaN/inf/<= 0; não toca no espelho nem no `2xMoney`; retorno aditivo `(ok, código?, recibo?)` |
| `PurchaseFlow` | `new({ Economy, Deliver?, DeliveryLedger? })`; `Purchase(player, { requestId, itemId, price, source? })` | `opId = buy:<item>:<requestId>`; retry com mesmo `opId` -> `ALREADY_APPLIED`; preço diferente -> `OPID_CONFLICT`; falha de entrega mantém a cobrança (`DELIVERY_FAILED`, retryable) e o retry entrega sem cobrar |
| `PixFlow` | `new({ Economy, GetPlayers, Clock?, Cooldown?, FeePercent?, GenerateId? })`; `Send(player, destino, valor, requestId?)`; `resolvePlayer(players, nome)` | `Name` exato vence, `DisplayName` só único; cooldown 30 s; taxa debitada do receptor (mesmo resultado do legado); retry com `requestId` devolve o resultado cacheado |

Dependência de teste: `tests/economy_env.luau` usa o `EconomyService` real e os fakes de `EB-Core/tests/fakes.luau` (somente leitura). Se o EB-Core mover os arquivos, o caminho precisa ser atualizado.

## 7. Critérios de aceite

Os critérios ECO-01..08 do contrato continuam válidos e são reexecutados no staging. Critérios adicionais desta integração:

| ID | Critério | Tipo |
|---|---|---|
| ECO-01 | Nenhum `.Dinheiro.Value =` fora do `EconomyService` (grep; espelho interno é exceção documentada) | estático |
| ECO-02 | Invariante: soma(créditos) - soma(débitos) == saldo em teste de propriedade | unitário |
| ECO-03 | Mesmo `opId` aplicado 2x não dobra o saldo | unitário |
| ECO-04 | Débito acima do saldo retorna `INSUFFICIENT_FUNDS` e não muda nada | unitário |
| ECO-05 | Teto Int32: crédito excedente rejeitado (`CAP_EXCEEDED`), sem wrap | unitário |
| ECO-06 | Escrita externa no espelho é revertida e gera `Economy.IllegalWrite` | integração |
| ECO-07 | PIX mantém cooldown de 30 s e taxa de 10-30% | integração |
| ECO-08 | `2xMoney` multiplica apenas fontes `multipliable`; lista inicial vazia | unitário |
| ECO-A1 | Mesmo `requestId` (mesma sessão e após rejoin) -> 1 cobrança e 1 entrega (`DeliveryLedger`) | unitário (staging: verde) |
| ECO-A2 | Retry de PIX com o mesmo `requestId` não move dinheiro de novo | unitário (staging: verde) |
| ECO-A3 | Falha de persistência no Transfer: nenhuma taxa cobrada e a transferência pendente reconcilia exatamente 1x | unitário (staging: verde) |
| ECO-A4 | Reconciliação diária do espelho: soma(`wallet`) == soma(`PlayerData.Dinheiro`), tolerância 0 na coorte | integração |
| ECO-A5 | Rollback de cada onda ensaiado no universo de teste (flag off restaura o legado) | ensaio |
| ECO-A6 | 100% dos escritores da §2 mapeados e atrás de flag | estático |
| ECO-A7 | `Economy.Changed`/`IllegalWrite` consumidos pelo `AuditService` e pela ponte do anti-cheat; anti-cheat não lê `Dinheiro` direto | estático |
| ECO-A8 | Nenhum jogador é expulso por causa da economia durante a migração (modo degradado cai no legado) | integração |
| ECO-A9 | `CodigosModule` não é mais replicado ao cliente (sem escrita de dinheiro em `ReplicatedStorage`) | estático |

## 8. Testes executados (staging)

```powershell
cd game-source/EB-Sistemas/Economia
C:\Users\Dell\.local\bin\lune.exe run tests\MoneyAdapter_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\PurchaseFlow_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\PixFlow_test.luau
```

Resultado em 2026-12-17 (Lune 0.11.2):

| Suite | Cobre | Resultado |
|---|---|---|
| `MoneyAdapter` | crédito/débito com recibo e persistência, normalização, `opId` duplicado, ausência de `2xMoney`, saldo insuficiente, fonte desconhecida, `NOT_LOADED`, delegação de saldo | 8 pass |
| `PurchaseFlow` | compra única, retry sem recobrança, conflito de `opId`, `requestId` novo, insuficiente, pedido inválido, falha de entrega + retry, erro de entrega, fonte customizada, `DeliveryLedger` após rejoin | 11 pass |
| `PixFlow` | transferência com taxa, resolução de destino, ambiguidade, autoenvio, cooldown, insuficiente, retry idempotente, taxa 0%, falha de persistência sem taxa | 9 pass |
| **Total** | | **28 pass, 0 fail** |

Também reexecutada a baseline do EB-Core: `EconomyService_test.luau` = 20 pass, 0 fail.

## 9. Riscos

| # | Risco | Prob. | Impacto | Mitigação |
|---|---|---|---|---|
| R-01 | `requestId` de compra forjado/antigo reentrega item sem cobrar (janela de 200 opIds) | Média | **Alto** | `DeliveryLedger` durável + `requestId` emitido pelo servidor por tentativa; ao aprovar, teste de rejoin |
| R-02 | Retry tardio após o `OPID_LIMIT` não deduplica | Baixa | Alto | idempotência durável por fluxo (códigos, entregas), nunca só o wallet |
| R-03 | `Transfer` + taxa não atômicos: taxa perdida em falha de persistência | Média | Médio | documentado; pedir `fee` no `Transfer` à Equipe 1; taxa pendente no recibo |
| R-04 | Corrida no join: `Economia` carrega o `PlayerData` depois do `EconomyService` e sobrescreve o espelho | Média | **Alto** | ordem do ciclo de vida do EB Core (§5.3 do contrato) + invariante `VerifyMirror` no join; W1/W2 do doc 11 |
| R-05 | Dois escritores de `PlayerData` durante a convivência | Baixa | **Alto** | espelho unidirecional Core -> `Dinheiro` -> `PlayerData`; `Economia` não escreve por conta própria |
| R-06 | PIX continua inacessível (caminho `BankBuild`) e a migração esconde o bug | Alta | Baixo | corrigir o caminho na onda E2 (dono do script) e testar no Studio |
| R-07 | Compra de gamepass em `LocalScript` provavelmente quebrada; sem `PromptGamePassPurchaseFinished` | Alta | Médio | mover prompt para o servidor e conceder no evento da plataforma (E5) |
| R-08 | `2xMoney` sem consumidor efetivo e decisão em aberto (Q7) | Alta | Baixo | decidir a lista `MULTIPLIABLE` com o dono; até lá nada dobra |
| R-09 | Jogador sai no meio de uma compra: recibo pode não chegar ao ledger | Baixa | Alto | `EconomyService` persiste antes de responder; `Release` só após `Flush` (ciclo de vida do contrato) |
| R-10 | `DEVTEST`/somas grandes estouram o Int32 | Baixa | Médio | `DEVTEST` já removido; `CAP_EXCEEDED` testado (ECO-05) |
| R-11 | Código marcado e recompensa falha | Baixa | Médio | `CodigosService` já desmarca em erro; `opId = code:<CODIGO>` impede crédito duplo |
| R-12 | Taxa do PIX cobrada do receptor divergir do esperado pelo jogador | Média | Baixo | manter a regra legada; UI explica a taxa; testar (ECO-07) |

## 10. O que falta / decisões pendentes

| # | Pendência | Dono |
|---|---|---|
| 1 | `Transfer` com `fee` (ou destino da taxa) para eliminar a saga do PIX | Equipe 1 (contrato) |
| 2 | Consulta por `opId` (`HasOp`/recibo) ou namespace `purchases` para o `DeliveryLedger` | Equipe 1 + Equipe 3 |
| 3 | Definir `MULTIPLIABLE` (2xMoney vale para quais fontes?) | dono do jogo (Q7) |
| 4 | Executar W0-W5 da migração de dados (`wallet`) e o espelho de rollback | Equipe 3 ([[11 - Plano de Migracao de Dados]]) |
| 5 | Ponte do anti-cheat consumindo `Economy.Changed`/`IllegalWrite`; política para escrita ilegal no espelho | Equipe 2 |
| 6 | `sessionId`/`nonce` do heist e atributo `Joias` como insumo do `opId` | Equipe 5 |
| 7 | UI da loja/HUD/códigos lendo o espelho somente leitura; popup de códigos | Equipe 6 |
| 8 | Playtest: ECO-07, ECO-A4, ECO-A5, ECO-A8 | Equipe 11 |
| 9 | Revisão final do plano e dos adaptadores | Equipe 12 |
| 10 | Remover `CodigosModule` de `ReplicatedStorage` e `MoneyService`/Knit da economia | Equipe 4 + 1 |
| 11 | Corrigir o caminho `Workspace.BankBuild` (PIX inacessível) | Equipe 4 |
| 12 | `ProcessReceipt` de Developer Products (não existe hoje; só se a monetização crescer) | Equipe 4 |

## 11. Checklist de execução

- [ ] Aprovação do coordenador e revisão da Equipe 12
- [ ] `EconomyService` iniciado no Bootstrap com `wallet` e `Journal`
- [ ] `wallet` importado e reconciliado (doc 11 W2)
- [ ] Flags por escritor (`Writers.MoneyService`, `.Pix`, `.Kali`, `.Heist`, `.Codes`, `.Gamepasses`)
- [ ] `MoneyAdapter`/`PurchaseFlow`/`PixFlow` instalados como ModuleScripts server-only
- [ ] `DeliveryLedger` durável definido
- [ ] Cada onda com 48 h-7 dias de observação e rollback ensaiado
- [ ] Espelho desligado após os critérios da §5.1
- [ ] Grep gates (ECO-01/ECO-A6/ECO-A7/ECO-A9) verdes
- [ ] Vault atualizado ([[Economia]], [[PIX]], [[Loja e Gamepasses]], [[DataStores]])

## Links

[[Brief da Operacao]] · [[01 - EB Core - Contratos]] · [[11 - Plano de Migracao de Dados]] · [[07 - Integracao do EB Core]] · [[Economia]] · [[PIX]] · [[Loja e Gamepasses]] · [[DataStores]] · [[01 - Economia - Helena Economides]] · [[Home]]
