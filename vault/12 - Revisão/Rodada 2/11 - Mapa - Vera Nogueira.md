---
tags: [revisao, rodada-2, mapa]
status: concluido
---

# Mapa - Vera Nogueira

## Resumo

Rodada 2 de correção do mapa. Antes de mexer em qualquer coisa, verifiquei no Studio o que a Rodada 2 anterior já tinha resolvido (não refiz): **W-01** (laje do TAF ancorada), **W-02** (4 SpawnLocations pretos agora com `Enabled=false`), **W-04** (portão da muralha com caminho e patente corrigidos), **W-10** (0 welds com ponta `nil` em 1.301), **W-12** (a rua solta da raiz agora está ancorada), **W-14** (truss do Parkour 1 visível) e **W-15** (254 Models com `PrimaryPart`, a maioria no TAF). Executei 6 findings seguros: **M-02, M-05, M-13 (guarda), M-15, M-16, M-19**. **M-12 e a espessura do M-13 eram falsos positivos** (comprovado por medição) e foram documentados em vez de "corrigidos". **M-06/M-09/M-10/M-11** ficaram só com plano detalhado, como pedido. Nenhum playtest, nenhuma mudança fora do Workspace.

## Findings executados

| ID | Gravidade | Mudança | Antes → Depois | Verificação | Status |
|----|-----------|---------|----------------|-------------|--------|
| M-02 | Alta | Kit-Obby elevado no eixo Y | bottom mín. -9,00 → **1,50** (top 10,50); posições: botão -4,25→6,25, Passou -4,50→6,00, Part -6,75→3,75, fim -8,89→1,61 | `GetPartBoundsInBox` (folga 0,2): só intersecta as lajes de piso; nenhuma nova colisão | **Corrigido** (+10,50 studs) |
| M-05 | Média | `Base-PE.PORTAO-BAC` → `PORTAO-BPE`; `Base-FE.PORTAO-BAC` → `PORTAO-BFE`; `ObjectText` do portão FE "C.I.E." → "B.F.E."; scripts dos 2 portões atualizados | 3 modelos chamados `PORTAO-BAC` → **1** (só a BAC, correto); FE com 2 rótulos trocados → 0 | Script de cada base resolve o portão do próprio modelo (`script cita PORTAO-X | existe no modelo? true` nas 4) | **Corrigido** |
| M-12 | Média | **Nenhuma peça adicionada** | Grade do bbox: 12/144 sem hit → os 12 são margem do bbox, **0 dentro da laje real** (coordenada local x=416; half = 175,6) | Laje `351,2 × 1 × 831,5` cobre o TAF inteiro | **Fechado - falso positivo** |
| M-13 | Média | Guarda defensiva `if plr and char:FindFirstChild("Humanoid") and ...` nos 4 `Base-*.Barreira-Letal.Script`; 4 partes `Part` renomeadas para `Barreira-Letal` | 0/4 → **4/4** scripts com guarda; espessura real **0,5** (não 0) | Fonte dos 4 scripts relida; `Union` já tinha `if plr and ...` | **Corrigido** (espessura: falso positivo) |
| M-15 | Baixa | `MCP_Test_Marker` destruído | 1 → **0** | `FindFirstChild("MCP_Test_Marker")` = nil; nenhum script o referenciava | **Corrigido** |
| M-16 | Baixa | 53 BaseParts da raiz agrupadas em 4 pastas novas | BaseParts na raiz 54 → **1** (`Terrain`, que precisa ficar na raiz) | `Mapa-Pisos`=10, `Mapa-Ruas`=18, `Mapa-Limites`=22, `Mapa-Legado`=3; nenhum script referencia `workspace.Part`/`FindFirstChild("Part")` | **Corrigido** |
| M-19 | Baixa | Só caso claro: 10 partes `Vidro` da Joalheria `SmoothPlastic` (transp. 0,75) → `Glass` | 0/10 → **10/10**; `EmitterGlass` (10) mantidos | Heurística nome × material em todo o Workspace: só restou o `EmitterGlass` | **Parcial** (duvidosos documentados) |

## Detalhe: como reverter cada mudança

