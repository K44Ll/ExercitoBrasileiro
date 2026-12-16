---
tags: [revisao, consolidacao, estado-final]
status: concluido
---

# Estado Final da Revisão

Consolidação das rodadas de revisão, correção e verificação do projeto **Exército Brasileiro [EB]**.

## Equipes

- **Núcleo de revisão (11):** Helena Economides (Economia), Rui Tavares (Combate), Beatriz Vasconcelos (Arquitetura), Lúcia Andrade (GUI), Horácio Mendes (Construção), Davi Albuquerque (Código), Carla Bastos (Segurança), Rodrigo Pinheiro (Rede), Débora Lima (Dados), Otávio Fontes (Performance), Sofia Ramalho (RP e Progressão).
- **Mapa e assets (4):** Vera Nogueira (mapa), Tomás Ribeiro (assets 3D), Íris Monteiro (iluminação/VFX), Artur Salgado (importação).
- **Anti-cheat (5):** Sônia Barreira (arquitetura), Marcos Freio (movimento), Aline Controle (remotes), Bruno Sentinela (detecção no cliente), Paula Arquivo (auditoria).

Detalhes por agente em [[Equipe de Revisão]] e [[Manual da Equipe]].

## Playtests de verificação (6 no total)

| # | Contexto | Resultado |
|---|---|---|
| 1 | Linha de base, antes das correções | Erros catalogados; dados preservados |
| 2 | Após a Rodada 2 de correções | Nova regressão encontrada: `Thread` (tombstone quebrava o ACS) |
| 3 | Após as correções das regressões | Limpo; dados íntegros |
| 4 | Integração do anti-cheat | `ACRemoteGuard.New` nil; guard=false |
| 5 | Após correção do guard + Economia | `math.random` com intervalo vazio no nonce |
| 6 | Final | **Sem erros novos**; anti-cheat completo em modo sombra; dados íntegros |
| 7 | Após a última rodada de remanescentes (Refil/Surrender/HitEffect, times do servidor privado, compras do Heist) | **Sem erros de servidor**; anti-cheat completo (`guard=true, signals=true`); dados íntegros |

Em todos os playtests o `PlayerData` do jogador de teste foi comparado antes/depois: nenhuma perda de dados.

## Vereditos da Rodada Final (por área)

- **Economia (Helena):** remanescentes do próximo dono resolvidos; E-27 corrigido (timeouts). F-01/F-02 corrigidos pela Débora.
- **Combate (Rui):** núcleo compilável (45/45), cadência server-side, relays com rate limit, `Breach` corrigido. Resta redesign profundo documentado.
- **Arquitetura (Beatriz):** zero findings novos; `LoadingFinished` idempotente.
- **GUI (Lúcia):** zero findings novos; 27/27 scripts compilam.
- **Construção (Horácio):** zero findings novos e sem regressões; números auditados.
- **Código (Davi):** sem regressões; 307/307 scripts compilam via `loadstring`.
- **Segurança (Carla):** sem regressões; segredos movidos para server-only; itens altos remanescentes documentados.
- **Rede (Rodrigo):** sem regressões; inventário dos 51 remotes revalidado.
- **Dados (Débora):** zero findings Média+ abertos; sessão por jogador e marcação idempotente.
- **Performance (Otávio):** sem findings novos altos; `RopeDamper` e bandeiras confirmados; +31 luzes a avaliar em mobile.
- **RP (Sofia):** sem regressões; fuga da prisão bloqueada no servidor.
- **Mapa (Vera):** correções aplicadas; M-06/M-09/M-10/M-11 dependem de decisão do dono.
- **Anti-cheat (Sônia et al.):** bootstrap ativo em modo sombra; 136+ testes Lune verdes; enforcement ainda desligado por decisão de segurança.

## Itens que dependem do dono do jogo

1. **Importar os 8 `.glb`** de `assets-3d/` no Studio e informar os assetIds (pipeline Open Cloud bloqueado por erro de ambiente `x-api-key`).
2. **Rotacionar os 5 webhooks do Discord** (já estiveram expostos) e decidir sobre HTTPS na API de patentes.
3. Decidir o destino de M-06 (bases duplicadas), M-09 (Casa Civil), M-10 (perímetro oeste) e M-11 (REC-TAF).
4. Autorizar a fase de *enforcement* do anti-cheat depois de observar o modo sombra em servidor real.

## Riscos residuais conhecidos (documentados, não urgentes)

- Combate ainda confia no cliente para o momento/zona do tiro (servidor já valida vítima, distância, LOS, dano e cadência).
- Munição não é validada no servidor (não há estado de recarga server-side).
- Pistas `parkur5`/`parkour5` não existem (botões ausentes).
- Assets quebrados de terceiros (`1840884617`, `203785492`, `257460689`) e atualização do TopbarPlus.
- HD Admin é caixa-preta (asset externo).
- `AntiCheatClient` legado desativado; substituído pelo sistema novo.

## Números finais

- 30 agentes mobilizados no total (11 revisão + 4 mapa + 5 anti-cheat + 10 na leva inicial de documentação).
- 6 playtests de verificação, 0 perda de dados.
- 307/307 scripts compilam.
- Código-fonte original versionado em `game-source/` (repositório privado).

## Links

[[Home]] · [[Equipe de Revisão]] · [[Confirmações em Runtime]] · [[Auditoria Completa]] · [[Cobertura da Análise]] · [[Limitações da Investigação]] · [[Arquitetura do Anti-Cheat]]
