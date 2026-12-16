---
tags: [revisao, rodada-final, construcao]
status: concluido
---

# Construção - Horácio Mendes (Rodada Final)

## Resumo

Varredura física completa do Workspace no estado atual, depois das correções da Construção (R2), da organização de mapa da Vera, das 28 luzes da Íris e dos scripts alterados por todos. **Não há regressões**: contadores de ancoragem, juntas, spawns, colisões e compilação batem com o esperado e todas as diferenças foram explicadas. Nenhuma correção nova foi necessária. Permanecem apenas as pendências já documentadas (prisão, `chao_planalto`, colisões duvidosas, spawns pretos desativados).

Varredura refeita em modo Edit (houve um breve modo Play aberto por outra sessão no meio da rodada; aguardei o retorno ao Edit). Sem playtest.

## Findings remanescentes

Nenhum finding novo. Pendências conhecidas, todas já documentadas:

| ID | Gravidade | Título | Evidência atual | Status |
|----|-----------|--------|-----------------|--------|
| W-05 | Alta | Prisão sem controlador funcional | `PrisaoServer` procura `workspace:FindFirstChild("CelaN")`, mas as celas são filhas de `Workspace.PRISAO` (script de outro dono) | Pendente (outro dono) |
| N-01 | Média | 8 portas das celas com `CanCollide=false` | `Cela1..8.Porta` → `anchored=true`, `CanCollide=false`, `Transparency=0` | Pendente (só corrigir junto com W-05) |
| W-08 | Média | 1.516 partes finas (<0,05) colidindo | Inclui pisos das bases (305,5×0,02×341) e guias de 305,985×0,5×0,02 | Documentado (revisão manual por grupo) |
| W-09 | Baixa | 496 partes invisíveis colidindo | TAF-REC 217, Refeitório 113, bases 27 cada, Build-EB 27, BASE-TREINO 11, Cerca-Rec 12, LADO DE FORA 4, PRISAO 1, segmento-muro 3 | Documentado (barreiras intencionais/Seats) |
| W-13 | Baixa | `chao_planalto` a -1.723 studs | `Workspace.Mapa-Legado.chao_planalto` @ (-799,-1723,8440), não ancorado, abaixo de `FallenPartsDestroyHeight` | Pendente (decisão do dono) |
| W-02 | Média | 4 SpawnLocations pretos | Desativados (`Enabled=false`); 27 spawns habilitados restantes com cores válidas | Pendente (remover ou atribuir time) |

Observações novas (Info, sem ação):
- Com o fix do `portaconfig`, as portas das celas passam a ser registradas de fato; ao tocar, o script gira a **Cela inteira** (comportamento original do `PivotTo` na Model), não só a porta.
- As paredes-limite agora em `Mapa-Limites` cruzam geometria de `Base-PE`, `Base-FE` e `TAF-REC`. Não é regressão: as 53 partes dos `Mapa-*` são exatamente as antigas partes soltas da raiz (verificado por contagem), só reorganizadas.

## Correções seguras aplicadas

**Nenhuma** nesta rodada: a varredura não encontrou regressão nem anomalia nova que justificasse mudança. As correções anteriores seguem aplicadas e verificadas (piso do TAF ancorado, Truss visível, portão da muralha, `portaconfig` defensivo, diálogo do Edvaldo).

## Evidência numérica

### Contadores globais

| Métrica | R2 | Final | Esperado |
|---|---|---|---|
| BaseParts | 23.745 | **23.772** | +27 explicados abaixo |
| Não ancoradas | 40 | **40** | 39 pranchas de ponte de corda + `chao_planalto` |
| Juntas/Welds inválidas | 0 | **0** | 0 |
| Invisíveis colidindo | 496 | **496** | igual |
| Finas colidindo | 1.516 | **1.516** | igual |
| Models | 1.400 | **1.400** | igual |
| Models com PrimaryPart | 254 | **254** | igual |
| Spawns habilitados / desativados | 27 / 4 | **27 / 4** | igual |
| Seats | 127 | **127** | todas `CanTouch` |
| Filhos diretos da raiz | 45 | **45** | 4 pastas `Mapa-*` + resto |
| Luzes no Workspace | 98 | **126** | +28 da Íris |
| Scripts do Workspace compilados | 89 | **89** | **0 falhas** |

