---
tags: [revisao, rodada-2, iluminacao]
status: concluido
---

# Iluminação e VFX - Íris Monteiro (Rodada 2)

## Resumo

Apliquei no Studio a parte segura e reversível do plano da Rodada 1: configuração global de `Lighting` (exposição, ambient, atmosfera, bloom, correção de cor) e 28 luzes novas dentro de `Workspace.Iluminacao` (que estava vazia), organizadas por camada e zona - entrada, pátio, fachada da Presidência, interiores dos 4 pavimentos e prisão. Nada de VFX de partículas (fase seguinte), nenhum script alterado e nenhuma geometria visível mudada: as luzes vivem em âncoras invisíveis de 0,2³ studs.
Estado final medido: `Lighting` com 4 filhos (Atmosphere, SunRays, ColorCorrection, Bloom), `Workspace` com **126 luzes (98 antigas + 28 novas)**, **45 com sombra** (39 + 6). Os valores originais ficaram gravados como atributos `Iris_R1_orig_*` para reversão exata.

## Escopo desta rodada

| Autorizado | Feito |
|---|---|
| Configuração global (Lighting, Atmosphere, Bloom, ColorCorrection) | Sim |
| Luzes nas pastas de `Workspace.Iluminacao` por zona | Sim (28) |
| Prisão | Sim (2, dentro de `Iluminacao.Prisao`) |
| VFX de partículas | **Não** - fase seguinte |
| Scripts | **Não** |
| Geometria visível | **Não** - só âncoras invisíveis |

## 1. Configuração global

### Lighting

| Propriedade | Antes (Rodada 1) | Depois | Justificativa |
|---|---|---|---|
| `Ambient` | `(0, 0, 0)` | `(10, 11, 14)` | Preto absoluto mata o detalhe em interiores sem fonte; um fill azulado mínimo separa "escuro" de "morto" |
| `OutdoorAmbient` | `(0.275, 0.275, 0.275)` | `(46, 51, 61)` | Sombra exterior mais fria e coerente com céu tropical |
| `Brightness` | `2` | `2` | Mantido - o sol já está equilibrado |
| `ExposureCompensation` | `0` | `-0.1` | Compensa o bloom novo e reduz lavagem do branco |
| `ClockTime` | `14.5` | `16` | Fim de tarde mais quente; **não usei 17,3 do plano** porque fica no pôr do sol e escurece o gameplay - ajuste conservador, reversível |
| `ShadowSoftness` | `0.2` | `0.3` | Sombra menos dura com `LightingStyle = Soft` |
| `EnvironmentDiffuseScale` | `1` | `1` | Mantido |
| `EnvironmentSpecularScale` | `1` | `0.8` | Reduz o brilho especular do skybox nas superfícies |
| `LightingStyle` | `Soft` | `Soft` | Mantido |
| `LightAttenuationMode` | `Legacy` | `Legacy` | Mantido de propósito: migrar para `Realistic` muda a aparência das 98 luzes antigas e exige A/B completo (L-07). Não é seguro nesta rodada |

### Atmosphere

| Propriedade | Antes | Depois | Justificativa |
|---|---|---|---|
| `Density` | `1` | `0.3` | Densidade 1 apagava o mapa à distância |
| `Color` | `(0, 1, 0.933)` verde-menta | `(255, 238, 220)` neutro quente | Tom militar/tropical, sem o verde |
| `Decay` | `(0, 0.918, 1)` ciano | `(110, 130, 160)` azul-acinzentado | Longe do sol o tom esfria sem virar ciano |
| `Glare` | `0` | `0.3` | Halo suave do sol |
| `Haze` | `0` | `1.5` | Névoa visível - é o que dá corpo à atmosfera |
| `StartDistance` | (padrão) | `200` | Primeiro plano limpo; névoa só ao longe |

### BloomEffect (criado nesta rodada)

| Propriedade | Antes | Depois |
|---|---|---|
| Existência | **ausente** | `Lighting.Bloom` |
| `Intensity` | - | `0.5` |
| `Size` | - | `28` |
| `Threshold` | - | `2` |
| `Enabled` | - | `true` |

