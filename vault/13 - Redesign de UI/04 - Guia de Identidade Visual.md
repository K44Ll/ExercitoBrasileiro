---
tags: [eb, ui, identidade-visual, design-system, redesign]
status: rodada-3 (regenerado na Rodada 4)
autor: Luna Azevedo
data: 2026-12-16
studio_id: f4086611-5482-4136-b54c-4a6a44edff81
---

# 04 - Guia de Identidade Visual

> [!info] Papel deste documento
> Especifica a identidade visual do **Exército Brasileiro [EB]**: o que é sober, o que é acento, o que é estado. É a referência de qualquer GUI nova ou redesenhada.
> **Base técnica:** `ReplicatedStorage.UITheme` v2.0.0 (tokens reais do jogo) e o que foi aplicado nas 10 GUIs da Rodada 3, registrado em [[06 - Redesign por GUI]]. Todos os contrastes deste documento foram **calculados** (WCAG 2.x, luminância relativa), não estimados.
> Documentos irmãos: [[01 - Pesquisa e Diretrizes]] · [[02 - Inventário de GUIs]] · [[03 - Arquitetura do Sistema de UI]] · [[05 - Auditoria Multiplataforma]].

> [!note] Versão
> Este arquivo foi perdido na Rodada 2 e regenerado na Rodada 4 a partir do `UITheme` v2 e do redesign aplicado. Onde a identidade propõe algo que **ainda não é token** do `UITheme`, o texto marca **[extensão proposta]**.

## 1. Essência

### 1.1 Personalidade

**Institucional, sóbria, hierárquica, legível.** A interface do EB não é uma UI de jogo arcade: é a sinalização de uma instituição - placa de repartição, painel de comando, ficha funcional. O jogador deve sentir que está dentro de uma organização, não num cassino.

| É | Não é |
| --- | --- |
| Sóbrio | Apagado |
| Hierárquico | Decorativo |
| Preciso | Arredondado demais |
| Legível | Cheio de detalhes |
| Verde institucional | Verde-neon |

### 1.2 Os cinco princípios

1. **Legibilidade é patente.** Texto legível em qualquer tela vence qualquer efeito. Contraste é medido, não sentido.
2. **Uma superfície, um nível.** Profundidade vem de camadas (`Background` → `Surface` → `SurfaceRaised`), não de sombras pesadas.
3. **Cor tem função.** Verde = ação/positivo · âmbar = atenção · vermelho = perigo · dourado = honra (patente/medalha). Nunca os três como decoração no mesmo grupo.
4. **Movimento com propósito.** 0,12-0,28 s, sem quique, sem pulsar decorativo. Quem pediu movimento reduzido recebe 0.
5. **Um token, um lugar.** Nenhum hex solto em GUI: cor, fonte, raio, espaçamento e tempo vêm do `UITheme`.

### 1.2a Tom de voz

Rótulos curtos em português do Brasil institucional: "Confirmar", "Cancelar", "Equipar", "Comprar", "Fechar", "Salvar". Sem gírias e sem inglês misturado no rótulo do jogador. Números de moeda abreviados com uma casa consistente (`1,2 mil` · `1,8 mi`).

## 2. Paleta

### 2.1 Cores base (tokens do `UITheme` v2)

| Token | Hex | RGB | Uso |
| --- | --- | --- | --- |
| `Background` | `#0C110E` | 12, 17, 14 | fundo de app, HUD, scrim opaco |
| `Surface` | `#151D18` | 21, 29, 24 | painel, corpo de menu |
| `SurfaceRaised` | `#1D2821` | 29, 40, 33 | card, linha de lista, botão secundário, toast |
| `SurfaceSunken` | `#111713` | 17, 23, 19 | trilho de barra, input, área de scroll |
| `Border` | `#314639` | 49, 70, 57 | borda de 1 px |
| `Text` | `#EEF4EF` | 238, 244, 239 | texto primário |
| `TextMuted` | `#9DADA2` | 157, 173, 162 | texto secundário, legenda |
| `Disabled` | `#606C63` | 96, 108, 99 | texto/elemento desabilitado |
| `Overlay` | `#040705` | 4, 7, 5 | fundo de modal (com `Opacity.Overlay = 0.5`) |

### 2.2 Cores de ação e semântica

