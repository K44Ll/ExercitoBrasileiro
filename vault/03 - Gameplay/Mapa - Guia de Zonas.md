---
tags: [gameplay, mapa, guia, zonas]
status: analisado
---

# Mapa - Guia de Zonas

Guia navegável do mundo de **Exército Brasileiro [EB]**: o que existe em cada zona, onde fica, quem entra e o que fazer lá. Fonte espacial: leitura do `Workspace` em modo Edit (sem playtest). Documento irmão: [[Mundo]] (diagrama técnico) e [[Regras]] (regras de acesso por patente).

> Convenção: coordenadas `(x, y, z)` são o pivô de cada modelo em studs. Links entre colchetes levam ao documento técnico da zona.

## Visão geral

```mermaid
flowchart TB
  subgraph Oeste["Oeste - Cidade e Governo"]
    CASA["Casa Civil / Palácio<br/>Spawn_Presidente (-274, 5516)"]
    CIDADE["Cidade - LADO DE FORA<br/>x -177..1135, z 4112..5686"]
    REF["Refeitório<br/>(1842, 4886)"]
  end
  subgraph Centro["Centro - Acesso e Recrutamento"]
    MURALHA["Muralha / Portão<br/>x=1405"]
    FILA["Fila (1333, 5213)"]
    SCAN["Scanner (1470, 5204)"]
    STS["STS-REC (1492, 5236)"]
    REC["Zona de Recrutamento<br/>ZONA-REC-NEW (1877, 5363)"]
    TAF["Área TAF<br/>TAF-REC (2529, 5409)"]
  end
  subgraph Leste["Leste - Complexo Militar"]
    EB["QG central<br/>Build-EB (3409, 5138)"]
    TRE["Base de treino<br/>BASE-TREINO (3115, 4886)"]
    FE["Base FE (2658, 4486)"]
    CIE["Base CIE (3137, 4485)"]
    PE["Base PE (2657, 3931)"]
    BAC["Base BAC (3136, 3931)"]
    PRI["Prisão<br/>PRISAO (2353, 4030)"]
  end
  subgraph Norte["Norte - Percursos"]
    TOR["Torres 1 e 2<br/>z 5302/5356"]
    PAR["Parkour 1-4<br/>z 5501..5676"]
    KIT["Kit-Obby (2949, 5602)"]
  end
  CIDADE --> FILA
  FILA --> MURALHA
  MURALHA --> SCAN
  SCAN --> STS
  STS --> REC
  REC --> TAF
  TAF --> EB
  EB --> TRE
  TRE --> FE
  TRE --> CIE
  FE --> PE
  CIE --> BAC
  EB --> TOR
  EB --> PAR
  PAR --> KIT
  PE --> PRI
  CIDADE --> REF
  CIDADE --> CASA
```

| Região | Centro aproximado | O que é |
|---|---|---|
| Oeste | x -500..1.135 | Cidade civil, Refeitório, Casa Civil/Palácio |
| Centro | x 1.269..2.944 | Muralha, fila, Scanner, STS, recrutamento, TAF |
| Leste | x 2.505..3.456 | QG central, 4 bases de divisão, treino, prisão |
| Norte | z 5.300..5.680 | Torres, Parkour, Kit-Obby |

## Cidade e Governo (Oeste)

### Cidade civil - `Workspace.LADO DE FORA`
- **O que é:** a cidade do jogador civil, com 208 filhos diretos, 308 Models, 5.908 Parts, 133 Unions e 311 Decals.
- **Marcos:** Planalto (33,48,5636), Joalheria (869,22,4413), Kali - armas (596,4,5225), 2 BankBuild com 8 CaixaEletronico no total, 142 Segmentos de rua, 12 modelos "Predio 1" e 8 "Predio 1.5".
- **Quem entra:** todos. 3 SpawnLocations civis (842..1.135, 5089..5164) em `New Yeller`.
- **POIs:** 10 prompts "Roubar" na Joalheria, 1 prompt "Falar" na Kali (Kali (Armas)).
- **Estado:** o heist da Joalheria está inativo (ver [[Heist Joalheria]]); o teleportador do Planalto é um placeholder (`print("Hello world!")`).
- **Leia mais:** [[Mundo]], [[Heist Joalheria]].