### Por que +27 partes

- +28 partes de luz sob `Workspace.Iluminacao` (Íris) — cada uma com uma `Light` filha.
- -1 `MCP_Test_Marker` (artefato de teste removido).
- Reorganização da Vera sem efeito líquido: as 54 BaseParts da raiz (sem o Terrain) viraram 53 partes em `Mapa-Legado` (3), `Mapa-Limites` (22), `Mapa-Ruas` (18) e `Mapa-Pisos` (10); a 54ª era o `MCP_Test_Marker`.

### Verificação das mudanças de outros agentes

- **Vera / Kit-Obby (+10,5):** `GetBoundingBox` atual center=(2949,1; 6,0; 5602,1), size=(16,2; 9,0; 27,5) → base em **Y=1,50**, exatamente no topo do chão (Y≈1,5). Antes o percurso estava enterrado (pivô em Y=-4); agora está apoiado, não flutuando. 4 partes, 1 Model, 1 script preservados.
- **Vera / pastas na raiz:** `Mapa-Legado`, `Mapa-Limites`, `Mapa-Ruas`, `Mapa-Pisos` somam 53 partes; todas ancoradas exceto `chao_planalto`; nenhuma parte não ancorada nova (total continua 40). Nenhuma zona perdeu partes (contagens de Build-EB, bases, LADO DE FORA, Spawn_Presidente, TAF-REC, PRISAO e demais idênticas às da R2).
- **Íris / 28 luzes:** `Iluminacao` tem 28 partes + 28 luzes, 0 colidindo, 0 não ancoradas, Y entre 3 e 62, todas as luzes filhas de BasePart válida; total de luzes 126 (81 PointLight, 11 SpotLight, 34 SurfaceLight). Apenas 1 sobreposição de AABB com outra geometria (inofensiva: `CanCollide=false`).

### Portas e celas

- 5 portões `PORTAO-*` presentes e ancorados.
- `Cela1..8.Porta`: ancoradas, `CanCollide=false` (N-01).
- `portaconfig`: fix defensivo presente (compila OK); `Edvaldo.Head.Script`: handler `DialogChoiceSelected` presente e `Selected` removido (compila OK).

### Compilação

- **89 scripts do Workspace via `loadstring`: 0 falhas.**
- `ServerScriptService.portaconfig`: **OK**.

## Inventário revisado

- Zonas varridas: raiz (45 filhos), `LADO DE FORA`, `Build-EB`, `Base-{PE,CIE,BAC,FE}`, `BASE-TREINO`, `TAF-REC`, `PRISAO`, `Spawn_Presidente`, `Refeitório`, `Scanner`, torres, parkour, `Kit-Obby`, `segmento-muro`, `Viagem Rapida`, recintos de recrutamento e as novas pastas `Mapa-*`.
- Documentos comparados: relatórios R1/R2 da Construção e [[Mundo]] · [[Portas e Interações do Mundo]] · [[Mapa do Projeto]] · [[Regras]] · [[Estados]].

## Erros na documentação existente

- [[Mundo]] e [[Mapa do Projeto]] ainda descrevem partes soltas na raiz do Workspace; elas agora estão em `Mapa-Legado`/`Mapa-Limites`/`Mapa-Ruas`/`Mapa-Pisos` (Vera).
- [[Mundo]]/[[Regras]]: spawns válidos são 27, não 31 (4 pretos desativados).

## Perguntas em aberto

1. Remover os 4 SpawnLocations pretos desativados ou atribuí-los a um time?
2. `chao_planalto` e `MCP_Test_Marker`: remover de vez?
3. Quando a prisão for corrigida, as portas das celas devem bloquear?

## Links

[[Home]] · [[Equipe de Revisão]] · [[Manual da Revisão]] · [[05 - Construção - Horácio Mendes]] · [[Mundo]] · [[Portas e Interações do Mundo]] · [[Regras]]
