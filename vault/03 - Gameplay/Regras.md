---
tags: [gameplay, regras, acesso, patentes]
status: analisado
---

# Regras

## Identificação
- **Objetivo:** consolidar as regras de jogo que dá para comprovar pelo código: quem pode entrar onde, requisitos de patente, cooldowns, prisão e treinamento.
- **Fontes:** scripts de portas/partes do Workspace, `ServerScriptService.TorreServer`, `ServerScriptService.HeistJoalheriaV2`, `ServerScriptService.ViagemRapidaServer`, `ServerScriptService.services.MoneyService`, `ServerScriptService.PrisaoServer` (sistema externo lido para completar as regras de prisão) e `ServerScriptService.LS` (carregador de patentes, externo).

## Times e patentes
Cada jogador tem `leaderstats.Patente` (string) carregada via API externa por `ServerScriptService.LS`; a patente define o time (`player.Team`).

| Patente | Time |
|---|---|
| `[C]` | `[C] Civil` |
| `[Rcr]`, `[Sd]`, `[Cb]` | `[PR] Praças` |
| `[3° Sgt]`, `[2° Sgt]`, `[1° Sgt]`, `[ST]` | `[GD] Graduados` |
| `[Asp]`, `[2° Ten]`, `[1° Ten]`, `[Cap]`, `[Maj]`, `[Ten-Cel]`, `[Cel]`, `[Gen-Brig]`, `[Gen-Div]`, `[Gen-Ex]`, `[SCmdt]`, `[Cmdt]` | `[OF] Oficiais` |

Além desses, existem os times de divisão `[BAC] Comandos`, `[FE] Forças Especiais`, `[CIE] Centro de Inteligência do Exército` e `[PE] Polícia do Exército`. As patentes canônicas usam **prefixo curto** (`[Cb]`), e não `[Cb] Cabo` (ver divergência em [[Portas e Interações do Mundo]]).

## Quem pode entrar onde
| Local | Regra | Fonte | Situação |
|---|---|---|---|
| Portão `Base-BAC` | somente `[BAC] Comandos` | `Workspace.Base-BAC.botao.ProximityPrompt.Script` | funciona |
| Portão `Base-CIE` | somente `[CIE] ...` | `Workspace.Base-CIE.botao.ProximityPrompt.Script` | funciona |
| Portão `Base-FE` | somente `[FE] ...` | `Workspace.Base-FE.botao.ProximityPrompt.Script` | funciona |
| Portão `Base-PE` | somente `[PE] ...` | `Workspace.Base-PE.botao.ProximityPrompt.Script` | funciona |
| Portão `BASE-TREINO` | todos exceto `[PR] Praças`, `[GD] Graduados`, `[C] Civil` | `Workspace.BASE-TREINO.botao.ProximityPrompt.Script` | funciona |
| Portão da muralha (`segmento-muro.Portao-base`) | não `[C]`/`[PR]` **ou** Cabo | `Workspace["segmento-muro"].Portao-base.botao-porta.ProximityPrompt.Script` | **quebrado**: `Workspace["Portao-base"]` é `nil` |
| Porta com Gamepass (`segmento-muro.Part`) | Gamepass `1836212393` **ou** não `[C]`/`[PR]` **ou** `[Cb]` | `Workspace["segmento-muro"].Part.Script` | funciona; civil barrado perde todas as Tools |
| Interior das bases (Partes letais) | só sobrevive o time da base | `Workspace.Base-*.Part.Script` (4 cópias) | funciona (morte instantânea) |
| Porta interna (Union) de cada base | abre 1 s só para o time da base | `Workspace.Base-*.Union.Script` (4 cópias) | funciona |
| Viagem Rápida | civis bloqueados; 4 destinos exclusivos por time | `ServerScriptService.ViagemRapidaServer` | funciona (sem validar origem) |
| Torres/Parkour (configuração) | civis + todas as patentes de Praças bloqueados | `ServerScriptService.TorreServer` | funciona |
| Joalheria (assalto) | times militares bloqueados | `ServerScriptService.HeistJoalheriaV2` | inativo (trava no `WaitForChild`) |
| Celas da prisão | (sem trava por toque) | `ServerScriptService.portaconfig` | todos poderiam abrir, se o script não falhasse antes |

