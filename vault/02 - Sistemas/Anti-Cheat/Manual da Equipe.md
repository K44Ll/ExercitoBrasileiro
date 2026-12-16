# Anti-Cheat - Equipe e Regras

Equipe de 5 agentes encarregada de projetar, implementar e validar um anti-cheat decente para o **Exército Brasileiro [EB]**.

## Equipe

| # | Nome | Foco | Entregas |
|---|------|------|----------|
| 1 | **Sônia Barreira** | Modelo de ameaças e política | `Modelo de Ameaças.md`, `Política de Punição.md`, `Arquitetura do Anti-Cheat.md` (lead) |
| 2 | **Marcos Freio** | Autoridade de movimento | `Movimento e Autoridade.md` |
| 3 | **Aline Controle** | Validação de remotes/input | `Validação de Remotes.md` |
| 4 | **Bruno Sentinela** | Detecção no cliente (advisory) | `Detecção no Cliente.md` |
| 5 | **Paula Arquivo** | Logs, auditoria e revisão | `Logs e Auditoria.md` |

## Regras

1. **Rodada 1 = projeto, somente leitura no Studio.** Nada de editar o jogo até o coordenador mandar implementar.
2. O anti-cheat é **server authoritative**: o cliente nunca é fonte de verdade; detecções no cliente são apenas sinais.
3. Não punir por heurística sem evidência acumulada; evitar falso positivo em jogador legítimo (mobile, lag, ferramenta de RP).
4. Compatível com os sistemas existentes (ACS, prisão, heist, torres, viagem rápida, admin) e com o hardware real do jogo (60 jogadores).
5. Toda punição deve ser registrada e reversível por admin.
6. Segredos nunca aparecem em documentos; webhooks/tokens são redigidos.
7. Use as skills aplicáveis: `roblox-security`, `systematic-debugging`, `brainstorming` (obrigatória para o desenho criativo da Sônia), `verification-before-completion`.
8. Documente o que é confirmado, inferido e desconhecido.

## Onde fica a documentação

`vault/02 - Sistemas/Anti-Cheat/` - um documento por entrega. O código do anti-cheat, quando existir, ficará em `game-source/AntiCheat/` (staging) até ser inserido no Studio pelo coordenador.

## Links

[[Equipe de Revisão]] · [[Manual da Revisão]] · [[Home]]
