---
tags: [revisao, rodada-1, construcao]
status: concluido
---

# Construção - Horácio Mendes

## Resumo

O Workspace tem 95 filhos diretos, 23.745 BaseParts (apenas 42 não ancoradas), 1.400 Models, 31 SpawnLocations, 127 Seats e 89 scripts (24 fontes únicas). A escala entre as quatro bases de divisão é consistente (306×77×342 studs) e as pontes de corda (107 RopeConstraints) estão íntegras. Os problemas graves estão na física: o piso inteiro do TAF-REC está não ancorado e sem juntas; a Casa Civil é inacessível (sem spawn, sem teleporte e sem porta com script) e vive como 1.885 partes soltas num único Model; o portão da muralha aponta para um caminho inexistente; e as portas das 8 celas não têm controlador funcional. Há ainda 999 juntas mortas, 1.548 partes finas colidindo e 724 partes invisíveis colidindo.

Todas as evidências vêm do DataModel em modo Edit via Roblox Studio MCP (`search_game_tree`, `inspect_instance`, `execute_luau` somente leitura). Sem playtest nesta rodada.

## Findings

| ID | Gravidade | Título | Local | Evidência | Impacto | Correção proposta |
|----|-----------|--------|-------|-----------|---------|-------------------|
| W-01 | Alta | Piso do TAF-REC não ancorado e sem juntas | `Workspace.TAF-REC.Part` (351×1×832 @ 2528,8 / 1,5 / 5409,1) | `execute_luau`: `Anchored=false`, `GetJoints()=0`, área de 292.066 studs²; é o único piso grande do TAF e sobrepõe o chão gigante em Y≈1; a ponta norte (Z>5754) fica fora do chão | Piso inteiro do TAF sujeito à física: jitter, deslocamento e custo de simulação; pode assentar/deslizar sob os jogadores | `Anchored = true` (ou substituir por piso já ancorado) |
| W-02 | Média | 4 SpawnLocations pretos que não correspondem a nenhum time | `Base-PE.Build-BPE.SpawnLocation` (2709,3,3800), `Base-CIE.Build-CIE` (3085,3,4616), `Base-BAC.Build-BAC` (3188,3,3800), `Base-FE.Build-BFE` (2606,3,4616) | `execute_luau`: `TeamColor=Black`, `Neutral=false`, `Enabled=true`; `Teams` não tem nenhum time Black (`[BAC]` é `Really black`) | 4 spawns silenciosamente inúteis; jogadores dessas divisões podem nascer no lugar errado | Trocar `TeamColor` para o time da base (ou `Neutral=true`), ou remover |
| W-03 | Alta | Casa Civil inacessível in-game | `Workspace.Spawn_Presidente`; `Workspace.LADO DE FORA.PLANALTO.teleportador.teleporter` | Nenhum `SpawnLocation` na Casa Civil (31 spawns no total, nenhum lá); teleporter é `print("Hello world!")`; `script_grep "Spawn_Presidente"` e `"PLANALTO"` retornam 0 matches | O palácio (1.936 partes, heliponto, elevadores, salões) não pode ser visitado; trabalho de construção sem uso | Implementar teleporte/porta de entrada, ou documentar oficialmente como decorativo |
| W-04 | Alta | Portão da muralha nunca abre | `Workspace.segmento-muro.Portao-base.botao-porta.ProximityPrompt.Script` | Linha 2: `local porta = game.Workspace["Portao-base"].Portao.Basepart`; `Portao-base` é filho de `segmento-muro`, não da raiz → `nil` e erro ao acionar. Linha 38 compara `patente.Value == "[Cb] Cabo"` (canônico é `[Cb]`) | Portão principal morto; Cabos também seriam barrados | Usar `workspace["segmento-muro"]["Portao-base"].Portao.Basepart` e comparar `[Cb]` |
| W-05 | Alta | Portas das 8 celas sem controlador funcional | `Workspace.PRISAO.Cela1..8.Porta`; `ServerScriptService.portaconfig`; `ServerScriptService.PrisaoServer` | `portaconfig` linha 22 faz `porta.Touched`, mas `Workspace.LADO DE FORA.Joalheria.Porta` é **Model** (filhos `Luz`/`Paredes`) e vem antes da PRISAO na ordem de descendentes → o loop morre antes das celas. `PrisaoServer` linha 63 faz `workspace:FindFirstChild("Cela"..i)`, mas as celas são filhas de `Workspace.PRISAO` | Portas das celas não abrem/fecham por nenhum dos dois sistemas; prisão inoperante | Em `portaconfig`, ignorar `Porta` que não seja BasePart; em `PrisaoServer`, procurar em `Workspace.PRISAO` (ou mover as celas para a raiz) |
| W-06 | Média | Casa Civil: 1.885 partes soltas num único Model, todas colidíveis | `Workspace.Spawn_Presidente` | `execute_luau`: 1.885 Parts diretas + `Os_Orixas` + 19 SurfaceLights; 0 scripts; 16 `Porta_Elevador` sem script; 94 partes decorativas (tapetes, molduras, quadros) com `CanCollide=true`; 0 partes não colidíveis | Hierarquia impraticável de manter; jogador trava em tapete/moldura; elevadores não funcionam | Agrupar por pavimento/cômodo em Models com PrimaryPart; desligar colisão das decorações; implementar ou remover elevadores |
| W-07 | Baixa | Parte degenerada de 306×~0×~0 no Build-BAC | `Workspace.Base-BAC.Build-BAC.Part` @ (3136,10,3760) | `execute_luau`: size X=306 com Y e Z < 0,05; é o que infla o bounding box do Build-BAC (306×52×113) contra 132×52×96 dos demais | Colisor de espessura ~0 e bounding box inconsistente entre bases | Remover ou dar espessura mínima de 0,2 |
| W-08 | Média | 1.548 partes finas (<0,05) ainda colidindo | Todo o Workspace | `execute_luau`: 1.597 partes com alguma dimensão <0,05; 1.548 com `CanCollide=true` (ex.: `Joalheria.Aladin` 19,1×0,001×10,7; `PLANALTO.Segmento-rua.Part` 36×0,01×0,25; piso das bases 305,5×**0,02**×341) | Z-fighting, colisão imprevisível em quinas e custo de física desnecessário | `CanCollide=false` nas decorativas finas |
| W-09 | Baixa | 724 partes invisíveis ainda colidindo | Todo o Workspace | `execute_luau`: `Transparency>=1` e `CanCollide=true`; por zona: TAF-REC 217, Refeitório 113, bases 64 cada, Build-EB 61, LADO DE FORA 34, BASE-TREINO 26, Cerca-Rec 12; PRISAO 1, Parkour 1 1, segmento-muro 3 | Colisão fantasma e custo; ex.: 16 quadros por bandeira (BASE-TREINO, 42×22×9 @ Y=111), arbustos 3,2³ invisíveis | Revisar caso a caso: `CanCollide=false` onde é decoração |
| W-10 | Baixa | 999 Weld/WeldConstraint com `Part0`/`Part1` nil | TAF-REC 651, Base-BAC/CIE/FE/PE 63 cada, Build-EB 60, Cerca-Rec 36 | `execute_luau`: 999 juntas sem nenhuma das pontas; amostra: WeldConstraints sob `Cerca` (Part ancorada) | Juntas mortas; se algo perder ancoragem, nada segura; sujeira de manutenção | Limpar as juntas órfãs |
| W-11 | Baixa | Botões e teleportador com script placeholder | `Torre 1/2.botao-*.ClickDetector.Script`, `Parkour 1..4`, `Kit-Obby`, `PLANALTO.teleportador.teleporter` | `script_grep "Hello world"`: 8 ocorrências no mundo, todas `print("Hello world!")`; `TorreServer` cria seu próprio `ProximityPrompt` (linhas 30/48), então o ClickDetector é lixo | Dois sistemas concorrentes, confusão e teleporte do Planalto morto | Remover ClickDetectors/scripts mortos; implementar o teleporte |
| W-12 | Baixa | 55 BaseParts soltas na raiz do Workspace (50 nomeadas "Part") | `Workspace` | `execute_luau`: 55 BaseParts na raiz, 50 delas chamadas "Part"; inclui uma laje 901×0,5×20,5 **não ancorada** em (1550,1,4537) e 4 peças 30×~0×~0 a Y≈94 no LADO DE FORA | Organização e um piso não ancorado sujeito à física | Renomear, agrupar e ancorar |
| W-13 | Baixa | `chao_planalto` abandonado 1.723 studs abaixo do mapa | `Workspace.chao_planalto` @ (-799, -1723, 8440), 315×1×694 | `execute_luau`: `Anchored=false`, abaixo de `FallenPartsDestroyHeight` (-500) → será destruído em runtime; `MCP_Test_Marker` ancorado na mesma posição | Geometria morta; marcador de teste esquecido | Remover ou reposicionar sob o Planalto |
| W-14 | Baixa | Truss invisível no Parkour 1 | `Workspace.Parkour 1.Truss` @ (3364,17,5665) | `execute_luau`: `TrussPart` 2×31×2 com `Transparency=1` e `CanCollide=true` | Escada escalável invisível | Tornar visível ou remover |
| W-15 | Baixa | 1.375 de 1.400 Models sem PrimaryPart | Todo o Workspace | `execute_luau`: apenas 25 Models têm PrimaryPart; nenhum caso confirmado de script dependendo de PrimaryPart (portas usam `PivotTo`) | Qualquer código futuro que use `PrimaryPart`/`SetPrimaryPartCFrame` quebra nesses Models | Definir PrimaryPart nos Models que scripts movem |
| W-16 | Baixa | Nomenclatura de portões inconsistente e scripts frágeis | `Base-PE.PORTAO-BAC`, `Base-FE.PORTAO-BAC`, `Base-CIE.PORTAO-CIE` | Os scripts acessam o portão por `script.Parent.Parent.Parent["PORTAO-..."]`; em PE e FE o portão se chama "PORTAO-BAC" | Renomear/mover a hierarquia quebra o script silenciosamente | Renomear por base e trocar o caminho por atributo ou FindFirstChild explícito |
| W-17 | Info | Escala consistente entre as bases de divisão | `Base-PE/CIE/BAC/FE` | `GetBoundingBox`: 306×77×342 idênticos; pisos 305,5×0,02×341; Builds 132×52×96 com 2.448–2.458 partes | Ponto positivo: as bases são réplicas fiéis em escala | Manter |
| W-18 | Info | `CanQuery`/`CanTouch` sem desativação em massa | Todo o Workspace | `execute_luau`: 125 partes com `CanQuery=false`, 267 com `CanTouch=false` (~1% das 23.745), 831 com `CanCollide=false` | Estado saudável; a amostra dos desativados é de meshes pequenos decorativos | Nenhuma ação |
| W-19 | Info | 107 RopeConstraints válidas | `TAF-REC.REC-P1` (84), `Parkour 1` (16), `Parkour 4` (7) | `execute_luau`: 0 attachments nil; 107 com ao menos uma extremidade ancorada | As 42 partes não ancoradas dessas zonas são pranchas de ponte de corda intencionais, não peças caindo | Nenhuma ação (W-01 continua sendo o piso, não as pranchas) |
| W-20 | Info | 161 UnionOperations todas com CollisionFidelity Default | Todo o Workspace | `execute_luau`: `Default=161` | Sem caso de `PreciseConvexDecomposition` para encarecer colisão | Nenhuma ação |

