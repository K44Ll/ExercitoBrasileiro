---
tags: [revisao, rodada-1, iluminacao]
status: concluido
---

# Iluminação e VFX - Íris Monteiro

## Resumo

A atmosfera do jogo está num ponto de partida, não num plano: o `Lighting` usa `LightingStyle = Soft` com uma `Atmosphere` de densidade 1, cor verde-menta e `Haze = 0`, sem `Sky` própria, sem `BloomEffect`, sem `DepthOfField` e sem `ColorGrading`; o mapa tem 98 luzes (58 `PointLight`, 34 `SurfaceLight`, 6 `SpotLight`), 59 delas sem sombra, e a pasta `Workspace.Iluminacao` - que deveria organizar a luz da Presidência por pavimento - está **completamente vazia**. A Presidência é iluminada por 19 `SurfaceLight` idênticas (B 1,2 · alcance 36 · sem sombra) escondidas dentro do modelo, sem nenhuma luz de fachada. Não há som de ambiente no jogo: o único `Sound` loopado do `Workspace` é a sirene da joalheria.
Nenhum finding Crítico ou Alto; 7 Médios, 5 Baixos, 3 Info. O documento traz o inventário medido, um plano de luz por zona e a lista de VFX de ambiente com parâmetros.

## Findings

| ID | Gravidade | Título | Local | Evidência | Impacto | Correção proposta |
|----|-----------|--------|-------|-----------|---------|-------------------|
| L-01 | Média | `Workspace.Iluminacao` existe e está vazia | `Workspace.Iluminacao` | Árvore: `Terreo`, `Pavimento_Saloes`, `Pavimento_Gabinete`, `Pavimento_CasaCivil` - 4 `Folder`, 0 descendentes no total. Os pavimentos com os mesmos nomes também estão vazios (0 filhos). | Não existe camada de iluminação da Presidência: as 19 luzes ficam presas dentro de `Spawn_Presidente`, sem organização por piso, sem lugar para sancas/fachada/emergência. Qualquer luz nova vai para o lugar errado. | Popular as pastas com as luzes por zona (ver "Plano de iluminação por zona") e mover as luzes do modelo para elas; manter o modelo só com as fixtures visíveis. |
| L-02 | Média | `Atmosphere` com cor verde-menta, `Decay` ciano, densidade 1 e `Haze` 0 | `Lighting.Atmosphere` | `Density=1`, `Color=(0,1,0.933)`, `Decay=(0,0.918,1)`, `Haze=0`, `Glare=0`, `Offset=0` | Hoje o tom quase não aparece (Haze 0), mas no momento em que a Haze subir para a atmosfera ficar visível o céu fica esverdeado - incompatível com o tema militar. Densidade 1 apaga o mapa à distância (streaming + neblina) e some com o horizonte. | `Color` neutra quente (ex. 255,238,220), `Decay` azul-acinzentado (ex. 110,130,160), `Density` 0,25-0,35, `Haze` 1-2, `Glare` 0,2-0,4, `StartDistance` 150-250. |
| L-03 | Média | Sem `BloomEffect`: VFX e lentes emissivas sem halo | `Lighting` | Varredura de descendentes por classe: nenhum `BloomEffect` no DataModel; em `Lighting` só `Atmosphere`, `SunRays`, `ColorCorrection` | Efeitos com `Brightness` 5-50 (ACS, lentes, holofotes) ficam chapados; as referências de VFX assumem bloom para o brilho ler. Luz de holofote sem bloom parece um adesivo. | Adicionar `BloomEffect` `Intensity` 0,4-0,6 · `Size` 24-32 · `Threshold` 1,8-2,2 e validar com Rui (os VFX de arma usam a mesma base). |
| L-04 | Média | As 19 luzes da Presidência são idênticas e sem sombra | `Workspace.Spawn_Presidente.Laje_Soffit` / `Laje_Piso_1..3` / `Laje_Cobertura` | 19× `SurfaceLight`: `Brightness=1,2`, `Range=36`, `Shadows=false`, `Color=(1,0.933,0.808)`, todas `Enabled=true` | Ambientes internos planos e sem profundidade: colunas, móveis e corredores sem sombra de contato; nenhuma hierarquia (tudo no mesmo nível de luz), então o olho não sabe onde é entrada, corredor ou salão. | Três camadas por ambiente: luz de teto com sombra nos pontos-chave, sanca indireta de baixa intensidade, luminárias pontuais (pendente/arandela). Variar `Brightness`/`Range` por função em vez de copiar o mesmo valor. |
| L-05 | Média | Fachada, colunas e jardim da Presidência sem iluminação arquitetural | `Workspace.Spawn_Presidente` (exterior) + `Workspace.Exterior` | Todas as 19 luzes do modelo estão em partes de laje (interior); `Workspace.Exterior` tem só 4 `Part` de vaso/árvore, 0 luzes | O monumento não é lido à noite nem contra o céu: fachada, colunas e bandeiras ficam escuras; é a vista mais importante do jogo e a única sem luz própria. | Uplights rasantes nas colunas (quente 2700-3000K), balizadores no jardim, luz de bandeira, wash suave na fachada (ver plano, Zona 4). |
| L-06 | Média | Nenhum som de ambiente; único loop é a sirene da joalheria | `Workspace`, `SoundService` | `SoundService`: 0 `Sound`. `Workspace`: 298 `Sound`, 1 loopado (`LADO DE FORA.Joalheria.Sirene.sirene`, `rbxassetid://1470797856`, Vol 0,246, MaxDist 300). | Silêncio total fora de arma e sirene: o mapa não tem presença sonora (vento, grilos, gerador, salas, prisão). Atmosfera não é só luz. | `Soundscape`/`SoundGroup` com loops leves por zona (ver "VFX de ambiente", V-11 a V-13); volume baixo e `RollOffMode` Linear/Inverse com distâncias curtas. |
| L-07 | Média | `LightAttenuationMode = Legacy` com `LightingStyle = Soft` | `Lighting` | `LightAttenuationMode = Enum.LightAttenuationMode.Legacy`; `LightingStyle = Enum.LightingStyle.Soft`; atributos `RBX_LightingTechnologyUnifiedMigration=true`, `RBX_OriginalTechnologyOnFileLoad=3` | O decaimento legado não segue o inverso do quadrado: pools de luz "estouram" longe e apagam perto; todo ajuste de B/R feito hoje será recalibrado se migrarem. O atributo sugere (inferido) que o place veio de `ShadowMap` e foi migrado para o sistema unificado. | Comparar `Legacy` × `Realistic` com as 98 luzes existentes antes de migrar (a migração muda o mapa inteiro); decidir com o dono do jogo. |
| L-08 | Baixa | Luzes das bases em branco puro, templadas | `Base-PE`, `Base-BAC`, `Base-FE`, `Workspace.Build-EB` | 7 luzes por base, todas `Color=(1,1,1)`, `Brightness=1`, `Range=50`, `Shadows=false` (2 `SurfaceLight` + 5 `PointLight`) | Luz fria e chapada, sem identidade por base e sem sombra de contato; o mesmo template em 4 lugares deixa tudo igual. | Padronizar 2 temperaturas: entrada quente (2700-3000K) e operacional fria (4000-5000K); ligar sombra só nas luzes-chave. |
| L-09 | Baixa | `Range` nominal alto com `Brightness` 1 engana a leitura | `PRISAO`, `Refeitório`, `ZONA-REC-NEW` | Ex.: `PointLight B=1 R=120`; prisão com `avgB=1`, `maxRange=120`; refeitório `SurfaceLight B=1 R=120` | Com decaimento, a B=1 o fim do alcance é invisível: o número no Explorer não descreve o resultado e futuros ajustes partem de premissa falsa. | Cortar `Range` ao valor útil (20-60) e subir `Brightness`, ou medir o horizonte real de cada luz. |
| L-10 | Baixa | `ColorCorrection` só com `Saturation +0,3` | `Lighting.ColorCorrection` | `Saturation=0,3`, `Contrast=0`, `Brightness=0`, `TintColor=(1,1,1)` | Saturação acima do normal em tons militares (verde/oliva estoura) sem moldar valor; não cria clima nenhum, só cor. | `Saturation` 0-0,1, `Contrast` 0,05-0,1, `TintColor` levemente quente (255,248,240) e um `ColorGradingEffect` suave se quiserem look filmado. |
| L-11 | Baixa | ACS aplica `ColorCorrection` e `Blur` próprios no personagem | `StarterPlayer.StarterCharacterScripts.ACS_Client.FX.FX` | Filhos: `BlurEffect` `Blur`, `ColorCorrectionEffect` `ColorCorrection` | Qualquer `ColorCorrection` global adicionado ao `Lighting` se acumula com o do ACS durante dano/tiro; dois efeitos somados podem estourar a tela no hit. | Alinhar com Rui antes de mexer no global; documentar a soma e testar dano com o global ligado. |
| L-12 | Baixa | `Ambient` totalmente preto | `Lighting` | `Ambient=(0,0,0)`, `OutdoorAmbient=(0,275)` | Interiores sem luz ficam preto absoluto (perde detalhe de sombra) e o contraste fica chapado; um fill mínimo é o que separa "escuro" de "morto". | Subir levemente para um azulado (0,04,0,045,0,055) mantendo o contraste. |
| L-13 | Info | Sem `Sky` própria; céu padrão do Roblox | `Lighting` | Nenhuma instância `Sky` no DataModel | Visual genérico, sem horizonte temático; o céu padrão compete com a atmosfera. | Opcional: manter a padrão com a atmosfera ajustada (recomendado agora) ou criar céu próprio depois. |
| L-14 | Info | `ClockTime` fixo em 14,5, sem ciclo dia/noite | `Lighting` | `ClockTime=14.5`; `script_grep "ClockTime"` = 0 ocorrências em todo o código | A iluminação é sempre de tarde; luzes internas acesas de dia não produzem efeito e luzes noturnas nunca são vistas. | Decidir: ciclo lento (ex. 20 min/dia, calculado por `workspace:GetServerTimeNow()`) ou manter fixo e calibrar tudo para a hora escolhida. |
| L-15 | Info | `PrioritizeLightingQuality = true` | `Lighting` | `true` | Melhor sombra em desktop; risco de custo em mobile low-end com 60 jogadores e `StreamingEnabled`. | Medir em mobile; se cair FPS, desligar por dispositivo. |
| L-16 | Baixa | Torres de vigia sem nenhuma luz | `Workspace.Torre 1`, `Workspace.Torre 2` | 0 `Light` nos dois modelos (36 e 41 partes) | Torres invisíveis/planas à noite, sem farol de vigilância - o elemento mais "militar" do mapa fica sem função visual. | Holofote `SpotLight` + beacon vermelho + cone de poeira (ver plano, Zona 7). |

