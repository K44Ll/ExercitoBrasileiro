---
tags: [revisao, rodada-2, construcao]
status: concluido
---

# Construção - Horácio Mendes (Rodada 2)

## Resumo

Rodada de correção física no Workspace, com mudanças mínimas e justificadas. Foram ancorados o piso do TAF-REC e a laje solta da raiz; 4 SpawnLocations órfãos foram desativados; 208 quadros de bandeira e 32 pads invisíveis finos perderam a colisão; 999 juntas inválidas foram removidas; o Truss invisível do Parkour 1 voltou a ser visível; 229 Models receberam PrimaryPart; e o portão da muralha foi corrigido em 2 edições de script. O W-07 da Rodada 1 era falso positivo (arredondamento de `%.0f`): as peças de 306 studs são guias de asfalto 305,985×0,5×0,02, não partes degeneradas. W-05 e W-13 ficaram apenas documentados, por dependerem de scripts de outros donos ou de decisão de arquitetura.

Todas as evidências são leituras/consultas no DataModel em modo Edit via Roblox Studio MCP. Sem playtest.

## Findings da Rodada 1 → mudança → verificação → status

| ID | Gravidade | Título | Mudança aplicada | Instâncias | Verificação pós-mudança | Status |
|----|-----------|--------|------------------|-----------|------------------------|--------|
| W-01 | Alta | Piso do TAF-REC não ancorado | `Anchored = true` no piso 351×1×832 | 1 | `TAF floor anchored=true`; não ancoradas no Workspace: 42 → **40** | **Corrigido** |
| W-02 | Média | 4 SpawnLocations com `TeamColor=Black` | `Enabled = false` (não inventei time, conforme instrução) | 4 | Spawns: 31 total, **27 habilitados / 4 desabilitados**; nenhum spawn habilitado com cor sem time | **Corrigido** (decisão: desativar) |
| W-04 | Alta | Portão da muralha nunca abre | `multi_edit` no script: caminho `game.Workspace["segmento-muro"]["Portao-base"]...` e patente `"[Cb]"` | 1 script (2 edições) | Linha 2 e linha 38 relidas via `script_read` com os valores novos | **Corrigido** |
| W-05 | Alta | Portas das celas sem controlador | **Nenhuma** (fora do meu escopo: `PrisaoServer`/`portaconfig` têm outros donos) | 0 | Patch necessário documentado abaixo | **Documentado** |
| W-07 | Baixa | Parte degenerada no Build-BAC | **Nenhuma** — falso positivo | 0 | As duas peças de 306 são `305.985×0.500×0.020` (Asphalt) em (3136,24, 9,52/10,52, 3759,74); não há parte com Y<0,05 e X>300 | **Fechado como falso positivo** |
| W-08 | Média | Partes finas colidindo | `CanCollide = false` só em partes finas (<0,05) invisíveis (`Transparency>0,5`), todas 4–7 studs, planas | 32 | Finas colidindo: 1.548 → **1.516** | **Parcial** (32 seguras corrigidas; 1.516 duvidosas listadas) |
| W-09 | Baixa | Partes invisíveis colidindo | `CanCollide = false` nos quadros da animação das bandeiras | 208 (16 × 13 bandeiras) | Invisíveis colidindo: 724 → **496** | **Parcial** (bandeiras corrigidas; 496 restantes listadas) |
| W-10 | Baixa | 999 juntas com `Part0`/`Part1` nil | `Destroy()` apenas nas juntas inválidas | 999 | Juntas inválidas: 999 → **0** | **Corrigido** |
| W-12 | Baixa | Partes soltas na raiz | `Anchored = true` na laje solta 901×0,5×20,5 | 1 | Laje ancorada; resta na raiz apenas `chao_planalto` não ancorado | **Parcial** (agrupamento/renomeação não feito de propósito) |
| W-13 | Baixa | `chao_planalto` abaixo do mapa | **Nenhuma** (instrução: documentar e sugerir) | 0 | Segue em (-799, -1723, 8440), não ancorado, abaixo de `FallenPartsDestroyHeight=-500` | **Documentado** |
| W-14 | Baixa | Truss invisível no Parkour 1 | `Transparency = 0` (mantendo colisão/função) | 1 | `truss transparency=0.00` | **Corrigido** |
| W-15 | Baixa | Models sem PrimaryPart | `PrimaryPart` só em Models com filho BasePart homônimo **e** fora de zonas com script | 229 | Models com PrimaryPart: 25 → **254** (de 1.400); 0 com PrimaryPart fora da própria hierarquia | **Parcial** (18 duvidosos + 1.128 sem filho homônimo) |

