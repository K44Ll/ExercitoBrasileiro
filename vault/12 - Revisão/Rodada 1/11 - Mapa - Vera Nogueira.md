---
tags: [revisao, rodada-1, mapa]
status: concluido
---

# Mapa - Vera Nogueira

## Resumo

O Workspace tem **38.116 descendentes e 23.745 BaseParts** distribuídos por ~24 zonas macro, com piso contínuo e `StreamingEnabled = true`. O macro-layout funciona, mas a "cidade" e o "quartel" vivem em escalas e hierarquias diferentes, e há anomalias concretas: o **Kit-Obby está enterrado** sob o piso, **4 SpawnLocations não correspondem a nenhum time**, o **portão da muralha nunca abre** (caminho `nil`) e o **`chao_planalto` está solto a mais de 1 km do mapa**. A Casa Civil existe como 1.885 partes soltas dentro de `Spawn_Presidente` enquanto as pastas de pavimento/mobiliário/iluminação estão vazias. Não houve playtest e nada foi editado no jogo.

## Findings

| ID | Gravidade | Título | Local | Evidência | Impacto | Correção proposta |
|----|-----------|--------|-------|-----------|---------|-------------------|
| M-01 | Alta | 4 SpawnLocations com cor `Black`, que não corresponde a nenhum time | `Base-BAC.Build-BAC.SpawnLocation` (3188,3,3800) · `Base-PE.Build-BPE` (2709,3,3800) · `Base-CIE.Build-CIE` (3085,3,4616) · `Base-FE.Build-BFE` (2606,3,4616) | Times existentes: BAC = `Really black`, PE = `Deep blue`, CIE = `Lily white`, FE = `Maroon`; nenhum time usa `Black`. Todas as 4 têm `Neutral=false`, `Enabled=true` | Inferido: spawn órfão — jogador da divisão pode nascer no lugar errado ou não usar esse spawn; hoje cada base tem 4 spawns válidos + 1 inválido | Reatribuir `TeamColor` ao time da base (ou `Neutral=true`/`Enabled=false`) e validar em playtest |
| M-02 | Alta | Kit-Obby inteiro enterrado sob o piso | `Workspace.Kit-Obby` (2949,-4,5602) | As 4 partes têm centro abaixo de y=0 (bbox y = -9..-4); o piso do jogo está em y≈1,5. Botão do obby em (2945,-4,5596) | Percurso e botão inacessíveis/invisíveis; conteúdo morto | Elevar ~+14 studs até o nível do piso e revisar o encaixe com o Parkour 4 (171 studs de vão) |
| M-03 | Alta | Portão da muralha inoperante: script aponta para `Workspace["Portao-base"]` (nil) | `Workspace.segmento-muro.Portao-base.botao-porta.ProximityPrompt.Script`, linha 2 | `local porta = game.Workspace["Portao-base"].Portao.Basepart`; o modelo real é `Workspace.segmento-muro.Portao-base` (com `Portao.Basepart`, `aberto`, `Sound`). A `fila` (z 5212..5215) termina exatamente no portão (z 5213) | O portão principal do quartel nunca abre; o fluxo fila → quartel fica bloqueado nesse ponto (já registrado em [[Regras]], mas é um problema de mapa) | Trocar o caminho por `workspace["segmento-muro"]["Portao-base"]` e corrigir a comparação `"[Cb] Cabo"` → `"[Cb]"` |
| M-04 | Alta | `chao_planalto` solto, não ancorado e deslocado para (-799,-1723,8440) | `Workspace.chao_planalto` (Part 315x1x694, Marble) | `Anchored=false`; posição a >1 km de qualquer zona e abaixo de y=0; não há outro objeto por perto | Cai para sempre (física eterna) e é lixo visual/físico; não serve ao Planalto, que fica em (33,48,5636) | Reancorar e reposicionar no Planalto ou remover |
| M-05 | Média | Base-FE rotulada como "C.I.E." e `PORTAO-BAC` repetido em FE e PE | `Base-FE.botao` (2608,7,4315) · `Base-FE.Build-BFE.ThreeDTextObject` "B.F.E." | Prompt do portão da FE: `obj=C.I.E.`; o script da FE usa `script.Parent.Parent.Parent["PORTAO-BAC"]`; a PE também usa `PORTAO-BAC`; só a CIE usa `PORTAO-CIE` | Nomes não dizem a que base pertencem; erro de copy-paste confunde jogador e manutenção | Renomear para `PORTAO-BPE`/`PORTAO-BFE` e corrigir o `ObjectText` para "B.F.E." |
| M-06 | Média | Base-BAC e Base-PE são a mesma construção (99,6% idênticas) | `Workspace.Base-BAC` × `Workspace.Base-PE` | Assinatura de 2.540 partes: 2.530 iguais (99,6%). FE×CIE: 0,9%. Build-EB×bases: 0% | Manutenção duplicada e zero identidade visual entre BAC e PE; correção em uma não vai para a outra | Transformar em template único (Package) com variantes por divisão |
| M-07 | Média | 1.597 partes com alguma dimensão < 0,05 (6,7% de todas) | Workspace inteiro | Ex.: `Workspace.Part @(2636,1,5223) size=(1945,0,20)`; muros `(0,0,2048)`; 344 em LADO DE FORA, 421 em TAF-REC, 64 por base, 148 em BASE-TREINO, 204 em ZONA-REC-NEW | Colisão imprevisível, z-fighting, partes "invisíveis"; ruas em y=1 ficam embutidas na laje (topo y=1,5) | Dar espessura mínima (0,5–1) e elevar ruas 0,05–0,1 acima do piso; apagar planos decorativos que não colidem |
| M-08 | Média | Casa Civil: pastas vazias e 1.885 partes soltas em `Spawn_Presidente` | `Workspace.Pavimento_CasaCivil`, `Pavimento_Saloes`, `Pavimento_Gabinete`, `Estrutura`, `Circulacao`, `Terreo`, `Mobiliario.*`, `Iluminacao.*` | Todas com 0 descendentes; `Spawn_Presidente` tem 1.956 descendentes (1.936 Parts) com nomes descritivos (`Parede_Gabinete_Interna`, `Tapete_Salao_Nobre`, `Mesa_Presidencial`, `Retrato_Presidente` x16) | A hierarquia não corresponde à organização documentada; difícil achar e editar qualquer peça | Mover as partes para as pastas por pavimento ou apagar as pastas vazias e documentar a estrutura real |
| M-09 | Média | Palácio/Casa Civil isolado a 1.491 studs da zona mais próxima e fora do perímetro murado | `Workspace.Spawn_Presidente` (-274,50,5516) | Vizinho mais próximo: `fila` a 1.491 studs; borda oeste do piso em x≈-487 e o palácio chega a x=-499 | Jogador não encontra a Casa Civil; 12 studs do prédio ficam além da laje | Integrar ao fluxo (ligação viária/sinalização) e alinhar dentro do piso |
| M-10 | Média | Perímetro sem muro na borda oeste | Raiz do Workspace, laje em x≈-487 | Muros contínuos existem em z=3706, z=5754 e x=3609; não encontrei muro/valla contínua na borda oeste | Risco de jogador cair do mapa a oeste | Fechar o perímetro oeste (muro, cerca ou barreira invisível) |
| M-11 | Média | `REC-TAF` é uma pasta de pastas vazias | `Workspace.REC-TAF` → `REC-F1`, `REC-F2`, `REC-F3` | 3 filhos, todos Folder com 0 descendentes | Área fantasma; os modelos reais de TAF (REC-P1/P2/T) estão em `Workspace["TAF-REC"]` | Preencher ou remover e corrigir a documentação |
| M-12 | Média | TAF-REC com buracos de piso na amostragem | `Workspace.TAF-REC` | Grade 12×12: 12/144 amostras (8%) sem piso; as demais 22 zonas deram 0% | Pode ser intencional (pista de obstáculos), mas se não for, é queda | Verificar em playtest; se não for intencional, fechar com piso ou rede de proteção |
| M-13 | Média | Barreira letal e porta da base com espessura 0 e script sem guarda de `plr` | `Base-*.Part` (2730,6,4100) size (6,7,0) + `Base-*.Union` no mesmo ponto | `Part.Script`: `if plr.Team ~= teams["[PE] Polícia do Exército"] then char.Humanoid.Health = 0`; `Union.Script`: mesmo padrão | Espessura 0 pode falhar em Touched/colisão (inferido); `plr` nil gera erro com NPC/personagem sem jogador | Espessura ≥ 0,5 e `if plr and plr.Team ...`; considerar `Touched` em volume real |
| M-14 | Baixa | Porta de gamepass permanentemente invisível | `Workspace.segmento-muro.Part` (1404,6,4996) size (1,8,7) + `Part.Script` | O script faz `part.Transparency = 1` ao abrir **e** ao fechar (`CanCollide` é o que alterna) | Jogador não vê que existe uma porta ali; só descobre ao esbarrar | Restaurar `Transparency = 0` (ou material visível) ao fechar; manter feedback |
| M-15 | Baixa | `MCP_Test_Marker` esquecido em (-799,-1721,8440) | Raiz do Workspace | Part 2×2×2 ancorada, longe de tudo | Lixo de teste no DataModel | Remover |
| M-16 | Baixa | 55 partes soltas na raiz do Workspace, todas chamadas "Part" | Raiz do Workspace | 55 BaseParts (muros, ruas, lajes), 2 não ancoradas, além de `Baseplate` 512×512 em (0,-10,0) e `Terrain` em torno do origem | Hierarquia ilegível; não dá para saber o que é piso, muro ou rua sem inspecionar cada uma | Agrupar em pastas (`Perimetro`, `Ruas`, `Pisos`) e renomear |
| M-17 | Baixa | Nomes genéricos em massa | Workspace | 2.454 partes chamadas "Part" por base; LADO DE FORA: 142 "Segmento-rua", 22 "Model", 12 "Predio 1", 8 "Predio 1.5", 4 "Predio 5"; PRISAO usa nomes descritivos (bom contraste) | Sem convenção de nomes, busca e manutenção ficam caras | Convenção `<Zona>_<Tipo>_<NN>`; renomear os modelos de prédio por identificador |
| M-18 | Baixa | 264 pares de duplicatas exatas por base (folhagem sobreposta) | Base-BAC/PE/CIE/FE, ex.: `Leaves @(3189,4,3871)` 1,1×1,1×1,1 repetido | Coincidência de posição+tamanho; exemplos observados são todos "Leaves" | Z-fighting e peso desnecessário | Deduplicar a vegetação (agrupar em um único modelo otimizado) |
| M-19 | Baixa | Paleta de materiais inconsistente entre zonas | Workspace | Base-BAC: Grass=1280, Plastic=489, Brick=448 · BASE-TREINO: Wood=120, Asphalt=117 · PRISAO: DiamondPlate=266, Metal=86 · Refeitório: Plastic=122, Metal=120 | Estilo "colcha de retalhos": base militar com material de grama, treino de madeira etc. | Definir paleta por tipo de zona (militar = Concrete/Metal, cidade = Brick/Wood, prisão = DiamondPlate) |
| M-20 | Baixa | `Workspace.FE_BASE` órfã | (2609,3,4144), Part 6×1×6 ForceField + `ExclusiveTeam` = `[FE] Forças Especiais` | Duplica a lógica de destino que existe em `Workspace["Viagem Rapida"].FE_BASE` (2649,3,4598) | Confusão sobre qual é o destino real | Remover ou repontar a lógica para ela |
| M-21 | Baixa | Pacotes de terceiros dentro do Workspace | `Workspace.HD Admin`, `Workspace.TopbarPlus` | HD Admin: 9 descendentes, 6 scripts; TopbarPlus: 25 descendentes, 21 ModuleScripts | Polui a hierarquia do mapa e o streaming | Mover para `ServerScriptService`/`ReplicatedStorage` conforme o pacote |
| M-22 | Baixa | Base de divisão (~305×341) é ~3× o QG central EB (~94×129) | Build-EB × Base-* | Span das posições em mundo: bases 305×341; Build-EB 94×129 | Hierarquia de escala invertida: o quartel-general parece menor que as bases de divisão | Decidir a hierarquia visual (QG maior ou bases mais compactas) |
| M-23 | Info | Números do mapa | Workspace | 31 SpawnLocations, 48 POIs (41 ProximityPrompts + 7 ClickDetectors), 9 pontos de Viagem Rápida, 8 CaixaEletronico, StreamingEnabled=true | Contexto quantitativo para as próximas rodadas | Nenhuma ação |
| M-24 | Info | Joalheria: 10 prompts "Roubar" no mapa com sistema inativo | `LADO DE FORA.Joalheria` | Prompts em `JoiasStand.promptPart` (854–868, y=4); heist trava em `WaitForChild` segundo [[Heist Joalheria]] | O POI existe e chama o jogador, mas a mecânica não responde | Alinhar: reativar o heist ou desligar os prompts |