## Inventário do estado atual

### Lighting (medido em Edit)

| Propriedade | Valor |
|---|---|
| `LightingStyle` | `Soft` |
| `Technology` | não legível (migração unificada; atributo `RBX_OriginalTechnologyOnFileLoad = 3` - valor do enum `Technology`, interpretado como `ShadowMap` por inferência) |
| `LightAttenuationMode` | `Legacy` |
| `PrioritizeLightingQuality` | `true` |
| `Ambient` | `(0, 0, 0)` |
| `OutdoorAmbient` | `(0.275, 0.275, 0.275)` |
| `Brightness` | `2` |
| `ExposureCompensation` | `0` |
| `ClockTime` | `14.5` |
| `GeographicLatitude` | `0` |
| `GlobalShadows` | `true` |
| `ShadowSoftness` | `0.2` |
| `EnvironmentDiffuseScale` / `EnvironmentSpecularScale` | `1` / `1` |
| `FogColor` / `FogStart` / `FogEnd` | `(0.753, 0.753, 0.753)` / `0` / `100000` (legado, sem efeito com Atmosphere) |

### Filhos do Lighting

| Instância | Propriedades | Estado |
|---|---|---|
| `Atmosphere` | `Density=1`, `Offset=0`, `Color=(0,1,0.933)`, `Decay=(0,0.918,1)`, `Glare=0`, `Haze=0` | Presente |
| `SunRaysEffect` (`SunRays`) | `Intensity=1`, `Spread=20`, `Enabled=true` | Presente |
| `ColorCorrectionEffect` (`ColorCorrection`) | `Brightness=0`, `Contrast=0`, `Saturation=0.3`, `TintColor=(1,1,1)`, `Enabled=true` | Presente |
| `Sky` | - | **Ausente** (céu padrão) |
| `BloomEffect` | - | **Ausente** |
| `DepthOfFieldEffect` | - | **Ausente** |
| `ColorGradingEffect` | - | **Ausente** |
| `BlurEffect` | - | Ausente em Lighting (existe só o do ACS, no personagem) |
| `Clouds` (Terrain) | - | **Ausente** |

