---
tags: [relatorio, runtime, validacao]
status: analisado
---

# Confirmações em Runtime

Segunda passagem de validação feita com **playtest no Roblox Studio** (modo Play, um jogador), autorizada pelo dono do jogo. Nada foi alterado no jogo: nenhum script foi editado, nada foi publicado nem salvo, e o playtest foi encerrado ao final.

> **Proteção de dados:** antes de encerrar, o saldo em memória (`Dinheiro = 0`) foi comparado com o persistido em `PlayerData` (`{"Dinheiro":0}`) e confirmado idêntico; após o encerramento, a releitura do DataStore retornou o mesmo valor. Nenhum dado de jogador foi perdido.

## O que foi confirmado

| Ponto antes incerto | Resultado confirmado | Evidência (console/consulta) |
|---|---|---|
| Efeito de `NaN` em `IntValue` | A atribuição **não gera erro**; o valor vira **0** | Teste com `IntValue` temporária (filha de nil, destruída): `pcall` ok, `Value` final `0` |
| Coerção da chave numérica de DataStore | `GetAsync(123)` e `GetAsync("123")` acessam a **mesma chave** — o engine converte número em string | Ambas as leituras retornaram ok no Studio (API access habilitado) |
| Strings reais da API de patente | A API responde de verdade: `{"return":"[Cmdt]"}` → Patente `[Cmdt]`, Time `[OF] Oficiais`; Divisão `[CIE]`; Curso `[ITA]`; Subdivisão `N/A` | Console: `[DEBUG] Resposta recebida: {"return":"[Cmdt]"}` etc. |
| Heist Joalheria inicia? | **Não** — `Workspace:WaitForChild("Joalheria")` entra em yield infinito | Console: `Infinite yield possible on 'Workspace:WaitForChild("Joalheria")'` (`HeistJoalheriaV2`, linha 8) |
| PIX/Banco inicia? | **Não** — `WaitForChild("BankBuild")` em yield infinito | Console: `Infinite yield possible on 'Workspace:WaitForChild("BankBuild")'` (`BankSystemServer`, linha 22) |
| `portaconfig` funciona? | **Não** — aborta na porta da Joalheria, que é `Model` | Console: `Touched is not a valid member of Model "Workspace.LADO DE FORA.Joalheria.Porta"` (linha 22) |
| `AntiCheatClient` protege? | **Não** — depende de `AntiCheatConfig`, que não existe | Console: `Infinite yield possible on 'ReplicatedStorage:WaitForChild("AntiCheatConfig")'` (linha 7) |
| `CDA Revision AC` bane? | **Não** — `plr.Banned` não existe | Console: `Banned is not a valid member of Player` (linha 5) |
| Economia carrega limpa? | **Não** — erro em `onPlayerAdded` | Console: `Value is not a valid member of Folder "AutoEquip"` (`Economia`, linha 33) |
| Torres/parkour completos? | **Não** — pistas `parkur5`/`parkour5` sem botão | Console: `Botão não encontrado para a pista: parkur5` / `parkour5` |
| `RopeDamper` duplicado? | **Sim** — duas implementações inicializam juntas (39 parts cada) | Console: duas mensagens de carga distintas |
| `PrisaoServer` inicializa? | Sim, o serviço sobe (`Sistema de Prisão inicializado!`), mas a colocação na cela falha no fluxo (caminho `workspace.CelaN`) | Console + análise estática de [[Prisão]] |
| HD Admin carrega? | Sim (`Requiring asset 3239236979`) | Console |
| TopbarPlus | v3.4.0 embarcada; v3.5.0 disponível | Console |
| Remotes órfãos (`AbreUIs`, `JoalheriaAlarme`, `Heist_BreakGlass`, `ID`, `Check`) | **Confirmado**: nenhuma referência no `Source` de nenhum script | Varredura literal dos 307 containers |
| `PlayEmote` | Usado 2× em `Workspace.Refeitório.Edvaldo.Animate` (não é órfão) | Varredura literal |
| NPC Edvaldo | Script de diálogo quebrado | Console: `Selected is not a valid member of DialogChoice` (linha 94) |
| Assets com problema | Sons/skybox com ID inválido ou tipo errado (`1840884617`, `203785492`, `257460689`) | Console |
| Contrato da API de patente | Endpoints `/patente`, `/discordid`, `/div`, `/div/divisao`, `/subdiv`, `/curso`, `/verify/*` e a taxonomia de strings confirmados no código do bot ([[API de Patentes (eb-bot)]]) | Repositório eb-bot (`src/api/routes/verify.js`, `discordHelpers.js`) |
| LoadingUI trava sempre? | **Não** sempre: o loading concluiu neste teste (`Loading finalizado ... Entregando itens`) | Console |

## O que continua sem confirmação

| Ponto | Motivo |
|---|---|
| Internos do HD Admin (rank, ban, DataStores próprios) | Código vem de asset externo (`require(3239236979)`); não auditável localmente |
| Versão publicada vs. place aberto no Studio | `open_cloud_invoke` falhou no ambiente (`Header x-api-key has a value too long`), então não foi possível consultar a versão publicada. O place em Edit está na versão 915 |
| Botões de compra da Loja em runtime | Exigiria clicar em botões que chamam APIs de servidor em `LocalScript`; evitei disparar prompts de compra durante o playtest. Continua **inferido** que falham |
| Origem dos 529 `StyleRule` em `StylingService` | Pode ser do editor/plugins, não do jogo |

## Limitações

- Um único playtest, sem MicroProfiler/Script Profiler: nada sobre FPS, memória ou custo real por script.
- O playtest usa a conta do dono; compras e ações destrutivas não foram testadas por decisão de segurança.
- O lugar em Edit pode divergir da versão publicada.

## Links

[[Home]] · [[Auditoria Completa]] · [[Cobertura da Análise]] · [[Limitações da Investigação]] · [[Vulnerabilidades Potenciais]] · [[Gargalos]] · [[Sistemas Incompletos]]
