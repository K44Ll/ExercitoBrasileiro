---
tags: [eb-evolution, monetizacao, gamepasses, perks, integracao, fase-2]
status: plano-proposto
autor: Fernando Lopes (Equipe 4 - Economia e Monetização)
data: 2026-12-17
studio_id: f4086611-5482-4136-b54c-4a6a44edff81
---

# 17 - Monetização e Perks

> [!info] Papel deste documento
> Auditoria da monetização atual (3 gamepasses), desenho da integração dos perks com o `IdentityService`/`MarketplaceAdapter` do EB Core e plano de migração. Os adaptadores `PerkAdapter` e `PurchaseVerifier` foram implementados **em staging** (`game-source/EB-Sistemas/Monetizacao/`) e testados em Lune. **Nada foi alterado no jogo, no Studio ou no EB-Core** nesta rodada; a execução é uma rodada futura, após aprovação do coordenador.
>
> Contratos de destino: [[01 - EB Core - Contratos]] §7.1 (`IdentityService`) e §7.2 (`PermissionService`) · Onda E5: [[15 - Integracao da Economia]] · Revisão do Core: [[10 - Review do EB Core]] (PR-08, PR-09)

## 0. Resumo executivo

| # | Fato | Evidência |
|---|---|---|
| 1 | Toda a monetização é **3 gamepasses** (VIP `1836212393`, 2x Dinheiro `1836554340`, Rádio `1840927349`); não existe Developer Product nem `ProcessReceipt`. | `GamepassesService.lua:6-8`; grep `ProcessReceipt` = 0 |
| 2 | Só o **VIP** e o **Rádio** têm benefício real hoje. O **2x Dinheiro** é vendido sem efeito: o único leitor da flag (`MoneyService:AddMoney`) não tem chamador e a lista `MULTIPLIABLE` do `EconomyService` está vazia (Q7). | `MoneyService.lua:12-22`; `EconomyService.lua:63-65` |
| 3 | Os IDs das gamepasses estão **duplicados em 10 pontos de 6 scripts de produção** (mais HD Admin e teste). | §2.4 |
| 4 | Os **botões de compra são `LocalScript`s** que chamam `UserOwnsGamePassAsync` (API de servidor) dentro de `pcall` - o estado "Comprado" nunca é confiável - e conectam `PromptGamePassPurchaseFinished`, que é evento do servidor: o benefício só aparece no respawn/rejoin. | `StarterGui/Loja/.../VIP.lua`, `DINHEIRO2X.lua`, `RADIO.lua` |
| 5 | Falha da consulta de posse é tratada como "não possui": a flag é escrita `false` e o perk é **revogado na sessão** por erro transitório. | `GamepassesService.lua:20-41` |
| 6 | Não existe modelo de **grants, papéis ou expiração**: perks são 3 booleanos recalculados apenas no join/respawn; sem reação a compra na sessão. | §2.6 |
| 7 | O staging desta rodada resolve (2)-(6) no servidor: posse verificada → retrato, conjunto efetivo por união de fontes, grants com expiração, compra idempotente com retry. | §6, §9 (`23 pass, 0 fail`) |

## 1. Escopo, fontes e limites

### 1.1 Fontes consultadas

| Fonte | Uso |
|---|---|
| [[Brief da Operacao]] | fases, contratos entre equipes, roster |
| [[01 - EB Core - Contratos]] §7.1/§7.2 | retrato `Identity` (perks), `GetPerk`, `PermissionService` (papéis e grants) |
| [[15 - Integracao da Economia]] | onda E5, `MULTIPLIABLE` (Q7), riscos R-07/R-08 |
| [[Loja e Gamepasses]] | catálogo, fluxo da loja, muro VIP, limitações conhecidas |
| [[05 - Matriz de Autorizacao]] §2.5 | autoridade das flags de gamepass |
| [[04 - Matriz de Ameacas e Seguranca]] AM-30 | 2x sem efeito comprovado |
| `game-source/ServerScriptService/services/GamepassesService.lua`, `Gamepasses/Launch.lua`, `Gamepasses/radioconfig.lua`, `Economia.lua`, `services/MoneyService.lua` | entrega real dos perks |
| `game-source/StarterGui/Loja/**`, `StarterGui/RadioGUI/BTN_RADIO/LocalScript.lua`, `Workspace/segmento-muro/Part.lua` | venda e leitura no cliente/servidor |
| `game-source/EB-Core/src/{IdentityService,Platform}.lua`, `src/Integrations/MarketplaceAdapter.lua` | integração de destino |
| `game-source/EB-Sistemas/Monetizacao/` | staging desta entrega |