### Luzes construídas no Workspace (98)

Resumo: 58 `PointLight` · 34 `SurfaceLight` · 6 `SpotLight` · 39 com sombra / 59 sem · `Brightness` média 1,1 (máx. 5,22) · alcance máx. 120 · nenhuma desligada.

| Zona | Luzes | Sombras | B médio | Alcance máx. | Observação |
|---|---|---|---|---|---|
| `LADO DE FORA` (joalheria/rua) | 16 | 14 | 1,3 | 120 | 6 `SpotLight` (todos na joalheria), âmbar `(1,0.88,0.51)` ×4 e `(0.84,0.80,0.41)` ×8 |
| `PRISAO` | 25 | 24 | 1,0 | 120 | 24 `PointLight`: 15 verde-claro `(0.80,0.90,0.86)` + 8 vermelhas `(0.69,0.18,0.16)`; 1 `SurfaceLight` |
| `Spawn_Presidente` (Presidência) | 19 | 0 | 1,2 | 36 | 19× `SurfaceLight` idênticas em lajes, cor quente `(1,0.93,0.81)` |
| `Base-CIE` | 8 | 1 | 1,5 | 50 | 2 `SurfaceLight` + 6 `PointLight` |
| `Base-PE` / `Base-BAC` / `Base-FE` / `Build-EB` | 7 cada | 0 | 1,0 | 50 | Template idêntico: branco puro, sem sombra |
| `Refeitório` | 1 | 0 | 1,0 | 120 | `SurfaceLight` |
| `ZONA-REC-NEW` | 1 | 0 | 1,0 | 100 | `SurfaceLight` |
| `Torre 1` / `Torre 2` | 0 | - | - | - | Sem iluminação |

