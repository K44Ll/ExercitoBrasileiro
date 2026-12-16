---
tags: [revisao, rodada-1, assets]
status: concluido
---

# Assets - Tomás Ribeiro

## Resumo

Primeira rodada de assets 3D da revisão. Estudei a linguagem visual do mapa aberto no Studio (peças stud, `BlockMesh`/`SpecialMesh`, `SmoothPlastic`, branco/cinza com verde EB), usei o navegador para confirmar proporções reais de mobiliário militar e modelei **6 props** em Sculta-Pipe: beliche, armário de quartel, mesa de oficial, placa de unidade, poste de bandeira e cone de trânsito. Todos os modelos são watertight (`WT=ok`), foram exportados em `.glb` para `assets-3d/` e nada foi importado no jogo. O espaço `Workspace.Mobiliario` da Casa Civil está vazio (0 BaseParts), então esses props têm onde aterrissar na Rodada 2.

Convenção de escala usada: **1 stud = 0,28 m** (a mesma do mapa - o `Armario-armario` existente tem 7,6 studs de altura ≈ 2,1 m). O jogador R6 tem ~5 studs de altura e serve de régua de leitura. Arquivos `.glb` em metros; a tabela de cada asset dá as duas unidades.

## Findings

| ID | Gravidade | Título | Local | Evidência | Impacto | Correção proposta |
|----|-----------|--------|-------|-----------|---------|-------------------|
| A-01 | Info | Pasta de mobiliário da Casa Civil vazia | `Workspace.Mobiliario` | consulta Luau: `Mobiliario total BaseParts: 0` (4 subpastas, `Folder=4`) | gabinetes/salões sem mobiliário; props desta rodada podem preencher | importar `12-mesa-oficial.glb` e `12-armario-quartel.glb` nos pavimentos na Rodada 2 |
| A-02 | Info | Refeitório com piso/paredes em `Asphalt` verde | `Workspace.Refeitório` | 273 BaseParts; ex.: `Part size=88,0.2,80 mat=Asphalt color=248,248,248` e paredes `color=35,74,12` | material de asfalto em área interna é escolha estética (camuflagem), não erro funcional | manter; só registrar para coerência com futuros props |
| A-03 | Baixa | Base EB pesada em malhas legadas | `Workspace.Build-EB` | `BlockMesh=1328`, `SpecialMesh=464`, `MeshPart=113`, `Part=2505` | custo de instâncias/memória; props novos devem nascer como `MeshPart` importado | usar `glb` → Open Cloud → `MeshPart` nos props novos (pipeline do Artur) |
| A-04 | Info | Não há beliche nem armário individual no Workspace | `Workspace` inteiro | busca por nome no Luau: só `Build-EB.Armario-armario` (bbox 8,2 × 7,6 × 2,2 studs), `Refeitório.mesa` e `Refeitório.cadeira` | lacuna de props de quartel | os 6 assets desta rodada cobrem a lacuna base (cama, armário, mesa, placa, bandeira, cone) |

Nenhum finding de gravidade Média+ na minha área nesta rodada.

## Catálogo de assets