## W-05 - patch necessário (não aplicado)

`ServerScriptService.PrisaoServer` linha 63 faz `workspace:FindFirstChild("Cela" .. celaIndex)`, mas as celas são filhas de `Workspace.PRISAO`. Patch: trocar por `workspace:FindFirstChild("PRISAO") and workspace.PRISAO:FindFirstChild("Cela" .. celaIndex)` (com guarda de nil). Complemento: em `ServerScriptService.portaconfig`, ignorar o `Porta` da Joalheria quando não for BasePart (hoje é Model e derruba o loop antes das celas).

## W-12 - por que só ancorar

As 55 BaseParts da raiz incluem 50 chamadas "Part", os dois planos de chão de 2048×2048, `Baseplate`, `FE_BASE`, `MCP_Test_Marker` e `chao_planalto`. Renomear ou reparentar pode quebrar scripts que buscam `workspace.Part` por nome. Só a laje não ancorada foi tocada.

## W-13 - sugestão

- Remover `Workspace.chao_planalto` (está a -1.723 studs, abaixo de `FallenPartsDestroyHeight=-500`, e será destruído em runtime) ou reposicioná-la sob o Planalto, em (33, ~1, 5636), junto ao chão do palácio.
- Remover `Workspace.MCP_Test_Marker` (artefato de teste ancorado na mesma posição).
- Nada foi movido nesta rodada por não haver certeza da arquitetura pretendida.

## W-08 / W-09 - duvidosas (não alteradas)

- **W-08 (1.516 restantes):** pisos das bases e do palácio com 0,02 de espessura (ex.: piso da Base-PE 305,5×0,02×341), guias de asfalto 305,985×0,5×0,02, cercas e grades finas. Desligar colisão em massa quebraria chão/parede; precisam de revisão manual por grupo.
- **W-09 (496 restantes) por zona:** TAF-REC 217 (grades de cerca), Refeitório 113 (assentos/Seats e móveis), bases 27 cada, Build-EB 27, BASE-TREINO 11, Cerca-Rec 12, LADO DE FORA 4, PRISAO 1, segmento-muro 3. A maioria é barreira intencional ou parte funcional (Seat); nenhuma é claramente decorativa.

## Novos problemas encontrados na varredura

| ID | Gravidade | Título | Evidência | Impacto | Correção |
|----|-----------|--------|-----------|---------|----------|
| N-01 | Média | As 8 portas das celas estão com `CanCollide=false` | `execute_luau`: `Cela1..8.Porta` → `anchored=true`, `CanCollide=false`, `Transparency=0` | Cela visualmente fechada mas atravessável; somado ao W-05, a cela não prende ninguém | Só corrigir junto com o controlador do W-05; forçar `CanCollide=true` agora trancaria o preso para sempre |
| N-02 | Info | Constraint sem Attachment inválido | `execute_luau`: 0 constraints com `Attachment0/1` nil | Sem problema | Nenhuma |

> A checagem de "peças fora da bounding box da zona" foi descartada como não confiável: `Model:GetBoundingBox()` não cobre todas as partes de `TAF-REC.REC-P2` mesmo sem PrimaryPart, então os 725 resultados eram ruído de medição, não peças deslocadas.

## Verificação final (contadores antes → depois)

| Métrica | Rodada 1 | Agora |
|---|---|---|
| BaseParts no Workspace | 23.745 | 23.745 |
| Parts não ancoradas | 42 | **40** (39 pranchas de ponte de corda + `chao_planalto`) |
| Juntas/Welds inválidas | 999 | **0** |
| Partes invisíveis colidindo | 724 | **496** |
| Partes finas colidindo | 1.548 | **1.516** |
| Models com PrimaryPart | 25 | **254** |
| SpawnLocations habilitados | 31 | **27** |
| Truss invisível | 1 | **0** |
| Constraints com attachment nil | 0 | 0 |
| Seats (todas CanTouch) | 127 | 127 |
| Portões ancorados | 5 | 5 |
| Piso do TAF ancorado | não | **sim** |

## Inventário revisado