## Inventário por zona

> Coordenadas = pivô do modelo (mundo). Tamanhos = span das posições das partes, em studs. "Desc." = descendentes.

| Zona | Instância | Centro (x,y,z) | Tamanho aprox. | Desc. | Papel / estado |
|---|---|---|---|---|---|
| Cidade / exterior | `Workspace.LADO DE FORA` | bbox (-177..1135, 0..111, 4112..5686) | ~1.312 × 1.574 | 7.152 | 208 filhos diretos, 308 Models, 5.908 Parts, 133 Unions, 311 Decals, 61 Sounds; 142 Segmentos de rua, 12 Predio 1, 8 Predio 1.5, 2 BankBuild, Joalheria, Kali, Planalto |
| Base central EB | `Workspace.Build-EB` | (3409,27,5138) | 94 × 129 | 5.010 | QG central; 8 Spawns (PR/GD/OF), 8 armários, fardamento, 3 tapetes |
| Base BAC | `Workspace.Base-BAC` | (3136,40,3931) | 305 × 341 | 4.891 | Base de Comandos; 5 Spawns (4 válidos), portão, 4 armários |
| Base PE | `Workspace.Base-PE` | (2657,40,3931) | 305 × 341 | 4.891 | Cópia 99,6% da BAC; 5 Spawns (4 válidos), portão, 4 armários; 101 studs da PRISAO |
| Base CIE | `Workspace.Base-CIE` | (3137,40,4485) | 305 × 341 | 4.911 | Base de Inteligência; 5 Spawns (4 válidos), portão, 4 armários |
| Base FE | `Workspace.Base-FE` | (2658,40,4486) | 305 × 341 | 4.890 | Base de Forças Especiais; 5 Spawns (4 válidos), portão rotulado errado, 4 armários |
| Base de treino | `Workspace.BASE-TREINO` | (3115,65,4886) | 346 × 323 | 283 | Portão OF+, 2 palcos, bandeira; 148 partes finas |
| Prisão | `Workspace.PRISAO` | (2353,10,4030) | 240 × 98 | 476 | 8 celas (`Cela1..8`) + mobiliário nomeado, 24 PointLights; sem scripts próprios |
| Refeitório | `Workspace.Refeitório` | (1842,9,4886) | 80 × 87 | 369 | NPC Edvaldo, 8 mesas, 16 cadeiras, 112 Seats |
| Fila | `Workspace.fila` | (1333,1,5213) | 129 × 3 | 67 | Corredor da fila até o portão da muralha |
| Zona de recrutamento | `Workspace.ZONA-REC-NEW` | (1877,13,5363) | 428 × 261 | 339 | Paredes, piso, placas "Zona de Recrutamento" |
| Área TAF | `Workspace.TAF-REC` | (2529,57,5409) | 830 × 350 | 2.993 | Pistas REC-P1/P2/T, 84 RopeConstraints, 651 WeldConstraints, 21 partes não ancoradas (pontes de corda) |
| STS | `Workspace.STS-REC` | (1492,1,5236) | 30 × 30 | 19 | 19 partes |
| Cerca de recrutamento | `Workspace.Cerca-Rec` | (1462,5,5262) | ~104 compr. × 8 alt. | 120 | 12 modelos de cerca |
| Scanner | `Workspace.Scanner` | (1470,7,5204) | 12 × 11 | 7 | 5 partes + Script + Sound |
| Kit-Obby | `Workspace.Kit-Obby` | (2949,-4,5602) | 16 × 28 | 9 | **enterrado** (M-02) |
| Torre 1 / Torre 2 | `Workspace.Torre 1` / `Torre 2` | (3395,57,5302) / (3399,57,5356) | 48×26 / 49×27 | 41 / 46 | Percursos verticais (até y=111), botão + placa |
| Parkour 1–4 | `Workspace.Parkour 1..4` | (3358,17,5586) · (3301,2,5577) · (3214,15,5551) · (3151,25,5589) | 37×169 · 32×147 · 35×96 · 33×173 | 148 · 83 · 97 · 92 | Pontes de corda (RopeConstraints 16 / 0 / 0 / 7) |
| Muralha | `Workspace.segmento-muro` | (1404,5,4730) | 3 × 1.137 | 49 | Portão (quebrado), porta gamepass (invisível) |
| Palácio / Casa Civil | `Workspace.Spawn_Presidente` | (-274,50,5516) | 450 × 222 | 1.956 | Prédio detalhado, sem pastas de interior (M-08) |
| Terrain / Baseplate | `Workspace.Terrain` / `Baseplate` | (0,0,0) / (0,-10,0) | 2.044×252×2.044 / 512×20×512 | — | Sobras do template, fora da área jogável |

