---
tags: [eb-evolution, mundo, imersao, plano, equipe-9, fase-5]
status: proposta - aguardando aprovacao
autor: Vera Nogueira (Equipe 9 - Mundo e Imersão)
equipe: [Vera Nogueira, Íris Monteiro]
data: 2026-12-17
studio_id: 0fe4df79-cd99-41a1-a8a4-56f0f9d523da
---

# 16 - Plano de Imersão do Mundo

> [!info] Papel deste documento
> Especifica como dar **vida** ao mundo existente de **Exército Brasileiro [EB]** sem reconstruir o mapa: ciclo dia/noite, som ambiente, NPCs, interações contextuais, terminais, portas, elevador, objetos interativos, interiores, garagem, cidade e eventos ambientais. É um plano com viabilidade, custo de performance, risco, dependências e prioridade de cada ideia.
> **Nada foi editado no jogo nesta rodada.** A investigação no Studio foi somente leitura (consulta de hierarquia, propriedades e scripts); não houve playtest, mudança de instância, publicação nem git.

> [!warning] Divergência de identificação
> O [[Brief da Operacao]] registra o `studio_id` `f4086611-5482-4136-b54c-4a6a44edff81`, mas a instância conectada nesta rodada respondeu `0fe4df79-cd99-41a1-a8a4-56f0f9d523da` para o mesmo lugar **Exército Brasileiro [EB]** (`placeId 121821352024962`, `universeId 10150560129`), em modo Edit. Usei o id vivo; fica o registro para o coordenador reconciliar a documentação.

## 0. Resumo executivo

| # | Ideia | Prioridade | Por que agora |
|---|---|---|---|
| 1 | **Ciclo dia/noite + relógio do servidor** | **P0** | A maior alavanca visual e a maior lacuna: `Lighting.ClockTime` está fixo em 16 e não existe script de tempo. Baixo custo se o cálculo for no cliente, mas exige acordo com o anti-cheat. |
| 2 | **Interações contextuais unificadas** | **P0** | Há 42 `ProximityPrompt` ad hoc espalhados pelo mundo; sem um registro único, cada prop novo vira um script novo e um risco novo. |
| 3 | **Paisagem sonora ambiente por zona** | **P1** | `SoundService` está vazio e não há música/ambiente no jogo; som é a camada de imersão mais barata depois da luz. |
| 4 | **NPCs de presença** | **P1** | Só existem 2 modelos com `Humanoid` no Workspace (Kali e Edvaldo); sentinelas estáticos custam pouco e mudam muito a leitura de "lugar habitado". |
| 5 | **Portas e celas funcionais** | **P1** | A lógica já existe em 5 cópias divergentes + `portaconfig` com defeito conhecido; unificar melhora imersão **e** segurança. |

O terminal do Centro de Operações no QG (IMO-04) é a 6ª ideia e fica **bloqueado** até o `InterfaceClient` existir no cliente (hoje ele não está no `ReplicatedStorage`).

## 1. Escopo, método e limites

### 1.1 Objetivo

Investigar e priorizar possibilidades de imersão que caibam no mundo atual - sem mover zonas, sem redesenhar o mapa e sem duplicar serviços do EB Core.

### 1.2 Fontes lidas no vault

| Fonte | Uso |
|---|---|
| [[Brief da Operacao]] | fases, contratos entre equipes, roster (Equipe 9) |
| [[Mapa - Guia de Zonas]] | zonas, POIs, regras de acesso, coordenadas |
| [[Portas e Interações do Mundo]] | inventário e defeitos de portas/prompts |
| [[13 - Iluminação e VFX - Íris Monteiro]] | estado de `Lighting`, 126 luzes (45 sombras), calibração por zona |
| [[Mundo]] | zonas e rede de Viagem Rápida |
| [[08 - Carreira Militar]] | onde cerimônia/evento de carreira pode se encontrar com o mundo |
| [[09 - Centro de Operacoes]] | zonas do mapa Ops, acesso local por prompt no QG, telas |
| [[01 - EB Core - Contratos]] | `InterfaceService`, `EventService`, `PermissionService`, `AuditService` |
| [[Som e Áudio]] | mixer em `SoundGroup`, 341 sons no DataModel, nenhuma música ambiente |
| [[11 - Mapa - Vera Nogueira]] | contagens de referência da Rodada 2 (23.772 BaseParts, 31 spawns, 42 prompts) |

### 1.3 Leitura do Studio (somente leitura)

Ferramentas usadas: `list_roblox_studios`, `list_roblox_skills`, `get_best_practices`, `search_game_tree`, `inspect_instance`, `script_read`, `script_grep` e consultas Luau **puramente de leitura** (contagens e listas, sem escrever em nenhuma instância).

### 1.4 Não-objetivos

- Não editar o jogo, scripts, luzes ou geometria nesta rodada.
- Não reconstruir zonas nem mover prédios (a Casa Civil isolada, M-09, é decisão do dono).
- Não criar serviço paralelo de dados, permissão, eventos ou notificação.
- Não definir regra de negócio de economia, patente ou punição.
- Não construir GUI - a Equipe 6 constrói; o mundo só pede ao `InterfaceService`.

### 1.5 Estado da entrega

| Entregável | Estado |
|---|---|
| Investigação no Studio (leitura) | ✅ |
| Catálogo de ideias com viabilidade/custo/risco/dependências | ✅ |
| Roadmap P0-P3, wireframes, props e critérios de aceite | ✅ neste documento |
| Implementação | ⚪ fora desta rodada |

## 2. Estado atual medido

> Tudo abaixo é leitura do DataModel em Edit, nesta rodada, salvo quando cito o relatório da Rodada 2 ou o vault.