Todos os arquivos em `C:\Users\Dell\ExercitoBrasileiro\assets-3d\`. Código executado em `tools.sculta.eval` (Z-up, metros, `scene=true`). Contagem de faces `F` é a do linter da Sculta (majoritariamente quads); `V` = vértices.

### Palette de materiais (coerente com o mapa)

| Material | Cor (RGB 0-1) | Uso |
|---|---|---|
| `aco_branco` | 0.93, 0.94, 0.95 · metallic 0.75 | estrutura de beliche |
| `verde_eb` | 0.23, 0.49, 0.08 | grade do beliche (verde do mapa 58,125,21) |
| `colchao` | 0.76, 0.75, 0.70 | colchões |
| `borracha` | 0.05, 0.05, 0.05 | pés e apoio |
| `aco_verde` | 0.42, 0.47, 0.38 · metallic 0.55 | corpo do armário |
| `porta_aco` | 0.48, 0.53, 0.44 | portas do armário |
| `ferragem` | 0.08, 0.08, 0.08 · metallic 0.6 | maçanetas, fechadura, pés |
| `placa` | 0.95, 0.95, 0.93 | etiquetas |
| `jacaranda` | 0.30, 0.16, 0.08 | mesa de oficial |
| `jacaranda_escuro` | 0.20, 0.10, 0.05 | frentes de gaveta |
| `couro_verde` | 0.06, 0.22, 0.10 | tampo de couro |
| `latao` | 0.85, 0.68, 0.20 · metallic 0.9 | puxadores, bandeira de mesa |
| `verde_placa` | 0.16, 0.35, 0.10 | fundo da placa de unidade |
| `branco` / `amarelo` | 0.96 / 0.95, 0.80, 0.10 | letras e faixa |
| `concreto` | 0.55, 0.55, 0.52 | base do poste |
| `aluminio` | 0.88, 0.89, 0.91 · metallic 0.85 | mastro |
| `dourado` | 0.85, 0.68, 0.20 · metallic 0.9 | ponteira e anéis |
| `laranja` / `refletivo` | 0.90, 0.30, 0.02 / 0.95, 0.95, 0.92 | cone e faixas |

### 1. Beliche militar

- **Propósito:** cama de dois níveis para alojamento de recrutas.
- **Local sugerido no mapa:** alojamentos e dormitórios das bases (`Workspace.Build-EB`, `Base-FE`, `Base-BAC`), em fileiras de 4-6 junto às paredes; variante solteira perto do `Refeitório`.
- **Dimensões:** 1,90 × 0,85 × 1,70 m → **6,8 × 3,0 × 6,1 studs** (L × P × A).
- **Poligonagem:** 4 peças, V=450, F=912 (estrutura 796, grade 80, colchões 12, pés 24). `WT=ok` em todas.
- **Materiais:** aço branco + grade verde EB + colchão bege + pés de borracha.
- **Arquivo exportado:** `assets-3d/12-beliche-militar.glb` (38.128 bytes, 4 nodes).
- **Detalhes:** 6 ripas por estrado, escada integrada de 4 degraus na cabeceira, grade de segurança no nível superior, pés de borracha.

```sculta
L = 1.90
W = 0.85
H = 1.70

_p = box(0.05, 0.05, H - 0.02) | move(0.025, 0.025, 0.02 + (H - 0.02) / 2)
  | array(2, step=(L - 0.05, 0, 0)) | array(2, step=(0, W - 0.05, 0)) | mat("aco_branco", color=(0.93, 0.94, 0.95), metallic=0.75, roughness=0.35)
_r = box(L, 0.04, 0.08) | move(L/2, 0.045, 0.32)
  | array(2, step=(0, W - 0.09, 0)) | array(2, step=(0, 0, 1.0)) | mat("aco_branco", color=(0.93, 0.94, 0.95), metallic=0.75, roughness=0.35)
_e = box(0.04, W - 0.08, 0.08) | move(0.045, W/2, 0.32)
  | array(2, step=(L - 0.09, 0, 0)) | array(2, step=(0, 0, 1.0)) | mat("aco_branco", color=(0.93, 0.94, 0.95), metallic=0.75, roughness=0.35)
_s = box(L - 0.09, 0.04, 0.02) | move(L/2, 0.065, 0.35)
  | array(6, step=(0, 0.13, 0)) | array(2, step=(0, 0, 1.0)) | mat("aco_branco", color=(0.93, 0.94, 0.95), metallic=0.75, roughness=0.35)
_l = box(0.03, 0.03, 1.00) | move(L - 0.07, 0.18, 0.87)
  | array(2, step=(0, 0.44, 0)) | mat("aco_branco", color=(0.93, 0.94, 0.95), metallic=0.75, roughness=0.35)
_ls = box(0.03, 0.46, 0.03) | move(L - 0.07, 0.40, 0.50)
  | array(4, step=(0, 0, 0.22)) | mat("aco_branco", color=(0.93, 0.94, 0.95), metallic=0.75, roughness=0.35)
estrutura = _p | add(_r) | add(_e) | add(_s) | add(_l) | add(_ls)