## Inventário revisado

### Snapshot
- Scripts do Workspace: **89 instâncias**, **24 fontes únicas**.
- Gravados em `game-source/Workspace/`: **22 fontes** (21 arquivos novos + `LADO DE FORA/PLANALTO/Flag/AnimatedFlag/Animate.lua`, que já existia no repositório).
  - `segmento-muro/Portao-base/botao-porta/ProximityPrompt/Script.lua`
  - `segmento-muro/Part.lua`
  - `BASE-TREINO/botao/ProximityPrompt/Script.lua`
  - `Scanner/view/Script.lua`
  - `LADO DE FORA/PLANALTO/teleportador/teleporter.lua`
  - `Build-EB/Armario-armario/Part.lua`
  - `Build-EB/Armario-armario/Lockers/Locker/PROMPT/ProximityPrompt/LocalScript.lua`
  - `Refeitório/Edvaldo/Head/Script.lua`
  - `Base-{PE,CIE,BAC,FE}/Union.lua`, `Base-{PE,CIE,BAC,FE}/Part.lua`, `Base-{PE,CIE,BAC,FE}/botao/ProximityPrompt/Script.lua`
  - `Base-CIE/Build-CIE/Model/Part.lua`
- **Não copiadas (com motivo):** `Refeitório.Edvaldo.Animate` (15.630 caracteres, Animate R6 stock do Roblox) e `HD Admin.Core.Loader` (pacote de terceiros).

