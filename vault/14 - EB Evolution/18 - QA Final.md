---
tags: [eb-evolution, qa, final, playtest]
status: concluido
autor: Camila Duarte (Equipe 11 - QA e Testes)
data: 2026-12-17
studio_id: 0fe4df79-cd99-41a1-a8a4-56f0f9d523da
---

# 18 - QA Final da Operação

> [!info] Escopo e método
> QA final antes do encerramento, com **playtest autorizado** no Studio (`0fe4df79-cd99-41a1-a8a4-56f0f9d523da`), 1 jogador local, teclado/mouse. Foram observados o Output do servidor e do cliente, o estado do `PlayerGui`, o driver do EB Core, o Armário, a estrutura da prisão, o ciclo dia/noite (lado cliente) e o `PlayerData` do jogador de teste antes/durante/depois.
> Sem git; nenhum script foi alterado nesta rodada.

## 1. Resultado por área

| Área | Resultado | Evidência |
| --- | --- | --- |
| Início do jogo (menu → PLAY → personagem) | **OK** | `MainMenu` construída, clique real em PLAY (503,238) destruiu o menu após o fade; personagem spawnado com `Humanoid.Health = 100` |
| Driver do EB Core | **OK** | `[EBCore] modo observacao: 14 carregados, 0 falhas`; atributos `DriverMode=Observation`, `DriverServices=EventService,DataService`, `ObservationLoaded=14`, `ObservationFailed=0` |
| Armário | **OK (parcial)** | `ArmarioUI` Billboard criada no mundo (correção da Lúcia); tela aberta programaticamente com 35 botões visíveis e itens de **44 px**. Fluxo real por ProximityPrompt não exercitado |
| Prisão / algemas | **OK (mínimo estrutural)** | `PrisaoRemotes` com 6 filhos; `ServerStorage.Prisão` presente; init do `PrisaoServer` no Output. **Fluxo de prender/soltar não exercitado** |
| Ciclo dia/noite | **OK** | No cliente: `Lighting.ClockTime` 16,339 → 16,419 em 6 s (delta 0,081) - `WorldAmbienceClient` está rodando. No servidor o valor fica em 16 (o ciclo é do cliente, por design) |
| Anti-cheat | **OK** | `[AntiCheat] remote registry: 35 registrados, 1 ignorados`; guard em modo observação |
| `PlayerData` do jogador de teste | **OK** | Antes: `version=1, Dinheiro=0, sem lock` · Durante: `Dinheiro=0` · Depois: `Dinheiro=0`, lock do Economia legado presente por alguns segundos após o Stop e **liberado** em seguida. Sem perda de dados |

## 2. Erros no Output

**Nenhum erro NOVO.** Presentes apenas os ruídos conhecidos:

- `ContentId: rbxassetid://1840884617 failed due to: Asset type does not match requested type` (+ falha de som no mesmo id);
- `ContentId: rbxassetid://203785492 failed due to: Asset type does not match requested type`;
- aviso de versão do TopbarPlus e mensagens normais de boot (EB Core, Anti-Cheat, Prisão, Tags).

Não apareceram nesta rodada: `AntiCheatConfig` legado, `parkur5` ausente nem os erros de `require` sandboxed do Armário.

## 3. Divergências e observações

1. **Contagem de remotes do anti-cheat:** o briefing da operação menciona 16 remotes registrados; o Output observado diz **35 registrados, 1 ignorados**. O QA registra o valor observado - os donos do anti-cheat devem confirmar qual é o correto (pode ser contagem de outra etapa/registro).
2. **Lock do `PlayerData` logo após o Stop:** o lock do Economia legado ainda é visível na leitura imediata pós-encerramento e some depois (lease de 45 s cobre). Já registrado como QA-48 em [[07 - Relatório de QA]] e resolvido no EB Core/Economia pela Débora; o comportamento observado é consistente com o lease.
3. **Linha de shutdown do driver:** desta vez `[EBCore] shutdown: 0 sessoes liberadas, 0 falhas, 0 pendentes apos drenagem` (sessões curtas de QA; o finalizador único foi atualizado). Em sessões mais longas a linha já apareceu como `1 sessoes liberadas`.
4. As mensagens `[EventService] evento desconhecido: Data.*` observadas na rodada anterior **não foram reverificadas** nesta rodada.

## 4. Não testado

- Fluxo real de **prisão/algemas** (prender, escoltar, soltar), heist, PIX, servidor privado, admin e rádio.
- **Gamepad/console e toque** (sem hardware; desktop).
- **Multiplayer** (>1 jogador), rejoin, teleport entre places.
- Persistência do `profile_v2` entre sessões e cenários de lock de outro servidor (staging da Débora).
- Contraste visual/legibilidade sobre o mundo 3D.

## 5. Veredito

**APROVADO com ressalvas para homologação.** O jogo inicia, o menu entra no personagem, o driver do EB Core opera em modo observação sem erros novos, o Armário abre com alvos de 44 px, a estrutura da prisão está presente e o ciclo dia/noite roda no cliente. Nenhuma perda de dados do jogador de teste.

Ressalvas: o fluxo funcional de prisão/algemas, multiplayer e gamepad/toque **não foram exercitados** e não devem ser considerados validados; a contagem de remotes do anti-cheat precisa ser confirmada pelos donos.

Relacionado: [[07 - Integracao do EB Core]] · [[14 - Auditoria da Prisao e Algemas]] · [[17 - Ciclo Dia-Noite - Iris Monteiro]] · [[07 - Relatório de QA]] · [[Brief da Operacao]] · [[Home]]