### 1.2 Não-objetivos

- Não editar o jogo, o Studio, o EB-Core, a Loja ou os scripts legados.
- Não definir preço, balanceamento nem a lista `MULTIPLIABLE` do 2xMoney (decisão do dono - Q7).
- Não redesenhar a UI da Loja (Equipe 6): o nosso lado é a intenção autorizada e o servidor.
- Não integrar o HD Admin (autoridade paralela documentada).
- Não processar Developer Product: não existe nenhum no jogo.
- Não executar playtest nesta rodada.

## 2. Auditoria do estado atual

### 2.1 Catálogo confirmado

| Produto | GamePassId | Vende em | Benefício real | Estado |
|---|---|---|---|---|
| VIP | `1836212393` | Loja (botão), muro `segmento-muro`, HD Admin | flag `VIP`, golden AK-47 após loading/respawn, passagem no muro, rank VIP do HD Admin | Funciona no servidor; compra só aparece no respawn/rejoin |
| 2x Dinheiro | `1836554340` | Loja (botão) | **nenhum** | Vendido sem efeito |
| Rádio | `1840927349` | Loja (botão) | flag `Radio`, Tool `Radio`, GUI de rádio | Funciona no servidor; compra só aparece no respawn/rejoin |

Não há **Developer Products** nem `ProcessReceipt` no lugar (grep = 0). Toda a monetização é por gamepass.

### 2.2 Onde cada perk é reconhecido (cliente × servidor)

| Ponto | Camada | VIP | 2x | Rádio | Observação |
|---|---|---|---|---|---|
| `services.GamepassesService` | servidor (Knit) | ✔ consulta/escreve | ✔ consulta/escreve | ✔ consulta/escreve | única entrega por posse no join |
| `Gamepasses.Launch` | servidor | ✔ | ✔ | ✔ | chama `CheckAndApplyAttributes` no `PlayerAdded` |
| `Economia` | servidor | ✔ cria BoolValue | ✔ cria BoolValue | ✔ cria BoolValue | segundo criador das flags |
| `services.MoneyService:AddMoney` | servidor | - | ✔ lê | - | **sem chamadores** |
| `Gamepasses.radioconfig` | servidor | - | - | ✔ equipa Tool e ações | segundo entregador da Tool |
| `Workspace.segmento-muro.Part` | servidor | ✔ posse + prompt | - | - | cache próprio por UserId |
| `Workspace.HD Admin.Settings` | externo | ✔ rank VIP | - | - | autoridade paralela |
| `ServerScriptService.Billboard` | servidor | ✔ lê | - | - | tag dourada |
| `StarterGui.RadioGUI.BTN_RADIO` | cliente | - | - | ✔ lê flag | só visibilidade |
| `StarterGui.Loja.{VIP,DINHEIRO2X,RADIO}` | cliente | ✔ posse/prompt/finished | ✔ idem | ✔ idem | `UserOwnsGamePassAsync` é API de servidor |
| `EBCore.Platform.applyIdentity` | servidor | ✔ escreve espelho | ✔ escreve espelho | ✔ escreve espelho | dono futuro previsto no contrato |

Leitura: a **posse** é consultada no servidor em `GamepassesService` e no muro; o **cliente** só deveria exibir. Hoje ele também tenta consultar e reagir à compra - sem autoridade.

### 2.3 O 2x quebrado (cadeia de causas)

| # | Causa | Evidência | Efeito |
|---|---|---|---|
| 1 | `MoneyService:AddMoney` é o único leitor de `2xMoney` e **não tem chamador** | `MoneyService.lua:12-22`; grep `AddMoney(` só acha a definição e testes de staging | nada dobra |
| 2 | O `EconomyService` só multiplica fontes da lista `MULTIPLIABLE`, que está **vazia por decisão do dono (Q7)** | `EconomyService.lua:63-65`; [[10 - Review do EB Core]] PR-08 | mesmo depois da migração, nada dobra até o dono definir |
| 3 | A flag é setada com `WaitForChild("2xMoney", 5)`: se o `Economia` demorar no DataStore, o perk não é aplicado em silêncio | `GamepassesService.lua:43-55`; `Economia.lua:230-243` | jogador pagou e a flag ficou `false` |

Divergência doc × código: [[Loja e Gamepasses]] diz que `MoneyService` espera `"Money2x"`; o código atual lê `"2xMoney"` (`MoneyService.lua:14`) - o erro de nome foi corrigido, mas o código morto permaneceu e a nota ficou velha.