- **M-02:** `Position -= Vector3.new(0, 10.5, 0)` nas 4 partes do `Kit-Obby`.
- **M-05:** renomear de volta para `PORTAO-BAC` nos dois modelos e trocar a string nos 2 scripts; `ObjectText` de volta para "C.I.E.".
- **M-13:** reverter as guardas com `multi_edit` e renomear `Barreira-Letal` → `Part`.
- **M-15:** irreversível (`Destroy`); a parte era `Part 2×2×2` ancorada em (-799,-1721,8440), Plastic.
- **M-16:** mover os filhos das 4 pastas de volta para `Workspace` e apagar as pastas.
- **M-19:** voltar `Material` das 10 partes para `SmoothPlastic`.

## Verificação do que já foi feito (não refeito)

| Item | Como verifiquei | Estado |
|---|---|---|
| W-01 piso TAF ancorado | laje `Part 351,2×1×831,5` em (2528.8, 1.5, 5409.1): `Anchored=true` | OK |
| W-02 spawns pretos | 4 SpawnLocations `Black` com `Enabled=false` (PE, CIE, BAC, FE) | OK (mitigado) |
| W-04 portão da muralha | script lê `game.Workspace["segmento-muro"]["Portao-base"]` e compara `patente.Value == "[Cb]"` | OK |
| W-10 welds inválidos | 1.301 Weld/WeldConstraint/Motor6D/RopeConstraint, **0** com ponta `nil` | OK |
| W-12 laje solta | a única parte não ancorada na raiz agora é `chao_planalto`; a rua em (1550,1,4537) foi ancorada | OK (a laje do Planalto ficou de fora) |
| W-14 truss do Parkour 1 | `TrussPart` com `Transparency=0` | OK |
| W-15 PrimaryParts | 254 Models com `PrimaryPart` (218 no TAF-REC); modelos de zona de topo seguem sem - registro, não é meu finding | OK (registrado) |

## Não executados - plano detalhado

### M-06 - Base-BAC e Base-PE são a mesma construção (99,6%)
1. Eleger a BAC como matriz e transformar em um pacote/variante reutilizável (Package ou `Model` clonado via script de build).
2. Aplicar as diferenças observadas na PE (hoje só o nome do portão e o time dos scripts) como variante declarativa.
3. Manter as duas instâncias no Workspace (não quebrar teleportes/spawns) até um playtest validar a troca.
4. **Risco:** mexer em 2×~4.900 descendentes; qualquer correção precisa ser replicada. **Bloqueio:** decisão do dono sobre identidade visual própria por divisão.

### M-09 - Palácio/Casa Civil isolado a 1.491 studs
Opções: (a) mover a Casa Civil para perto do eixo cívico da cidade; (b) manter onde está e criar ligação viária + sinalização + ponto de Viagem Rápida; (c) assumir como "complexo fora do mapa" e fechar o perímetro oeste. A borda do piso já corta o prédio em 12 studs (x=-499 vs -487): qualquer opção exige alinhar o piso. **Só com decisão do dono e playtest.**

### M-10 - Perímetro oeste sem muro
1. Medir a faixa livre da borda oeste (x≈-487) entre z 3.706 e 5.754.
2. Reaproveitar o padrão do muro existente (segmentos de 1 stud de espessura + altura ~11) ou barreira invisível.
3. Checar colisão com prédios da cidade encostados na borda.
**Risco:** altera silhueta da cidade; precisa de playtest para ver se alguém cai.

### M-11 - `REC-TAF` vazia
Opção recomendada: remover a pasta e corrigir [[Regras]] (que hoje a cita como parte do complexo). Alternativa: preencher com os modelos reais de TAF, mas eles já vivem em `TAF-REC` e duplicar seria pior. **Bloqueio:** confirmar que nada mais referencia `REC-TAF` (nenhum script referencia - grep).

## Correções ao meu relatório da Rodada 1

1. **M-13 "espessura 0":** falso positivo. As partes e portas mediam **0,5 stud**; meu relatório arredondou com `%.0f` e exibiu "0". A espessura estava adequada.
2. **M-12 "buracos de piso no TAF":** falso positivo. A laje cobre o TAF inteiro; as amostras sem hit eram a margem do bounding box.
3. **M-23 "41 ProximityPrompts":** contagem errada. São **42** (são 11 na Joalheria: 10 "Roubar" + 1 "Abrir" do botão da cor), 7 ClickDetectors = 49 POIs no total.
4. **M-01:** continua real (TeamColor `Black` sem time), mas foi mitigado por W-02 (`Enabled=false`); não reativei nada.