### 2.1 Números do mundo

| Métrica | Valor | Observação |
|---|---|---|
| `Workspace` | 45 filhos diretos · 38.176 descendentes | inclui Terrain, pastas de mapa e zonas |
| `BaseParts` | 23.772 (Rodada 2) | 40 não ancoradas |
| `SpawnLocation` | 31 | 4 pretos desativados (W-02) |
| `ProximityPrompt` | 42 | 24 armários, 10 stands da Joalheria, 5 botões de portão, 1 portão da muralha, 1 botão da Joalheria, 1 Kali |
| `ClickDetector` | 7 | botões de Torre/Parkour/Kit-Obby |
| `Seat` | 127 | 112 no Refeitório |
| `Sound` no Workspace | 298 | 341 no DataModel inteiro (doc Som e Áudio) |
| `ParticleEmitter` | 20 | todos na Joalheria e no FN FAL - nenhum efeito ambiental |
| `Beam` | 2 | efeitos de arma |
| `SurfaceGui` | 19 | placas/decoração |
| Luzes no Workspace | 126 (45 com sombra) | 98 antigas + 28 da Íris |
| Modelos com `Humanoid` | 2 | `Kali` e `Edvaldo` |

### 2.2 Luz e tempo

- `Lighting.ClockTime = 16`, `Brightness = 2`, `GlobalShadows = true`, `ExposureCompensation = -0.1`, `EnvironmentDiffuseScale = 1`, `FogEnd = 100000`, `GeographicLatitude = 0`.
- Filhos de `Lighting`: `Atmosphere`, `SunRays`, `ColorCorrection`, `Bloom` (o relatório da Íris registra os valores e os atributos de reversão `Iris_R1_orig_*`).
- **Não existe ciclo dia/noite.** `script_grep("ClockTime")` encontra apenas o watcher do anti-cheat (`StarterPlayer.StarterPlayerScripts.ACClientSignals`); `GetMinutesAfterMidnight` só aparece no sistema de textura da AK-47.
- As luzes de zona da Íris foram calibradas para o fim de tarde fixo; o próprio relatório avisa que um ciclo dia/noite exigiria recalibração.

### 2.3 Som

- `SoundService` com **0 filhos** no Edit; os `SoundGroup` (`MasterVolume`, `RadiosVolume`) são criados em runtime pelo `AudioConfigManager`.
- Não há música de fundo nem ambiente; os 4 sons loopados são sirene, beep de carga, ear ring e o som vazio do rádio.
- O mixer de volume já existe e é controlado pela `ConfiguracoesUI` (sem persistência).

### 2.4 Interações

- 42 prompts + 7 click detectors, cada um com script próprio ou quase nenhum script.
- Defeitos já documentados em [[Portas e Interações do Mundo]]: `portaconfig` provavelmente morre na Joalheria (`Porta` é Model, sem `Touched`); porta de gamepass sempre invisível; botões de Torre/Parkour com placeholder `print("Hello world!")`; teleportador do Planalto morto; 5 scripts de portão de base diferentes entre si.

### 2.5 NPCs

- Apenas `Workspace.Refeitório.Edvaldo` (usa `Dialog` legado) e `Workspace.LADO DE FORA.Kali` (prompt "Falar").
- `ServerStorage.RBX_ANIMSAVES` guarda animações de Edvaldo, Kali e de um `Rig` (`JJ-ANIM`, `Oi`) - matéria-prima para novos NPCs sem desenhar tudo do zero.

### 2.6 Interiores e Casa Civil

- `Spawn_Presidente`: 1.886 filhos diretos, 1.956 descendentes; as pastas `Terreo`, `Circulacao`, `Estrutura`, `Pavimento_Saloes`, `Pavimento_Gabinete` e `Pavimento_CasaCivil` estão **vazias** - o conteúdo real está solto sob o modelo.
- `Porta_Elevador`: **16 peças em 4 alturas exatas** (y = 7, 24, 42 e 58), todas em x = -433,95, z 5.503,75..5.527,75. O poço/portas dos 4 pavimentos já existem; falta só a lógica.
- Não há script de elevador: `script_grep("Elevador")` não retorna nada.
- `LADO DE FORA`: 208 filhos diretos, 7.152 descendentes - a cidade inteira.
- **Garagem: não existe no mundo.** A busca por "garagem/garage" só encontra as portas do elevador; o desenho de zonas do [[09 - Centro de Operacoes]] trata a garagem como zona conceitual do mapa Ops, não como geometria.

### 2.7 Anti-cheat e luz - risco crítico

`StarterPlayer.StarterPlayerScripts.ACClientSignals` (linhas 794-814) observa seis propriedades de `Lighting`: `Ambient`, `Brightness`, `ClockTime`, `GlobalShadows`, `FogEnd`, `ExposureCompensation`. Qualquer mudança gera um relatório **P-05** (o id está na lista de sinais habilitados, linha 87). Hoje `ACConfig.enforce = false` (modo sombra, `ServerScriptService.AntiCheat.src.ACConfig`), mas um ciclo dia/noite mudaria essas propriedades continuamente e produziria relatórios de todos os clientes - ruído que inviabiliza a triagem se não houver acordo com a Equipe 2.

### 2.8 EB Core e InterfaceService