> [!warning] Produto
> O gamepass 2x é vendido sem efeito. Antes de qualquer migração técnica, o dono precisa decidir: definir `MULTIPLIABLE`, ou desabilitar/reescrever a venda até o efeito existir. Entregar o perk não cria o efeito.

### 2.4 Duplicação de IDs

| Arquivo | Linha | IDs | Papel |
|---|---|---|---|
| `ServerScriptService/services/GamepassesService.lua` | 6-8 | VIP, 2x, Rádio | consulta no join |
| `StarterGui/Loja/Frame/VIP/BTN_VIP_COMPRA/VIP.lua` | 2 | VIP | botão |
| `StarterGui/Loja/Frame/DINHEIRO2X/BTN_2X_COMPRA/DINHEIRO2X.lua` | 2 | 2x | botão |
| `StarterGui/Loja/Frame/RADIO/BTN_2X_COMPRA/RADIO.lua` | 2 | Rádio | botão |
| `Workspace/segmento-muro/Part.lua` | 6 | VIP | muro |
| `EB-Core/src/Integrations/MarketplaceAdapter.lua` | 12-16 | VIP, 2x, Rádio | adapter do Core |
| `Workspace.HD Admin.Settings` (Studio) | - | VIP | rank externo |
| `EB-Core/tests/marketplace_adapter_test.luau` | 20 | VIP | teste |

Total: **10 IDs crus em 6 scripts de produção** (+ HD Admin no Studio + 1 no teste). Qualquer troca de passe exige editar todos - risco alto de divergência. Fonte única proposta: `MarketplaceAdapter` (§3.3).

### 2.5 Botões de compra em LocalScript

Os três botões são o mesmo script copiado (`VIP.lua`, `DINHEIRO2X.lua`, `RADIO.lua`):

```lua
local function checarPosse()
    local ok, possui = pcall(function()
        return mks:UserOwnsGamePassAsync(plr.UserId, id)
    end)
    if ok and possui then marcarComprado() end
end

btn.Activated:Connect(function()
    pcall(function() mks:PromptGamePassPurchase(plr, id) end)
end)

mks.PromptGamePassPurchaseFinished:Connect(function(player, gamePassId, wasPurchased) ... end)
```

| Problema | Consequência |
|---|---|
| `UserOwnsGamePassAsync` é API de autoridade do servidor | no `LocalScript` o `pcall` engole a falha; "Comprado" nunca é confiável |
| `PromptGamePassPurchase` no cliente | pode abrir o prompt, mas o **servidor não reage** à compra |
| `PromptGamePassPurchaseFinished` conectado no cliente | evento do servidor; não dispara ali - a notificação "aplicado ao renascer ou reentrar" confirma |
| ID repetido no cliente | §2.4 |

Correção proposta: o cliente envia **intenção** (`shop.buy { perk = "vip" }`) por `UIAction`/`ACRemoteGuard`; o `PurchaseVerifier` no servidor valida o perk, chama o prompt e trata o evento de compra. O cliente nunca vê IDs nem decide posse.

### 2.6 Outros achados

| ID | Achado | Evidência | Impacto |
|---|---|---|---|
| M-01 | IDs duplicados (§2.4) | 10 pontos | Alto (divergência de preço/produto) |
| M-02 | Compra/posse em `LocalScript` (§2.5) | 3 scripts | Alto (compra sem efeito imediato) |
| M-03 | Nenhum handler de `PromptGamePassPurchaseFinished` no servidor | grep = 0 no servidor | Alto |
| M-04 | 2x vendido sem efeito (§2.3) | `MoneyService`, `MULTIPLIABLE` | **Alto (produto)** |
| M-05 | Erro de consulta vira `false` e revoga o perk | `GamepassesService.lua:20-41` | Médio |
| M-06 | Corrida de 5 s com a criação das flags em `Economia` | `GamepassesService.lua:26,49,63` × `Economia.lua:230-243` | Médio |
| M-07 | Perks só no join/respawn; consulta repetida a cada `CharacterAdded` | `GamepassesService.lua:96-108` | Médio (rate limit) |
| M-08 | Tool `Radio` entregue por dois scripts sem lock comum | `GamepassesService.lua:66-74` × `radioconfig.lua:37-51` | Médio (Tool duplicada) |
| M-09 | HD Admin é autoridade paralela do rank VIP | `HD Admin.Settings` | Médio (fora do nosso modelo) |
| M-10 | Docs do vault desatualizadas vs código (`Money2x`, `MouseButton1Click`) | [[Loja e Gamepasses]] §Funcionamento | Baixo |
| M-11 | Sem grants, papéis ou expiração; sem reação a compra na sessão | arquitetura atual | Médio |
| M-12 | `Economia` e `Platform` criam as mesmas flags | `Economia.lua:241-243`; `Platform.lua:90-92` | Baixo (concorrência de dono) |