## Anomalias transversais

### Layout e fluxo de jogador
- **Eixo natural:** cidade (x ≈ -177..1135) → fila/portão (x ≈ 1.269..1.469) → recrutamento (x 1.663..2.091) → TAF (x 2.114..2.944) → complexo militar (x 2.505..3.456). O eixo oeste→leste é coerente e legível.
- **Quebras de fluxo:** portão da muralha inoperante (M-03) fica no fim da fila; Kit-Obby enterrado (M-02); Casa Civil fora do perímetro e isolada (M-09); `REC-TAF` vazia (M-11).
- **Boa vizinhança (registro positivo):** a PRISAO fica a 101 studs da Base-PE (polícia do exército) — faz sentido funcional; as bases formam uma grade regular (vãos de 173 a 555); a BASE-TREINO fica a 68–70 studs do Build-EB e da Base-CIE.
- **Leitura geral do fluxo:** as 4 bases de divisão ficam ao sul do QG, os percursos ao norte, o treino no meio-leste. A leitura macro é boa.

### Colisões e física
- Nenhuma parte isolada no ar: as 94–105 por base e as 79 do Build-EB sem suporte vertical estão todas encostadas em parede/teto. O problema de física não é decoração flutuante.
- 1.597 partes com dimensão < 0,05 (M-07), incluindo muros e ruas de espessura zero.
- 2 partes não ancoradas na raiz (`chao_planalto` e uma rua 901×0×20 em (1550,1,4537)) + pontes de corda não ancoradas em TAF-REC (21), Parkour 1 (11) e Parkour 4 (7) — as pontes de corda são provavelmente intencionais (RopeConstraints), mas devem ser verificadas.
- 831 partes `CanCollide=false`, 267 `CanTouch=false`, 125 `CanQuery=false` — nada alarmante, mas há 125 partes fora de raycast.