_gt = box(1.10, 0.03, 0.03) | move(0.95, 0.025, 1.67)
_gt = _gt | add(box(1.10, 0.03, 0.03) | move(0.95, 0.025, 1.52))
_gp = box(0.03, 0.03, 0.15) | move(0.45, 0.025, 1.595)
  | array(2, step=(1.0, 0, 0))
grade = _gt | add(_gp) | mat("verde_eb", color=(0.23, 0.49, 0.08), metallic=0.15, roughness=0.55)

colchoes = box(1.80, 0.78, 0.10) | move(0.95, 0.425, 0.41)
  | add(box(1.80, 0.78, 0.10) | move(0.95, 0.425, 1.41)) | mat("colchao", color=(0.76, 0.75, 0.70), roughness=0.95)

pes = box(0.06, 0.06, 0.02) | move(0.025, 0.025, 0.01)
  | array(2, step=(L - 0.05, 0, 0)) | array(2, step=(0, W - 0.05, 0)) | mat("borracha", color=(0.05, 0.05, 0.05), roughness=1.0)

modelo = [estrutura, grade, colchoes, pes]
```

### 2. Armário de quartel (roupeiro militar)

- **Propósito:** armário individual de aço de 2 portas para pertences do soldado (referência NR-24: ~1,82 m de altura).
- **Local sugerido no mapa:** alojamentos e vestiários das bases; sala de pessoal no `Pavimento_Gabinete` e corredores da Casa Civil.
- **Dimensões:** 1,02 × 0,52 × 1,82 m → **3,6 × 1,9 × 6,5 studs**.
- **Poligonagem:** 4 peças, V=276, F=438 (corpo 96, portas 204, ferragens 126, placas 12). `WT=ok`.
- **Materiais:** aço verde-militar com portas em tom mais claro, ferragens pretas, etiquetas brancas.
- **Arquivo exportado:** `assets-3d/12-armario-quartel.glb` (29.040 bytes, 4 nodes).
- **Detalhes:** bevel no corpo e nas portas, 3 venezianas por porta, maçanetas verticais, fechadura central, 6 dobradiças, rodapé e tampo salientes.

```sculta
W = 1.00
D = 0.50
H = 1.82

_corpo = box(W, D, H) | move(W/2, D/2, H/2) | bevel(all, 0.008)
  | mat("aco_verde", color=(0.42, 0.47, 0.38), metallic=0.55, roughness=0.45)
_rodape = box(W - 0.04, D - 0.04, 0.10) | move(W/2, D/2, 0.09)
  | mat("aco_verde", color=(0.42, 0.47, 0.38), metallic=0.55, roughness=0.45)
_tampo = box(W + 0.02, D + 0.02, 0.02) | move(W/2, D/2, H - 0.01) | bevel(all, 0.004)
  | mat("aco_verde", color=(0.42, 0.47, 0.38), metallic=0.55, roughness=0.45)
corpo = _corpo | add(_rodape) | add(_tampo)

_porta = box(0.465, 0.02, 1.60) | move(0.245, -0.015, 1.02) | bevel(all, 0.004)
  | mat("porta_aco", color=(0.48, 0.53, 0.44), metallic=0.55, roughness=0.42)
portas = _porta | add(box(0.465, 0.02, 1.60) | move(0.755, -0.015, 1.02) | bevel(all, 0.004))
  | add(box(0.03, 0.025, 0.03) | move(0.03, -0.02, 1.60))
  | add(box(0.03, 0.025, 0.03) | move(0.03, -0.02, 0.30))
  | add(box(0.03, 0.025, 0.03) | move(0.97, -0.02, 1.60))
  | add(box(0.03, 0.025, 0.03) | move(0.97, -0.02, 0.30))

_venez = box(0.34, 0.012, 0.035) | move(0.245, -0.028, 1.52)
  | array(3, step=(0, 0, 0.055))