## 3. Arquitetura-alvo

### 3.1 Donos únicos

| Responsabilidade | Dono | Não faz |
|---|---|---|
| IDs das gamepasses e consulta de posse | `MarketplaceAdapter` (server-only) | não decide perk nem UI |
| Conjunto efetivo de perks, grants, expiração | `PerkAdapter` (staging → `EBCore.Integrations`) | não consulta IDs, não aplica espelhos |
| Retrato do jogador e espelhos `VIP`/`2xMoney`/`Radio` | `IdentityService` | não decide papel |
| Fluxo de compra (intenção, prompt, evento, retry) | `PurchaseVerifier` | não escreve perks diretamente - chama o `PerkAdapter` |
| Papéis e grants de papel | `PermissionService` | não entrega gamepass |
| Intenção da UI | `InterfaceService` + cliente | não consulta posse |
| Auditoria/notificação | `AuditService`/`NotificationService` | - |
| Rank HD Admin | HD Admin (externo) | não é fonte de verdade dos perks |

Regra derivada: **um perk é escrito por um dono** (`IdentityService` via `PerkAdapter`), e **um ID existe em um lugar** (`MarketplaceAdapter`). Nenhum script de UI ou de gameplay consulta `UserOwnsGamePassAsync` por conta própria.

### 3.2 Fluxo de dados

```mermaid
flowchart TB
    subgraph CLIENT["Cliente"]
        LOJA["Loja (UI)"]
        RADIOGUI["RadioGUI"]
        BILL["Billboard (servidor)"]
    end

    subgraph SERVER["Servidor"]
        IA["InterfaceService / ACRemoteGuard<br/>UIAction shop.buy"]
        PV["PurchaseVerifier<br/>prompt · dedupe · retry"]
        PA["PerkAdapter<br/>posse + grants · expiração"]
        ID["IdentityService<br/>retrato + espelhos"]
        PM["PermissionService<br/>papéis"]
        MA["MarketplaceAdapter<br/>IDs · CheckOwnership"]
        MK["MarketplaceService"]
        AU["AuditService"]
        NT["NotificationService"]
        CONSUMERS["Consumidores<br/>VIP tool · Radio tool · muro · HD Admin (externo)"]
    end

    LOJA -->|"shop.buy { perk }"| IA
    IA --> PV
    PV -->|"RequestPurchase"| MK
    MK -->|"PromptGamePassPurchaseFinished"| PV
    PV --> PA
    PA --> MA
    MA --> MK
    PA -->|"ApplyPerks"| ID
    PM -->|"Grant/Revoke role"| PA
    ID --> CONSUMERS
    RADIOGUI -. "lê flag (somente)" .-> ID
    BILL -. "lê flag (somente)" .-> ID
    PV --> AU
    PV --> NT
```

### 3.3 APIs novas necessárias

`MarketplaceAdapter` (aditivo, mantém `GetPerks`):

| API | Parâmetros | Retorno | Regra |
|---|---|---|---|
| `CheckOwnership(userId, perk)` | `number`, `"vip"\|"doubleMoney"\|"radio"` | `(ok, owns, code?)` | separa **falha** de **não possui**; `pcall` interno |
| `GetPerkForPass(passId)` | `number` | `string?` | mapa único ID → perk |
| `GetPassId(perk)` | `string` | `number?` | mapa único perk → ID |

`IdentityService` (aditivo):

| API | Parâmetros | Retorno | Regra |
|---|---|---|---|
| `ApplyPerks(player, perks, detail?)` | `Player`, `{ [perk]: boolean }`, `{ reason }?` | `(boolean, string?)` | atualiza `identity.perks`, espelhos `VIP`/`2xMoney`/`Radio` e emite `Identity.PerksChanged`; não refaz HTTP |

Os perks passam a ser resolvidos **fora do caminho crítico do loading** (`Ready` não espera o Marketplace; o retrato nasce com `perks = false` e recebe `ApplyPerks` quando a posse resolve). Isso ataca o PR-09 do [[10 - Review do EB Core]] e mantém o fail-closed.