### Partes soltas / flutuantes / enterradas
- **Enterradas:** Kit-Obby inteiro (4 partes abaixo de y=0).
- **Soltas:** `MCP_Test_Marker` e `chao_planalto` em (-799,-1721..-1723,8440) (M-04, M-15).
- **Flutuantes decorativas:** 94–105 por base e 79 no Build-EB sem suporte vertical, mas todas encostadas em outra parte (muros, tetos); não achei parte isolada no ar.
- **Fora do mapa:** Terrain e Baseplate no origem (0,0,0), longe do jogo (3000,5000).

### Escalas inconsistentes
- Bases de divisão 305×341 × QG central 94×129 (M-22).
- Torres chegam a y=111, mais altas que qualquer prédio (QG y≈49) — aceitável para desafios verticais, mas domina a silhueta.
- TAF-REC ocupa 830×350 studs, maior que qualquer base — coerente com pista de obstáculos.
- Palácio 450×222 (grande) mas isolado.

### Assets ausentes que deixam áreas vazias
- 19 pastas vazias: `Pavimento_*` (4), `Mobiliario.*` (4), `Iluminacao.*` (4), `Estrutura`, `Circulacao`, `Terreo`, `REC-TAF.REC-F1/F2/F3` (3), `ACS_WorkSpace.Client/Server`.
- `Workspace.Exterior` tem só 4 Parts.
- O palácio tem conteúdo (1.885 partes) mas sem interior organizado.