Justificativa: sem bloom, lentes emissivas, holofotes e VFX de arma ficavam chapados (L-03). Threshold 2 evita que superfícies claras comuns brilhem.

### ColorCorrectionEffect

| Propriedade | Antes | Depois | Justificativa |
|---|---|---|---|
| `Saturation` | `0.3` | `0.05` | 0,3 estourava verde/oliva militares |
| `Contrast` | `0` | `0.08` | Separa valores sem perder sombra |
| `TintColor` | `(1, 1, 1)` | `(255, 248, 240)` | Tinta levemente quente |
| `Brightness` | `0` | `0` | Mantido |

## 2. Iluminação por zona

Todas as luzes abaixo estão em âncoras invisíveis dentro de `Workspace.Iluminacao` (nada de geometria visível). `SHADOW` = projeta sombra.

### 2.1 Terreo - entrada, fachada e pátio

| Nome | Tipo | Posição → alvo | Cor | B | R | Sombra |
|---|---|---|---|---|---|---|
| `Fachada_Uplight_01` | SpotLight | (-146, 3, 5462) → (-150, 18, 5462) | quente (255,214,160) | 1.6 | 22 | não |
| `Fachada_Uplight_02` | SpotLight | (-146, 3, 5492) → (-150, 18, 5492) | quente | 1.6 | 22 | **SHADOW** |
| `Fachada_Uplight_03` | SpotLight | (-146, 3, 5515) → (-150, 18, 5515) | quente | 1.6 | 22 | não |
| `Fachada_Uplight_04` | SpotLight | (-146, 3, 5538) → (-150, 18, 5538) | quente | 1.6 | 22 | **SHADOW** |
| `Fachada_Uplight_05` | SpotLight | (-146, 3, 5568) → (-150, 18, 5568) | quente | 1.6 | 22 | não |
| `Entrada_Poste_E` | PointLight | (-110, 14, 5496) | quente | 1.5 | 26 | **SHADOW** |
| `Entrada_Poste_D` | PointLight | (-110, 14, 5536) | quente | 1.5 | 26 | **SHADOW** |
| `Entrada_Hall` | PointLight | (-172, 12, 5515) | quente suave (255,230,195) | 1.0 | 16 | não |
| `Mastro_Bandeira` | PointLight | (-184, 26, 5515) | quente | 1.2 | 18 | não |
| `Patio_Fill_Lua` | PointLight | (-90, 35, 5515) | lua (168,196,224) | 0.3 | 60 | não |
| `Patio_Mastro_N` | PointLight | (3350, 14, 5100) | frio (190,214,255) | 1.5 | 45 | não |
| `Patio_Mastro_L` | PointLight | (3468, 14, 5100) | frio | 1.5 | 45 | não |
| `Patio_Mastro_S` | PointLight | (3350, 14, 5178) | frio | 1.5 | 45 | não |
| `Patio_Mastro_O` | PointLight | (3468, 14, 5178) | frio | 1.5 | 45 | não |

Justificativa: os uplights rasantes leem as colunas da fachada; os postes flanqueiam a rampa de entrada; os mastros dão luz uniforme ao pátio de formatura de `Build-EB` (sem sombra em campo aberto, por custo).

### 2.2 Pavimento_Saloes (Piso 1, y 17,45-35,45)

| Nome | Tipo | Posição | Cor | B | R | Sombra |
|---|---|---|---|---|---|---|
| `Salao_Central_A` | PointLight | (-210, 28, 5430) | quente | 0.8 | 20 | **SHADOW** |
| `Salao_Central_B` | PointLight | (-210, 28, 5515) | quente | 0.8 | 20 | não |
| `Salao_Central_C` | PointLight | (-210, 28, 5600) | quente | 0.8 | 20 | não |
| `Salao_Ala_Oeste` | PointLight | (-300, 28, 5515) | quente | 0.8 | 20 | não |
| `Salao_Sanca_A` | PointLight | (-260, 30, 5470) | pálido (255,240,210) | 0.3 | 24 | não |
| `Salao_Sanca_B` | PointLight | (-260, 30, 5560) | pálido | 0.3 | 24 | não |

Justificativa: segunda camada sobre as 19 `SurfaceLight` existentes (que ficaram intactas) - teto quente + sanca indireta, sombra só onde ela paga (1 ponto central).