### Refeitório - `Workspace.Refeitório` (1842, 9, 4886)
- **O que é:** restaurante com NPC garçom **Edvaldo**, 8 mesas, 16 cadeiras e 112 `Seat`.
- **Quem entra:** todos.
- **Estado:** funcional como cenário; 116 partes invisíveis compõem o mobiliário.
- **Observação:** fica a 307 studs da zona de recrutamento mais próxima; sem spawn próprio.

### Casa Civil / Palácio - `Workspace.Spawn_Presidente` (-274, 50, 5516)
- **O que é:** prédio de 1.956 descendentes (1.936 Parts) com paredes, gabinete, salão nobre, tapetes, mesa presidencial e 16 retratos do presidente. Tapete de mármore no térreo.
- **Quem entra:** sem regra de porta lida; aberto a quem chega.
- **Hierarquia:** as pastas `Pavimento_CasaCivil`, `Pavimento_Saloes`, `Pavimento_Gabinete`, `Estrutura`, `Circulacao`, `Terreo`, `Mobiliario.*` e `Iluminacao.*` estão **vazias** - o conteúdo real está solto sob `Spawn_Presidente`.
- **Problema de mapa:** fica a 1.491 studs da zona mais próxima e 12 studs além da borda oeste do piso (finding M-09).
- **Leia mais:** [[Mundo]], [[11 - Mapa - Vera Nogueira]].

## Acesso e Recrutamento (Centro)

### Muralha e portão - `Workspace.segmento-muro` (x=1405)
- **O que é:** muro de 2.048 studs (z 4.349..5.486) separando cidade e quartel, com `Portao-base` (portão levadiço em z=5213) e uma porta de gamepass (`Part` 1×8×7 em z=4996).
- **Quem entra:** portão libera todos menos `[C] Civil` e `[PR] Praças` (Cabo tem exceção); a porta de gamepass (id 1836212393) libera quem tem o passe.
- **Estado:** portão funcional desde a Rodada 2 (W-04: o script resolve `segmento-muro.Portao-base` e aceita Cabo). A porta de gamepass alterna colisão mas fica sempre invisível (M-14).
- **Leia mais:** [[Portas e Interações do Mundo]], [[Regras]].

### Fila - `Workspace.fila` (1333, 1, 5213)
- **O que é:** corredor de 67 partes, ~129 studs de comprimento por 3 de largura (z 5212..5215), alinhado ao portão da muralha.
- **Função:** organiza a fila de acesso ao quartel/recrutamento.
- **Observação:** termina exatamente no portão da muralha (z 5213).

### Scanner - `Workspace.Scanner` (1470, 7, 5204)
- **O que é:** detector de armas (5 partes, Script e Sound), 12 × 11 studs.
- **Função:** barreira de entrada para civis (regra pertence a [[Regras]]).
- **Estado:** visual pequeno e funcional; sem prompt próprio.

### STS-REC - `Workspace.STS-REC` (1492, 1, 5236)
- **O que é:** 19 partes em 30 × 30 studs. Provável área de espera/registro do recrutamento.
- **Leia mais:** [[Recrutamento]].

### Cerca de recrutamento - `Workspace.Cerca-Rec` (1462, 5, 5262)
- **O que é:** 12 modelos de cerca em linha (104 × 8 studs), delimitando a área de recrutamento.
- **Observação:** fica 17 studs do STS-REC.

### Zona de Recrutamento - `Workspace.ZONA-REC-NEW` (1877, 13, 5363)
- **O que é:** 428 × 261 studs com paredes, piso e duas placas 3D "Zona de Recrutamento" (z 5233 e z 5493).
- **Leia mais:** [[Recrutamento]].

### Área TAF - `Workspace.TAF-REC` (2529, 57, 5409)
- **O que é:** 2.993 descendentes, 830 × 350 studs, com 3 modelos `REC-P1`, 3 `REC-P2` e 3 `REC-T`, 84 `RopeConstraint` e 651 `WeldConstraint`. Placa 3D "ÁREA T.A.F." em (2781, 2, 5344).
- **Observação:** 21 partes não ancoradas (pontes de corda) e 421 partes finas; a grade de piso tem 8% de amostras sem chão (pode ser obstáculo intencional).
- **Leia mais:** [[Recrutamento]], [[Regras]].

### REC-TAF - `Workspace.REC-TAF`
- **O que é:** pasta com `REC-F1`, `REC-F2`, `REC-F3` - **todas vazias** (M-11). Os modelos reais de TAF estão em TAF-REC.

## Complexo Militar (Leste)