### Spawns e pontos de interesse
- 31 SpawnLocations: 3 civis (LADO DE FORA), 8 no Build-EB (2 PR, 4 GD, 2 OF), 5 por base de divisão. 4 delas sem time (M-01).
- 48 POIs: 41 ProximityPrompts (10 na Joalheria, 1 na Kali, 8 armários no EB, 4 armários + 1 portão por base, 1 no portão da muralha, 1 no treino) e 7 ClickDetectors (Torre 1/2, Parkour 1–4, Kit-Obby).
- 9 pontos de Viagem Rápida (6×1×6), todos no mesmo molde, com `ExclusiveTeam` em 4.

### Naming e hierarquia
- Raiz com 55 "Part" soltas + `MCP_Test_Marker` + `Baseplate` + `Terrain` + `Camera`.
- 2.454 "Part" por base; 142 "Segmento-rua"; 22 "Model".
- Nomes descritivos e bons em PRISAO e no interior de Spawn_Presidente (contraste).
- Pacotes de terceiros no Workspace (M-21).

### Duplicação entre bases
- BAC = PE (99,6%); FE e CIE são desenhos próprios; Build-EB não é cópia de nenhuma base.
- 264 pares de duplicatas exatas por base (folhagem).
- Na cidade: 12 "Predio 1", 8 "Predio 1.5", 22 "Model", 2 BankBuild, 2 FN FAL.

