# EB-Sistemas / Monetizacao (staging)

Integracao dos perks de gamepass com o `IdentityService`/`MarketplaceAdapter` do
EB Core e fluxo de compra autoritativo no servidor (Fase 2 da OPERAÇÃO EB
EVOLUTION, Equipe 4 - Economia e Monetização).
Nada aqui esta instalado no jogo: e staging para revisao das Equipes 1, 2, 11 e 12.

- Design e auditoria: `vault/14 - EB Evolution/17 - Monetizacao e Perks.md`
- Contrato de destino: `vault/14 - EB Evolution/01 - EB Core - Contratos.md` §7.1/§7.2
- Plano da economia (onda E5): `vault/14 - EB Evolution/15 - Integracao da Economia.md`

## Arquivos

| Arquivo | Papel | Legado que substitui |
|---|---|---|
| `src/PerkAdapter.lua` | dono do conjunto efetivo de perks: posse do servidor + grants de papel/temporarios, com expiracao e sem duplicar | flags `VIP`/`2xMoney`/`Radio` escritas pelo `GamepassesService` |
| `src/PurchaseVerifier.lua` | prompt, verificacao de posse, dedupe e retry da compra de gamepass no servidor | botoes de compra em `LocalScript` e ausencia de handler de `PromptGamePassPurchaseFinished` |

Os dois modulos sao puros: recebem `Marketplace`, `ApplyPerks`, `Prompt`,
`Clock`, `Notify`, `Audit` e `IsPlayer` por injecao - sem servicos do Roblox.
O mapa de IDs de gamepass pertence ao `MarketplaceAdapter` (fonte unica); estes
modulos nunca guardam IDs.

## Rodar os testes

```powershell
cd game-source/EB-Sistemas/Monetizacao
C:\Users\Dell\.local\bin\lune.exe run tests\PerkAdapter_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\PurchaseVerifier_test.luau
```

Resultado em 2026-12-17 (Lune 0.11.2): `PerkAdapter 11/11`,
`PurchaseVerifier 12/12` - **23 verificacoes, 0 falhas**.

Os testes usam apenas o `Harness` do EB-Core (leitura, sem edicao) e fakes
locais em `tests/fakes.luau`.

## Integracao (quando aprovado, fora deste staging)

1. `MarketplaceAdapter` ganha `CheckOwnership`, `GetPerkForPass` e `GetPassId`
   (mapa unico de IDs) e vira a unica fonte dos IDs.
2. `IdentityService` ganha `ApplyPerks` e passa a resolver perks depois do
   `Ready` (nao bloqueia o loading).
3. `PerkAdapter` e ligado ao `IdentityService` e ao `MarketplaceAdapter` no
   `Bootstrap`; grants de papel vem do `PermissionService`.
4. `PurchaseVerifier` e ligado ao `UIAction` da Loja (intencao por nome do perk)
   e ao `MarketplaceService.PromptGamePassPurchaseFinished` no servidor.
5. `GamepassesService`, os botoes `LocalScript` e o leitor de `2xMoney` do
   `MoneyService` sao aposentados.

## O que este staging NAO faz

- Nao edita o jogo, o Studio, o EB Core ou scripts legados.
- Nao define preco, balanceamento nem a lista `MULTIPLIABLE` do 2xMoney (Q7).
- Nao processa Developer Product (o jogo nao vende nenhum).
- Nao substitui a UI da Loja, o anti-cheat, o HD Admin ou a persistencia.
