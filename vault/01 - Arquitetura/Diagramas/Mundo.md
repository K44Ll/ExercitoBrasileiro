---
tags: [arquitetura, mundo, diagrama, mapa]
status: analisado
---

# Mundo

## Identificação
- **Objetivo:** mapear as zonas físicas do place e a rede de teleporte do jogo, servindo de referência espacial para os demais documentos.
- **Localização (instâncias):** `Workspace` (raiz), com destaque para `Workspace.LADO DE FORA`, `Workspace.Build-EB`, `Workspace.Base-BAC`, `Workspace.Base-CIE`, `Workspace.Base-FE`, `Workspace.Base-PE`, `Workspace.BASE-TREINO`, `Workspace.Torre 1`, `Workspace.Torre 2`, `Workspace.Parkour 1..4`, `Workspace.Kit-Obby`, `Workspace.PRISAO`, `Workspace["Viagem Rapida"]`.
- **Arquivos/scripts envolvidos:** `ServerScriptService.ViagemRapidaServer`, `StarterGui.ViagemRapidaGUI.MainFrame.ViagemRapidaClient`, scripts de portões (`Workspace.*.botao.ProximityPrompt.Script`), `ServerScriptService.TorreServer`, `ServerScriptService.HeistJoalheriaV2`.

> Todos os dados abaixo são leitura do DataModel em modo Edit (confirmados). Coordenadas são o pivô de cada modelo, arredondadas.

## Zonas do mapa

| Zona | Instância principal | Coordenada (pivô) | Papel |
|---|---|---|---|
| Cidade / exterior | `Workspace.LADO DE FORA` | — (contém 208 filhos) | Planalto, Joalheria, BankBuild, Kali, ruas, prédios |
| Base central EB | `Workspace.Build-EB` | (3409, 27, 5138) | Prédio central com 8 SpawnLocations (Praças/Graduados/Oficiais) |
| Base BAC | `Workspace.Base-BAC` | (3136, 40, 3931) | Base do time Comandos |
| Base CIE | `Workspace.Base-CIE` | (3137, 40, 4485) | Base do Centro de Inteligência |
| Base FE | `Workspace.Base-FE` | (2658, 40, 4486) | Base das Forças Especiais |
| Base PE | `Workspace.Base-PE` | (2657, 40, 3931) | Base da Polícia do Exército |
| Base de treino | `Workspace.BASE-TREINO` | (3115, 65, 4886) | Portão de treino, palcos e bandeira |
| Torre 1 / Torre 2 | `Workspace.Torre 1` / `Workspace.Torre 2` | (3395, 57, 5302) / (3399, 57, 5356) | Percursos verticais com botão e placar |
| Parkour 1–4 | `Workspace.Parkour 1..4` | (3358,17,5586) · (3301,2,5577) · (3214,15,5551) · (3151,25,5589) | Percursos com pontes de corda |
| Kit-Obby | `Workspace.Kit-Obby` | (2949, -4, 5602) | Mini-percurso de demonstração |
| Prisão | `Workspace.PRISAO` | (2353, 10, 4030) | 8 celas (`Cela1..8`) |
| Refeitório | `Workspace.Refeitório` | (1842, 9, 4886) | NPC Edvaldo (garçom) |
| Scanner | `Workspace.Scanner` | (1470, 7, 5204) | Detector de armas para civis |
| Recrutamento | `Workspace["ZONA-REC-NEW"]`, `Workspace.fila`, `Workspace["TAF-REC"]`, `Workspace["STS-REC"]`, `Workspace["REC-TAF"]` | (1877,13,5363) · (1333,1,5213) · (2529,57,5409) · (1492,1,5236) | Zona de recrutamento, fila e testes físicos |
| Palácio / Casa Civil | `Workspace.Spawn_Presidente` + pastas `Pavimento_*` | — | Casa Civil; no Edit as pastas `Pavimento_CasaCivil`, `Pavimento_Saloes`, `Pavimento_Gabinete`, `Estrutura`, `Circulacao` e `Terreo` estão **vazias** |

```mermaid
flowchart TB
  subgraph Cidade["LADO DE FORA - cidade"]
    JOA["Joalheria (869,22,4413)"]
    KAL["Kali (596,4,5225)"]
    BANK1["BankBuild 1 (767,12,4436)"]
    BANK2["BankBuild 2 (767,12,4224)"]
    PLA["Planalto: Flag, teleportador"]
    SCAN["Scanner (1470,7,5204)"]
    REF["Refeitório / Edvaldo (1842,9,4886)"]
    REC["Recrutamento: fila, ZONA-REC-NEW, TAF-REC, STS-REC"]
    PRIS["Prisão (2353,10,4030)"]
    PAL["Casa Civil: Spawn_Presidente"]
  end

  subgraph Militares["Área militar"]
    EB["Build-EB (3409,27,5138)"]
    BAC["Base-BAC (3136,40,3931)"]
    CIE["Base-CIE (3137,40,4485)"]
    FE["Base-FE (2658,40,4486)"]
    PE["Base-PE (2657,40,3931)"]
    TRE["BASE-TREINO (3115,65,4886)"]
  end

  subgraph Desafios["Percursos"]
    T1["Torre 1"]
    T2["Torre 2"]
    P1["Parkour 1"]
    P2["Parkour 2"]
    P3["Parkour 3"]
    P4["Parkour 4"]
    KO["Kit-Obby"]
  end

  Cidade -->|portões e viagem rápida| Militares
  Militares --> Desafios
  Desafios -->|fim de prova| Desafios
```

