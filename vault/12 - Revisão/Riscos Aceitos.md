---
tags: [revisao, riscos-aceitos, consolidacao]
status: concluido
---

# Riscos Aceitos e Itens Reclassificados

Registro oficial dos findings que **não serão corrigidos nesta fase**, com justificativa, mitigação existente e ação necessária. O objetivo é que nenhum item fique "esquecido": ou é corrigido, ou é aceito formalmente aqui.

## Ações do dono (bloqueiam o fechamento total)

| Item | Estado atual | Por que não foi corrigido | Ação do dono |
|---|---|---|---|
| Webhook do Discord | 1 webhook server-only em `ServerSecrets` | **Decisão do dono: manter como está, desde que funcione** | Nenhuma |
| API de patentes (HTTP + senha embutida) | Embutida no `LS`, endpoint HTTP; respondeu corretamente nos playtests (`[Cmdt]`, `[CIE]`, `[ITA]`) | **Decisão do dono: manter como está, desde que funcione** | Nenhuma |
| Importar os 8 `.glb` de `assets-3d/` | Open Cloud bloqueado (`x-api-key` longo) | Erro de ambiente; `insert_asset` exige assetId | Autorizado a importar pelo agente; como o pipeline falha, os props foram reconstruídos nativamente no jogo (os `.glb` ficam prontos para quando voltar) |
| M-06 (bases duplicadas) | **Decidido pelo dono: manter as bases duplicadas** | Custo de consolidação sem benefício claro | Nenhuma |
| M-09 / M-10 / M-11 (mapa) | Planos prontos nos relatórios | Exigem decisão de design | Decidir o destino da Casa Civil, perímetro oeste e REC-TAF |
| Enforcement do anti-cheat | **Autorizado pelo dono** | Observação em servidor real antes de punir | Validar no playtest após ativar |
| Pistas `parkur5`/`parkour5` | Botões ausentes | O conteúdo das pistas não existe; criar é trabalho de mapa | Decidir se cria as pistas ou remove as referências |
| `acs.doorEvent` (anti-cheat) | Nunca exercitado em playtest | **Decisão do dono: não haverá portas no jogo; ACS é exclusivamente PvP** | Nenhuma |
| `acs.damage` e `world.segurar` (anti-cheat) | Em sombra; clicks sintéticos não ativam o ACS/Tools | **Decisão do dono: aceitos em sombra por ora**; critério de promoção documentado no Registro-de-Remotes | Promover após uma sessão PvP real, se desejar |

## Redesigns documentados (aceitos por ora)

| Item | Evidência | Mitigação atual |
|---|---|---|
| Zona/momento do tiro ainda decididos pelo cliente no ACS | `02 - Combate - Rui Tavares.md`, S-40 | Servidor valida vítima, distância, linha de visão, cadência, clamp de dano e rate limit; o redesign completo está documentado |
| Munição sem estado server-side (recarga não validada) | `02 - Combate - Rui Tavares.md` | Cadência server-side por arma; redesign documentado |
| HD Admin caixa-preta | `01 - Arquitetura`, `07 - Segurança` | Isolado em `Workspace`; documentado como não auditável |
| Assets de terceiros quebrados (`1840884617`, `203785492`, `257460689`) e TopbarPlus desatualizado | Console dos playtests | Não impedem o jogo; pertencem a pacotes externos |
| `Shared.Hello` como tombstone | Varredura final do Davi | Sem consumidores |
| U-07/U-08/U-11/U-12/U-17/U-21/U-22/U-24/U-25/U-27/U-28 (GUI) | `04 - GUI - Lúcia Andrade.md` | Dependem de decisão de design ou de outros donos; documentados |

## Itens corrigidos nas últimas rodadas (para não reabrir)

- Fuga da prisão por `ViagemRapidaEvent`/`SegurarEvent` (bloqueio server-side).
- `isOficial` em lista positiva.
- `LoadingFinished` idempotente.
- `Refil`/`Breach` deixam de expulsar jogador legítimo.
- `Surrender`/`HitEffect`/relays com validação e rate limit.
- Nome de time `[Gd]` → `[GD]` e falha fechada no servidor privado.
- Compras do Heist com posse/proximidade e débito atômico.
- `Economia`: sessão por jogador, marcação idempotente de códigos, `createValue` seguro.
- `Thread` como shim moderno, `newNonce` corrigido.

## Fechamento formal dos findings (contagens finais)

| Relatório | Corrigidos | Risco aceito | Ação do dono | Sem classificação |
|---|---|---|---|---|
| Segurança (Carla) | 12 | 6 | 2 | **0** |
| Combate (Rui) | 6 | 7 | 4 | **0** |

Ações do dono restantes: decidir o balanceamento do AK (`StoredAmmo = math.huge`/calibre); M-09/M-10/M-11 do mapa. Webhook e senha da API permanecem como estão por decisão do dono. O sistema de portas da HUD foi resolvido no código (código morto removido; `DoorEvent` mantido por ser usado pelas portas com chave do ACS).

## EB Evolution - aceites homologados do EB Core

Registrados após a homologação final da Equipe 12 (202 testes, 0 falhas). Espelham os aceites formais do review `10 - Review do EB Core.md`:

| Item | Decisão | Motivo | Gatilho para revisar |
|---|---|---|---|
| `InterfaceClient` | adiado | Sem GUI migrada/controlador; seria código morto | Primeira GUI migrada |
| `AntiCheatBridge` | adiado | Nenhum evento de domínio no modo observação | Quando Permission/Economy/Audit iniciarem |
| `Types` em `ServerScriptService` | aceito por ora | Só o servidor consome | Cliente precisar dos tipos |
| `staff` com `admin.ban`/`economy.grant` | aceite formal | 3 UserIds canônicos são a autoridade desta fase; `owner` vazio | Quando houver owner/grants |
| Performance dos testes (`AUD-02`, `EVT-H`) | limiares mantidos | Variabilidade da máquina; melhores medições atendem ao contrato | Re-medir em máquina ociosa |

## Critério de saída

O projeto está "impecável" para os itens que dependem de código. O que resta é: ações do dono (segredos/infra/assets/decisões), redesigns de combate já documentados, e o enforcement do anti-cheat após observação. Nenhum item restante é um erro desconhecido ou sem registro.

## Encerramento (2026-12-16)

O dono do jogo revisou os itens restantes e decidiu: webhook e API de patentes mantidos como estão; sem portas no jogo (ACS exclusivamente PvP); bases duplicadas mantidas; os remotes `acs.damage`, `acs.doorEvent` e `world.segurar` permanecem em sombra por ora. Não há mais nenhuma pendência sem decisão. O objetivo está encerrado.

## Links

[[Estado Final da Revisão]] · [[Vulnerabilidades Potenciais]] · [[Sistemas Incompletos]] · [[Dívidas Técnicas]] · [[Auditoria Completa]]