### Organização da iluminação da Presidência

`Workspace.Iluminacao` → `Terreo`, `Pavimento_Saloes`, `Pavimento_Gabinete`, `Pavimento_CasaCivil` - **4 folders, 0 luzes**.
`Workspace.Terreo`, `Pavimento_Saloes`, `Pavimento_Gabinete`, `Pavimento_CasaCivil`, `Circulacao` e `Estrutura` também estão vazios; `Workspace.Exterior` tem só 4 props de jardim (2 vasos, 2 árvores). A Presidência real vive dentro de `Workspace.Spawn_Presidente` (1.886 descendentes).

### Som

| Onde | Sons | Loopados |
|---|---|---|
| `Workspace` | 298 | 1 (`Joalheria.Sirene.sirene`) |
| `SoundService` | 0 | 0 |

Sem música ambiente, sem windscape, sem loops de sala. `AmbientReverb = NoReverb` (ver [[Som e Áudio]]).

## Plano de iluminação por zona

> Tudo abaixo é **proposta** - nada foi aplicado no jogo. Escala: `Brightness`/`Range` em studs. "Quente" = 2700-3000K, "frio" = 4500-5500K, "lua" = azul dessaturado.

```mermaid
graph TD
  G[Lighting global<br/>atmosfera + pós] --> EX[Exterior]
  G --> IN[Interior]
  EX --> E1[Entrada e portões]
  EX --> E2[Pátio de formatura]
  EX --> E3[Presidência - fachada e jardim]
  EX --> E4[Torres de vigia]
  EX --> E5[Rua / joalheria]
  IN --> I1[Presidência - Terreo]
  IN --> I2[Presidência - Salões]
  IN --> I3[Presidência - Gabinete]
  IN --> I4[Presidência - Casa Civil]
  IN --> I5[Prisão]
  IN --> I6[Bases e refeitório]
```