ferragens = _venez | add(box(0.34, 0.012, 0.035) | move(0.755, -0.028, 1.52) | array(3, step=(0, 0, 0.055)))
  | add(box(0.025, 0.035, 0.14) | move(0.44, -0.035, 0.98))
  | add(box(0.025, 0.035, 0.14) | move(0.56, -0.035, 0.98))
  | add(box(0.06, 0.02, 0.08) | move(0.50, -0.032, 1.10))
  | add(box(0.05, 0.05, 0.04) | move(0.05, 0.05, 0.02))
  | add(box(0.05, 0.05, 0.04) | move(W - 0.05, 0.05, 0.02))
  | add(box(0.05, 0.05, 0.04) | move(0.05, D - 0.05, 0.02))
  | add(box(0.05, 0.05, 0.04) | move(W - 0.05, D - 0.05, 0.02))
  | mat("ferragem", color=(0.08, 0.08, 0.08), metallic=0.6, roughness=0.5)

placas = box(0.16, 0.006, 0.06) | move(0.245, -0.027, 1.70)
  | add(box(0.16, 0.006, 0.06) | move(0.755, -0.027, 1.70)) | mat("placa", color=(0.95, 0.95, 0.93), roughness=0.6)

modelo = [corpo, portas, ferragens, placas]
```

### 3. Mesa de oficial

- **Propósito:** mesa de gabinete de oficial com tampo de couro, gaveteiro, plaqueta e bandeira de mesa do Brasil.
- **Local sugerido no mapa:** `Pavimento_Gabinete` do Palácio, salas de comando das bases, sala de briefing do `Build-EB`.
- **Dimensões:** 1,40 × 0,70 m, altura 0,78 m (topo da bandeira 1,08 m) → **5,0 × 2,5 × 2,8 studs** (bandeira até 3,9).
- **Poligonagem:** 8 peças, V=242, F=378 (madeira 108, bandeira 140, detalhe 76, gavetas 18, puxadores 18, couro 6, plaqueta 6, pano 6). `WT=ok`.
- **Materiais:** jacarandá escuro, couro verde, latão.
- **Arquivo exportado:** `assets-3d/12-mesa-oficial.glb` (25.928 bytes, 8 nodes).
- **Detalhes:** tampo com bevel, 3 gavetas com puxadores de latão, painel de fundo, bandeira do Brasil simplificada (campo verde, losango amarelo, círculo azul) em escala de mesa.

```sculta
L = 1.40
D = 0.70
H = 0.78

_tampo = box(L, D, 0.04) | move(L/2, D/2, H - 0.02) | bevel(all, 0.006)
_lat = box(0.04, D - 0.04, H - 0.08) | move(0.03, D/2, (H - 0.08)/2)
  | array(2, step=(L - 0.06, 0, 0))
_ped = box(0.42, D - 0.06, H - 0.10) | move(L - 0.23, D/2, (H - 0.10)/2)
_fundo = box(L - 0.08, 0.02, 0.32) | move(L/2, D - 0.05, H - 0.26)
madeira = _tampo | add(_lat) | add(_ped) | add(_fundo)
  | mat("jacaranda", color=(0.30, 0.16, 0.08), roughness=0.5)

_gav = box(0.38, 0.02, 0.16) | move(L - 0.23, 0.02, 0.52)
  | array(3, step=(0, 0, -0.19))
gavetas = _gav | mat("jacaranda_escuro", color=(0.20, 0.10, 0.05), roughness=0.55)

_pux = box(0.10, 0.02, 0.02) | move(L - 0.23, 0.005, 0.52)
  | array(3, step=(0, 0, -0.19))
latas = _pux | mat("latao", color=(0.85, 0.68, 0.20), metallic=0.9, roughness=0.3)

tampo_couro = box(0.72, 0.42, 0.008) | move(0.48, D/2, H + 0.004)
  | mat("couro_verde", color=(0.06, 0.22, 0.10), roughness=0.8)

placa = box(0.18, 0.02, 0.06) | move(0.75, 0.12, H + 0.03)
  | mat("latao", color=(0.85, 0.68, 0.20), metallic=0.9, roughness=0.3)