| Token | Hex | Papel | Regra |
| --- | --- | --- | --- |
| `Accent` | `#54A965` | ação primária, seleção | **texto por cima é `TextOnAccent`**, nunca branco |
| `AccentStrong` | `#70CF82` | foco, hover de destaque | anel de foco de gamepad |
| `AccentDim` | `#2D693C` | acento apagado | preenchimento (nunca texto fino) |
| `TextOnAccent` | `#0A100B` | rótulo sobre `Accent` | 6,63:1 |
| `Success` | `#46B56A` | confirmação, vida cheia, aliado | + ícone/texto |
| `Warning` | `#D3A94B` | atenção, custo alto, bloqueio | + ícone/texto |
| `Danger` | `#C64545` | erro, ação destrutiva, inimigo | preenchimento/ícone; **texto pequeno só com 4,5:1+** |
| `Info` | `#5894C4` | informação neutra | 5,28:1 sobre `Surface` |
| `Focus` | `#70CF82` | anel de foco | igual a `AccentStrong` |

### 2.3 Extensões propostas (ainda não no `UITheme`)

| Nome | Hex | Para quê | Contraste medido |
| --- | --- | --- | --- |
| `DangerText` | `#EA7B7B` | **texto** vermelho sobre superfície escura (`Danger` como texto dá só 3,55:1) | 6,24:1 sobre `Surface` |
| `SelectedFill` | `#1F3A27` | fundo de linha selecionada | texto 11,12:1 · muted 5,28:1 |
| `Honor` | `#C9A227` | dourado de patente/medalha | 7,11:1 sobre `Surface` |
| `Rarity.Comum` | `#8A9A8F` | raridade de item | 5,15:1 sobre `SurfaceRaised` |
| `Rarity.Raro` | `#6FA8D8` | raridade de item | 6,00:1 sobre `SurfaceRaised` |
| `Rarity.Épico` | `#B48CE0` | raridade de item | 5,64:1 sobre `SurfaceRaised` |
| `Rarity.Lendário` | `#D9B45A` | raridade de item | 7,71:1 sobre `SurfaceRaised` |

### 2.4 Matriz de contraste medida

Texto normal exige **4,5:1**; texto grande (≥ 24 px ou 18,7 px bold), ícones e bordas de controle exigem **3:1** (WCAG 2.2 AA).

| Par | Contraste | Veredito |
| --- | --- | --- |
| `Text` × `Background` | **17,08:1** | ✅ |
| `Text` × `Surface` | **15,42:1** | ✅ |
| `Text` × `SurfaceRaised` | **13,66:1** | ✅ |
| `Text` × `SurfaceSunken` | **16,28:1** | ✅ |
| `TextMuted` × `Surface` | **7,32:1** | ✅ |
| `TextMuted` × `SurfaceRaised` | **6,48:1** | ✅ |
| `Accent` × `Surface` (texto/ícone) | **5,93:1** | ✅ |
| `AccentStrong` × `Surface` | **8,96:1** | ✅ |
| `TextOnAccent` × `Accent` | **6,63:1** | ✅ (rótulo padrão do botão primário) |
| `TextOnAccent` × `AccentStrong` | **10,02:1** | ✅ |
| `Success` × `Surface` | **6,62:1** | ✅ |
| `Warning` × `Surface` | **7,82:1** | ✅ |
| `Info` × `Surface` | **5,28:1** | ✅ |
| `Info` × `SurfaceRaised` | **4,68:1** | ✅ (limite) |
| `Danger` × `Surface` (texto pequeno) | **3,55:1** | ❌ texto · ✅ ícone/barra - usar `DangerText` |
| `Disabled` × `Surface` | **3,13:1** | ⚠️ isento (desabilitado) - mínimo para ainda ser lido |
| `Border` × `Surface` | **1,69:1** | ❌ nunca como única affordance |
| `Focus` × `Background` | **9,92:1** | ✅ anel de foco |
| `#FFFFFF` × `Accent` | **2,90:1** | ❌ **proibido** |
| `Text` × `Accent` | **2,60:1** | ❌ **proibido** |
| `#FFFFFF` × `Danger` (preenchido) | **4,84:1** | ✅ única exceção de branco puro em texto |
| `TextOnAccent` × `Warning` (preenchido) | **8,74:1** | ✅ |
| `TextOnAccent` × `Success` (preenchido) | **7,40:1** | ✅ |
| `Text` × `AccentDim` (preenchido) | **5,89:1** | ✅ |
| `TextMuted` × `AccentDim` | **2,79:1** | ❌ |
| `AccentDim` × `Surface` | **2,62:1** | ❌ só preenchimento, nunca texto/traço fino |