## Plano de melhorias priorizado

> Apliquei a skill `brainstorming` antes de propor este plano. Como subagente não tenho o dono do jogo para responder perguntas, então mantive as decisões em aberto na seção "Perguntas em aberto" e escolhi o caminho mais seguro.

### Abordagens consideradas
| Abordagem | O que faz | Trade-off | Veredito |
|---|---|---|---|
| A. Cirúrgica | Só corrige anomalias (M-01..M-04) e renomeia o que dói | Baixo risco, baixo ganho de experiência; não resolve hierarquia | Fazer **agora** |
| B. Modular | Consolida as bases em template + variantes, organiza pastas, padroniza nomes e materiais | Médio risco (mexe em muita coisa), ganho estrutural grande | Fazer **depois da A** |
| C. Redesenho do macro-layout | Reposiciona palácio/refeitório/recrutamento, refaz perímetro, redesenha eixos | Alto custo e alto risco sem playtest para validar | Só depois de um playtest com jogadores |

**Recomendação:** A agora (P0), B em seguida (P1–P2), C avaliado com playtest (P3).

### P0 — Correções que destravam o mapa (Alta)
1. **M-03** Portão da muralha: corrigir o caminho para `workspace["segmento-muro"]["Portao-base"]` e a comparação de patente do Cabo.
2. **M-01** Spawns pretos: definir o time correto nos 4 SpawnLocations.
3. **M-02** Kit-Obby: subir para o nível do piso.
4. **M-04 / M-15** Limpar `chao_planalto` e `MCP_Test_Marker`.
5. **M-13** Guarda `plr` e espessura mínima na barreira/porta da base.