- `ServerScriptService.EBCore` existe com `InterfaceService`, `EventService`, `PermissionService`, `NotificationService`, `AuditService`, `DataService`, `EconomyService`, `IdentityService`, `Policy`, `Config`, `Types` e `EBCoreBootstrap`.
- **`ReplicatedStorage.EBCore` / `InterfaceClient` não existem no lugar.** O cliente do `InterfaceService` ainda não foi instalado (o contrato prevê `ReplicatedStorage.EBCore.InterfaceClient`). Consequência: qualquer terminal que abra tela via `InterfaceService` fica bloqueado até a Equipe 1 entregar o cliente.
- `StarterGui.OpsCenter` já existe como `ScreenGui` (a casca do Centro de Operações), mas sem `InterfaceClient` não há caminho autorizado de abertura.

## 3. Princípios de imersão

1. **Presença, não volume.** Uma luz que acende, um som que muda e uma porta que responde valem mais que uma zona nova.
2. **O mundo pede, o serviço decide.** Interação do mundo nunca concede item/dinheiro sozinha; ela emite intenção para o dono do sistema (armário, prisão, economia, Ops).
3. **Servidor autoritário, cliente visual.** Tempo, clima, som e animação de ambiente podem ser client-side; estado de jogo (porta aberta, preso, autorização) é servidor.
4. **Reuso antes de criação.** Props existentes, animações existentes, luzes existentes, pastas existentes. Geometria nova só com decisão do dono.
5. **Degradação honesta.** Se `InterfaceService`, som ou rede falharem, a interação mostra "em manutenção" e o mundo continua.
6. **Mobile primeiro no orçamento.** 60 FPS em aparelho médio é o teto de custo para qualquer camada nova.
7. **Reversível por pasta e flag.** Tudo novo vive em pastas nomeadas e pode ser desligado por atributo/ConfigService sem desfazer o mapa.

## 4. Abordagens consideradas (brainstorming)

| Abordagem | O que inclui | Custo | Risco | Prós | Contras |
|---|---|---|---|---|---|
| **A - Camada viva** | tempo, luz, som, pequenas respostas e props sem lógica de gameplay | Baixo | Baixo | rápido, reversível, não depende de UI nova | pode parecer "filtro" e não "mundo" |
| **B - Mundo habitado** | A + NPCs de presença, portas/elevador, terminais e eventos simples | Médio | Médio | melhor valor de RP por esforço; integra com Ops e prisão | depende de `InterfaceClient`, anti-cheat e orçamento de NPCs |
| **C - Simulação viva** | B + clima, multidão, veículos, rotinas completas, garagem jogável | Alto | Alto | visão de longo prazo | muitos sistemas novos, risco de performance e de escopo |

**Recomendação:** executar **A como P0**, **B como P1/P2** e **C como P3**, com gates de performance e de segurança entre elas. É a única ordem em que cada fase pode ser medida e revertida sem desfazer a anterior.

## 5. Catálogo de ideias

### 5.0 Resumo

| ID | Ideia | Prioridade | Viabilidade | Custo de performance | Risco | Dependências principais |
|---|---|---|---|---|---|---|
| IMO-01 | Ciclo dia/noite + relógio do servidor | **P0** | Alta | Baixo (cliente) | **Alto** (AC P-05, visual) | Equipe 2, Íris, Equipe 1 (EventService) |
| IMO-02 | Interações contextuais unificadas | **P0** | Alta | Baixo | Médio | EB Core (`InterfaceService`, `EventService`), anti-cheat |
| IMO-03 | Paisagem sonora ambiente | **P1** | Média | Baixo-médio | Médio | Equipe 6 (mixer), dono dos uploads de áudio |
| IMO-04 | Terminal do Centro de Operações no QG | **P1** (bloqueado) | Média | Baixo | Médio | `InterfaceClient` (Equipe 1), Ops (Equipe 8), GUI (Equipe 6) |
| IMO-05 | NPCs de presença | **P1** | Alta (estático) / Média (patrulha) | Médio | Médio | animações existentes, Equipe 5 se houver gameplay |
| IMO-06 | Portas e celas funcionais | **P1** | Alta | Baixo | **Alto** (segurança/regressão) | Prisão, Regras, `PermissionService`, Equipe 2 |
| IMO-07 | Eventos ambientais | **P2** | Média | Médio | Médio | `EventService`, Ops agenda, notificação |
| IMO-08 | Elevador da Casa Civil | **P2** | Alta | Baixo | Médio | decisão M-09, Equipe 2 (teleporte) |
| IMO-09 | Objetos interativos diversos | **P2** | Alta | Baixo | Baixo | IMO-02 |
| IMO-10 | Ambientes internos mobiliados | **P2** | Média | Médio | **Alto** (mexer em 1.956 descendentes) | decisão M-09, Equipe 5, Equipe 7 |
| IMO-11 | Cidade viva | **P3** | Média | Alto | Alto | Equipe 5, Equipe 4, Equipe 2 |
| IMO-12 | Garagem e veículos | **P3** | Baixa-média | Alto | Alto | Equipe 5, Equipe 7, Equipe 2 |
| IMO-13 | Clima dinâmico | **P3** | Média | Médio | Médio | IMO-01, Íris, Equipe 2 |

---

### 5.1 P0 - Fundação

#### IMO-01 · Ciclo dia/noite e relógio do mundo

**O que é:** o servidor mantém uma hora autoritativa do mundo; o cliente desenha `ClockTime`, `Atmosphere`, `ColorCorrection`, `Bloom` e `SunRays` interpolados; as 126 luzes existentes acendem/apagam por fase. A hora também vira evento de domínio (`World.PhaseChanged`) para cerimônias, Ops e eventos ambientais.