### 2.5 Regras de uso da cor

1. **90% da tela é neutra** (`Background`/`Surface`/`SurfaceRaised`), ~8% acento, ~2% semântica.
2. **Nunca branco puro como fundo de painel** e nunca texto branco sobre verde/amarelo claro.
3. **Nunca só cor para indicar estado**: seleção ganha ✓/barra lateral/anel; raridade ganha rótulo; perigo ganha ícone.
4. **Dourado é de honra** (patente, medalha, destaque cerimonial), não de botão genérico.
5. Testar todo texto sobre cena clara, escura e poluída - o HUD fica sobre o mundo 3D.
6. Respeitar `GuiService.PreferredTransparency` multiplicando a transparência dos painéis de texto.

## 3. Tipografia

### 3.1 Famílias (máximo 2)

| Papel | Fonte | Regra |
| --- | --- | --- |
| **Display** | **Michroma** | Só títulos, sempre MAIÚSCULA, **mínimo 20 px** (ideal 24+). Nunca corpo, nunca botão, nunca abaixo de 20. |
| **Corpo** | **Gotham** (Regular / Medium / Bold / Black) | Todo o resto: rótulos, listas, descrições, números. |

Proibido: `LegacyArial`, fonte decorativa em corpo, mais de 2 famílias no jogo.

### 3.2 Escala

Tokens de `Theme.Typography.Sizes` + o valor derivado usado nos painéis:

| Nível | Tamanho | Fonte / peso | Uso |
| --- | --- | --- | --- |
| `Caption` | 12 | Gotham Medium | metadados, contadores, legendas, hint |
| `Body` | 14 | Gotham Regular/Medium | texto padrão, botões, listas |
| `BodyStrong` | 16 | Gotham Bold | valor monetário, linha de destaque |
| `Subtitle` | 18 | Gotham Bold | título de seção/card |
| `Title` | 24 | Michroma (MAIÚSC.) | título de painel grande |
| `Display` | 32 | Michroma (MAIÚSC.) | splash, título de menu |
| *(derivado)* | **20** | Michroma (MAIÚSC.) | título de painel compacto (Rádio, Config, Viagem) - **não é token do UITheme**; promover na próxima versão |

**Regras da escala**

- Piso absoluto: **12 px** em qualquer lugar do jogo (o mínimo da engine é 9; o mínimo legível em mobile é 14 para conteúdo interativo).
- Uma tela usa **no máximo 4 tamanhos**; um painel, no máximo 3.
- Título de painel: 20 (compacto) ou 24 (grande). Nunca 18 em Michroma, nunca 32 fora de splash.
- `Text` vira `TextSize` fixo + `AutomaticSize`; `TextScaled` **só** com `UITextSizeConstraint` (mín. 14). Nunca `TextScaled` + `AutomaticSize` no mesmo label.
- `LineHeight`: 1 no texto de uma linha; 1,2 no corpo que quebra linha.
- Sem "letter-spacing" falso com espaços entre letras (a engine não suporta tracking).
- Números: alinhamento à direita em listas/valores; largura reservada para não "tremer" ao mudar o valor.
- Rótulo de jogador em PT-BR; nomes técnicos internos podem ficar em inglês.

## 4. Espaçamento e grade

Grade de **4 px**, ritmo de **8**.

| Token | Valor | Uso |
| --- | --- | --- |
| `XXS` | 2 | ajuste óptico, separador |
| `XS` | 4 | gap interno de chip, raio de respiro |
| `S` | 8 | gap entre itens da mesma função |
| `M` | 12 | padding mobile, gap entre controles |
| `L` | 16 | padding de painel (desktop), margem de tela |
| `XL` | 24 | separação entre seções |
| `XXL` | 32 | separação entre blocos de tela |

`Padding.Panel = 16` · `Padding.PanelMobile = 12` · `Padding.List = 8` · `ScreenMargin = 12`.

**Regras de composição**