## Rede de Viagem Rápida

Pasta única: `Workspace["Viagem Rapida"]` (Folder com 9 Parts). Cada Part funciona como ponto de embarque **e** de destino; ao tocar, o cliente abre a GUI com todos os destinos diferentes do ponto tocado.

| Destino | Coordenada | `ExclusiveTeam` (restrição) |
|---|---|---|
| `PORTÃO` | (1469, 2, 4977) | — |
| `BASE-EB` | (3415, 3, 5136) | — |
| `ZONA-RECRUTAMENTO` | (1832, 2, 5223) | — |
| `ZONA-TREINO` | (3170, 2, 5056) | — |
| `PERCURSOS` | (3194, 2, 5274) | — |
| `PE_BASE` | (2667, 3, 3817) | `[PE] Polícia do Exército` |
| `CIE_BASE` | (3126, 3, 4600) | `[CIE] Centro de Inteligência do Exército` |
| `FE_BASE` | (2649, 3, 4598) | `[FE] Forças Especiais` |
| `BAC_BASE` | (3146, 3, 3816) | `[BAC] Comandos` |

```mermaid
flowchart LR
  HUB(("Viagem Rápida<br/>9 pontos"))
  HUB --- A["PORTÃO"]
  HUB --- B["BASE-EB"]
  HUB --- C["ZONA-RECRUTAMENTO"]
  HUB --- D["ZONA-TREINO"]
  HUB --- E["PERCURSOS"]
  HUB -. "só PE" .- F["PE_BASE"]
  HUB -. "só CIE" .- G["CIE_BASE"]
  HUB -. "só FE" .- H["FE_BASE"]
  HUB -. "só BAC" .- I["BAC_BASE"]
```

Regras observadas no código:
- Civis (`[C] Civil`) são bloqueados no servidor (`ServerScriptService.ViagemRapidaServer`) e no cliente.
- Destinos com `ExclusiveTeam` só aparecem/funcionam para o time exato do `StringValue`.
- Combate bloqueia a viagem por 15 s (cliente e servidor rastreiam dano recebido).
- O ponto `PORTÃO` fica próximo do portão principal da muralha; `ZONA-TREINO` fica junto da `BASE-TREINO`; `PERCURSOS` fica junto das Torres/Parkour.

Mais detalhes do sistema em [[Viagem Rápida]].

## Spawns por time

| Time | Cor do time | SpawnLocations |
|---|---|---|
| `[C] Civil` | New Yeller | 3 em `Workspace.LADO DE FORA` |
| `[PR] Praças` | Bright green | `Build-EB` (2) |
| `[GD] Graduados` | Parsley green | `Build-EB` (4) |
| `[OF] Oficiais` | Really red | `Build-EB` (2) |
| `[BAC] Comandos` | Really black | `Base-BAC` (5) |
| `[FE] Forças Especiais` | Maroon | `Base-FE` (5) |
| `[CIE] Centro de Inteligência do Exército` | Lily white | `Base-CIE` (5) |
| `[PE] Polícia do Exército` | Deep blue | `Base-PE` (5) |

Todos os `SpawnLocation` são `Neutral=false`, `AllowTeamChangeOnTouch=false`, `Enabled=true`, `Duration=10`.

## Observações estruturais
- `Workspace.FE_BASE` é uma Part órfã em (2608, 3, 4143) com um `ExclusiveTeam` = `[FE] Forças Especiais`; nenhum script a usa (o destino real fica dentro de `Workspace["Viagem Rapida"]`).
- Existem **2 modelos `BankBuild`** (em (767,12,4436) e (767,12,4224)), somando **8 `CaixaEletronico`**.
- `Workspace.LADO DE FORA.PLANALTO.teleportador.teleporter` é um placeholder `print("Hello world!")` — o teleportador do Planalto não funciona.
- As pastas `Pavimento_*`, `Estrutura`, `Circulacao` e `Terreo` (interiores da Casa Civil) estão vazias no Edit; os modelos de mobiliário/iluminação existem apenas como pastas vazias homônimas.
- `Workspace.HD Admin` e `Workspace.TopbarPlus` são pacotes de terceiros (administração e ícones), fora do escopo deste documento.

## Links
[[Visão Geral]] · [[Viagem Rápida]] · [[Portas e Interações do Mundo]] · [[Torres]] · [[Parkour e Obby]] · [[Heist Joalheria]] · [[Regras]] · [[Estados]]