### Zona 0 - Global (base de tudo)

| Item | Proposta |
|---|---|
| Conceito | "Brasília ao entardecer": sol quente, sombra azul, concreto límpido |
| `ClockTime` | 17,3 (golden hour) se fixo; ou ciclo lento |
| `Brightness` | 2 |
| `ExposureCompensation` | -0,1 |
| `Ambient` / `OutdoorAmbient` | `(0.04,0.045,0.055)` / `(0.18,0.20,0.24)` |
| `ShadowSoftness` | 0,3 |
| `Atmosphere` | `Density` 0,3 · `Haze` 1,5 · `Color` (255,238,220) · `Decay` (110,130,160) · `Glare` 0,3 · `StartDistance` 200 |
| `ColorCorrection` | `Saturation` 0,05 · `Contrast` 0,08 · `Tint` (255,248,240) |
| `Bloom` | `Intensity` 0,5 · `Size` 28 · `Threshold` 2 |
| `SunRays` | `Intensity` 0,8 · `Spread` 18 |
| `DepthOfField` | só em menu/cutscene (nunca no gameplay) |
| Paleta | Âmbar `#FFD9A0` (entrada/interior), azul-noite `#A8C4E0` (exterior/fill), vermelho `#FF3B30` (alarme/status), verde-prisão `#8FD9B0`, ciano tecnológico `#7FE3E0` (só CIE/tecnologia) |

### Zona 1 - Entrada principal e portões

- **Intenção:** posto de guarda à noite, acolhedor e vigilante.
- **Luz-chave:** 2 postes (prop `poste-iluminacao.glb`) com `SpotLight` quente B 2 · R 45 · Angle 70 · Shadows true.
- **Preenchimento:** `SurfaceLight` nos abrigos do guarda B 0,8 · R 12 · quente.
- **Destaques:** beacon vermelho no topo do portão (B 0,5 · R 20 · pulso lento), luz nas bandeiras B 1,2 · R 18.
- **Sombras:** só nos 2 postes.
- **Orçamento:** 6 luzes (2 com sombra).

### Zona 2 - Pátio de formatura (`Build-EB`)

- **Intenção:** praça solene, luz uniforme e limpa.
- **Luz-chave:** 4 postes altos com `SpotLight` frio B 2,5 · R 70 · Angle 80 · Shadows false.
- **Preenchimento:** `SurfaceLight` nas fachadas das bases B 0,6 · R 15 · quente (contraponto).
- **Destaques:** mastro da bandeira com B 1,5 · R 20.
- **Sombras:** nenhuma (custo/campo aberto).
- **Orçamento:** 9 luzes.

### Zona 3 - Presidência: fachada e jardim (exterior)

- **Intenção:** monumento - a fachada deve ser o ponto mais quente e mais belo do mapa.
- **Luz-chave (uplight):** `SpotLight` rasante nas colunas B 2 · R 25 · Angle 40 · quente · Shadows true (4-6 unidades).
- **Lavagem de fachada:** `SurfaceLight` B 0,7 · R 30 · quente suave nas paredes entre colunas.
- **Jardim:** 6 balizadores B 0,8 · R 8 (quente), árvores com uplight B 1,5 · R 12 (verde-amarelado).
- **Lua/fill:** `PointLight` frio B 0,3 · R 60 no centro do pátio frontal.
- **Bandeira:** B 1,2 · R 18.
- **Sombras:** 4-6 nas colunas (é o lugar onde sombra paga o custo).
- **Orçamento:** 14-18 luzes (6 com sombra).

### Zona 4 - Presidência: interiores (Terreo, Salões, Gabinete, Casa Civil)