- **Contêiner em Scale, conteúdo em Offset.** O painel ocupa a tela (com `UISizeConstraint`); botão de 44 px e texto de 14 px são legíveis em qualquer tela.
- Alvo de toque: **44×44 mínimo**, 48 para ação primária.
- Alturas padrão de linha: 44 (compacta) · 56 (padrão) · 72 (com controle/descrição).
- `UIPadding`/`UIListLayout.Padding` para espaçar - nunca Position manual.
- Proximidade: mesma função mais perto; grupos diferentes mais longe.
- Nada importante nas zonas reservadas do mobile (joystick, pulo, cantos inferiores).

## 5. Raios

| Token | Valor | Uso |
| --- | --- | --- |
| `Chip` | 4 | badge, tag, pílula de texto |
| `Small` | 6 | chip maior, miniatura |
| `Control` | 8 | botão, input, linha de lista |
| `Panel` | 8 | painel, card, HUD |
| `Modal` | 12 | modal e popover |
| `Pill` | 999 (`UDim.new(1,0)`) | **só** toggle, avatar, tag em pílula |

Proibido: cantos 100% arredondados em painéis (o ACS usa 14× hoje), raios fora da escala, raio diferente para elementos da mesma função.

## 6. Bordas

| Regra | Detalhe |
| --- | --- |
| Espessura | **1 px** (`Theme.Stroke.Thickness`). 2 px (`Emphasis`) só para anel de foco/estado. |
| Cor | `Border` (`#314639`) sobre superfícies do tema. |
| Posição | Preferir `BorderStrokePosition.Inner` para não invadir o layout. |
| Quantidade | **No máximo 1 `UIStroke` por elemento**, salvo o anel de foco. |
| `BorderSizePixel` | sempre 0 - a borda é o `UIStroke`, nunca a borda legada. |
| Divisores | 1 px `Border`, largura total menos padding. |
| Sem borda | botões preenchidos (Accent/Danger), linhas dentro de lista, HUD transparente. |

## 7. Sombras e elevação

Profundidade preferencialmente por **nível de superfície**, não por sombra:

| Nível | Uso | Como |
| --- | --- | --- |
| `e0` | HUD, elementos inline | sem sombra |
| `e1` | card, linha elevada | `SurfaceRaised` + borda |
| `e2` | painel, popover | `Surface` + borda + `UIShadow` sutil |
| `e3` | modal, toast | `SurfaceRaised` + borda + `UIShadow` mais forte |

`UIShadow` (quando usado): sombra preta, nunca colorida; deslocamento vertical pequeno (2-8 px), desfoque crescente com o nível, opacidade 20-35%. Valores finais calibrados no Studio. **Fallback** se `UIShadow` não estiver disponível: superfície mais clara + borda 1 px (nunca frames falsos de sombra).

Proibido: glow colorido, sombra em todo painel, sombra sobre HUD.

## 8. Gradientes permitidos

`UIGradient` é exceção, não padrão. Permitido **apenas**:

1. **Vinheta de fundo** em menu/splash/loading: `Background` → quase-preto, 2 stops, vertical ou radial.
2. **Preenchimento de barra** (vida/progresso): 2 stops da mesma matiz (`AccentDim` → `Accent`) para dar profundidade, opcional.
3. **Fade de transição** (teleporte, loading): preto ↔ transparente.

Regras: máximo **2 stops**, mesma família de cor, nenhum gradiente em texto, botão ou borda, no máximo 2 `UIGradient` visíveis ao mesmo tempo. Proibido "arco-íris", gradiente em todo painel "porque fica bonito".

## 9. Iconografia

- **Uma única família de ícones outline**, grade de 24 px, traço 2 px (1,5 em 16 px), pontas arredondadas.
- Tamanhos de token: 16 (`Small`), 20 (`Medium`), 24 (`Large`), 32 só em empty state.
- Cor: herda o `TextColor3` do contexto (nunca ícone colorido sem função).
- Ícone sozinho = botão de 44×44 com hitbox invisível + rótulo acessível/tooltip.
- **Sem emoji como ícone no produto final.** Hoje ainda existem placeholders (`🛒` na entrada da Loja, `♫` no botão do rádio, `⚙` no de configurações) até existir a família de ícones licenciada - registrar como dívida.
- Símbolos institucionais (brasão, insígnia, patente) só com asset autorizado - nunca desenhar por conta própria.
- Todo ícone precisa de equivalente textual quando é a única informação (regra: nunca só cor/forma).