_base = cyl(0.035, 0.02, 24) | move(1.30, 0.18, H + 0.01)
_haste = cyl(0.006, 0.28, 12) | move(1.30, 0.18, H + 0.16)
bandeira = _base | add(_haste) | mat("latao", color=(0.85, 0.68, 0.20), metallic=0.9, roughness=0.3)
pano = box(0.10, 0.006, 0.07) | move(1.36, 0.18, H + 0.26)
  | mat("verde_bandeira", color=(0.10, 0.42, 0.16), roughness=0.7)
_losango = box(0.045, 0.010, 0.038) | rot(0, 45, 0) | move(1.36, 0.18, H + 0.26)
_circulo = cyl(0.012, 0.010, 16) | rot(90, 0, 0) | move(1.36, 0.176, H + 0.26)
detalhe = _losango | add(_circulo) | mat("detalhe_bandeira", color=(0.95, 0.80, 0.10), roughness=0.6)

modelo = [madeira, gavetas, latas, tampo_couro, placa, bandeira, pano, detalhe]
```

### 4. Placa de unidade

- **Propósito:** placa de parede de unidade militar com letras "EB" em relevo 3D.
- **Local sugerido no mapa:** paredes de entrada das bases e do quartel-general, corredores do Palácio, portaria do `Build-EB`.
- **Dimensões:** 1,12 × 0,06 × 0,42 m → **4,0 × 0,2 × 1,5 studs** (padrão de placa de 4 × 1,5 studs).
- **Poligonagem:** 4 peças, V=296, F=262 (texto 108, placa 92, parafusos 56, faixa 6). `WT=ok`.
- **Materiais:** fundo verde militar, letras brancas, faixa amarela, parafusos metálicos.
- **Arquivo exportado:** `assets-3d/12-placa-unidade.glb` (26.596 bytes, 4 nodes).
- **Detalhes:** moldura em relevo, bevel na chapa, texto `text3d("EB")` com 108 faces (leve o bastante para várias cópias), 4 parafusos de fixação.

```sculta
W = 1.12
T = 0.05
Hh = 0.42

_placa = box(W, T, Hh) | move(W/2, T/2, Hh/2) | bevel(all, 0.006)
_moldura = box(W - 0.08, 0.015, 0.03) | move(W/2, T + 0.005, Hh - 0.035)
  | add(box(W - 0.08, 0.015, 0.03) | move(W/2, T + 0.005, 0.035))
  | add(box(0.03, 0.015, Hh - 0.10) | move(0.055, T + 0.005, Hh/2))
  | add(box(0.03, 0.015, Hh - 0.10) | move(W - 0.055, T + 0.005, Hh/2))
placa = _placa | add(_moldura)
  | mat("verde_placa", color=(0.16, 0.35, 0.10), roughness=0.55)

texto = text3d("EB", height=0.16, depth=0.02) | rot(90, 0, 0) | move(0.42, T + 0.012, 0.21)
  | mat("branco", color=(0.96, 0.96, 0.94), roughness=0.5)

faixa = box(0.46, 0.012, 0.025) | move(W/2, T + 0.006, 0.075)
  | mat("amarelo", color=(0.95, 0.80, 0.10), roughness=0.5)

parafusos = cyl(0.008, 0.012, 12) | rot(90, 0, 0) | move(0.06, T + 0.006, 0.06)
  | array(2, step=(W - 0.12, 0, 0)) | array(2, step=(0, 0, Hh - 0.12))
  | mat("parafuso", color=(0.75, 0.76, 0.78), metallic=0.9, roughness=0.3)