### 2.3 Pavimento_Gabinete (Piso 2, y 35,45-51,45)

| Nome | Tipo | Posição | Cor | B | R | Sombra |
|---|---|---|---|---|---|---|
| `Gabinete_Central` | PointLight | (-210, 46, 5515) | quente | 0.7 | 16 | **SHADOW** |
| `Gabinete_Oeste` | PointLight | (-300, 46, 5515) | quente | 0.7 | 16 | não |
| `Gabinete_Mesa` | PointLight | (-240, 42, 5500) | quente suave | 0.45 | 8 | não |

### 2.4 Pavimento_CasaCivil (Piso 3, y 51,45-68)

| Nome | Tipo | Posição | Cor | B | R | Sombra |
|---|---|---|---|---|---|---|
| `CasaCivil_A` | PointLight | (-200, 62, 5430) | frio (190,214,255) | 0.9 | 16 | não |
| `CasaCivil_B` | PointLight | (-260, 62, 5515) | frio | 0.9 | 16 | não |
| `CasaCivil_C` | PointLight | (-320, 62, 5600) | frio | 0.9 | 16 | não |

Justificativa: administração se diferencia da pompa por temperatura mais fria e sombra desligada (funcional).

### 2.5 Prisao (nova pasta `Iluminacao.Prisao`)

| Nome | Tipo | Posição | Cor | B | R | Sombra |
|---|---|---|---|---|---|---|
| `Prisao_Cela5_Porta` | PointLight | `Workspace.PRISAO.Cela5.Porta` + (0, 10, 0) | quente | 1.0 | 18 | não |
| `Prisao_Corredor` | PointLight | (2353, 14, 4090) | verde-prisão (143,217,176) | 0.8 | 20 | não |

Nota de honestidade: procurei a porta principal da prisão e a primeira parte com "Porta" no nome foi a `Cela5.Porta`; a luz foi para lá e renomeada de acordo. A posição do corredor vem do bbox do modelo (2353, 10, 4030 · 101 × 18 × 240) - **confirmar em jogo**.

## 3. Verificação antes/depois

### Capturas de tela (screen_capture, modo Edit)

| Antes | Depois | Ponto de câmera | Alvo | Resultado |
|---|---|---|---|---|
| `Iris_R2_before_fachada` | `Iris_R2_after_fachada` | (-10, 45, 5515) | (-180, 30, 5515) | Mesma câmera antes e depois |
| `Iris_R2_before_interior` | `Iris_R2_after_interior` | (-200, 23, 5515) | (-330, 18, 5515) | Mesma câmera antes e depois |
| `Iris_R2_before_patio` | `Iris_R2_after_patio` | (3408, 45, 5230) | (3408, 20, 5138) | Mesma câmera antes e depois |
| - | `Iris_R2_final_fachada` | (-10, 45, 5515) | (-180, 30, 5515) | Re-captura depois dos ajustes finos da reavaliação |

Formato do retorno: a ferramenta devolve **imagem JPEG inline (base64)** - não grava arquivo em disco, então as capturas não ficam no vault; foram exibidas na sessão e são identificadas pelos ids acima. As capturas `after` foram feitas imediatamente após a aplicação; `Iris_R2_final_fachada` é a única re-capturada depois dos ajustes finos (mudanças de 0,2-0,4 em brilho e remoção de 4 sombras).

### Leitura de propriedades (estado final confirmado)

| Verificação | Resultado |
|---|---|
| `Lighting` filhos | `Atmosphere`, `SunRaysEffect`, `ColorCorrectionEffect`, `BloomEffect` (4) |
| `ClockTime` / `Ambient` | `16.0` / `(0.039, 0.043, 0.055)` |
| `Atmosphere` | `D=0.3 · Color=(1,0.933,0.863) · Decay=(0.431,0.510,0.627) · Glare=0.3 · Haze=1.5` |
| `Bloom` | `I=0.5 · Size=28 · Threshold=2` |
| `ColorCorrection` | `Sat=0.05 · Contrast=0.08 · Tint=(1,0.973,0.941)` |
| Luzes em `Workspace.Iluminacao` | **28** (23 PointLight + 5 SpotLight), **6 com sombra** |
| `Workspace` total | **126 luzes, 45 com sombra** (98/39 da Rodada 1 + 28/6 desta) |
| `LightAttenuationMode` / `LightingStyle` | `Legacy` / `Soft` (mantidos, documentados) |

