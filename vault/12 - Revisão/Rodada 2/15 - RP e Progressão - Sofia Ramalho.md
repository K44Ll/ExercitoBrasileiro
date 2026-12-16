---
tags: [revisao, rodada-2, rp-progressao]
status: concluido
---

# RP e Progressão - Sofia Ramalho (Rodada 2)

## Resumo

Correções aplicadas nos scripts da área com `multi_edit`, sem playtest e sem reverter os patches da Carla/Débora. Os 20 findings da Rodada 1 ficaram assim: **17 corrigidos por mim**, **1 corrigido por outro agente** (R-09, patch da Débora preservado), **1 bloqueado tecnicamente** (R-15, caminho com 24 cópias homônimas) e **1 pendente de ação do dono** (R-02, segredos embutidos). Na releitura das minhas próprias mudanças achei e corrigi um erro (`Falas` ainda usava `player.Name`). Todos os snapshots dos scripts alterados foram regravados e conferidos por hash contra o Studio (11/11 batem).

## Findings → mudança → verificação → status

| ID | Status | Mudança aplicada | Verificação |
|----|--------|------------------|-------------|
| R-01 | **Corrigido** | `PrisaoServer.getCela` procura em `Workspace.PRISAO` (`Cela1..8`) com fallback para `Workspace.CelaN`. Portas: `CanCollide=true` no início do fechamento e `false` no início da abertura, tween único por cela (cancela o anterior). `CanTouch=false` nas 8 portas para coordenar com o `portaconfig`, que gira qualquer Model com uma Part `Porta` ao toque. | Releitura do script; o DataModel confirma `Workspace.PRISAO.Cela1..8` com `Porta` e nenhuma `CelaN` na raiz. |
| R-02 | **Aberto (dono)** | Nada aplicado: rotacionar webhook/senha e migrar a API para HTTPS exige ação fora do place. | Código continua com `WEBHOOK_URL` e `API_PASSWORD` embutidos (`<segredo>` no relatório). |
| R-03 | **Corrigido (em cima do patch da Carla)** | A Carla já barrou personagem de jogador no ramo `Model`. Acrescentei a normalização da checagem de "já preso" (`ocupante == alvo` ou `ocupante == alvo.Character`) e a validação de `HumanoidRootPart` no teleporte (cancela a prisão se faltar). | Releitura de `SolicitarAlvo` e `prenderJogador`. |
| R-04 | **Corrigido** | `ConfirmarPrisao` revalida: alvo ainda existe, `Humanoid` vivo (`Health > 0`), `HumanoidRootPart` presente e distância ≤ `MAX_PRISON_DISTANCE` (15) do oficial. | Releitura do handler. |
| R-05 | **Corrigido** | `escolherCela` devolve `nil` quando todas as celas estão ocupadas; os 3 chamadores tratam `nil` (prisão não aplicada / pendência mantida). O thread do countdown confere `celaState[i].preso == preso` antes de escrever ou limpar. | Releitura de `escolherCela`, `iniciarCountdown`, `ConfirmarPrisao`, `verificarPendencia`. |
| R-06 | **Corrigido** | No rebaixamento, a Tool é removida do `Backpack` **e** do `StarterGear`; na promoção, é reposta nos dois. | Releitura de `darTool`. |
| R-07 | **Corrigido (em cima do patch da Débora)** | Mantive a fila de escrita com retry e o `BindToClose`. `PlayerRemoving` agora libera a cela na hora (`preso=nil`, `ocupado=false`, `countdown=0`, abre a porta); o thread antigo sai pelo token. | Releitura do handler. |
| R-08 | **Corrigido** | `NAO_OFICIAIS` virou `OFICIAIS` (lista positiva: Asp, 2º/1º Ten, Cap, Maj, Ten-Cel, Cel, Gen-Brig, Gen-Div, Gen-Ex, SCmdt, Cmdt); `isOficial` usa `OFICIAIS[pat.Value] == true`. | Releitura; `[Al] Aluno`, `[Dev]` e grafias erradas deixam de receber a Tool (decisão registrada em Pendências). |
| R-09 | **Corrigido por Débora** | Patch preservado: leitura com retry, flag `loaded`, bloqueio de gravação em falha e `BindToClose` para pendências. | Releitura do `ArmarioService` atual; nada revertido. |
| R-10 | **Corrigido** | `accessoryKind` classifica por tokens do nome (`cap`, `capacete`, `boina`, `bone`...) em vez de substring crua: "CAPA" deixa de ser `Head`. `countEquippedAccessories(player, character)` conta só acessórios do catálogo. | Releitura; "CAPA" não casa `HEAD_TOKENS`/prefixos e "CAPACETE"/"BONE_TATICO" casam. |
| R-11 | **Corrigido** | `applyBuffs` guarda a base em `ArmarioBaseMaxHealth` (atributo do Humanoid) e aplica `base * multiplicador`, em vez de `100 * multiplicador`. | Releitura; o atributo é limpo junto com o Humanoid no respawn. |
| R-12 | **Corrigido** | `Falas` virou módulo puro: `return function(playerName)`. O `LocalScript` chama com `player.Name` e envia o texto no `InvokeServer(lineIndex, msg)`. O servidor resolve `Falas` (mesmo módulo, agora requireable no servidor), rejeita cabeçalhos e exige `msg == fala canônica`. | Releitura dos 3 scripts. |
| R-13 | **Corrigido** | Tabela hierárquica de patentes + `isAllowedToGrab(player, targetChar)`: exige patente conhecida do usuário e, para alvos jogadores, patente conhecida e **estritamente menor**; cooldown de 3 s por usuário. | Releitura; NPCs continuam algemáveis. |
| R-14 | **Corrigido** | `grab` guarda `WasWalkSpeed`, `WasJumpPower` e `WasPlatformStand`; `release` restaura esses valores (fallback 16/50/false). | Releitura. |
| R-15 | **Não aplicado** | `multi_edit` não resolve `Workspace.Build-EB.Armario-armario.Lockers.Locker.PROMPT.ProximityPrompt.LocalScript` (24 cópias homônimas): responde que o script não existe e exigiria `className`, o que criaria um script novo. Não forcei. | Tentativa registrada; nenhum script alterado. |
| R-16 | **Corrigido** | `lastSent` só é marcado quando o gate aprova; botão mostra "Negado." quando o servidor recusa. `MAX_LINE_INDEX` foi eliminado (o servidor usa `#Falas`). | Releitura de cliente e servidor. |
| R-17 | **Corrigido** | Sem `VIP` após 30 s a tag é criada mesmo assim (sem dourado), e `atualizar` reconsulta `VIP` a cada atualização. Removida a conexão morta de `Dispositivo`. | Releitura do `Billboard`. |
| R-18 | **Corrigido** | Nota normaliza vírgula e espaços antes de `tonumber` ("5,5" → "5.5"). | Releitura via `script_grep` da linha alterada. |
| R-19 | **Corrigido** | Motivo/oficial são atualizados em toda mensagem do countdown (`motivoLabel`); a GUI é destruída em `CharacterAdded` (morte/respawn); `countdownThread` removido. | Releitura do `PrisaoClient`. |
| R-20 | **Corrigido** | Removidos `pendencias` (`PrisaoServer`) e `countdownThread` (`PrisaoClient`). | Releitura dos dois scripts. |