modelo = [placa, texto, faixa, parafusos]
```

### 5. Poste de bandeira

- **Propósito:** mastro de praça de armas para a bandeira nacional (a bandeira fica como modelo animado separado, como o `BASE-TREINO.Flag.AnimatedFlag` do mapa).
- **Local sugerido no mapa:** praça central de cada base, frente do `TAF-REC` e do Palácio; pares flanqueando entradas.
- **Dimensões:** base 0,36 m de diâmetro, altura total 3,04 m → **1,3 × 1,3 × 10,9 studs**.
- **Poligonagem:** 6 peças, V=896, F=1151 (ponteira 400, anéis 384, base 255, corda 80, mastro 26, plaqueta 6). É o asset mais pesado - se o Otávio reclamar, reduzir `segs` dos anéis/ponteira na importação.
- **Materiais:** base de concreto, mastro de alumínio escovado, ponteira e anéis dourados, corda bege.
- **Arquivo exportado:** `assets-3d/12-poste-bandeira.glb` (59.868 bytes, 6 nodes).
- **Detalhes:** base escalonada com bevel, mastro cônico, ponteira dupla esfera, 2 anéis de bandeira, corda com limpeiro, plaqueta de identificação na base.

```sculta
_base = cyl(0.18, 0.06, 32) | move(0, 0, 0.03) | bevel(bottom_rim, 0.008)
_base = _base | add(cyl(0.12, 0.035, 32) | move(0, 0, 0.075))
base = _base | mat("concreto", color=(0.55, 0.55, 0.52), roughness=0.85)

_mastro = cone(0.028, 0.016, 2.85, 24) | move(0, 0, 0.09 + 2.85/2)
mastro = _mastro | mat("aluminio", color=(0.88, 0.89, 0.91), metallic=0.85, roughness=0.25)

_ponta = sphere(0.05, 16) | move(0, 0, 2.96) | add(sphere(0.028, 12) | move(0, 0, 3.01))
ponta = _ponta | mat("dourado", color=(0.85, 0.68, 0.20), metallic=0.9, roughness=0.3)

_anel = torus(0.035, 0.007, 16) | move(0, 0, 2.30) | add(torus(0.035, 0.007, 16) | move(0, 0, 1.10))
aneis = _anel | mat("dourado", color=(0.85, 0.68, 0.20), metallic=0.9, roughness=0.3)

_corda = cyl(0.004, 2.10, 8) | move(0.031, 0, 1.60)
_limp = box(0.035, 0.025, 0.055) | move(0.045, 0, 0.95)
corda = _corda | add(_limp) | mat("corda", color=(0.80, 0.76, 0.62), roughness=0.9)

_plaq = box(0.14, 0.018, 0.06) | move(0, 0.20, 0.045)
placa = _plaq | mat("placa", color=(0.95, 0.95, 0.93), roughness=0.6)

modelo = [base, mastro, ponta, aneis, corda, placa]
```

### 6. Cone de trânsito

- **Propósito:** cone laranja com faixas refletivas para sinalização.
- **Local sugerido no mapa:** pista do `TAF-REC`, estacionamento, entrada das bases, pátio de instrução do `BASE-TREINO`.
- **Dimensões:** 0,36 × 0,36 × 0,57 m → **1,3 × 1,3 × 2,0 studs**.
- **Poligonagem:** 3 peças, V=437, F=472 (corpo 378, faixas 68, base 26). `WT=ok`.
- **Materiais:** laranja com faixas brancas refletivas.
- **Arquivo exportado:** `assets-3d/12-cone-transito.glb` (28.412 bytes, 3 nodes).
- **Detalhes:** base quadrada com bevel, corpo cônico em 5 segmentos (3 laranja + 2 brancos) sem z-fighting de faixas sobrepostas, ponteira arredondada.

```sculta
_base = box(0.36, 0.36, 0.03) | move(0, 0, 0.015) | bevel(all, 0.007)
base = _base | mat("laranja", color=(0.90, 0.30, 0.02), roughness=0.6)

_s1 = cone(0.134, 0.1139, 0.09, 32) | move(0, 0, 0.075)
_s3 = cone(0.0961, 0.0693, 0.12, 32) | move(0, 0, 0.26)
_s5 = cone(0.0515, 0.018, 0.15, 32) | move(0, 0, 0.475)
_ponta = sphere(0.018, 12) | move(0, 0, 0.55)
corpo = _s1 | add(_s3) | add(_s5) | add(_ponta)
  | mat("laranja", color=(0.90, 0.30, 0.02), roughness=0.6)