Ícones mínimos necessários: fechar ✕, ajustes, loja, rádio, armário, prancheta, torre, viagem, moeda, joia, cadeado, check, chevron, +, −, play, pause, volume, velocidade, aviso, info, vida, munição, jogador, esquadrão, mapa, microfone, relógio, seta.

## 10. Movimento

Tokens: `Fast = 0,12 s` · `Base = 0,18 s` · `Slow = 0,28 s` · easing `Quad`, direção `Out` (`Theme.Motion`).

| Interação | Duração | Easing | Propriedade |
| --- | --- | --- | --- |
| Press (entrada) | 0,09 | Quad Out | `UIScale` 1 → 0,97 |
| Release | `Fast` | Quad Out | `UIScale` → 1 |
| Hover | `Fast` | Linear | cor do fundo (+8% de luz) |
| Foco (gamepad) | `Fast` | Linear | transparência do anel |
| Seleção de linha | `Fast` | Linear | fundo + barra lateral |
| Abrir painel | `Base` | Quad Out | posição (−16 px → 0) + transparência |
| Fechar painel | `Fast` | Quad In | reverso |
| Abrir modal | `Slow` | Quad Out | `UIScale` 0,96 → 1 + fade |
| Toast entra / sai | `Base` / `Fast` | Quad Out / In | transparência |
| Transição de página | 0,24 | Quad Out | fade |
| Fill de barra | 0,2 | Linear | valor (dirigido pelo jogo) |
| Flash de dano | 0,09 | Quad In | transparência 0,35 → 0 |
| Pulso de vida baixa | 1 s em laço | Linear | transparência 0,75 ↔ 1 **só abaixo de 25%** |

**Regras**

- Animar `UIScale`/posição/transparência - **nunca** `TextSize`, `UIStroke.Thickness` ou `Size` de texto.
- `GuiService.ReducedMotionEnabled` → substituir movimento por fade e duração 0-0,09 s. Todo tween novo consulta a preferência.
- Sem "bounce", elastic ou rotação 3D decorativa.
- Movimento infinito só para spinner de carregamento e pulso de vida baixa.

## 11. Estados de interação

Todo controle interativo precisa dos seis. Nenhum interativo sem estado visível; nenhum decorativo com evento.

| Estado | Como aparece | Observação |
| --- | --- | --- |
| **Default** | superfície + borda (ou preenchimento) | |
| **Hover** | fundo +8% de luz ou borda `Accent` | **só mouse** - nunca requisito de informação |
| **Pressed** | escurecer 12% + `UIScale` 0,97 | mouse e toque |
| **Selected** | fundo `Accent` (ou `SelectedFill`) + ✓ + texto `TextOnAccent` | nunca só cor |
| **Focused** | anel de 2 px `Focus` (offset 2) | obrigatório em gamepad/D-pad |
| **Disabled** | transparência 0,5 + `Disabled` no texto + cadeado | nunca só cor |
| **Loading** | spinner + texto, mantendo o tamanho | nunca sumir sem feedback |

Matriz por componente:

| Componente | Hover | Pressed | Selected | Focus | Disabled |
| --- | --- | --- | --- | --- | --- |
| Botão primário | +8% | 0,97 | - | anel | 0,5 |
| Botão secundário | `SurfaceHover` | 0,97 | - | anel | 0,5 |
| Linha de lista | +4% | 0,97 | fill + ✓ | anel | 0,5 |
| Toggle | - | knob anima | `Accent` + "LIGADO" | anel | 0,5 |
| Slider | trilho cresce | knob cresce | - | anel + setas | 0,5 |
| Campo de texto | borda `Accent` | cursor | - | borda `Focus` 2 px | 0,5 |
| Aba | +8% | - | sublinhado `Accent` | anel | 0,5 |

## 12. Composição por tipo de tela

### 12.1 HUD

```
┌────────────────────────────────────────────────────────────┐
│ [status esquerda]                            [radar/estado]│  topo: só leitura
│                                                            │
│                    mira / centro                           │
│                                                            │
│ [vida/supressão]                             [munição/arma]│
│ [interação contextual - centro inferior]     [mobile: jump]│
└────────────────────────────────────────────────────────────┘
```