### P1 — Organização e colisão (Média)
6. **M-07** Espessura mínima para ruas/muros e elevar ruas embutidas.
7. **M-16 / M-17** Agrupar a raiz em pastas e padronizar nomes; renomear `PORTAO-*`.
8. **M-05** Corrigir rótulos e nomes de portão (FE/PE).
9. **M-08 / M-11** Preencher ou remover pastas vazias (Casa Civil, REC-TAF, ACS_WorkSpace, Mobiliario/Iluminacao).
10. **M-10** Fechar o perímetro oeste.
11. **M-14** Devolver visibilidade à porta de gamepass.

### P2 — Legibilidade e identidade (Média/Baixa)
12. **M-06** Template único de base com variantes por divisão (cores, brasão, placa).
13. **M-19** Paleta de materiais por tipo de zona.
14. **M-22** Decidir a hierarquia de escala QG × bases.
15. **M-09** Sinalização/ligação para a Casa Civil.
16. **M-20 / M-21** Limpar órfãos e pacotes de terceiros.

### P3 — Polimento (Baixa)
17. **M-18** Deduplicar folhagem.
18. **M-12** Validar os buracos do TAF em playtest.
19. **M-24** Alinhar Joalheria (prompts × sistema inativo).
20. Limpeza de Terrain/Baseplate do template.

## Referências visuais (browser)

Buscas feitas com o navegador real (MCP `browse`), lendo páginas de referência:

| Referência | Link | Impressão para o mapa |
|---|---|---|
| Quartel-General do Exército (QGEx / Forte Caxias) | https://pt.wikipedia.org/wiki/Quartel-General_do_Ex%C3%A9rcito | Sede em Brasília, projeto de Oscar Niemeyer (1969–1974), 117 mil m², Setor Militar Urbano. Sugere que o QG central do jogo deveria ser o edifício **monumental** (bandeira, praça de armas, entrada simbólica), não o menor prédio do conjunto. |
| Academia Militar das Agulhas Negras (AMAN) | https://pt.wikipedia.org/wiki/Academia_Militar_das_Agulhas_Negras | Campus-escola em Resende, com alojamentos e pátio de formatura. Referência direta para `BASE-TREINO`/TAF: pátio central, alojamentos, pista de aptidão física. |
| Centro de Inteligência do Exército (CiEx) | https://pt.wikipedia.org/wiki/Centro_de_Intelig%C3%AAncia_do_Ex%C3%A9rcito | Unidade de inteligência desde 1967. Para a Base-CIE: prédio discreto, sem signage chamativo, acesso controlado. |
| Comando de Operações Especiais (COpEsp) | https://pt.wikipedia.org/wiki/Comando_de_Opera%C3%A7%C3%B5es_Especiais | Brigada de elite em Goiânia (1º BFEsp + 1º BAC). FE e BAC deveriam compartilhar vocabulário visual de elite (preto/vermelho, pouca ornamentação, treino pesado), distintos das bases comuns. |
| Polícia do Exército (Brasil) | https://pt.wikipedia.org/wiki/Pol%C3%ADcia_do_Ex%C3%A9rcito_(Brasil) | Polícia interna das guarnições, criada em 1944, com batalhão em Brasília. Justifica PRISAO próxima da Base-PE (hoje 101 studs) e um desenho de cadeia militar, não de cadeia comum. |
| Palácio do Planalto | https://pt.wikipedia.org/wiki/Pal%C3%A1cio_do_Planalto | Obra de Niemeyer/Cardozo, abriga a Casa Civil. A Casa Civil do jogo deveria ser um **edifício de trabalho** (gabinete, salões, rampas, vidro), não uma casca; hoje ela tem interior detalhado mas fora das pastas certas. |