**Viabilidade técnica: Alta.**
- `WorldClock` (ModuleScript) no servidor: deriva a hora de `workspace:GetServerTimeNow()` + offset persistido/configurado; publica a hora em atributo do Workspace no máximo 1×/5 s.
- Cliente: um `LocalScript` calcula a hora a cada frame a partir do `GetServerTimeNow()` (sem tráfego de replicação) e interpola os alvos de luz (a skill de world building recomenda exatamente isso).
- Fases: madrugada, amanhecer, dia, entardecer, noite, com keyframes de cor/brilho/exposição/atmosfera.
- Luzes: atributo `NightOnly` por luz (inventário das 126), `Enabled` controlado pelo cliente conforme a fase - nenhuma luz nova.

**Custo de performance: Baixo.** Mudanças de propriedade no cliente não replicam; nenhum loop de servidor por frame. O custo real é sombra dinâmica à noite (as 45 sombras continuam) e o custo de recalibrar.

**Risco: Alto.**
- **P-05 do anti-cheat** (§2.7): é o bloqueio nº 1; precisa de allowlist/acordo da Equipe 2.
- Regressão visual: a Íris calibrou tudo para 16h; cada fase precisa de A/B (`16h`, `18h`, `21h`, `6h`) e de valores de reversão.
- Jogabilidade: noite escura demais em áreas de combate/TAF.

**Dependências:** Equipe 2 (anti-cheat), Íris Monteiro (calibração), Equipe 1 (`EventService` para fases), Equipe 7 (medição), Equipe 6 se houver HUD de relógio.

**Critérios-chave:** ciclo configurável (duração e hora inicial), nenhum relatório P-05 legítimo, 0 mudanças de `Lighting` replicadas pelo servidor por frame, FPS móvel ±5%.

---

#### IMO-02 · Interações contextuais unificadas

**O que é:** um `InteractionService` no servidor com registro declarativo de prompts (`id`, instância, distância máxima, permissão, cooldown, handler) e um contrato único de payload. Portas, scanner, NPCs, terminais e props passam a usar o mesmo padrão.

**Viabilidade técnica: Alta.**
- Servidor escuta `ProximityPromptService.PromptTriggered`, valida distância/estado/permissão, aplica rate limit e chama o handler.
- Handlers só emitem intenção: `InterfaceService:Open` para telas; `EventService:Emit("World.InteractionUsed", ...)`; serviços donos (armário, prisão, economia) para o resto.
- Client não abre nada sozinho - respeita o contrato UI-01 do EB Core.

**Custo de performance: Baixo.** O(1) por prompt; 42 prompts hoje, dezenas novos no futuro; sem loop.

**Risco: Médio.** Regressão das portas existentes; abuso de prompt (spam, spoof de distância); prompts sobrepostos no mesmo prop; comportamento em mobile.

**Dependências:** EB Core (`InterfaceService`, `EventService`, `PermissionService`), `ACRemoteGuard`/`ACRemoteRegistry` para qualquer remote novo, Equipe 2.

**Critérios-chave:** 100% dos prompts novos no registro; distância e permissão revalidadas no servidor; cooldown por prompt; nenhuma tela aberta sem `UICommand`.

---

### 5.2 P1 - Primeira expansão

#### IMO-03 · Paisagem sonora ambiente

**O que é:** camas sonoras por zona (cidade, pátio do QG, interior da Presidência, corredor da prisão, recrutamento, TAF) com crossfade por região; one-shots de mundo (portão, sirene, pássaros, passos em piso diferente); música institucional em cerimônias e menu.

**Viabilidade técnica: Média.**
- O mixer existe (`MasterVolume`/`RadiosVolume` criados em runtime), mas não há assets de ambiente no jogo nem música.
- Duas rotas: (a) `Sound` clássico com `SoundGroup = MasterVolume` (compatível com o mixer atual); (b) Audio API (`AudioPlayer`/`AudioEmitter`/`AudioListener`), que é o best practice atual da Roblox, mas exige novo roteamento e decisão da Equipe 6.
- Recomendação para esta fase: (a) para não quebrar o controle de volume existente; migrar para Audio API quando a Equipe 6 revisar as configurações.
- Zonas: `Attachment` + 2 `Sound` loopados por zona; detector de região no cliente (0,5 s) com tween de volume 1-2 s.

**Custo de performance: Baixo-médio.** ≤ 6 loops concorrentes; one-shots com pool e limite por minuto; evitar `PlayOnRemove` global.

**Risco: Médio.** Direitos/ownership dos áudios (áudio precisa ser do dono da experiência), volume excessivo, sons órfãos em respawn, conflito com ACS.

**Dependências:** uploads de áudio pelo dono, `AudioConfigManager`, Equipe 6 (volume/mute), `SoundService`.

**Critérios-chave:** crossfade suave, volume sob o mixer do jogador, nenhum som vazando após respawn, ≤ 6 loops simultâneos.

---

#### IMO-04 · Terminal do Centro de Operações no QG

**O que é:** prop físico de mesa/monitor no QG com `ProximityPrompt` "Acessar Centro de Operações" que chama `InterfaceService:Open(player, "Ops.Overview")`. Um `SurfaceGui` no monitor mostra o status (`NORMAL`/`ATENÇÃO`/`CRÍTICO`) atualizado a cada 30 s. Pode haver terminal secundário na prisão (registro de presos) e na garagem (logística).

**Viabilidade técnica: Média - bloqueada hoje.** `StarterGui.OpsCenter` existe, o `InterfaceService` do servidor existe, mas `ReplicatedStorage.EBCore.InterfaceClient` **não existe** no lugar. Sem ele, o prompt só pode abrir um estado "em manutenção".

**Custo de performance: Baixo.** `SurfaceGui` atualizado em baixa frequência (`MaxDistance` limitado), prompt único.

**Risco: Médio.** Abrir tela em contexto errado; permissão negada sem feedback; duplicar o canal de abertura (proibido pelo contrato).