### QG central - `Workspace.Build-EB` (3409, 27, 5138)
- **O que é:** prédio central EB, 5.010 descendentes, 8 SpawnLocations (2 Praças, 4 Graduados, 2 Oficiais), 8 armários com prompt "Abrir", áreas de fardamento (placas 3D "Fardamentos", "Fardamento Praças", "Fardamento Graduados & Oficiais").
- **Quem entra:** todos os militares; civis ficam na cidade.
- **POIs:** 8 `ProximityPrompt` de armário (`Prompt.Triggered` → [[Armário]]).
- **Leia mais:** [[Mundo]], [[Armário]].

### Bases de divisão

| Base | Instância | Centro | Time | Portão |
|---|---|---|---|---|
| BAC | `Workspace.Base-BAC` | (3136, 40, 3931) | `[BAC] Comandos` | `PORTAO-BAC` |
| PE | `Workspace.Base-PE` | (2657, 40, 3931) | `[PE] Polícia do Exército` | `PORTAO-BPE` |
| FE | `Workspace.Base-FE` | (2658, 40, 4486) | `[FE] Forças Especiais` | `PORTAO-BFE` |
| CIE | `Workspace.Base-CIE` | (3137, 40, 4485) | `[CIE] Centro de Inteligência do Exército` | `PORTAO-CIE` |

- **O que são:** ~4.900 descendentes cada, 305 × 341 studs, com 5 SpawnLocations, 4 armários, portão com tween de 5 s, porta interna (Union) e barreira letal que só deixa passar o time da base.
- **Quem entra:** só o time da base no interior (Part letal e porta). O portão de cada base verifica o time no script.
- **Problemas:** 1 SpawnLocation por base com cor `Black` sem time (M-01, desativado por W-02); BAC e PE são a mesma construção (M-06, só plano); barreira letal com guarda de `plr` corrigida na Rodada 2 (M-13).
- **Leia mais:** [[Regras]], [[Mundo]], [[Portas e Interações do Mundo]].

### Base de treino - `Workspace.BASE-TREINO` (3115, 65, 4886)
- **O que é:** 283 descendentes, 346 × 323 studs, com 2 `PALCOS-TREINO`, bandeira animada e portão com prompt "Abrir/Fechar OF+".
- **Quem entra:** todos exceto `[PR] Praças`, `[GD] Graduados` e `[C] Civil` (Oficiais e divisões).
- **Leia mais:** [[Regras]], [[Mundo]].

### Prisão - `Workspace.PRISAO` (2353, 10, 4030)
- **O que é:** 476 descendentes, 240 × 98 studs, 8 celas (`Cela1..8`), beliches, câmeras, colunas de segurança e placa 3D "Prisão". 24 PointLights.
- **Quem entra:** controlada por [[Prisão]] (Tool `Prisão` para oficiais); as portas das celas não são controladas pelo script da prisão (ver [[Regras]]).
- **Boa vizinhança:** fica a 101 studs da Base-PE, o que faz sentido (polícia do exército).
- **Leia mais:** [[Prisão]].

## Percursos (Norte)

### Torres - `Workspace.Torre 1` (3395, 57, 5302) · `Torre 2` (3399, 57, 5356)
- **O que é:** percursos verticais de 41 e 46 partes, chegando a y=111, com `botao-torre1/2` (ClickDetector), `Passou-torre1/2` e `fim-torre1/2`.
- **Quem entra:** civis e Praças são bloqueados para configurar prova (ver [[Regras]]).
- **Leia mais:** [[Torres]].

### Parkour - `Workspace.Parkour 1..4`
| Prova | Centro | Tamanho | Destaque |
|---|---|---|---|
| Parkour 1 | (3358, 17, 5586) | 37 × 169 | 16 RopeConstraints, 11 partes não ancoradas |
| Parkour 2 | (3301, 2, 5577) | 32 × 147 | 14 modelos `pilar` |
| Parkour 3 | (3214, 15, 5551) | 35 × 96 | 20 modelos `pilar` + `STS-PARKOUR` |
| Parkour 4 | (3151, 25, 5589) | 33 × 173 | 7 RopeConstraints, 7 partes não ancoradas |

- **O que são:** percursos com pontes de corda e botões `botao-parkour1..4`.
- **Leia mais:** [[Parkour e Obby]].