- **Intenção:** poder e história - quente, alto e em camadas; ambientes diferentes com a mesma paleta.
- **Camada 1 (teto):** `SurfaceLight` B 1 · R 20 · quente com **Shadows true** nos 4-6 pontos centrais de cada salão (substitui as 19 atuais).
- **Camada 2 (sanca):** `SurfaceLight` indireta B 0,4 · R 25 apontada para cima · amarelo pálido.
- **Camada 3 (pontual):** luminárias pendentes (prop `luminaria-pendente.glb`) com `PointLight` B 0,6 · R 10 · sombra false, e arandelas B 0,4 · R 8.
- **Gabinete:** `SpotLight` na mesa/bandeira B 1,2 · R 12 · Shadows true (1).
- **Casa Civil:** luz mais fria e funcional B 1 · R 18 (4100K) para diferenciar administração de pompa.
- **Corredores:** strips de piso B 0,3 · R 6 a cada 10 studs.
- **Sombras:** no máximo 8 simultâneas no interior inteiro.
- **Orçamento:** ~40 luzes, 8 com sombra.

### Zona 5 - Prisão (`PRISAO`)

- **Intenção:** contenção - frio, duro, com pontos de alarme.
- **Luz-chave:** manter as 24 `PointLight` com sombra, mas normalizar: celas em verde-prisão B 0,7 · R 18; corredor em branco frio B 0,9 · R 20.
- **Status:** manter o vermelho das 8 luzes `(0.69,0.18,0.16)` só como indicador (B 1 · R 10), não como luz de ambiente.
- **Destaques:** giroflex na entrada (ver V-04).
- **Orçamento:** manter 25 (já sombreadas - é a zona mais bem iluminada do jogo).

### Zona 6 - Bases militares e refeitório

- **Intenção:** função e rotina.
- **Bases:** mesmo template em EB/BAC/CIE/FE/PE: entrada quente B 1 · R 15 (Shadows true 1), operacional frio B 1 · R 25, pátio com 2 postes.
- **Refeitório:** luz quente sobre mesas B 1 · R 15, brilho na cozinha B 1,2 · R 20, vapor (V-06).
- **Orçamento:** 8-10 por base.

### Zona 7 - Torres de vigia (`Torre 1`, `Torre 2`)

- **Intenção:** vigilância.
- **Luz-chave:** `SpotLight` B 3,5 · R 90 · Angle 30 · Shadows false (o cone varrendo o pátio) + `Beam` de poeira (V-03).
- **Destaques:** beacon vermelho fixo no topo B 0,6 · R 15 (pisca 1 s).
- **Orçamento:** 3-4 por torre.

### Zona 8 - Rua / joalheria (`LADO DE FORA`)

- **Intenção:** vida urbana noturna.
- **Manter:** os 6 `SpotLight` âmbar da joalheria (já são as melhores luzes do mapa) e as 8 âmbar `(0.84,0.80,0.41)`.
- **Adicionar:** 4 postes de rua quentes B 1,5 · R 30 com sombra 1-2, pools no chão.
- **Orçamento:** 10 novas.

## VFX de ambiente

> Lista de proposta com parâmetros. Custo = instâncias + carga (Baixo: ≤ 60 partículas simultâneas; Médio: 60-250; Alto: > 250 ou luz com sombra). Todos rodam no cliente quando aplicados.