## 4. Modelo de perks: posse × grants × papéis × expiração

### 4.1 Fontes do conjunto efetivo

| Fonte | Origem | Duração | Como sai |
|---|---|---|---|
| **Posse de gamepass** (`ownership`) | `MarketplaceAdapter.CheckOwnership` no servidor | enquanto a conta possuir | refund/revogação na próxima consulta bem-sucedida |
| **Grant de papel** (`kind = role`) | `PermissionService` ao mudar papel (`role:vip`, `role:staff`) | enquanto o papel valer | `Revoke` explícito na troca de papel |
| **Grant temporário** (`kind = event`/`manual`) | comando autorizado, evento, trial | até `expiresAt` | `Sweep`/`Refresh` apagam |

### 4.2 Semântica

- **União, nunca contador:** `efetivo[perk] = posse OU algum grant ativo`. Comprar de novo, repetir o evento ou repetir o grant não duplica nada - o perk é booleano no retrato e a entrega física (arma, Tool) precisa de guarda própria (M-08).
- **Idempotência do grant:** a chave é `(perk, fonte)`. Repetir não estende a expiração; para estender, `Revoke` e `Grant` de novo (decisão explícita).
- **Expiração só de grants:** gamepass comprado é permanente pela política da Roblox e nunca expira por ação nossa. `expiresAt` é `nil` (papel) ou epoch (`Clock` injetado, tempo de parede).
- **Stale-while-error:** falha da consulta mantém o último valor verificado e marca o snapshot `stale`. Na primeira carga, sem verificação, é `false` (fail-closed).
- **Sem negação implícita:** grants só somam. Um "deny" seria decisão nova do dono e não é silenciosamente introduzido.
- **Papel não é decidido aqui:** o `PerkAdapter` não consulta grupo, patente ou HD Admin; recebe `Grant`/`Revoke` de quem já decidiu.

### 4.3 Matriz de precedência

| Posse verificada | Grant ativo | Efetivo | Observação |
|---|---|---|---|
| `true` | - | `true` | caminho normal |
| `false` | `true` | `true` | grant é override deliberado (trial/papel) |
| `false` | `false` | `false` | - |
| falha (último = `true`) | - | `true` (stale) | erro não revoga |
| falha (nunca verificado) | - | `false` | fail-closed |
| `true` | expirado | `true` | expiração não afeta posse |

## 5. Fluxo de compra

```mermaid
sequenceDiagram
    participant C as Cliente (Loja)
    participant G as UIAction / ACRemoteGuard
    participant PV as PurchaseVerifier
    participant M as MarketplaceService
    participant PA as PerkAdapter / MarketplaceAdapter
    participant ID as IdentityService
    participant AU as AuditService

    C->>G: shop.buy { perk = "vip" } (nunca o ID)
    G->>PV: RequestPurchase(player, "vip")
    PV->>PV: valida perk + cooldown
    PV->>M: PromptGamePassPurchase(player, 1836212393)
    M-->>PV: PromptGamePassPurchaseFinished(player, passId, true) [servidor]
    PV->>PA: Refresh(player)
    PA->>M: UserOwnsGamePassAsync(userId, passId) [servidor]
    M-->>PA: owns = true / falha
    alt owns = true
        PA->>ID: ApplyPerks(player, { vip = true }, { reason = "refresh" })
        PV->>AU: Monetization.Applied (1x por passe/sessão)
        PV-->>C: Identity.PerksChanged / notificação
    else falha ou posse atrasada
        PV->>PV: agenda Recheck com backoff (máx. tentativas)
    end
```

Detalhes:

- **Recompra:** a Roblox não vende o mesmo passe duas vezes para a mesma conta; o dedupe existe para eventos repetidos, retries, rejoin e múltiplos servidores - e garante uma única auditoria/notificação por sessão.
- **Compra fora do servidor** (site/outro servidor): não há evento; a posse é reconciliada no próximo join/refresh periódico.
- **Sem recibo de Developer Product:** não há saldo a creditar; a entitlement é a própria posse.

## 6. Staging implementado

`game-source/EB-Sistemas/Monetizacao/` (nada instalado no jogo):

| Módulo | Dependências injetadas | Substitui |
|---|---|---|
| `src/PerkAdapter.lua` | `Marketplace.CheckOwnership`, `ApplyPerks`, `Clock`, `Config.Perks/MaxGrants`, `Logger` | escrita direta das flags pelo `GamepassesService` |
| `src/PurchaseVerifier.lua` | `Perks.Refresh`, `Marketplace.GetPerkForPass/GetPassId`, `Prompt`, `Clock`, `Notify`, `Audit`, `IsPlayer`, `Config` | botões `LocalScript` + ausência de handler no servidor |