**Dependências:** Equipe 1 (`InterfaceClient`), Equipe 8 (`OpsCenterService` e telas), Equipe 6 (GUI), Equipe 2 (registro de remote), IMO-02.

**Critérios-chave:** só abre por `UICommand`; estado degradado honesto quando o serviço não está pronto; sem segundo canal de abertura.

---

#### IMO-05 · NPCs de presença

**O que é:** roster curto de NPCs que dão vida a lugares existentes, em camadas:
- **Estáticos (barato):** `AnimationController` + `Animator`, root ancorado, sem `Humanoid` físico - sentinela do portão da muralha, recepcionista do QG, guarda da prisão, atendente do recrutamento.
- **Sentados/em serviço:** Edvaldo (existente) e um cozinheiro no Refeitório.
- **Patrulha (opcional, caro):** 1-2 com `Humanoid` + `MoveTo` em rotas curtas, sem pathfinding por frame.

**Viabilidade técnica: Alta (estático) / Média (patrulha).** Há animações existentes em `ServerStorage.RBX_ANIMSAVES` e rigs de referência.

**Custo de performance: Médio.** Cada `Humanoid` completo custa física e animação; estáticos com `AnimationController` são muito mais baratos. Teto proposto: 8 NPCs totais (2 existentes + 6 novos), no máximo 2 com `Humanoid` móvel, pensamento a 5-10 Hz, `SetNetworkOwner(nil)` nos móveis.

**Risco: Médio.** Barreiras letais das bases matam NPCs sem checar dono (já documentado); colisão dos NPCs com jogadores; animações erradas; prompts em NPCs.

**Dependências:** Equipe 5 (se o NPC tiver função de gameplay), animações, `CollectionService` para tagging, IMO-02 para diálogo.

**Critérios-chave:** NPC estático não consome física; kill parts não matam NPC (guarda); cap de 8; sem loop por NPC.

---

#### IMO-06 · Portas e celas funcionais

**O que é:** um `DoorService` com configuração declarativa por porta (id, modelo, tipo, tempo, permissão, som, auto-close) substituindo as 5 cópias divergentes dos portões de base, `portaconfig`, a porta de gamepass e as celas. As celas passam a ter estado real (trancada/ocupada) integrado ao `PrisaoServer`.

**Viabilidade técnica: Alta.** A lógica existe; o trabalho é unificar e corrigir.

**Custo de performance: Baixo.** Tweens em partes ancoradas, poucas portas, eventos esporádicos.

**Risco: Alto.** Segurança (soltar preso), regressão dos portões das bases, dois sistemas mexendo na mesma cela (`portaconfig` × `PrisaoServer`), prompts abertos a quem não pode.

**Dependências:** [[Prisão]], [[Regras]], `PermissionService`, Equipe 2 (validação), IMO-02.

**Critérios-chave:** toda porta tem estado replicado e permissão no servidor; cela só abre para autorizado; `portaconfig` não erra mais na Joalheria; porta de gamepass visível para quem tem o passe; som único e sem spam.

---

### 5.3 P2 - Experiência

#### IMO-07 · Eventos ambientais

**O que é:** o mundo ganha um "pulso": sirene de formatura no pátio, acendimento das luzes ao entardecer, alarme de fuga na prisão, retreta/banda em horário agendado, chegada de helicóptero (visual), anúncio de alto-falante com legenda.

**Viabilidade:** Média. **Performance:** Média (eventos curtos e agendados; VFX no cliente; pool de sons). **Risco:** Médio (confundir jogador, loops infinitos no servidor, spam de som). **Dependências:** `EventService`, Ops agenda, `NotificationService`, IMO-01. **Critérios:** duração máxima, cleanup garantido, um evento por vez por zona, sem loop de servidor.

#### IMO-08 · Elevador da Casa Civil

**O que é:** os 4 andares do elevador já existem fisicamente (y = 7/24/42/58). Faltam: painel com 4 botões, fade, teleporte para um pad seguro de cada andar e indicador de andar. Alternativa barata: portas deslizantes cosméticas + teleporte.

**Viabilidade:** Alta (teleporte) / Média (plataforma móvel). **Performance:** Baixo. **Risco:** Médio (teleportar para dentro de parede, anti-cheat de movimento, Casa Civil isolada - M-09). **Dependências:** Equipe 2 (`ACTeleportGrace` já existe no ACClientSignals), decisão M-09. **Critérios:** só teleporta para pads medidos e seguros; fade; sem queda no vazio; atributo de grace usado.

#### IMO-09 · Objetos interativos diversos

**O que é:** catálogo de props que respondem: interruptor de luz, bebedouro, café, quadro branco, rádio de parede, banco, extintor, armário de evidências, mesa de briefing. Todos com tag `Interactable` + atributos (`interactionId`), um serviço só.

**Viabilidade:** Alta. **Performance:** Baixo. **Risco:** Baixo (clutter de prompts; sem recompensa). **Dependências:** IMO-02. **Critérios:** 1 prompt por prop, cooldown, animação/som, nenhum script por objeto.

#### IMO-10 · Ambientes internos mobiliados

**O que é:** usar o mobiliário solto que já existe (`Spawn_Presidente` tem 1.886 filhos; pastas de pavimento vazias) para mobiliar salas de função: gabinete, sala de briefing, sala de comando do Ops, sala de instrutor, cela de espera, refeitório de oficiais. Não é reconstrução: é organização e reuso.

**Viabilidade:** Média. **Performance:** Médio (mover milhares de partes exige streaming e teste). **Risco:** Alto (mexer em 1.956 descendentes, posição da Casa Civil M-09). **Dependências:** decisão M-09, Equipe 5 (mapa de salas), Equipe 7 (streaming). **Critérios:** nenhuma perda de parte; bbox preservado; FPS móvel medido; reversão por pasta.