| ID | Efeito | Onde | Tipo | Cor (RGB) | Intensidade / Brilho | Alcance / Tamanho | Vida / Taxa | Custo |
|---|---|---|---|---|---|---|---|---|
| V-01 | Poeira dourada no ar | Entradas, janelas da Presidência | `ParticleEmitter` | (255,236,200) | `LightEmission` 1 · `Transparency` 0,85→1 | `Size` 0,15→0,3 | `Lifetime` 8-12 · `Rate` 6 | Baixo |
| V-02 | Fumaça fina de gerador | Casas de serviço / fundos | `ParticleEmitter` | (200,185,165) → (150,150,150) | `Transparency` 0,9 | `Size` 1,5→5 | `Lifetime` 5 · `Rate` 3 · `Speed` 1,2 · `Acceleration` (0,0.8,0) | Baixo |
| V-03 | Cone de holofote com pó | Torres 1/2, pátio | `SpotLight` + `Beam` + `ParticleEmitter` | Feixe (255,240,210) · pó (255,240,210) | `SpotLight` B 3,5 · `Beam.Transparency` 0,6→1 | `Range` 90 · `Angle` 30 · `Width0` 4 / `Width1` 14 | `Beam` contínuo · pó `Rate` 12 | Médio |
| V-04 | Giroflex / sirene | Entrada da prisão, portão, joalheria | `PointLight` + `Decal` + `Sound` | (255,60,40) | B 0→4 em pulso 1,2 s | `Range` 40 | pulso contínuo | Médio |
| V-05 | Névoa baixa do planalto | Pátios, campo do TAF | `ParticleEmitter` ×6 | (200,210,220) | `Transparency` 0,95 | `Size` 8→20 | `Lifetime` 15 · `Rate` 2 · `Speed` 0,3 | Médio |
| V-06 | Vapor do refeitório | Cozinha do `Refeitório` | `ParticleEmitter` | (240,240,240) | `Transparency` 0,8 | `Size` 0,5→2 | `Lifetime` 3 · `Rate` 8 · `Speed` 0,5 | Baixo |
| V-07 | Feixes de janela na Presidência | Salões, corredor central | `Beam` ou `Part` transparente | (255,230,190) | `Transparency` 0,92 | largura 3-6 studs | estático | Baixo |
| V-08 | Folhas ao vento | Jardins (`Exterior`) | `ParticleEmitter` | (120,140,90) | `Transparency` 0,2 | `Size` 0,2→0,35 | `Lifetime` 8 · `Rate` 2 · `Speed` 2 · `Acceleration` (0,-2,0) | Baixo |
| V-09 | Faróis de viatura | Entrada, estacionamento | `SpotLight` | (255,244,214) | B 2 | `Range` 30 · `Angle` 60 | estático/movimento | Baixo |
| V-10 | Fogo de barril no pátio | Pátio de descanso | `ParticleEmitter` + `PointLight` | chama (255,120,40) · luz (255,160,90) | chama `Brightness` 4 · luz B 1,5 | `Range` 12 | `Rate` 10 · flicker 0,1 s | Médio |
| V-11 | Vento ambiente (som) | Todo o exterior | `Sound` loop | - | Volume 0,15 | `RollOffMaxDistance` 80 | loop | Baixo |
| V-12 | Grilos / noite (som) | Jardins, depois do relógio noturno | `Sound` loop | - | Volume 0,12 | `RollOffMaxDistance` 60 | loop | Baixo |
| V-13 | Murmúrio de sala (som) | Presidência, refeitório | `Sound` loop | - | Volume 0,1 | `RollOffMaxDistance` 25 | loop | Baixo |

Regras para aplicar: um template por efeito em `ReplicatedStorage.VFX.Ambiente`, emissores com `Enabled=false` por padrão e ativados por proximidade (cliente); nada de luz com sombra em partícula; orçamento total sugerido de ≤ 8 emissores ativos por vez.

## Assets 3D produzidos (Sculta → glb)

Pasta: `assets-3d/` (fora do jogo; importação futura pelo pipeline do Artur).

| Arquivo | Descrição | Dimensões | Malha | Uso sugerido |
|---|---|---|---|---|
| `assets-3d/poste-iluminacao.glb` | Poste de iluminação militar de 7 m: base cônica, fuste, anel de serviço, braço único e cabeça de holofote com lente emissiva âmbar; aço verde-escuro `(48,54,48)` metálico 0,75 / rugosidade 0,4 | 2,34 × 0,68 × 7,45 m (≈ 26 studs de altura na escala 1 stud = 0,28 m) | 414 vértices · 828 triângulos · watertight ok | Portões, pátios, estacionamento, rua |
| `assets-3d/luminaria-pendente.glb` | Luminária pendente de teto: canopla, haste, cúpula cônica de latão com aro e bulbo emissivo; latão `(120,92,48)` metálico 0,9 / rugosidade 0,35 | ~1,0 × 1,0 × 2,5 m | 741 vértices · 1.474 triângulos · watertight ok | Salões, gabinete, Casa Civil |