- Scripts do Workspace: 89 instâncias / 24 fontes únicas (inalterado na contagem).
- **Script editado nesta rodada:** `Workspace.segmento-muro.Portao-base.botao-porta.ProximityPrompt.Script` (2 edições). Nenhum outro script do Workspace foi alterado.
- **Scripts de outros donos intocados:** `ServerScriptService.PrisaoServer`, `ServerScriptService.portaconfig` e todo o StarterGui/StarterPlayer.
- Snapshot da Rodada 1 preservado em `game-source/Workspace/` (representa o estado **original**, antes desta correção).
- Documentos do vault revisados: [[Mundo]] · [[Portas e Interações do Mundo]] · [[Mapa do Projeto]] · [[Regras]] · [[Estados]] · relatório da Rodada 1.

## Erros na documentação existente

- **Meu próprio relatório da Rodada 1, W-07**: a afirmação "size X=306 com Y e Z < 0,05" estava errada (Y=0,5). Corrigido aqui.
- [[Mundo]]: continua valendo a correção da Rodada 1 - as pastas `Pavimento_*` estão vazias, mas o interior do palácio existe plano sob `Spawn_Presidente` (1.936 partes).
- [[Mundo]]/[[Regras]]: agora são 27 spawns habilitados (4 pretos desativados), não 31; atualizar a tabela de spawns quando o dono decidir se os pretos serão removidos ou recolocados.

## Perguntas em aberto

1. Os 4 SpawnLocations pretos devem ser removidos de vez ou receber o time correto?
2. O palácio deve ser jogável (teleporte/porta) ou decorativo?
3. `chao_planalto` deve ser removido ou movido para o Planalto?
4. As portas das celas devem ficar colidíveis quando o controlador da prisão for corrigido?
5. As ponte de corda (39 pranchas não ancoradas) devem continuar físicas ou ser fixas?

## Correções pós-playtest (Rodada 2.1)

Dois erros confirmados em playtest, corrigidos com `multi_edit` e verificados por `loadstring`.

| ID | Gravidade | Erro | Mudança aplicada | Verificação | Status |
|----|-----------|------|------------------|-------------|--------|
| E-01 | Alta | `portaconfig` linha 22: `Touched is not a valid member of Model "Workspace.LADO DE FORA.Joalheria.Porta"` | Resolução defensiva: se `objeto.Porta` não for `BasePart`, procura `Porta` descendente, depois `PrimaryPart`, depois a primeira `BasePart`; sem parte tocável, `warn` + `continue` (não aborta mais o loop). A rotação continua sendo `PivotTo` na Model, como antes; portas `UnionOperation` (celas) não mudam de comportamento | `loadstring(portaconfig.Source)` → **OK** | **Corrigido** |
| E-02 | Alta | `Workspace.Refeitório.Edvaldo.Head.Script` linha 94: `Selected is not a valid member of DialogChoice ".Cumprimentar.Feijão"` | `DialogChoice.Selected` (inexistente) trocado por uma tabela `escolhasPorDialogo` + um único handler em `dialog.DialogChoiceSelected(player, choice)`, a mesma API já usada para o cumprimento | `loadstring(Edvaldo.Source)` → **OK** | **Corrigido** |

### Nova passada nos scripts do Workspace

- Compilação via `loadstring`: **89 scripts do Workspace, 0 falhas** (e `portaconfig` OK).
- Revisão de propriedades/eventos usados: `flag["N"].Transparency` (16 quadros existem em todas as 13 bandeiras), `luz.Sound` do Scanner, `portao.Sound`/`Aberto` dos 5 portões, `porta.Sound`/`aberto` do portão da muralha, `PointLight`/`Sound` da luz da CIE (confirmados como filhos da Part correta), `ProximityPrompt.Triggered` e `ScreenGui.Enabled` do armário.
- Barreira letal: os scripts atuais (`Workspace.Base-*/Barreira-Letal.Script`) já têm guarda `if plr and char:FindFirstChild("Humanoid")`; nada a corrigir.
- Nenhum outro uso de propriedade inexistente encontrado.
- Snapshots atualizados: `game-source/ServerScriptService/portaconfig.lua` e `game-source/Workspace/Refeitório/Edvaldo/Head/Script.lua` (estado corrigido). Os snapshots das Barreiras na Rodada 1 (`Base-*/Part.lua`) são de uma cópia antiga do script; a versão atual vive em `Base-*/Barreira-Letal.Script`.

## Links

[[Home]] · [[Equipe de Revisão]] · [[Manual da Revisão]] · [[05 - Construção - Horácio Mendes]] · [[Mundo]] · [[Portas e Interações do Mundo]] · [[Regras]] · [[Estados]]