### 5.4 P3 - Simulação

#### IMO-11 · Cidade viva

**O que é:** a cidade (7.152 descendentes) ganha horário de funcionamento, 2-3 NPCs de rua estáticos, bancos com terminal, mercado, táxi/ônibus como Viagem Rápida temática, iluminação noturna nas ruas e um evento de rua. **Viabilidade:** Média. **Performance:** Alta (já pesada). **Risco:** Alto. **Dependências:** Equipe 5, Equipe 4 (economia), Equipe 2 (heist). **Critérios:** orçamento de FPS antes/depois, nenhum sistema de economia novo fora da Equipe 4.

#### IMO-12 · Garagem e veículos

**O que é:** a garagem não existe no mundo hoje; seria um interior novo (ou um pátio) com spawn de veículos. **Viabilidade:** Baixa-média (veículos são caros em física e rede). **Performance:** Alto. **Risco:** Alto. **Dependências:** Equipe 5 (garagem), Equipe 7, Equipe 2 (server authority). **Critérios:** só depois de um spike medido; nada de veículo no P0-P2.

#### IMO-13 · Clima dinâmico

**O que é:** chuva, trovão e névoa em fases curtas, no cliente (partículas + som + ajuste de `Lighting`), sincronizado com IMO-01. **Viabilidade:** Média. **Performance:** Médio (overdraw de partículas no cliente). **Risco:** Médio. **Dependências:** IMO-01, Íris, Equipe 2. **Critérios:** máx. de emissores ativos, sem sombra extra, desligável.

## 6. Roadmap priorizado

```mermaid
flowchart LR
  P0["P0 · Fundação<br/>IMO-01 tempo/luz<br/>IMO-02 interações"] --> P1["P1 · Primeira expansão<br/>IMO-03 som<br/>IMO-05 NPCs<br/>IMO-06 portas<br/>IMO-04 terminal (quando desbloquear)"]
  P1 --> P2["P2 · Experiência<br/>IMO-07 eventos<br/>IMO-08 elevador<br/>IMO-09 objetos<br/>IMO-10 interiores"]
  P2 --> P3["P3 · Simulação<br/>IMO-11 cidade<br/>IMO-12 garagem/veículos<br/>IMO-13 clima"]
```

| Fase | Entregáveis | Porta de saída (gate) | Responsável | Depende de |
|---|---|---|---|---|
| **P0** | IMO-01, IMO-02 | 0 P-05 legítimo; FPS móvel ±5%; prompts novos 100% no registro | Vera Nogueira | Equipe 2, Íris, Equipe 1 |
| **P1** | IMO-03, IMO-05, IMO-06; IMO-04 quando `InterfaceClient` existir | ≤ 6 loops de som; ≤ 8 NPCs; 0 porta sem permissão; terminal só por `UICommand` | Vera Nogueira | Equipe 1, 2, 5, 6, 8 |
| **P2** | IMO-07, IMO-08, IMO-09, IMO-10 | 1 evento por zona; teleporte seguro; FPS móvel ±10% | Vera Nogueira + Íris | Equipe 5, 7; decisão M-09 |
| **P3** | IMO-11, IMO-12, IMO-13 | spike medido aprovado pelo dono | Vera Nogueira | Equipes 4, 5, 7, 2 |

Regra de avanço: uma fase só começa quando a anterior fecha o gate com medição registrada (nada de "concluído" sem teste).

## 7. Wireframes e props necessários

### 7.1 Terminal do Centro de Operações (QG)

```text
      ┌──────────────────────────────────────────┐
      │  ┌────────────────────────┐              │
      │  │  EB · CENTRO DE OPS    │   [E] Acessar │
      │  │  SITUAÇÃO: ● NORMAL    │       Centro  │
      │  │  TURNO: 14:32          │               │
      │  └────────────────────────┘              │
      │   mesa ──────────────────────────        │
      └──────────────────────────────────────────┘
```
Props: 1 mesa (reuso), 1 monitor (Part + `SurfaceGui`), 1 `ProximityPrompt` (`ActionText = "Acessar"`, `ObjectText = "Centro de Operações"`), 1 âncora invisível para o prompt, 1 `Sound` de beep.

### 7.2 Terminal de intake da prisão

```text
   ┌────────────────────────────────────┐
   │ CELA 01..08   [ Consultar ]        │
   │ OCUPADAS: 3    [ Registrar ]        │
   └────────────────────────────────────┘
```
Props: balcão existente, monitor, prompt, integração com `PrisaoServer` (nunca escreve direto).

### 7.3 Painel do elevador (Casa Civil)

```text
        ┌─────────────┐
        │  EB · 1F    │
        │  [1] [2]    │  ← 4 andares reais: y 7 / 24 / 42 / 58
        │  [3] [4]    │
        └─────────────┘
```
Props: painel (Part), 4 botões com prompt ou 1 prompt + GUI de seleção (via `InterfaceService`), pads seguros invisíveis em cada andar, `ColorCorrection`/fade local no teleporte.

### 7.4 Marcador de zona sonora

```text
    cidade            quartel           prisão
   ┌───────┐        ┌────────┐        ┌───────┐
   │ ♪ 0.15│  →    │ ♪ 0.22 │  →    │ ♪ 0.18│
   └───────┘        └────────┘        └───────┘
   Attachment + 2 Sounds (loop/in, loop/out), crossfade 1-2 s
```
Props: 1 `Attachment` + 2 `Sound` por zona (6 zonas = 12 sons), 1 `SoundGroup` de ambiente se o mixer permitir.