## 4. Reavaliação e ajustes (2ª passada)

Depois da primeira aplicação, reavaliei com dados e ajustei:

| Ajuste | Antes → depois | Motivo |
|---|---|---|
| `Fachada_Uplight_01..05` | B 2 → **1.6** | SpotLight rasante em coluna gera hotspot no ponto próximo e, com o Bloom novo, estoura em branco |
| `Patio_Mastro_*` | B 1.8 → **1.5** | Chão aberto sem sombra: 1,8 lavava o piso do pátio |
| Sombras novas | 10 → **6** | Orçamento mobile: as 4 sombras de menor valor (salão B, mesa do gabinete, cela e corredor da prisão) foram desligadas; 45 sombras no total do mapa |
| `Prisao_Entrada` | renomeada `Prisao_Cela5_Porta` | A âncora caiu na porta da Cela 5, não na entrada |

Motivo de manter: as 19 `SurfaceLight` da Presidência não foram tocadas nesta rodada (somar camadas é reversível; subtrair as antigas é a próxima decisão, a medir).

## 5. Riscos remanescentes e limites da verificação

- **Sem playtest** (não autorizado): não medi FPS, sombras dinâmicas em movimento, nem o look em jogo. A verificação é por capturas estáticas + leitura de propriedades.
- **Bloom × joalheria:** os `SpotLight` existentes têm B até 5,2; com Threshold 2 eles vão brilhar forte. Se ficar exagerado, baixar `Bloom.Intensity` para 0,4.
- **Soma nos interiores:** 19 `SurfaceLight` (B 1,2 · R 36) + as novas camadas podem ficar claras demais em alguns pontos; próxima rodada deve medir e reduzir as antigas para ~0,8.
- **ACS × ColorCorrection global:** o ACS aplica `ColorCorrection` e `Blur` no personagem durante dano/tiro (L-11) - os dois efeitos se somam. Testar com o global ligado em um hit.
- **Prisão:** posições inferidas do nome da parte/bbox - confirmar in-game.
- **Attenuation Legacy:** as luzes novas foram calibradas para o decaimento atual; migrar para `Realistic` exige recalibrar tudo.
- **ClockTime fixo:** as luzes de zona só mostram seu efeito no fim de tarde; se o jogo ganhar ciclo dia/noite, recalibrar.

## 6. Reversibilidade

- **Config global:** cada propriedade alterada tem o valor da Rodada 1 gravado como atributo `Iris_R1_orig_<prop>` em `Lighting`, `Atmosphere`, `Bloom` e `ColorCorrection`. Para reverter, basta reler os atributos.
- **Luzes de zona:** todas as 28 luzes e suas 28 âncoras estão dentro de `Workspace.Iluminacao` - apagar o conteúdo das pastas remove tudo sem tocar no mapa.
- **Nada visível foi alterado:** as âncoras têm `Transparency = 1`, `CanCollide/CanTouch/CanQuery = false`, `CastShadow = false` e 0,2 × 0,2 × 0,2 studs.

## Inventário revisado

- **Alterado no DataModel:** `Lighting` (8 propriedades), `Atmosphere` (6), `ColorCorrectionEffect` (3), `BloomEffect` criado (3) e 28 âncoras + 28 luzes em `Workspace.Iluminacao` (incl. nova pasta `Prisao`).
- **Não alterado:** as 98 luzes pré-existentes, todos os scripts, toda a geometria visível, `Terrain`, `SoundService`.
- **Documentos do vault consultados:** relatório da Rodada 1 (`vault/12 - Revisão/Rodada 1/13 - Iluminação e VFX - Íris Monteiro.md`), [[Som e Áudio]], [[Manual da Revisão]] e o Brief de Análise.
- **Capturas:** 7 no total (3 antes, 3 depois, 1 final), retornadas como imagem inline sem arquivo.

## Links

[[Home]] · [[Equipe de Revisão]] · [[Som e Áudio]]