_s2 = cone(0.1139, 0.0961, 0.08, 32) | move(0, 0, 0.16)
_s4 = cone(0.0693, 0.0515, 0.08, 32) | move(0, 0, 0.36)
faixas = _s2 | add(_s4) | mat("refletivo", color=(0.95, 0.95, 0.92), roughness=0.25, metallic=0.1)

modelo = [base, corpo, faixas]
```

## Inventário revisado

- **Documentos do vault lidos:** `12 - Revisão/Manual da Revisão`, `12 - Revisão/Equipe de Revisão`, `Templates/Brief de Análise`.
- **Instâncias inspecionadas no Studio (somente leitura):**
  - `Workspace` (árvore nível 1-2, 200+ nós): bases `Build-EB`, `Base-FE/BAC/CIE/PE`, `TAF-REC`, `BASE-TREINO`, `Refeitório`, `Mobiliario`, `LADO DE FORA`, `PRISAO`, torres, parkour.
  - `Workspace.Refeitório`: 273 BaseParts (amostra de 25 com tamanho/material/cor).
  - `Workspace.Build-EB`: classes (`Part=2505`, `BlockMesh=1328`, `SpecialMesh=464`, `MeshPart=113`, `UnionOperation=2`) e amostras.
  - `Workspace.BASE-TREINO` e `Workspace.TAF-REC`: classes e amostras (bandeira animada, pista, decais, welds).
  - `Workspace.Mobiliario`: 4 subpastas, **0 BaseParts**.
  - Bounding boxes: `Build-EB.Armario-armario` (8,2 × 7,6 × 2,2 studs), `Refeitório.mesa` (5,6 × 2,8 studs), `Refeitório.cadeira`.
- **Navegador usado:** Wikimedia Commons (busca sem resultados úteis) e DuckDuckGo (referências de beliche militar 1,70 × 0,85 × 1,90 m e roupeiro de aço NR-24 ~1,82 m). Abas fechadas ao final.
- **Ferramentas Sculta:** `tools.sculta.eval` (modelagem + export), `tools.sculta.tx` (reset entre assets). `inspect` não foi necessário - o linter roda automático em cada eval.
- **Snapshot de código:** não se aplica à área de assets (nenhum script do jogo foi analisado ou copiado nesta rodada).

## QA dos exports

- Todos os 6 arquivos `.glb` verificados no disco (tamanho na tabela do catálogo).
- Todas as peças de todos os assets: `WT=ok` (watertight), `NM=0`, `B=0`.
- Avisos do linter são de duas naturezas, nenhum é erro:
  - `FLOATING_SHELL`: peças compostas por várias cascas desconexas unidas de propósito (ex.: 4 pés do beliche numa peça só).
  - `PART_INTERSECTION`: encaixes intencionais de marcenaria/ferragens (porta no corpo, puxador na gaveta, camada da bandeira).
- `THIN_WALL`/`EXTREME_ASPECT` aparecem só em fios finos (corda do poste, parafusos) - geometria decorativa, não estrutural.
- Nada foi importado no jogo nesta rodada; a verificação in-game (escala/orientação/ancoragem) fica para o pipeline do Artur.

## Erros na documentação existente

Nenhum erro confirmado na documentação 00-11 dentro da minha área. Observação: o brief cita `Armario-armario.Part.Script` 8× no projeto, mas nesta rodada eu só inspecionei a área de assets e não validei essa contagem (é território da Vera/Horácio).

## Perguntas em aberto

1. Onde exatamente cada prop deve ser inserido (base, prédio, coordenada) e quantas cópias de cada?
2. Os props novos devem seguir o estilo "stud/BlockMesh" da construção original ou malha lisa (`MeshPart`) é aceitável? Eu recomendo `MeshPart` (menos instâncias, A-03).
3. A escala de importação será 1 stud = 0,28 m mesmo? (os `.glb` estão em metros reais)
4. A bandeira deve ser estática no poste ou modelo animado separado (como `BASE-TREINO.Flag.AnimatedFlag`)?
5. Cores finais: manter o verde EB do mapa (58,125,21) ou usar a paleta mais sóbria de quartel (aço verde/cinza)?

## Links

[[Home]] · [[Equipe de Revisão]] · [[Manual da Revisão]]