## Inventário revisado

- **Scripts lidos:** 9
  - `Workspace.Base-BAC.botao.ProximityPrompt.Script`
  - `Workspace.Base-CIE.botao.ProximityPrompt.Script`
  - `Workspace.Base-FE.botao.ProximityPrompt.Script`
  - `Workspace.Base-PE.botao.ProximityPrompt.Script`
  - `Workspace.Base-PE.Part.Script` (filho da Part letal em (2730,6,4100))
  - `Workspace.Base-PE.Union.Script` (porta da base)
  - `Workspace.Base-PE.Build-BPE.Armario-armario.Part.Script` (representante; 4 cópias por base)
  - `Workspace.segmento-muro.Portao-base.botao-porta.ProximityPrompt.Script`
  - `Workspace.segmento-muro.Part.Script`
- **Instâncias inspecionadas:** Workspace inteiro (38.116 descendentes; 23.745 BaseParts), 24 zonas macro, 31 SpawnLocations, 48 POIs, 9 pontos de Viagem Rápida, 8 times, 2 modelos BankBuild (8 CaixaEletronico).
- **Consultas:** árvore do DataModel (Edit), inspeção de instâncias, `execute_luau` só com leitura (contagens, bounding boxes, raycasts, sobreposição de bounding boxes, assinaturas de duplicação, materiais).
- **Documentos do vault revisados:** [[Manual da Revisão]], [[Equipe de Revisão]], [[Brief de Análise]], [[Regras]], [[Mundo]].
- **Snapshot gravado em:** não executado nesta rodada. O brief desta tarefa limita a escrita a dois arquivos de relatório; a regra do usuário prevalece sobre a seção de snapshot do manual. O estado do jogo não foi alterado.

## Erros na documentação existente

1. **[[Regras]] — "Treinamento" (linha 74):** diz que `Workspace["REC-TAF"]` (REC-F1/F2/F3) compõe o complexo de recrutamento/TAF. Na verdade `REC-TAF` contém 3 subpastas **vazias**; os modelos de TAF (`REC-P1`, `REC-P2`, `REC-T`) estão em `Workspace["TAF-REC"]`. Correção: citar TAF-REC como o complexo real e registrar REC-TAF como pasta vazia.
2. **[[Mundo]] — tabela de zonas:** registra `Kit-Obby (2949, -4, 5602)` mas não sinaliza que o Y=-4 significa **enterrado** sob o piso (M-02). O dado está certo; falta a interpretação.
3. **[[Mundo]] / [[Regras]] — spawns:** dizem "cada time nasce no seu próprio conjunto de SpawnLocation", mas omitem os 4 SpawnLocations com cor `Black` sem time (M-01).
4. **[[Regras]] — "Porta com Gamepass":** "funciona". A colisão funciona, mas a porta fica permanentemente invisível (`Transparency = 1` ao abrir e ao fechar), então falta o feedback visual (M-14).

## Perguntas em aberto

1. O **Kit-Obby** era para ser subterrâneo (porão/bunker) ou é um erro de posicionamento?
2. O **Palácio/Casa Civil** fica mesmo a 1,5 mil studs do resto ou é uma área de teste/maquete a ser movida?
3. O **`chao_planalto`** deveria estar no Planalto (33,48,5636)?
4. As **4 bases de divisão** devem ser idênticas (BAC = PE hoje) ou cada divisão deve ter identidade visual própria?
5. O **muro a oeste** foi esquecido ou existe outra barreira prevista (terreno, valla, kill zone)?
6. As **1.597 partes de espessura zero** são intencionais (planos decorativos) ou acidente de construção?
7. Os **buracos de piso do TAF-REC** (8%) são obstáculos intencionais?
8. A **REC-TAF** deveria existir?

## Links

[[Home]] · [[Equipe de Revisão]] · [[Mapa - Guia de Zonas]] · [[Mundo]] · [[Regras]] · [[Manual da Revisão]]