### Kit-Obby - `Workspace.Kit-Obby` (2949, 5602)
- **O que é:** mini-percurso de 4 partes com `botao-torre`, `Passou-torre` e `fim-torre`.
- **Estado:** elevado +10,5 studs na Rodada 2 (M-02); agora apoia no piso (y 1,5..10,5) e o botão fica a 6,25 studs.

## Rápido: quem entra onde

| Local | Regra |
|---|---|
| Portão BAC / CIE / FE / PE | só o time da base |
| Portão BASE-TREINO | Oficiais e divisões (bloqueia Civil, Praças e Graduados) |
| Portão da muralha | todos menos Civil e Praças (Cabo tem exceção) |
| Porta de gamepass da muralha | gamepass `1836212393` ou militar |
| Interior das bases | Part letal: só o time sobrevive |
| Viagem Rápida | civis bloqueados; 4 destinos exclusivos por time |
| Torres/Parkour (configurar) | patente de Oficial ou divisão |
| Joalheria | assalto inativo |

Detalhes e cooldowns em [[Regras]].

## Viagem Rápida - `Workspace["Viagem Rapida"]`

9 pontos `6×1×6` que servem de embarque e destino (GUI no cliente, lógica em `ServerScriptService.ViagemRapidaServer`):

| Ponto | Coordenada | Exclusivo de |
|---|---|---|
| `PORTÃO` | (1469, 2, 4977) | - |
| `BASE-EB` | (3415, 3, 5136) | - |
| `ZONA-RECRUTAMENTO` | (1832, 2, 5223) | - |
| `ZONA-TREINO` | (3170, 2, 5056) | - |
| `PERCURSOS` | (3194, 2, 5274) | - |
| `PE_BASE` | (2667, 3, 3817) | `[PE] Polícia do Exército` |
| `CIE_BASE` | (3126, 3, 4600) | `[CIE] Centro de Inteligência do Exército` |
| `FE_BASE` | (2649, 3, 4598) | `[FE] Forças Especiais` |
| `BAC_BASE` | (3146, 3, 3816) | `[BAC] Comandos` |

Civis são bloqueados; combate bloqueia a viagem por 15 s. Mais em [[Viagem Rápida]].

## Fluxo do jogador (leitura de mapa)

1. **Civil** nasce na cidade (3 spawns em LADO DE FORA) e circula pela cidade, Refeitório, Joalheria e Kali.
2. Para virar militar, vai ao **recrutamento** (fila → Scanner → STS-REC → ZONA-REC-NEW → TAF-REC).
3. Oficiais e divisões usam a **muralha/portão** ou a **Viagem Rápida** para chegar ao quartel.
4. No quartel: **Build-EB** (fardamento/armário), **BASE-TREINO**, **bases de divisão** e **PRISAO**.
5. Para provas: **Torres**, **Parkour 1–4** e **Kit-Obby** (elevado na Rodada 2) a norte.

## Lacunas conhecidas deste guia

- O fluxo de recrutamento/TAF em detalhe pertence a [[Recrutamento]].
- O Refeitório, o Scanner e o STS-REC não têm documento técnico próprio; o que está aqui veio da leitura do Workspace.
- O interior da Casa Civil está detalhado como partes soltas, sem pastas (ver [[11 - Mapa - Vera Nogueira]], M-08).

## Organização da raiz do Workspace (Rodada 2)

As partes que ficavam soltas na raiz (todas chamadas "Part") foram agrupadas sem exclusão em 4 pastas:

| Pasta | Conteúdo | Itens |
|---|---|---|
| `Mapa-Pisos` | lajes de piso e plataformas (Grass/Ground) | 10 |
| `Mapa-Ruas` | ruas e faixas de asfalto | 18 |
| `Mapa-Limites` | muros e limites do mapa | 22 |
| `Mapa-Legado` | `Baseplate`, `FE_BASE`, `chao_planalto` (não ancorado) | 3 |

Só `Terrain` permanece na raiz (exigência do Roblox) e o `MCP_Test_Marker` foi removido. Detalhe e reversão em [[12 - Revisão/Rodada 2/11 - Mapa - Vera Nogueira|Relatório da Rodada 2]].

## Links

[[Mundo]] · [[Regras]] · [[Viagem Rápida]] · [[Torres]] · [[Parkour e Obby]] · [[Prisão]] · [[Recrutamento]] · [[Portas e Interações do Mundo]] · [[Heist Joalheria]] · [[Armário]] · [[11 - Mapa - Vera Nogueira]] · [[Home]]