### 6.1 PerkAdapter

| Método | Parâmetros | Retorno | Regras |
|---|---|---|---|
| `new(deps)` | `Deps` | instância | exige `Marketplace.CheckOwnership`; lista de perks validada |
| `Refresh(player)` | `Player-like` | `(ok, code?, snapshot?)` | consulta os 3 perks no servidor; falha mantém o último valor (`stale`) |
| `Apply(player)` | idem | `(ok, code?)` | reaplica sem consultar (após mudança de papel) |
| `Grant(player, perk, source, expiresAt?)` | `string`, `string`, `number?` | `(ok, code?)` | idempotente por `(perk, fonte)`; não estende; valida fonte/expiração/limite |
| `Revoke(player, perk, source)` | idem | `(ok, code?)` | `NOT_GRANTED` se não existe |
| `Sweep()` | - | `number` | remove grants expirados de todos e reaplica |
| `GetPerks(player)` | | `PerkSet` | consulta, nunca erro por ausência |
| `GetSnapshot(player)` | | `Snapshot?` | cópia: `perks`, `ownership`, `verified`, `grants`, `stale` |
| `Release(player)` | | `()` | limpa a sessão |

Códigos: `INVALID_ARG`, `UNKNOWN_PERK`, `INVALID_SOURCE`, `INVALID_EXPIRY`, `GRANT_LIMIT`, `NOT_GRANTED`, `APPLY_FAILED`, `MARKETPLACE_UNAVAILABLE`/`MARKETPLACE_ERROR`.

### 6.2 PurchaseVerifier

| Método | Parâmetros | Retorno | Regras |
|---|---|---|---|
| `new(deps)` | `Deps` | instância | exige `Perks.Refresh` e `Marketplace.GetPerkForPass/GetPassId` |
| `RequestPurchase(player, perk)` | `Player-like`, `string` | `(ok, code?)` | cooldown por jogador; prompt só no servidor; audita |
| `HandlePurchaseFinished(player, passId, wasPurchased)` | evento da plataforma | `(ok, code?, detail?)` | valida, dedupe, verifica posse, aplica 1x |
| `Recheck(player, passId)` | | idem | respeita backoff e `MaxAttempts` |
| `IsApplied(player, passId)` | | `boolean` | dedupe da sessão |
| `Release(player)` | | `()` | limpa dedupe/retry/cooldown |

Códigos: `INVALID_ARG`, `UNKNOWN_PERK`, `UNKNOWN_PASS`, `CANCELLED`, `ALREADY_APPLIED`, `NOT_OWNED_YET`, `RETRY_NOT_DUE`, `RETRY_EXHAUSTED`, `RATE_LIMITED`, `PROMPT_UNAVAILABLE`, `PROMPT_FAILED`, `MARKETPLACE_UNAVAILABLE`.

### 6.3 Decisões do staging

1. **O mapa de IDs não vive no staging:** `MarketplaceAdapter` é a fonte única (§3.3). Os módulos nunca recebem IDs crus.
2. **O cliente só manda o nome do perk**; o servidor resolve o ID. Nenhuma função aceita tabela de perks do cliente (teste PV-11).
3. **Falha de consulta não revoga** (PA-02) e falha de `ApplyPerks` não publica o perk (PA-08).
4. **Retry não dorme no módulo:** `Recheck` devolve `retryIn`; o driver usa `task.delay`.
5. **Auditoria/notificação são best-effort:** falha delas não desfaz a entrega (PV-08).
6. **`Release` no `PlayerRemoving`** é obrigatório no driver (senão o estado da sessão vaza).

## 7. Ondas de migração e rollback

```mermaid
flowchart LR
    E0["E5.0 Baseline<br/>flags + doc"] --> E1["E5.1 IDs unicos<br/>MarketplaceAdapter"]
    E1 --> E2["E5.2 Perks no Identity<br/>PerkAdapter sombra"]
    E2 --> E3["E5.3 Compra no servidor<br/>PurchaseVerifier"]
    E3 --> E4["E5.4 Aposentar legado<br/>GamepassesService/botoes"]
    E4 --> E5["E5.5 Decisao 2x<br/>Q7 + playtest"]
    E2 -. "incidente" .-> R["Rollback por flag<br/>legado volta a escrever"]
    E3 -. "incidente" .-> R
```