Spawns: cada time nasce no seu próprio conjunto de `SpawnLocation`; civis em `LADO DE FORA`, Praças/Graduados/Oficiais em `Build-EB`, e as divisões nas suas bases (detalhes em [[Mundo]]).

## Requisitos de patente
- **Torres/Parkour:** configurar prova exige patente fora de `[C], [Rcr], [Sd], [Cb], [3° Sgt], [2° Sgt], [1° Sgt], [ST]`.
- **Portão da muralha:** regra pretendida deixa Cabo passar (`[Cb]`), mas a comparação errada `"[Cb] Cabo"` barra Cabos (inferido).
- **Prisão:** só “oficiais” (patente fora da lista acima + `CARREGANDO...`) recebem a Tool `Prisão`.
- **Bases:** o requisito é o **time** (divisão), não a patente.

## Cooldowns e tempos
| Sistema | Tempo | Observação |
|---|---|---|
| PIX | 30 s | por jogador (`TextSafety`, chave `PixTransfer`) |
| Motivo de prisão | 30 s | por oficial (`PrisonReason`) |
| Combate p/ Viagem Rápida | 15 s | desde o último dano **recebido** |
| Toque na Viagem Rápida | 2 s (3 s em combate) | debounce do cliente |
| Assalto à joalheria | 600 s | duração máxima; **não** é cooldown |
| Hack da joia | 30 s | tempo do anagrama no cliente |
| Prova de torre | 10–30 s (torre) / 30–130 s (parkour) | escolhido pelo cliente |
| Portão de base | tween de 5 s | por abertura/fechamento |
| Porta com Gamepass | 1 s aberta + 2 s após prompt | debounce global |
| Porta Union | 1 s | por toque |
| Câmera/porta giratória | 90°/s + 2 s aberta | `portaconfig` |

## Prisão
Implementada em `ServerScriptService.PrisaoServer` (fora desta área, resumida aqui por afetar as regras):
- Só quem tem patente de oficial recebe a Tool `Prisão` (`ServerStorage.Prisão`).
- O oficial escolhe o alvo com a Tool; o motivo passa por `TextSafety.ValidateFreeText` (máx. 100) e filtro de texto; a pena é `clamp(1..60)` minutos.
- 8 celas (`Workspace.PRISAO.Cela1..8`); o estado guarda 1 preso por cela (o fallback pode sobrepor jogadores quando todas estão ocupadas). Contagem regressiva com save a cada 10 s em DataStore `PrisaoEB_v1`.
- Quem sai do jogo preso e volta recebe pena de fuga de **5 minutos**.
- **Defeito:** `PrisaoServer` procura `workspace:FindFirstChild("CelaN")`, mas as celas são filhas de `Workspace.PRISAO` → `prenderJogador` retorna antes do teleporte: o preso não chega a ser colocado na cela (confirmado pela auditoria de consistência).

## Treinamento
- `Workspace.BASE-TREINO` (portão, palcos e bandeira) é a área de treino aberta a Oficiais e divisões.
- `Workspace["TAF-REC"]` (REC-P1/P2/T, cerca), `Workspace["REC-TAF"]` (REC-F1/F2/F3), `Workspace["STS-REC"]`, `Workspace.fila` e `Workspace["ZONA-REC-NEW"]` compõem o complexo de recrutamento/TAF.
- Torres, Parkour e Kit-Obby são as pistas cronometradas usadas para provas.
- **Desconhecido:** o fluxo detalhado de recrutamento/TAF (filas, requisitos, recompensas) está em outra área e não foi analisado aqui.

## Regras que não funcionam como parecem
- Portão da muralha: nunca abre (caminho `nil`).
- Cabo: barrado no portão da muralha por formato de patente (`[Cb] Cabo`).
- Assalto/PIX/Kali: bloqueados pelos `WaitForChild` de `Joalheria`, `Kali` e `BankBuild`, que estão dentro de `LADO DE FORA`.
- Prisão: portas das celas não são controladas pelo script da prisão (caminho errado).
- `COOLDOWN_TIME` do assalto não é cooldown: o prompt reabre imediatamente após o fim.

## Links
[[Mundo]] · [[Estados]] · [[Heist Joalheria]] · [[Torres]] · [[Viagem Rápida]] · [[PIX]] · [[Portas e Interações do Mundo]] · [[Parkour e Obby]]