### Instâncias inspecionadas
- Workspace: 95 filhos diretos, 23.745 BaseParts, 1.400 Models, 31 SpawnLocations, 127 Seats, 42 ProximityPrompts, 7 ClickDetectors, 107 RopeConstraints, 161 UnionOperations.

| Zona | Filhos diretos | Descendentes | BaseParts | Modelos¹ | Scripts | Spawns | Prompts |
|---|---|---|---|---|---|---|---|
| LADO DE FORA | 208 | 7.152 | 6.253 | 308 | 3 | 3 | 12 |
| Build-EB | 153 | 5.010 | 2.631 | 160 | 18 | 8 | 8 |
| Base-BAC | 90 | 4.891 | 2.540 | 132 | 13 | 5 | 5 |
| Base-CIE | 36 | 4.911 | 2.553 | 136 | 14 | 5 | 5 |
| Base-FE | 92 | 4.890 | 2.539 | 132 | 13 | 5 | 5 |
| Base-PE | 92 | 4.891 | 2.540 | 132 | 13 | 5 | 5 |
| BASE-TREINO | 27 | 283 | 265 | 6 | 2 | 0 | 1 |
| PRISAO | 145 | 476 | 416 | 10 | 0 | 0 | 0 |
| Refeitório | 47 | 369 | 273 | 27 | 2 | 0 | 0 |
| Scanner | 5 | 7 | 5 | 1 | 1 | 0 | 0 |
| Spawn_Presidente | 1.886 | 1.956 | 1.936 | 2 | 0 | 0 | 0 |
| TAF-REC | 12 | 2.993 | 918 | 263 | 0 | 0 | 0 |
| ZONA-REC-NEW | 18 | 339 | 308 | 29 | 0 | 0 | 0 |
| fila | 67 | 67 | 67 | 1 | 0 | 0 | 0 |
| STS-REC | 19 | 19 | 19 | 1 | 0 | 0 | 0 |
| Cerca-Rec | 12 | 120 | 24 | 13 | 0 | 0 | 0 |
| REC-TAF | 3 | 3 | 0 | 0 | 0 | 0 | 0 |
| Torre 1 / Torre 2 | 36 / 41 | 41 / 46 | 36 / 41 | 1 / 1 | 1 / 1 | 0 | 0 |
| Parkour 1–4 | 64/50/57/45 | 148/83/97/92 | 64/64/72/60 | 1/15/21/2 | 1 cada | 0 | 0 |
| Kit-Obby | 4 | 9 | 4 | 1 | 1 | 0 | 0 |
| Viagem Rapida | 9 | 13 | 9 | 0 | 0 | 0 | 0 |
| ThreeDTextObject | 15 | 15 | 14 | 1 | 0 | 0 | 0 |

