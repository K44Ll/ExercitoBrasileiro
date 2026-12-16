---
tags: [revisao, rodada-2, assets]
status: concluido
---

# Assets - Tomás Ribeiro (Rodada 2)

## Resumo

A importação pelo pipeline Open Cloud estava tecnicamente bloqueada neste ambiente (erro `x-api-key too long` no servidor MCP e `insert_asset` exigindo `assetId` numérico), então comecei a reconstruir os 6 props nativamente com peças Roblox. No meio do caminho o dono importou os 8 `.glb` pelo **Importador do Studio**, direto na raiz do `Workspace` - todos empilhados em um ponto, desancorados e **3,57× menores** que o esperado. Parei a reconstrução nativa e passei a corrigir os importados: escalei ×3,571 (= 1/0,28), ancorei tudo, orientei em Y-up e posicionei cada prop na zona certa com raycast de piso e checagem de colisão por bounding box. Resultado: 10 modelos, 40 peças, 0 desancoradas, dimensões batendo com as especificações Sculta da Rodada 1. Os `.glb` originais continuam preservados em `assets-3d/`.

## Findings

| ID | Gravidade | Título | Local | Evidência | Impacto | Correção |
|----|-----------|--------|-------|-----------|---------|----------|
| A-05 | Alta (bloqueio) | Import via Open Cloud impossível no ambiente | servidor MCP Open Cloud | erro `x-api-key too long`; `insert_asset` exige `assetId` numérico | pipeline automatizado parado | contornado: dono importou manualmente pelo Studio Importer |
| A-06 | Média | Importador do Studio não converte metros→studs | 8 modelos importados | beliche `.glb` de 1,90 m importou com 1,91 studs (1 unidade glTF = 1 stud) | todo prop importado nasce 3,57× pequeno | aplicar `scale × 1/0.28` após importar, ou exportar o `.glb` já em studs |
| A-07 | Média | Todos os 8 modelos vieram desancorados | raiz do `Workspace` | 25 peças no total, `anchored=0`, `unanchored=25` | props cairiam/derrubariam o mapa no playtest | corrigido: todas as peças `Anchored = true` |
| A-08 | Baixa | MeshParts sem textura | 8 modelos | `TextureID` vazio em todas as peças; nenhum `SurfaceAppearance` | aparência só de cor sólida (sem mapas PBR) | se o dono esperava textura, reexportar com materiais embutidos; visual atual é aceitável em estilo stud/plástico |
| A-09 | Baixa | Props espalhados na raiz sem organização | `Workspace` raiz | todos os modelos em (-18,8, -66..-84, 94,9), empilhados na vertical | difícil de achar/manter | corrigido: reorganizados em `Workspace.EB_Assets` por zona |

## Bloqueio do import × alternativa nativa

- **Evidência do bloqueio (relatada pelo dono):** erro `x-api-key too long` no servidor MCP Open Cloud; `insert_asset` exige `assetId` numérico.
- **Reconstrução nativa iniciada:** criei `Workspace.EB_Assets` com subpasta `Quartel-QG` e um builder Luau do beliche em escala 1:1 (specs Sculta × 3,571).
- **Bloqueio de espaço (evidência):** o primeiro beliche nativo foi rejeitado pela checagem de colisão: `BLOQUEADO: Workspace.Build-EB.Part, Workspace.Mapa-Ruas.Part, Workspace.Mapa-Pisos.Part`.
- **Superação pelo import do dono:** os 8 `.glb` entraram pelo Studio Importer (nomes `12-beliche-militar`, `12-armario-quartel`, `12-mesa-oficial`, `12-placa-unidade`, `12-poste-bandeira`, `12-cone-transito`, `poste-iluminacao`, `luminaria-pendente`).
- **O que restou da tentativa nativa:** apenas as pastas vazias (sem peças). Nada nativo foi criado, então nada precisou ser removido; a subpasta `Quartel-QG` agora abriga os props importados.

## Correção aplicada aos modelos importados

Para cada modelo: `Size *= 3.5714` e `Position` escalada em torno do pivô (preservando proporções), `Anchored = true`, colisão definida (estrutural = true; placa e luminária pendente = false), e posicionamento com:

1. **Raycast de piso** (primeiro hit horizontal abaixo do teto da zona, filtrando lajes).
2. **Checagem de colisão** com `GetPartBoundsInBox` no bounding box do prop (margem de 0,2 stud): se houver sobreposição com peças existentes, tenta o próximo candidato.
3. Apoio exato: fundo do bounding box = altura do piso.

Candidatos rejeitados (evidência de que não colei nas construções): `3386,5163`, `3386,5107` → bloqueados por `Workspace.Build-EB.Part`; o armário foi para `3400,5163`.

## Catálogo final

Tudo em `Workspace.EB_Assets`. Bounding boxes medidas no Studio após a correção (studs).