## Erros novos encontrados na releitura (e corrigidos)

1. **`Falas` quebrada após a primeira edição:** o módulo deixou de ter `local player`, mas a primeira fala ainda usava `player.Name` → erro em runtime no `require`. Corrigido para `playerName` e reconferido na releitura completa do módulo.
2. **Snapshots com 1 byte a mais:** `RecrutamentoChatService`, `Falas` e `Billboard` tinham newline final que não existe no `Source` do Studio. Removido; os hashes agora batem.

## Verificação

- Releitura integral, via `script_read`, de cada script alterado: `PrisaoServer`, `ArmarioService`, `SegurarService`, `Recrutamento.LocalScript`, `Falas`, `RecrutamentoChatService`, `Billboard`, `PrisaoClient`, `PranchetaManager` (trecho alterado via `script_grep`).
- **Snapshots:** comparei tamanho em bytes + Adler-32 do `Source` no Studio com os arquivos em `game-source/`. 11/11 batem (3 com segredo redigido como `<segredo>`): `PrisaoServer`, `ArmarioService`, `SegurarService`, `RecrutamentoChatService`, `Recrutamento/LocalScript`, `Falas`, `Billboard`, `PrisaoClient`, `PranchetaManager`, `LS`, `KillLogService`.
- **Sem playtest** (conforme a instrução): tudo é verificação estática de código. Nada foi testado em execução.

## Interações com os patches da Carla/Débora (preservadas)

- `PrisaoServer`: mantive a fila de escrita com retry, o `BindToClose`, a validação de distância/linha de visão no `SolicitarAlvo` e a rejeição de personagem de jogador no ramo `Model`.
- `ArmarioService`: mantive leitura com retry, flag `loaded`, bloqueio de gravação em falha e salvamento de pendências no fechamento.
- `SegurarService`: mantive as validações de Tool equipada, distância, vida, posse e rate-limit do webhook.

## Pendências justificadas

- **R-02 (Alta):** segredos embutidos e API em HTTP. Depende do dono rotacionar credenciais e configurar HTTPS/segredo externo.
- **R-15 (Baixa):** bloqueado pelo endereçamento de 24 cópias homônimas via `multi_edit`; exige renomear/duplicar com unicidade ou autorização para editar via Luau.
- **Risco residual (Baixa):** o `Radio` ainda conta no limite de 9, pois está no catálogo de `Character`; `[Dev]`/`[Co-Dev]` perdem as Tools de prisão/algemas por não estarem nas listas positivas; a Prancheta continua 100% local (sem persistência).

## Links

[[Home]] · [[Equipe de Revisão]] · [[Manual da Revisão]] · [[15 - RP e Progressão - Sofia Ramalho]] · [[Armário]] · [[Prancheta]] · [[Recrutamento]] · [[Prisão]] · [[Segurar]] · [[KillLog e Billboard]] · [[Progressão]]