- Três camadas: **sempre visível** (vida, munição, mira) · **contextual** (prompt, hitmarker, dano) · **sob demanda** (menu, loja, rádio - vão para a pilha de menus, não para o HUD).
- Fundo transparente; nada de painéis grandes sobre o mundo; máxima densidade em cantos, centro livre.
- Contraste sobre o mundo 3D: sempre testar cena clara, escura e poluída.
- Safe areas: `CoreUISafeInsets` para HUD interativo; `DeviceSafeInsets`/`None` só para fundo full-bleed.
- Mobile: respeitar joystick (inferior esquerdo) e pulo (inferior direito); ações frequentes nas thumb zones.
- Hierarquia: o que o jogador está fazendo agora > o que precisa saber > o que pode abrir.

### 12.2 Modal

```
     ╔══════════════════════════════╗
     ║ TÍTULO                   ✕   ║   12 px de raio, máx. 520 px
     ║ ──────────────────────────── ║
     ║ Mensagem curta de 1-3 linhas ║
     ║                              ║
     ║             [Cancelar] [Ok]  ║   ação primária à direita
     ╚══════════════════════════════╝
```

- Scrim `Overlay` com opacidade 0,5 cobrindo a tela; clique atrás bloqueado.
- Largura máxima 520; altura por conteúdo (`AutomaticSize.Y`).
- Título 24 (Michroma) ou 18 (Gotham Bold); corpo 14; ações 44 px.
- Um modal por vez. Foco inicial: ação primária (ou "Cancelar" se destrutivo). `B`/`Escape` fecha. Foco preso (`SelectionGroup`) enquanto aberto.
- Ação destrutiva: `Danger` preenchido com rótulo branco (4,84:1) ou `DangerDim` + texto; nunca ambíguo ("Cancelar" sempre existe).

### 12.3 Menu / painel

```
┌───────────────────────────────────────────┐
│ TÍTULO DO PAINEL                       ✕  │  header 48-56
│ ───────────────────────────────────────── │
│ [linha]                                    │
│ [linha]                                    │  corpo com scroll
│ [linha]                                    │
│ ───────────────────────────────────────── │
│ [Ação secundária]            [Ação primária]│  footer
└───────────────────────────────────────────┘
```

- Janela centrada, `Scale` + `UISizeConstraint` (mín. ~300×260, máx. 720×520).
- Header com título e fechar 44×44; corpo em lista (8 px entre linhas) com scroll; footer com ações.
- Abas no topo quando houver mais de 3 grupos de conteúdo; divulgação progressiva para o resto.
- Uma entrada por função (não ter botão na tela **e** ícone na topbar para a mesma coisa - hoje ocorre na Loja e nas Configurações).

### 12.4 Loja

- Cabeçalho: título + moeda do jogador (sempre visível no contexto de compra).
- Itens em lista (telas estreitas) ou grade (≥ 900 px): imagem/ícone, nome, descrição curta, **preço com o mesmo formato em todo o jogo**, CTA.
- CTA primário `Accent` com rótulo `TextOnAccent`; estado impossível = `Disabled` + cadeado + motivo textual ("Requer patente").
- Raridade: cor **+** rótulo (Comum/Raro/Épico/Lendário).
- Compra → confirmação (modal) com preço e benefício; após compra → estado "Comprado" persistente, sem botão repetido.
- Nunca misturar moedas na mesma vitrine; nunca branco sobre amarelo/verde claro (1,86-2,20:1 medidos antes do redesign).

### 12.5 Notificação / toast / killfeed

```
                                ┌──────────────────────────────┐
                                │ ✓  Compra concluída      ✕    │  topo-direita
                                └──────────────────────────────┘
                                ┌──────────────────────────────┐
                                │ !  Você está em combate       │
                                └──────────────────────────────┘
```

- Posição: topo-direita (desktop), abaixo da topbar; no mobile, topo-centro abaixo da safe area.
- Máximo **3** empilhados, 8 px entre eles; duração 5 s (erro/destrutivo: persistente até fechar).
- Estrutura: ícone de severidade + título curto + corpo opcional + fechar 44×44.
- Cor de severidade na **borda/ícone**, não no fundo inteiro: `Info`/`Success`/`Warning`/`Danger`.
- Nunca bloqueia clique; nunca é o único canal de uma informação crítica (áudio/háptico complementam).
- KilFeed é uma notificação especializada: 32 px de altura, alinhada à direita, 6 s, some com fade.