## Reavaliação pós-mudanças

Passada de reavaliação depois das correções:

- **Contadores (medidos ao final):** 23.772 BaseParts, 40 não ancoradas, 31 SpawnLocations, 42 ProximityPrompts, 7 ClickDetectors, 9 pontos de Viagem Rápida, 1 BasePart na raiz (`Terrain`). Meu delta líquido foi **-1** parte (o `MCP_Test_Marker`), sem criar nenhuma parte; o total subiu +27 em relação à minha contagem da Rodada 1 por trabalho paralelo de outros agentes (inferido, não atribuível a mim). Partes fora do mapa: só `chao_planalto`, `Baseplate` e `Terrain` (as conhecidas). Nada novo apareceu.
- **Kit-Obby:** bottom 1,50 / top 10,50; não intersecta nada além das lajes de piso que o sustentam.
- **Portões:** os 4 scripts resolvem os 4 modelos (BAC/BPE/CIE/BFE); nenhum script referencia nome antigo.
- **Barreira letal:** 4/4 scripts com guarda; nada mais referencia a parte pelo nome antigo.
- **Raiz:** só `Terrain` sobrou como BasePart; `Camera` segue como está; as 4 pastas `Mapa-*` existem com 53 partes.
- **Novos problemas introduzidos:** nenhum identificado. O único resíduo consciente é `chao_planalto` continuar não ancorado dentro de `Mapa-Legado` (M-04, não atribuído; ancorar no lugar só congelaria o lixo no ar).

## Inventário revisado

- **Scripts do Workspace alterados (multi_edit):** 6
  - `Workspace.Base-PE.botao.ProximityPrompt.Script`
  - `Workspace.Base-FE.botao.ProximityPrompt.Script`
  - `Workspace.Base-BAC.Barreira-Letal.Script`
  - `Workspace.Base-PE.Barreira-Letal.Script`
  - `Workspace.Base-CIE.Barreira-Letal.Script`
  - `Workspace.Base-FE.Barreira-Letal.Script`
- **Instâncias alteradas via `execute_luau`:** 4 partes do Kit-Obby (posição), 2 modelos de portão (nome), 1 ProximityPrompt (ObjectText), 4 partes `Part` → `Barreira-Letal` (nome), 10 partes `Vidro` (material), 53 BaseParts (parent), 4 Folders criados, 1 `MCP_Test_Marker` destruído.
- **Documentos do vault revisados:** [[Manual da Revisão]], [[Regras]], [[Mundo]], [[Mapa - Guia de Zonas]].
- **Nada foi alterado fora de `Workspace`** e nenhum playtest foi rodado.

## Erros na documentação existente

1. **[[Regras]] - "Treinamento":** continua dizendo que `REC-TAF` (REC-F1/F2/F3) compõe o complexo; são 3 pastas vazias (M-11, não corrigido por depender de decisão).
2. **[[Mundo]] - spawns:** a tabela ainda não registra os 4 SpawnLocations pretos (agora desativados). A informação do documento está incompleta, não errada.
3. **[[Mapa - Guia de Zonas]] atualizado:** portão da muralha (funcional), nomes dos portões das bases, Kit-Obby (elevado) e organização da raiz.

## Perguntas em aberto

1. `chao_planalto` (M-04): mover para o Planalto, remover ou ancorar onde está?
2. O Kit-Obby elevado (botão a 6,25 studs) deve ser um percurso com salto ou o botão precisa ficar no nível do piso?
3. `EmitterGlass` da Joalheria: trocar para Glass também (10 partes) ou é emissor de propósito?
4. Perímetro oeste (M-10): muro visível ou barreira invisível?
5. Casa Civil (M-09): mover, sinalizar ou assumir fora do mapa?
6. `REC-TAF` (M-11): remover a pasta?

## Links

[[Home]] · [[Equipe de Revisão]] · [[Mapa - Guia de Zonas]] · [[Mundo]] · [[Regras]] · [[11 - Mapa - Vera Nogueira]] · [[Manual da Revisão]]
