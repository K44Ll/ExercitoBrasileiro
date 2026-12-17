# EB-Sistemas / Economia (staging)

Adaptadores de migracao das escritas de dinheiro para o `EconomyService` do EB Core
(Fase 2 da OPERAÇÃO EB EVOLUTION, Equipe 4 - Economia e Monetização).
Nada aqui esta instalado no jogo: e staging para revisao das Equipes 1, 2, 3, 11 e 12.

- Design e plano: `vault/14 - EB Evolution/15 - Integracao da Economia.md`
- Contrato de destino: `vault/14 - EB Evolution/01 - EB Core - Contratos.md` §7.4
- Servico real: `game-source/EB-Core/src/EconomyService.lua`

## Arquivos

| Arquivo | Papel | Legado que substitui |
|---|---|---|
| `src/MoneyAdapter.lua` | shim `AddMoney`/`RemoveMoney` -> `Credit`/`Debit` com recibo e `opId` | `MoneyService:AddMoney` e escritas diretas em `Dinheiro` |
| `src/PurchaseFlow.lua` | compra idempotente por `requestId` (`buy:<item>:<requestId>`), entrega pos-debito e retry seguro | `KaliShopService`, compras do `HeistJoalheriaV2` |
| `src/PixFlow.lua` | `Transfer` + taxa (10-30%) com cooldown de 30 s e resolucao unica de destino | `MoneyService:Pix` e `Client:SendPix` |

Todos os modulos sao puros: recebem o `EconomyService` e as funcoes de ambiente
(relogio, lista de jogadores, taxa) por injecao - sem servicos do Roblox.

## Rodar os testes

```powershell
cd game-source/EB-Sistemas/Economia
C:\Users\Dell\.local\bin\lune.exe run tests\MoneyAdapter_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\PurchaseFlow_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\PixFlow_test.luau
```

Resultado em 2026-12-17 (Lune 0.11.2): `MoneyAdapter 8/8`, `PurchaseFlow 11/11`,
`PixFlow 9/9` - **28 verificacoes, 0 falhas**.

Os testes usam o `EconomyService` **real** (`EB-Core/src/EconomyService.lua`) com o
`DataService` **falso** de `EB-Core/tests/fakes.luau` (leitura, sem edicao). Se o
EB-Core mover esses arquivos, atualize `tests/economy_env.luau`.

## Integracao (quando aprovado, fora deste staging)

1. `EconomyService` iniciado pelo Bootstrap com `wallet` registrado no `DataService`.
2. `MoneyService` vira shim: `AddMoney`/`RemoveMoney`/`Pix` delegam a
   `MoneyAdapter`/`PixFlow` (mesmas assinaturas e mensagens).
3. `KaliShopService` e `HeistJoalheriaV2` trocam `Dinheiro.Value = ...` por
   `PurchaseFlow`/`Credit` com `opId` de servidor.
4. `CodigosModule.money` sai de `ReplicatedStorage` e vira `Credit(..., "Code")`
   no servidor.
5. `GamepassesService`/`Loja` migram para `IdentityService` + `MarketplaceAdapter`
   (a compra passa a ser promovida no servidor com `PromptGamePassPurchaseFinished`).
6. `Player.Economia.Dinheiro` permanece como espelho somente leitura das GUIs ate
   o corte final (ver plano de espelho no documento 15).

## O que este staging NAO faz

- Nao edita o jogo, o `EconomyService`, o `DataService` ou qualquer script legado.
- Nao define preco, balanceamento ou a lista `MULTIPLIABLE` (decisao do dono).
- Nao processa recibo de Developer Product (nao existe nenhum no jogo hoje).
- Nao substitui UI, anti-cheat ou persistencia.