| Onda | O que muda | Saída | Rollback | Perda máxima |
|---|---|---|---|---|
| **E5.0** | documentação, flags `Perks.Writer`/`Purchases.Server`, baseline | aprovado este doc | nada escrito | nenhuma |
| **E5.1** | IDs só no `MarketplaceAdapter`; `CheckOwnership`; Loja/muro deixam de ter IDs | grep MP-01/MP-02 verdes | reverter os scripts | nenhuma |
| **E5.2** | `IdentityService:ApplyPerks`; `PerkAdapter` em sombra comparando com as flags legadas | 7 dias sem divergência | `Perks.Writer = "legacy"` | nenhuma |
| **E5.3** | `PurchaseVerifier` ligado ao `UIAction` e ao `PromptGamePassPurchaseFinished`; botoes viram intencao | compra aplica na sessão (MP-03) | `Purchases.Server = false` (prompt do cliente legado ainda abre) | nenhuma |
| **E5.4** | aposentam `GamepassesService`, leitor `2xMoney` do `MoneyService`, dead code do cliente; decisão do HD Admin | grep gates + 7 dias | restaurar serviços (estão versionados) | progresso pós-remoção |
| **E5.5** | decisão `MULTIPLIABLE` (Q7) e texto/estado da venda do 2x; playtest | ECO-08 + MP-08 | flag do multiplicador | economia real (assinatura do dono) |

## 8. Critérios de aceite

| ID | Critério | Tipo |
|---|---|---|
| MP-01 | IDs crus de gamepass só no `MarketplaceAdapter` (+ HD Admin documentado); 0 em client/legado | estático |
| MP-02 | Nenhum `UserOwnsGamePassAsync`/`PromptGamePassPurchase` em `LocalScript` | estático |
| MP-03 | Compra válida aplica o perk na sessão; evento repetido = `ALREADY_APPLIED`, 1 auditoria e 1 notificação | unitário (staging: PV-01) |
| MP-04 | Falha da consulta não revoga perk verificado; primeira carga é fail-closed | unitário (staging: PA-02) |
| MP-05 | Cliente não consegue conceder perk (remote só aceita o nome; servidor valida; argumento extra ignorado) | unitário (staging: PV-11) + integração |
| MP-06 | Grant expirado deixa de valer no sweep; grant de papel só sai com `Revoke` | unitário (staging: PA-04/PA-06) |
| MP-07 | Um jogador com VIP tem 1 flag, 1 golden AK e 1 Tool Radio (sem duplicatas em respawn/rejoin) | integração |
| MP-08 | 2x entregue no retrato e multiplica só fontes `MULTIPLIABLE`; lista vazia = nenhum efeito (decisão registrada) | unitário + integração (ECO-08) |
| MP-09 | Nosso código nunca escreve rank do HD Admin; o mapa externo é documentado | estático |
| MP-10 | `Monetization.Applied` 1x por passe/sessão; sem segredo/PII no payload | unitário (staging: PV-01) |
| MP-11 | Prompt tem cooldown; perk/passe desconhecido é rejeitado | unitário (staging: PV-07/ PV-03) |
| MP-12 | Playtest desktop e mobile: comprar, cancelar, falhar consulta, rejoin | integração (Equipe 11) |

## 9. Testes executados (staging)

```powershell
cd game-source/EB-Sistemas/Monetizacao
C:\Users\Dell\.local\bin\lune.exe run tests\PerkAdapter_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\PurchaseVerifier_test.luau
```

Resultado em 2026-12-17 (Lune 0.11.2):

| Suite | Cobre | Resultado |
|---|---|---|
| `PerkAdapter` | posse → retrato, stale-while-error, revogação real, grant idempotente, expiração/sweep, união de fontes, papel permanente, validações/limite, falha de apply retentável, jogador inválido, cópia do snapshot, release | 11 pass |
| `PurchaseVerifier` | compra 1x + dedupe, cancelamento, argumentos/passe desconhecido, retry backoff, esgotamento, falha de consulta, prompt no servidor + cooldown, falha de auditoria/notificação, release, jogadores/passes independentes, nenhum argumento extra concede perk, passe errado não entrega | 12 pass |
| **Total** | | **23 pass, 0 fail** |

Os falsos positivos esperados no log (`ApplyPerks falhou`, `audit falhou`, `notify falhou`) são os testes de injeção de falha PA-08 e PV-08.

## 10. Riscos