### 12.6 Loading / splash

- Fundo full-bleed com vinheta; título Michroma 32; barra de progresso (trilho `SurfaceSunken`, fill `Accent`); texto 14 muted.
- Nunca tela branca; nunca sem feedback por mais de 1 s.
- `SoftShutdownUI`: mesma linguagem, mensagem central 18-24.

## 13. Componentes prioritários

Critério: **frequência de uso × risco de acessibilidade/console × quantas telas destravam**.

### P0 - bloqueiam o redesign

1. **Button** (`Primary`, `Secondary`, `Ghost`, `Danger`, `Icon`) - estados completos, foco, mínimo 44×44.
2. **Panel / Window** - header, corpo com scroll, footer; `UISizeConstraint`.
3. **Modal + Scrim + Confirm** - confirmação destrutiva, foco preso, `B` fecha.
4. **ListRow / ItemCard** - unidade repetida de Loja, Armário, Rádio, Viagem, Config, Prancheta.
5. **Field controls** - `TextField`, `Toggle`, `Slider` (config, PIX, rádio, admin).

### P1 - cobertura do jogo

6. **Tabs / SectionHeader**
7. **StatBar / ProgressBar** (vida, fome, sede, oxigênio, cooldown)
8. **Toast / Notification** + **KillFeedEntry**
9. **Badge / Chip** (raridade, status, preço)
10. **Tooltip + KeybindHint** (prompt de input por plataforma)
11. **IconButton + família de ícones**
12. **ShopCard composto + CurrencyDisplay**
13. **Spinner / Loading / EmptyState**

### P2 - completude

14. Dropdown / Select
15. `UIPageLayout` (abas em carrossel)
16. AvatarCard / RankBadge
17. ContextMenu / linha de comando de admin
18. Popover
19. Timer / Countdown (prisão, heist, torre)
20. DataTable (export da Prancheta)
21. RadioPlayer controls
22. Pagination

## 14. Antes / depois conceitual

### 14.1 Loja (aplicado na Rodada 3)

**Antes** - painel 0,88×0,85 com aspect 2:1; 3 cartões de 0,46 com botões de compra de 458 px fixos; títulos Michroma 54; branco sobre `#F0B428` (1,86:1) e `#28C864` (2,20:1); fechar 77×25.

```
┌────────────────────────────────────────────┐
│ 🛒 LOJA                                    │
│ ┌─────────────┐ ┌─────────────┐            │
│ │ VIP         │ │ Dinheiro 2x │  ← 458 px  │
│ │ [Comprar]   │ │  [Comprar]  │    estoura  │
│ └─────────────┘ └─────────────┘            │
│ ┌─────────────┐        [Fechar 77×25]       │
│ │ Rádio       │                            │
│ └─────────────┘                            │
└────────────────────────────────────────────┘
```

**Depois** - painel `Surface` 0,9×0,8 com `UISizeConstraint 280×240…720×520`; título Michroma 24; fechar 88×44; três linhas empilhadas de 94% da largura.

```
┌────────────────────────────────────────────┐
│ LOJA                              [Fechar] │  44
│ ────────────────────────────────────────── │
│ ┌────────────────────────────────────────┐ │
│ │ [img] VIP                              │ │
│ │       Receba acesso total à base...     │ │
│ │                          [ Comprar ]   │ │  44 · Accent + TextOnAccent
│ └────────────────────────────────────────┘ │
│ ┌────────────────────────────────────────┐ │
│ │ [img] Dinheiro 2x                      │ │
│ │       Todos os ganhos multiplicados     │ │
│ │                          [ Comprar ]   │ │
│ └────────────────────────────────────────┘ │
│ ┌────────────────────────────────────────┐ │
│ │ [img] Rádio                            │ │
│ │                          [ Comprar ]   │ │
│ └────────────────────────────────────────┘ │
└────────────────────────────────────────────┘
```

Tokens: `Surface` (painel) · `SurfaceRaised` (linhas) · `Border` 1 px · `Text` 18/14 · `TextMuted` (descrição) · `Accent` + `TextOnAccent` (CTA) · raio 8 · espaço 16/8.

### 14.2 Configurações (aplicado na Rodada 3)