### 7.5 Posto de NPC

```text
        [nome]
         ▐█▌   ← NPC ancorado, AnimationController
         ▐█▌      prompt de diálogo no Torso
        ▄███▄     poste/marca no chão (opcional)
```
Props: 1 modelo de NPC, 1 `AnimationController`/`Animator`, 1 `ProximityPrompt`, 1 `BillboardGui` de nome, 1 animação existente ou nova.

### 7.6 Inventário de props

| Prop | Onde | Quantidade | Função | Custo | Dependência |
|---|---|---|---|---|---|
| Âncora de prompt | QG, prisão, garagem, portões | ~12 | suporta o prompt do registro | Baixo | IMO-02 |
| Monitor + SurfaceGui | QG/prisão | 2-3 | status do terminal | Baixo | IMO-04 |
| Attachment + 2 Sounds | 6 zonas | 12 sons | ambiente com crossfade | Médio | IMO-03 |
| NPC estático | portão, QG, prisão, recrutamento | 4-6 | presença | Médio | IMO-05 |
| Botão de elevador | Casa Civil | 4 | seleção de andar | Baixo | IMO-08 |
| Interruptor/luz de sala | interiores | 10-20 | objetos interativos | Baixo | IMO-09 |
| Placa 3D | terminais/zonas | 5-8 | sinalização | Baixo | - |

## 8. Arquitetura técnica proposta

### 8.1 Serviços e módulos

```text
ServerScriptService/EB-World/
  WorldBootstrap         -- liga os serviços no EBCoreBootstrap (quando aprovado)
  WorldAmbienceService   -- hora, clima e eventos ambientais (autoridade)
  InteractionService     -- registro de prompts e handlers
  NPCService             -- roster, think loop e animação
  DoorService            -- estado de portas e permissões
StarterPlayer/StarterPlayerScripts/
  WorldAmbienceClient    -- interpolação de luz/clima (cliente)
ReplicatedStorage/EB-World/
  InteractionConfig      -- definições declarativas (prompts, NPCs, portas)
  WorldTheme             -- keyframes de luz por fase
```

Regra: nada disso substitui `EBCore.InterfaceService`, `EventService`, `PermissionService`, `AuditService` ou `DataService`; eles são consumidos.

### 8.2 Fluxo

```mermaid
flowchart TB
  subgraph Cliente
    AC["WorldAmbienceClient<br/>(luz, som, clima)"]
    PP["ProximityPrompt do prop"]
  end
  subgraph Servidor
    WB["WorldAmbienceService"]
    IS["InteractionService"]
    NPC["NPCService"]
    DS["DoorService"]
    EB["EB Core<br/>Interface/Event/Permission/Audit"]
  end
  PP -->|"PromptTriggered"| IS
  IS -->|"permissão"| EB
  IS -->|"abre tela"| EB
  IS -->|"estado de porta"| DS
  WB -->|"World.PhaseChanged"| EB
  EB -->|"UICommand / evento"| AC
  NPC -->|"prompt de diálogo"| IS
```

### 8.3 Integração com o EB Core

| Serviço | O mundo consome | O mundo nunca faz |
|---|---|---|
| `InterfaceService` | `Open`, `OnAction`, `RegisterScreen` (do dono da tela) | abrir GUI por remote próprio |
| `EventService` | `Define`/`Emit` de `World.*` | criar barramento paralelo |
| `PermissionService` | `Has` para portas/terminais | lista própria de admins |
| `AuditService` | `Record` de ações privilegiadas (cela, terminal) | bloquear o mundo se a auditoria falhar |
| `NotificationService` | avisos de evento/porta | texto arbitrário do jogador |
| `DataService` | só se houver estado persistente aprovado | DataStore direto / store paralelo |

### 8.4 Anti-cheat

- **P-05:** a Equipe 2 precisa permitir mudanças legítimas de `Lighting` (allowlist por atributo ou remoção de `ClockTime`/`Brightness` do watcher), documentando o motivo em `ACClientSignals`.
- **Remotes:** qualquer remote novo entra em `ACRemoteRegistry` com schema em `ACValidate` e rate no `ACRateLimiter`.
- **Movimento:** teleportes do elevador usam `ACTeleportGrace` (já lido no cliente) e só para destinos fixos.
- **World:** regras `WORLD_DOOR_*`, `WORLD_GRAB_*` e `PRISON_*` do `ACConfig` já existem - o `DoorService` deve ser compatível com elas, não criar um canal alternativo.

### 8.5 Feature flags e reversibilidade

- Cada ideia liga por atributo (`World_IMO01_Enabled`, etc.) ou `ConfigService`, com padrão desligado até o gate.
- Pastas novas: `Workspace/World-Immersao/<IDEIA>/` para qualquer prop; `ServerScriptService/EB-World/`.
- Nenhuma luz, porta ou script antigo é destruído - o máximo é reparentar com registro de reversão, como foi feito na Rodada 2.

## 9. Orçamento de performance

| Recurso | Orçamento | Medição |
|---|---|---|
| Luzes com sombra | **+0** (usar as 45 existentes) | contagem no Workspace |
| Luzes totais | +0 no P0; +8 no máximo até P2 | contagem |
| Loops de som | ≤ 6 simultâneos | contagem em runtime |
| One-shots de som | ≤ 12/min por cliente | log do serviço |
| NPCs | ≤ 8 totais; ≤ 2 móveis | registry |
| Partículas ativas | ≤ 40 (cliente) | MicroProfiler |
| FPS móvel | ≥ 60 médio / ≥ 30 baixo, queda ≤ 5% no P0-P1 | Device Simulator + MicroProfiler |
| Memória cliente | +20 MB no máximo por fase | Dev Console |
| Loop de servidor por frame | **0** | code review |