¹ Inclui a própria zona quando ela é Model.

### Subzonas conferidas
- **Bases militares:** `Build-EB`, `Base-BAC`, `Base-CIE`, `Base-FE`, `Base-PE`, `BASE-TREINO`; portões `PORTAO-BAC` (PE/FE/BAC), `PORTAO-CIE`, `PORTAO-TREINO` (todos com `Aberto` e `Sound`); 5 scripts de portão distintos.
- **LADO DE FORA:** 198 Models + 7 Parts + 3 SpawnLocations; `Joalheria` (163 filhos, 683 descendentes), 2× `BankBuild` (57 filhos cada, 8 `CaixaEletronico` no total), `Kali` (21 filhos), `PLANALTO` (52 filhos, 120 descendentes).
- **Presidência/Casa Civil:** `Spawn_Presidente` + pastas `Pavimento_CasaCivil`, `Pavimento_Saloes`, `Pavimento_Gabinete`, `Estrutura`, `Terreo`, `Circulacao` (todas vazias), `Mobiliario` e `Iluminacao` (só subpastas vazias), `Exterior` (4 partes).
- **PRISAO:** `Cela1..8` presentes, cada uma com `Porta` (UnionOperation); 145 filhos diretos na raiz da prisão.
- **Viagem Rapida:** 9 Parts (`PORTÃO`, `BASE-EB`, `ZONA-RECRUTAMENTO`, `ZONA-TREINO`, `PERCURSOS`, `PE_BASE`, `CIE_BASE`, `FE_BASE`, `BAC_BASE`) com `ExclusiveTeam` apenas nos 4 das divisões.
- **Refeitório/Edvaldo, Scanner, torres, parkour, segmento-muro** conferidos por árvore e propriedades.