| # | Risco | Prob. | Impacto | Mitigação |
|---|---|---|---|---|
| R-01 | 2x vendido sem efeito (produto) | Alta hoje | **Alto** | decisão Q7 ou desabilitar a venda; nunca só "entregar a flag" |
| R-02 | Refund/revogação só é vista na próxima consulta bem-sucedida (stale) | Média | Médio | refresh periódico + no join; janela documentada |
| R-03 | Rate limit do Marketplace com consulta por respawn | Média | Baixo | cache do retrato; consultar no join/compra/periódico, não por respawn |
| R-04 | Tempestade de retries quando a plataforma atrasa | Média | Médio | backoff exponencial + `MaxAttempts` + dedupe por passe |
| R-05 | `ApplyPerks` antes do `IdentityService` estar pronto | Média | Médio | `ApplyPerks` enfileira ou só aplica após `Identity.Loaded`; teste de integração |
| R-06 | Grants em memória somem no rejoin | Média | Médio | decidir: grants só de sessão (papel reaplicado) ou namespace durável `perks` via `DataService` |
| R-07 | HD Admin diverge do perk (rank paralelo) | Média | Médio | documentar; não integrar nesta fase; avaliar remoção do mapeamento |
| R-08 | Tool duplicada em respawn (VIP/Radio) | Média | Médio | entrega única no consumidor (`PerkAdapter`/`Identity.PerksChanged`) com guarda por tipo |
| R-09 | UI mostra "Comprado" de dado velho | Média | Baixo | snapshot do servidor, nunca posse do cliente |
| R-10 | Remover prompt do cliente quebra a UX até a E5.3 | Baixa | Baixo | ordem das ondas (E5.3 antes de remover) |
| R-11 | `MULTIPLIABLE` altera a economia real | Média | **Alto** | assinatura do dono + teste ECO-08 + observação |
| R-12 | Compra no site/outro servidor não gera evento | Média | Baixo | reconciliação no join/refresh |

## 11. Decisões pendentes

| # | Pendência | Dono |
|---|---|---|
| 1 | `MULTIPLIABLE`: quais fontes o 2x dobra? | dono do jogo (Q7) |
| 2 | O que fazer com a venda do 2x até a decisão (desabilitar, reescrever, manter?) | dono + Equipe 4 |
| 3 | Grants duráveis ou só de sessão? | Equipe 1 + 3 + 4 |
| 4 | HD Admin: manter o mapeamento VIP-ranque ou remover? | dono |
| 5 | Intervalo do refresh periódico de posse | Equipe 1 + 4 |
| 6 | O menu VIP (golden AK) continua como benefício? | dono (balanceamento) |
| 7 | Quem redesenha a Loja (UI) e quando | Equipe 6 |
| 8 | O `shop.buy` entra no catálogo do `InterfaceService`/`ACRemoteRegistry` | Equipe 1 + 2 |

## 12. Checklist de execução

- [ ] Aprovação do coordenador e revisão da Equipe 12
- [ ] E5.1: `MarketplaceAdapter` com `CheckOwnership`/`GetPerkForPass`/`GetPassId` e IDs removidos dos demais scripts
- [ ] E5.2: `IdentityService:ApplyPerks` + `Identity.PerksChanged`; perks fora do caminho do `Ready`
- [ ] E5.2: `PerkAdapter` instalado em modo sombra (compara com flags legadas)
- [ ] E5.3: `UIAction shop.buy` registrado no `ACRemoteGuard`; `PurchaseVerifier` ligado ao evento do servidor
- [ ] E5.3: botoes da Loja viram intenção; `PromptGamePassPurchaseFinished` só no servidor
- [ ] E5.4: aposentar `GamepassesService`, leitor `2xMoney` do `MoneyService` e dead code do cliente
- [ ] E5.4: `Economia` para de criar `VIP`/`2xMoney`/`Radio` (dono passa a ser `IdentityService`)
- [ ] E5.5: decisão Q7 e estado da venda do 2x
- [ ] Playtest MP-07/MP-12 (desktop + mobile) e grep gates MP-01/MP-02/MP-09
- [ ] Vault atualizado ([[Loja e Gamepasses]], [[Administração]], [[Economia]])

## Links

[[Brief da Operacao]] · [[01 - EB Core - Contratos]] · [[15 - Integracao da Economia]] · [[10 - Review do EB Core]] · [[05 - Matriz de Autorizacao]] · [[04 - Matriz de Ameacas e Seguranca]] · [[Loja e Gamepasses]] · [[Economia]] · [[Rádio]] · [[Administração]] · [[DataStores]] · [[01 - Economia - Helena Economides]] · [[Home]]