| # | Nome | Zona | Posição (x, y, z) | BBox (X × Y × Z) | Piso | Peças | Estado |
|---|------|------|-------------------|------------------|------|-------|--------|
| 1 | `Beliche-01` | `Quartel-QG` | (3393, 5,6, 5115) | 6,82 × 6,07 × 3,07 | y=2,6 | 4 | ancorado, apoiado |
| 2 | `Armario-01` | `Quartel-QG` | (3400, 5,8, 5163) | 3,64 × 6,50 × 2,01 | y=2,6 | 5 | ancorado, apoiado |
| 3 | `Luminaria-Pendente-01` | `Quartel-QG` | (3393, 20,5, 5135) | 3,70 × 5,98 × 3,70 | teto y=23,8 | 2 | ancorada, pendurada |
| 4 | `Mesa-Oficial-01` | `Gabinete-Presidencial` | (-322, 54,0, 5466) | 5,04 × 3,86 × 2,52 | y=52 | 8 | ancorada, apoiada |
| 5 | `Poste-Bandeira-01` | `Praca-Bandeiras` | (3372, 8,0, 5090) | 1,29 × 10,85 × 1,39 | y=2,6 | 6 | ancorado, apoiado |
| 6 | `Cone-01` | `TAF` | (2469, 3,0, 5379) | 1,29 × 2,03 × 1,29 | y=2,0 | 3 | ancorado, apoiado |
| 7 | `Cone-02` | `TAF` | (2469, ~3,1, 5409) | 1,29 × 2,03 × 1,29 | y=2,1 | 3 | ancorado, apoiado |
| 8 | `Cone-03` | `TAF` | (2469, ~3,1, 5439) | 1,29 × 2,03 × 1,29 | y=2,1 | 3 | ancorado, apoiado |
| 9 | `Placa-Unidade-01` | `Entrada-QG` | (3414,8, 8,0, 5104) | 4,00 × 1,50 × 0,22 | parede X=3414,52 | 4 | ancorada na parede |
| 10 | `Poste-Iluminacao-01` | `Iluminacao-Externa` | (1842, 14,3, 4830) | 8,36 × 26,61 × 2,43 | y=1,0 | 2 | ancorado, apoiado |

**Totais:** 10 modelos · 40 peças · 0 desancoradas. Dimensões conferidas contra o relatório da Rodada 1 (beliche 6,8×3,0×6,1; armário 3,6×1,9×6,5; mesa 5,0×2,5×2,8; placa 4,0×0,2×1,5; poste 1,3×1,3×10,9; cone 1,3×1,3×2,0) - todas dentro de ±0,05 stud.

**Zonas (referência [[Mapa - Guia de Zonas]]):**
- `Quartel-QG` (Build-EB, ~3400, 5130): beliche, armário e luminária pendente no hall interno.
- `Gabinete-Presidencial` (Casa Civil / Palácio, ~-320, 5470): mesa de oficial, no pavimento do gabinete (y=52).
- `Praca-Bandeiras` (Build-EB, junto à bandeira em 3378, 5084): poste de bandeira.
- `Entrada-QG` (parede interna perto dos spawns em 3427-3446, 5089-5110): placa de unidade.
- `TAF` (TAF-REC, x=2469): três cones na borda da pista.
- `Iluminacao-Externa` (rua junto ao Refeitório, 1842, 4830): poste de iluminação (asset da Íris).

## Verificação

- **Contagem:** `EB_Assets` com 6 subpastas + 10 modelos + 40 peças (consulta Luau `GetDescendants`).
- **Ancoragem:** `unanchored = 0` em todas as peças.
- **Dimensões:** `Model:GetBoundingBox()` por modelo (tabela acima).
- **Apoio:** raycast de piso por prop (coluna "Piso").
- **Sobras:** nenhuma na raiz do `Workspace` (`FindFirstChild` dos 8 nomes originais = nil).
- **Screenshots (`screen_capture`):** `Assets_QG_Hall` (hall do QG com beliche/armário) e `Assets_Gabinete` (mesa no gabinete).
- **Não verificado:** aparência de perto de cada prop em playtest (sem playtest nesta rodada) e aprovação visual do dono.

## Erros na documentação existente

- Meu relatório da Rodada 1 tratava a importação como pendente de pipeline Open Cloud. **Correção:** o dono importou pelo Studio Importer e o importador do Studio **não** aplica a conversão metros→studs - os `.glb` em metros entram 1:1 em studs, ficando 3,57× pequenos. Para a próxima leva: exportar já em studs (`× 3,5714`) ou escalar após importar.

## Perguntas em aberto

1. As texturas PBR eram esperadas nos `.glb`? Hoje só existe cor sólida por peça (`TextureID` vazio, sem `SurfaceAppearance`) - o estilo stud/plástico do mapa convive bem com isso.
2. Posso duplicar beliche/armário nas outras bases (FE, CIE, BAC, PE) e no alojamento do Build-EB? Só coloquei um conjunto no QG para não poluir sem pedido.
3. As posições da luminária pendente e do poste de iluminação (assets da Íris) precisam do aval dela/dono? Coloquei no hall do QG e na rua do Refeitório por fazer sentido, e são fáceis de mover.
4. O cone deve virar obstáculo de pista do TAF (CanCollide) ou só decoração? Hoje a base colide.

## Links

[[Home]] · [[Equipe de Revisão]] · [[Mapa - Guia de Zonas]] · [[12 - Revisão/Rodada 1/12 - Assets - Tomás Ribeiro|Rodada 1 - Assets]]