### Documentos do vault revisados
[[Mundo]] · [[Portas e Interações do Mundo]] · [[Mapa do Projeto]] · [[Regras]] · [[Estados]]

## Erros na documentação existente

- **[[Mundo]] (tabela "Zonas do mapa" e "Observações estruturais")** diz que as pastas `Pavimento_*`, `Estrutura`, `Circulacao` e `Terreo` "estão vazias no Edit" e que os modelos de mobiliário/iluminação "existem apenas como pastas vazias homônimas". As pastas de fato estão vazias, mas a frase induz a concluir que o interior da Casa Civil não existe: há **1.885 partes diretas + 19 SurfaceLights** sob `Workspace.Spawn_Presidente` (além de `Os_Orixas`). Correção sugerida: "as pastas de pavimento estão vazias; a geometria do palácio está toda plana sob `Spawn_Presidente`".
- **[[Mundo]] (tabela "Spawns por time") e [[Regras]] ("Spawns")** listam 5 SpawnLocations por base de divisão sem mencionar que **1 de cada 5** (em PE, CIE, BAC e FE) tem `TeamColor = Black`, que não corresponde a nenhum time. Correção: anotar o spawn órfão em cada base.
- **[[Portas e Interações do Mundo]] ("Torres/Parkour")**: a afirmação de que "botões de torre usam ProximityPrompt próprio do TorreServer" está **correta** (`TorreServer` cria o prompt em runtime), mas o documento não registra que os `ClickDetector` + scripts `print("Hello world!")` das torres/parkour/Kit-Obby continuam no mundo como código morto. Sugestão: acrescentar essa nota.
- **[[Mapa do Projeto]] ("Números gerais")**: confirmados exatamente `23.745` BaseParts, `42` não ancoradas, `127` Seats, `89` scripts no Workspace e `LADO DE FORA (208 filhos)`. Sem erro.

## Perguntas em aberto

1. O palácio/Casa Civil deve ser jogável (há plano de teleporte) ou é peça decorativa? Hoje ninguém entra.
2. As 4 SpawnLocations pretas foram intencionais (spawn de visitante/preso/estafe) ou são cópias com a cor errada?
3. O piso do TAF-REC deveria ser ancorado, ou a ideia é ser um piso físico?
4. `chao_planalto` deveria estar sob o Planalto (foi movido por engano)? Ele está a -1.723 studs.
5. As pontes de corda (REC-P1/Parkour 1/4) devem balançar ou deveriam ser fixas?
6. `Pavimento_*` são pastas reservadas para uma futura reorganização da Casa Civil?
7. O TAF-REC e o `REC-P1` são a mesma instalação de recrutamento (o `REC-P1` tem 84 RopeConstraints dentro do `TAF-REC`)?

## Links

[[Home]] · [[Equipe de Revisão]] · [[Manual da Revisão]] · [[Mundo]] · [[Portas e Interações do Mundo]] · [[Mapa do Projeto]] · [[Regras]] · [[Estados]]
