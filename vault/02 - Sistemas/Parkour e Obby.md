---
tags: [sistema, parkour, obby, fisica]
status: parcial
---

# Parkour e Obby

## Identificação
- **Objetivo:** percorrer pistas de obstáculos (parkour com pontes de corda, torres e obby) e estabilizar fisicamente as partes penduradas por `RopeConstraint`.
- **Localização (instâncias):**
  - `Workspace.Parkour 1` (64 filhos), `Parkour 2` (50), `Parkour 3` (57), `Parkour 4` (45) — cada um com `botao-parkourN`, `fim-parkourN`, `Passou-parkourN`, partes com `RopeConstraint`/`Attachment`s, `TrussPart` e `UnionOperation`.
  - `Workspace.Kit-Obby` (4 Parts: `botao-torre`, `Passou-torre`, `Part`, `fim-torre`).
  - `Workspace.Torre 1` e `Torre 2` (percursos verticais).
- **Arquivos/scripts envolvidos:** `ServerScriptService.RopeDamper`; `ServerScriptService.TorreServer` e `StarterGui.TorreUI.TorreClient` (controle das provas de parkour, ver [[Torres]]); scripts `ClickDetector.Script` dos botões (todos `print("Hello world!")`).

## Funcionamento

### Pistas de parkour
- As pistas são modelos estáticos com plataformas, trusses, um trecho de corda e uma ponte suspensa por `RopeConstraint` entre `Attachment`s.
- Cada pista tem botão, linha de chegada e placar. A configuração da prova (duração, ranking) é feita pelo sistema de [[Torres]] (`TorreServer`/`TorreClient`) — o servidor procura as partes `botao-parkourN` / `fim-parkourN` / `Passou-parkourN`.
- Os `ClickDetector` dos botões existem, mas os scripts dentro deles são placeholders `Hello world!`; quem ativa é o `ProximityPrompt` criado em runtime pelo `TorreServer`.
- `parkour5` não existe: a prova “parkour5” do `TorreServer` nunca é configurável.

### `RopeDamper` — amortecimento angular (física)
- Varre o Workspace por `RopeConstraint`s, registra as `BasePart`s não ancoradas nas pontas (`Attachment0`/`Attachment1`) e aplica amortecimento por `RunService.Heartbeat`.
- Duas implementações completas estão **concatenadas no mesmo script**:
  1. **Primeira (linhas 1–129):** `PASSIVE_DAMPING = 0.78` por frame (corrigido por `dt`/60fps), limite `MAX_ANGULAR_SPEED = 0.5 rad/s`, ignora velocidade < 0,01; aplica `AssemblyAngularVelocity = angVel * dampFactor` todo frame.
  2. **Segunda (linhas 130–258):** o trecho começa dentro de um comentário `--[[ ... --]]`, mas o código após `--]]` **executa de novo**: `MAX_ANGULAR_SPEED = 1.5`, `DAMPING_STRENGTH = 0.85`, `TARGET_SPEED_MULT = 0.05`; só age quando `speed > 1.5`, reduzindo para `max(speed * 0.85, 0.075)`.
- Resultado prático: dois loops `Heartbeat`, dois registros de parts e dois loops de scan (a cada 5 s, varrendo o Workspace inteiro) rodando ao mesmo tempo.
- Partes com `AncestryChanged` são removidas do registro; partes ancoradas também.

## Dependências
- **Módulos utilizados:** nenhum.
- **Serviços:** `RunService` (`Heartbeat`), `Workspace.DescendantAdded`.
- **Eventos recebidos:** criação de novas `RopeConstraint`s.
- **Dados consumidos:** `AssemblyAngularVelocity`, `Anchored`, `Attachment0/1`.
- **Dados produzidos:** escrita em `AssemblyAngularVelocity` (física do servidor).

## Integrações
- **Torres:** as pistas são configuradas e rankeadas pelo `TorreServer` ([[Torres]]).
- **Jogadores:** qualquer avatar em cima das pranchas aplica torque; o amortecimento limita a inclinação a 0,5 rad/s (primeira implementação) e 1,5 rad/s (segunda).
- **Falha de dependência:** sem `RopeConstraint`s, o script fica só escaneando o Workspace a cada 5 s.

## Implementação
- **Funções importantes:** `registerPart`, `scanForRopeParts` (duas versões), `Heartbeat` (dois).
- **Variáveis relevantes:** `trackedParts` (duas tabelas), `PASSIVE_DAMPING`, `MAX_ANGULAR_SPEED`, `DAMPING_STRENGTH`, `SCAN_INTERVAL = 5`.
- **Algoritmos:** decaimento exponencial frame-rate independent (`PASSIVE_DAMPING ^ (dt / (1/60))`); hard cap por normalização do vetor; segunda passada com mínimo de 0,075 rad/s.
- **Limitações conhecidas:**
  - Código duplicado por concatenação de versões: mantém dois sistemas completos ativos (custo e comportamento duplicados).
  - Scan completo do Workspace a cada 5 s (custo crescente com o tamanho do mapa).
  - Sem limite de parts rastreadas nem verificação de jogador/autor.
  - A segunda implementação escreve `AssemblyAngularVelocity` só quando speed > 1,5; a primeira sempre decai.
  - Não há proteção anti-exploit: um jogador pode balançar a prancha o quanto quiser (dentro dos caps).

## Estado
**Parcialmente implementado.** As pistas existem e o amortecimento funciona, mas o `RopeDamper` está duplicado no mesmo script e a prova `parkour5` está ausente.

## Rastreabilidade
- `ServerScriptService.RopeDamper` → `local PASSIVE_DAMPING = 0.78` / `local MAX_ANGULAR_SPEED = 0.50`.
- `ServerScriptService.RopeDamper` → segundo bloco após `--]]`: `local MAX_ANGULAR_SPEED = 1.5` / `local DAMPING_STRENGTH = 0.85`.
- `ServerScriptService.RopeDamper` → `workspace.DescendantAdded` → `if desc:IsA("RopeConstraint")`.
- `Workspace.Parkour 1` → partes com `RopeConstraint` e `Attachment0/1` (ponte de corda).
- `ServerScriptService.TorreServer` → `["parkour1"]..."["parkour4"]`, `"parkur5"`, `"parkour5"` (2 pistas fantasma).

## Links
[[Torres]] · [[Portas e Interações do Mundo]] · [[Mundo]] · [[Regras]] · [[Estados]]