## 10. Critérios de aceite

| ID | Critério | Tipo |
|---|---|---|
| IMO-01 | Hora do mundo é autoritativa no servidor; cliente interpola; nenhum relatório P-05 legítimo | integração |
| IMO-02 | Todo prompt novo passa pelo registro; distância/permissão revalidadas; cooldown | unitário/integração |
| IMO-03 | Crossfade de zona sem estalo; volume sob o mixer; nenhum som órfão após respawn | integração |
| IMO-04 | Terminal só abre por `UICommand`; sem `InterfaceClient` mostra "em manutenção" | estático/integração |
| IMO-05 | NPC estático sem física de Humanoid; kill part não mata NPC; cap 8 | integração |
| IMO-06 | Toda porta tem estado e permissão no servidor; cela não abre sem autorização | integração |
| IMO-07 | Evento tem duração máxima, cleanup e um por zona | integração |
| IMO-08 | Elevador só teleporta para pads medidos; sem queda; grace de teleporte | integração |
| IMO-09 | 1 prompt por prop; nenhum script por objeto | estático |
| IMO-10 | Nenhuma parte perdida; bbox preservado; FPS medido | integração |
| IMO-11 | Orçamento de FPS da cidade aprovado antes de qualquer prop | medição |
| IMO-12 | Spike de veículo aprovado antes de geometria nova | decisão |
| IMO-13 | Clima desligável; sem sombra extra; sem overdraw acima do orçamento | medição |

## 11. Riscos

| Risco | Prob. | Impacto | Mitigação |
|---|---|---|---|
| P-05 do anti-cheat disparar com o ciclo dia/noite | Alta | Alto | acordo com a Equipe 2 antes de implementar; allowlist documentada |
| Regressão visual da iluminação da Íris | Alta | Médio | A/B por fase, atributos de reversão, calibração com a Íris |
| `InterfaceClient` atrasar e travar terminais | Alta | Médio | props com estado "em manutenção"; IMO-04 separado |
| Performance móvel cair com NPCs/som/partículas | Média | Alto | orçamento da §9 + gate por fase |
| Portas virarem brecha de segurança (soltar preso) | Média | Alto | `DoorService` server-side, auditoria, revisão da Equipe 2 |
| Falta de assets de áudio próprios | Média | Médio | inventário antes; fallback silencioso; dono decide uploads |
| Escopo crescer para reconstrução do mapa | Média | Alto | P3 só com decisão do dono; M-09 explícito |
| NPC morto por kill part ou colisão | Média | Baixo | guarda de `plr`/`Humanoid`, collision group |
| Dois sistemas na mesma cela (`portaconfig` × `PrisaoServer`) | Certa hoje | Alto | IMO-06 unifica antes de qualquer nova interação de cela |

## 12. Decisões do dono

| # | Pergunta | Padrão proposto |
|---|---|---|
| Q1 | Duração do dia e hora inicial? | ciclo acelerado de 30 min por dia; configurável |
| Q2 | O tempo deve pausar em servidores privados? | sim, herdando a config do servidor |
| Q3 | NPCs estáticos ou com patrulha? | estáticos no P1; patrulha só em spike no P2 |
| Q4 | Casa Civil: mover, sinalizar ou assumir fora do mapa (M-09)? | decidir antes de IMO-08/IMO-10 |
| Q5 | Garagem: prédio novo ou pátio com UI? | pátio com UI no P3, sem prédio novo |
| Q6 | Clima é desejado? | só no P3, desligável |
| Q7 | Quem fornece e sobe os áudios? | dono do lugar; inventário na fase P1 |
| Q8 | NPCs terão função de gameplay (guarda, atendente) ou são só presença? | presença no P1; função via Equipe 5 |

## 13. Rastreabilidade

- **Studio lido:** `Exército Brasileiro [EB]` (`0fe4df79-cd99-41a1-a8a4-56f0f9d523da`, place `121821352024962`), modo Edit.
- **Consultas de leitura:** `search_game_tree` (Workspace, ServerScriptService, ReplicatedStorage, StarterGui, StarterPlayer, SoundService, ServerStorage), `inspect_instance` (Workspace, Lighting), `script_read` (`ACClientSignals` 760-850, `ACConfig`), `script_grep` (`ClockTime`, `Elevador`, `GetMinutesAfterMidnight`, `InterfaceClient`, `P-05`), censo Luau de contagem (prompts, sons, luzes, seats, humanoides, partículas, alturas do `Porta_Elevador`).
- **Contagens citadas:** Workspace 38.176 descendentes · 42 prompts · 7 click detectors · 127 seats · 298 sons no Workspace · 126 luzes · 20 partículas · 2 humanoides de mundo · `SoundService` 0 filhos · `Lighting.ClockTime = 16` · `Porta_Elevador` 16 peças em y 7/24/42/58 · `Spawn_Presidente` 1.956 descendentes · `LADO DE FORA` 7.152 descendentes.
- **Nada foi alterado:** nenhuma instância criada, editada ou destruída; nenhum playtest; nenhum comando de git.

## Links

[[Brief da Operacao]] · [[Mapa - Guia de Zonas]] · [[Portas e Interações do Mundo]] · [[13 - Iluminação e VFX - Íris Monteiro]] · [[Mundo]] · [[09 - Centro de Operacoes]] · [[08 - Carreira Militar]] · [[01 - EB Core - Contratos]] · [[Som e Áudio]] · [[11 - Mapa - Vera Nogueira]] · [[Home]]