Observação de escala: recomendo escalar o poste para ~20-24 studs ao inserir (a altura real de 7 m é militarmente correta, mas o personagem do Roblox tem 5 studs e postes muito altos deixam o pool de luz longe do chão). Ambas as peças têm múltiplas cascas (shells) por serem conjuntos de peças - é esperado para prop; se quiserem malha única, fazer boolean-union antes de exportar.

## Inventário revisado

- Scripts lidos: **0 da minha área** - não existe script de iluminação no jogo. `script_grep` por `Lighting` (todo o código): só `ReplicatedStorage.ACS_Engine.GunModels.golden AK-47.Handle.Chamber.Shell.CoreTextureSystem` lê `Lighting:GetMinutesAfterMidnight()` (textura de arma, fora da minha área) e um comentário do TopbarPlus. `script_grep "ClockTime"` e `"Atmosphere"`: **0 ocorrências** - nada altera a iluminação em runtime.
- Instâncias inspecionadas: `Lighting` + 3 filhos e propriedades; varredura de pós-processamento no DataModel inteiro; 98 `Light` no `Workspace` (por classe, sombra, brilho, cor, alcance e zona); `Workspace.Iluminacao` e os 7 folders de pavimento/estrutura; `Workspace.Spawn_Presidente` (19 luzes); `Terrain` (sem `Clouds`); 298 `Sound` no `Workspace` e `SoundService`; `Torre 1`/`Torre 2`; `StarterPlayer.StarterCharacterScripts.ACS_Client.FX.FX` (ColorCorrection/Blur do ACS).
- Documentos do vault revisados: [[Som e Áudio]], [[Mapa do Projeto]], [[Equipe de Revisão]], [[Manual da Revisão]] e o Brief de Análise.
- Snapshot gravado em `game-source/`: **não se aplica** - nenhum script na minha área.
- Referências web consultadas (browser): documentação oficial de Efeitos Atmosféricos da Roblox Creator Hub (comportamento de `Density`, `Haze`, `Color`, `Decay`, `Glare`, `StartDistance`); projetos luminotécnicos de fachada (Lumideas) para conceito de camadas; tutoriais de VFX de holofote/poeira no Roblox. Abas fechadas ao final.

## Erros na documentação existente

- [[Mapa do Projeto]] lista `Iluminacao` como parte do mundo construído do `Workspace`, mas a pasta tem 0 descendentes. Correção: anotar "(vazia)" ou documentar o plano dela.
- Nenhum documento 00-11 cobre `Lighting`/`Atmosphere`/pós-processamento: é uma lacuna de documentação (não um erro), endereçada por este relatório.
- [[Som e Áudio]] está correto no essencial: confirma que não há música/ambiente no DataModel. A contagem de 341 `Sound` do documento é do DataModel inteiro; a minha (298) cobre só `Workspace` + `SoundService` - números compatíveis, não divergentes.

## Perguntas em aberto

1. O jogo terá ciclo dia/noite ou hora fixa? (L-14 - muda todo o plano)
2. A Presidência deve ser monumento iluminado mesmo de dia, ou a fachada só importa se houver noite?
3. Pode entrar um `BloomEffect` global? Ele também muda o look dos VFX de arma (alinhamento com Rui).
4. Qual o orçamento de luzes com sombra para mobile (60 jogadores, `StreamingEnabled`)?
5. A pasta `Workspace.Iluminacao` deve conter as luzes de verdade (movidas do modelo) ou serve só de registro/organização?
6. Migrar `LightAttenuationMode` para `Realistic`? Muda o look das 98 luzes atuais.
7. Quem é o dono dos loops de ambiente (Som e Áudio × Iluminação)? Proponho eu documentar e o dono do áudio implementar.

## Links

[[Home]] · [[Equipe de Revisão]] · [[Som e Áudio]] · [[Mapa do Projeto]]