**Antes** - painel quadrado com aspect normalizado em runtime; toggles 50×26; slider de 10 px; texto 8 px; engrenagem 1,25:1.

```
┌──────────────────────────┐
│ CONFIGURAÇÕES        [✖40]│
│ Auto JJS        [●  ]    │  50×26
│ Volume Geral             │
│ ▬▬▬▬▬▬──────────         │  10 px de altura
│ Mutar Rádios    [●  ]    │
└──────────────────────────┘
```

**Depois** - painel 0,9×0,8 (300×320…420×560); linhas de 56/72; toggle 84×44 com estado textual; slider com área de toque de 44 e trilho de 6.

```
┌────────────────────────────────────┐
│ CONFIGURAÇÕES                  [✕] │  44
│ ────────────────────────────────── │
│ ┌────────────────────────────────┐ │
│ │ Auto JJS            [LIGADO ●] │ │  84×44
│ └────────────────────────────────┘ │
│ ┌────────────────────────────────┐ │
│ │ Volume Geral                   │ │
│ │ ▬▬▬▬▬▬●──────────────          │ │  hitbox 44 · trilho 6
│ └────────────────────────────────┘ │
│ ┌────────────────────────────────┐ │
│ │ Mutar Rádios     [DESLIGADO ●] │ │
│ └────────────────────────────────┘ │
└────────────────────────────────────┘
```

### 14.3 HUD do ACS (`StatusUI`) - **conceitual, ainda não aplicado**

Hoje: 262 `GuiObject`s, 253 fundos `#FFFFFF`, SourceSansPro, cantos 100% arredondados, branco sobre branco (1,00:1) em pontos como o "BloodBag". Proposta (Rodada 4):

```
┌──────────────────────────────────────────────────────────┐
│                                                          │
│                        ·  mira  ·                          │
│                                                          │
│ ┌──────────────┐                        ┌───────────────┐ │
│ │ ▮▮▮▮▮▮░░░ 84 │  vida (Succes→Danger)  │ 30 / 90  AK   │ │
│ │ SUP ▮▮░░     │  supressão             │ ▮▮▮▮▮▮▮▮      │ │
│ └──────────────┘                        └───────────────┘ │
│              [ E ] Tratar ferimento                       │
└──────────────────────────────────────────────────────────┘
```

Regras: superfícies do tema com `HudIdle = 0,9`; barra de vida `Success` → `Warning` (< 50%) → `Danger` (< 25%) **com** ícone/percentual; munição em Gotham Bold; prompt contextual com tecla/ícone; remover o menu `Old` legado; separar controles mobile do HUD principal. É a maior migração restante (70% dos GuiObjects do jogo).

## 15. Checklist do designer

- [ ] Toda cor/fonte/raio/espaço/tempo vem do `UITheme` (sem hex solto).
- [ ] Máx. 2 famílias, máx. 4 tamanhos por tela, nada < 12 px (14 no interativo mobile).
- [ ] Michroma só ≥ 20 px e só em título.
- [ ] Contraste ≥ 4,5:1 em texto e ≥ 3:1 em ícone/borda (medido, não estimado).
- [ ] Nunca só cor para indicar estado (✓, ícone, rótulo).
- [ ] `UIPadding` presente; espaçamentos múltiplos de 4.
- [ ] Botões ≥ 44×44; alvos não se sobrepõem.
- [ ] Estados default/hover/pressed/selected/focused/disabled/loading definidos.
- [ ] Foco inicial ao abrir menu; `SelectionGroup` em modal; `B` fecha.
- [ ] `TextScaled` sem constraint nunca; `TextScaled` + `AutomaticSize` nunca.
- [ ] `ScreenInsets` correto (`CoreUISafeInsets` para interativo).
- [ ] Movimento reduzido respeitado.
- [ ] Nenhum decorativo com evento; nenhum interativo sem estado.
- [ ] Testado em telefone, tablet, desktop e TV (Device Simulator) e nos 3 inputs.

## 16. Links

[[Brief do Redesign]] · [[01 - Pesquisa e Diretrizes]] · [[02 - Inventário de GUIs]] · [[03 - Arquitetura do Sistema de UI]] · [[05 - Auditoria Multiplataforma]] · [[06 - Redesign por GUI]] · [[Equipe de Revisão]]
