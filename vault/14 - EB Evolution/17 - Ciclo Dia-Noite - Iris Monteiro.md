---
tags: [eb-evolution, mundo, imersao, iluminacao, equipe-9, imo-01, fase-5]
status: implementado - aguardando allowlist P-05 (Equipe 2)
autor: Íris Monteiro (Equipe 9 - Mundo e Imersão)
equipe: [Vera Nogueira, Íris Monteiro]
data: 2026-12-17
studio_id: 0fe4df79-cd99-41a1-a8a4-56f0f9d523da
---

# 17 - Ciclo Dia/Noite e Relógio do Mundo (IMO-01)

> [!info] Papel deste documento
> Registra a implementação do **IMO-01 (P0)** do [[16 - Plano de Imersao do Mundo]]: relógio autoritativo no servidor, interpolação da iluminação no cliente e preservação da calibração da [[13 - Iluminação e VFX - Íris Monteiro]]. Edição autorizada no Studio `Exército Brasileiro [EB]`. Sem playtest, sem git.

> [!warning] Divergência de identificação
> O [[Brief da Operacao]] cita `studio_id f4086611-5482-4136-b54c-4a6a44edff81`; a instância viva respondeu `0fe4df79-cd99-41a1-a8a4-56f0f9d523da` (placeId 121821352024962, universeId 10150560129, modo Edit) - a mesma divergência já registrada pela Vera. Usei o id vivo.

## 1. Resumo

O mundo agora tem **hora autoritativa no servidor** e **iluminação interpolada no cliente**, sem loop por frame em nenhum dos lados:

| Camada | Onde | O que faz |
|---|---|---|
| Relógio | `ServerScriptService.EB-World.WorldClockServer` (Script) | Um único loop de servidor a cada 5 s; publica `WorldHour`/`WorldPhase` em atributos do `Workspace` |
| Tema | `ReplicatedStorage.EB-World.WorldTheme` (ModuleScript) | Keyframes de cor/atmosfera/exposição por hora + interpolação; dado puro |
| Desenho | `StarterPlayer.StarterPlayerScripts.WorldAmbienceClient` (LocalScript) | Aplica o tema a cada 2 s (`Lighting`, `Atmosphere`, `ColorCorrection`, `Bloom`) e reverte quando a flag desliga |

A única propriedade vigiada pelo anti-cheat alterada pelo ciclo é `Lighting.ClockTime` (ver §6). `Bloom`, `ColorCorrection` e `Atmosphere` continuam intactos e passam a ser interpolados, não substituídos.

## 2. Como funciona

### 2.1 Servidor - relógio do mundo

- Hora = `WorldClockStartHour + (GetServerTimeNow() - epoch) / (WorldDayLengthMinutes * 60) * 24`, em módulo 24.
- Publica apenas quando a hora muda ≥ 0,02 h (evita spam de replicação); atributos: `WorldHour` (number 0-24) e `WorldPhase` (string: `Madrugada`, `Amanhecer`, `Dia`, `Entardecer`, `Noite`).
- Mudar `WorldClockStartHour` reancora o relógio no instante atual; mudar `WorldDayLengthMinutes` muda a velocidade.
- `WorldClockEnabled = false` congela a publicação; o cliente reverte para a iluminação original.
- **Nenhuma escrita em `Lighting` no servidor** - zero mudanças replicadas por frame (critério do plano).

### 2.2 Cliente - desenho da iluminação

- Lê `WorldHour` a cada `WorldLightUpdateInterval` (padrão 2 s; clamp 1-30) e extrapola localmente entre publicações de 5 s usando `os.clock()` - suave, sem tráfego extra.
- Aplica por atribuição direta (sem `TweenService`, por decisão explicada em §6): `ClockTime`, `ColorShift_Top/Bottom`, `Atmosphere.{Density, Color, Decay, Glare, Haze, StartDistance}`, `ColorCorrection.{Brightness, Contrast, Saturation, TintColor}` e `Bloom.{Intensity, Size, Threshold}`.
- **Nunca** toca em `Brightness`, `ExposureCompensation`, `Ambient`, `GlobalShadows` ou `FogEnd` - os valores da Íris permanecem exatamente como estavam.
- Na primeira execução grava o estado original como atributos `IMO01_orig_<propriedade>` (se ainda não existirem) e os usa para reversão.

### 2.3 Keyframes do tema

O keyframe das **16h reproduz exatamente o estado atual** da iluminação (ClockTime 16, Atmosphere 0,3 · (255,238,220) · (110,130,160) · Glare 0,3 · Haze 1,5, ColorCorrection 0,05/0,08 · (255,248,240), Bloom 0,5/28/2) - o boot é idêntico ao que o jogador vê hoje.

| Hora | Fase | Intenção |
|---|---|---|
| 0h | Madrugada | Noite fechada: atmosfera densa azulada, CC fria e contrastada, bloom baixo |
| 5h | Madrugada | Pré-amanhecer, névoa alta |
| 7h | Amanhecer | Sol baixo quente, atmosfera rosada |
| 12h | Dia | Meio-dia limpo: névoa mínima, CC neutra |
| **16h** | **Dia** | **Âncora = estado atual da Íris** |
| 18h | Entardecer | Pôr do sol âmbar, haze médio |
| 19,5h | Entardecer | Crepúsculo violeta |
| 21h | Noite | Noite azulada |
| 24h | = 0h | Fecha o ciclo |

### 2.4 Configuração (atributos do `Workspace`)

| Atributo | Valor atual | Efeito |
|---|---|---|
| `WorldClockEnabled` | `true` | Liga/desliga o ciclo; desligar reverte a iluminação |
| `WorldClockStartHour` | `16` | Hora inicial (coerente com o ClockTime atual) |
| `WorldDayLengthMinutes` | `30` | Duração de um dia completo (decisão Q1 do dono, configurável) |
| `WorldLightUpdateInterval` | `2` | Segundos entre aplicações no cliente |
| `WorldHour` / `WorldPhase` | runtime | Estado publicado pelo servidor |

## 3. Preservação do que existia

| Item | Antes | Depois |
|---|---|---|
| Luzes no `Workspace` | 126 (45 com sombra) | **126 (45)** - nenhuma tocada |
| Filhos de `Lighting` | 4 | 4 (`Atmosphere`, `SunRays`, `ColorCorrection`, `Bloom`) |
| `Lighting.ClockTime` | 16 | 16 (restaurado após as capturas) |
| `Bloom` | 0,5 / 28 / 2 | 0,5 / 28 / 2 |
| `ColorCorrection` | 0,05 / 0,08 / (255,248,240) | idem |
| `Atmosphere` | 0,3 · (255,238,220) · (110,130,160) · 0,3 · 1,5 · 200 | idem |
| `Brightness` / `ExposureCompensation` / `Ambient` | 2 / -0,1 / (10,11,14) | intocados (o ciclo nunca os escreve) |

> [!note] Observação honesta
> O relatório da Rodada 2 cita atributos `Iris_R1_orig_*` para reversão, mas eles **não estão presentes** no lugar atual (verifiquei `Lighting`, `Atmosphere`, `Bloom` e `ColorCorrection`). Por isso gravei agora `IMO01_orig_*` com o estado atual exato de cada propriedade que o ciclo pode tocar.

## 4. Reversibilidade

- Desligar `WorldClockEnabled` restaura os valores `IMO01_orig_*` no próximo tick do cliente.
- Apagar `ServerScriptService.EB-World.WorldClockServer` e `StarterPlayer.StarterPlayerScripts.WorldAmbienceClient` para o ciclo; o `WorldTheme` fica como dado.
- Apagar os atributos `IMO01_orig_*` remove a memória de reversão (não faça antes de decidir manter o ciclo).
- Nenhuma instância antiga foi destruída, movida ou renomeada.

## 5. Verificação

| Verificação | Método | Resultado |
|---|---|---|
| Sintaxe dos 3 scripts | `loadstring(source)` em Edit | `WorldTheme` ✅ · `WorldClockServer` ✅ · `WorldAmbienceClient` ✅ |
| Coerência das 16h | `WorldTheme.Sample(16)` vs estado real | valores iguais (diferença só de arredondamento float32 em Density/Saturation/Contrast/Glare) |
| Fases | `PhaseForHour` | 16h = Dia · 18h = Entardecer · 21h = Noite · 6h = Amanhecer |
| Capturas | `screen_capture`, câmera (-10, 45, 5515) → (-180, 30, 5515) | `Iris_IMO01_16h`, `Iris_IMO01_18h` (tema das 18h aplicado), `Iris_IMO01_06h` (tema das 6h aplicado) |
| Restauração pós-capturas | leitura de propriedades | ClockTime 16 · TimeOfDay 16:00:00 · Atmosphere 0,3 · CC 0,05 · Bloom 0,5 |
| Contagem de luzes | censo no `Workspace` | 126 / 45 inalterado |

Formato das capturas: JPEG inline devolvido pela ferramenta (não grava arquivo em disco) - identificadas pelos ids acima.

## 6. Dependência registrada: anti-cheat (P-05) - Equipe 2

**Situação:** `StarterPlayer.StarterPlayerScripts.ACClientSignals` (linhas 794-814) observa seis propriedades de `Lighting` - `Ambient`, `Brightness`, `ClockTime`, `GlobalShadows`, `FogEnd`, `ExposureCompensation` - e emite relatório **P-05** a cada mudança (P-05 habilitado na linha 87). Hoje `ACConfig.enforce = false` (modo sombra).

**Impacto do IMO-01:** o ciclo muda `ClockTime` a cada 2 s por cliente (~30 mudanças/min); as demais propriedades vigiadas **não** são tocadas. Sem acordo, cada cliente gera uma sequência contínua de relatórios P-05 legítimos, inviabilizando a triagem.

**Pedido à Equipe 2 (uma das opções):**
1. Ignorar P-05 de `ClockTime` enquanto `Workspace:GetAttribute("WorldClockEnabled")` for diferente de `false` (a flag já existe e é legível no cliente); ou
2. Remover `ClockTime` da lista `LIGHTING_PROPERTIES` do watcher (é a propriedade que qualquer ciclo legítimo precisa mudar); ou
3. Deduplicar P-05 de `ClockTime` por janela e marcar como informativo.

**Decisão de design relacionada:** usei atribuição direta em passos de 2 s em vez de `TweenService` no `ClockTime` justamente porque um tween dispararia `GetPropertyChangedSignal` a cada frame - multiplicando os relatórios P-05. Se a Equipe 2 preferir allowlist, o tween volta a ser viável e pode suavizar a transição.

## 7. Limites desta rodada e próximos passos

- **Sem playtest:** os scripts compilaram (`loadstring`) e o módulo foi exercitado em Edit, mas o loop servidor/cliente não rodou em jogo. FPS e sombras dinâmicas não foram medidos.
- **Luzes por fase (`NightOnly`) não implementadas:** as 126 luzes continuam sempre acesas para não arriscar a calibração da Rodada 2. Ligá-las por fase é o próximo passo (exige inventário e A/B por luz).
- **Anti-cheat:** produção só depois do allowlist da Equipe 2 (§6).
- **Calibração fina:** os valores de madrugada/crepúsculo foram escolhidos a partir do estado das 16h; recomendo A/B em jogo com a Equipe 7 medindo e a Íris ajustando os keyframes (basta editar `WorldTheme.Keyframes`, sem tocar em script).
- **`ColorShift`:** valores sutis (0 nas 16h para preservar o look atual); validar em tela.
- **Duração do dia:** 30 min é o padrão proposto para Q1; `WorldDayLengthMinutes` permite mudar sem editar código.

## 8. Rastreabilidade

- **Studio:** `Exército Brasileiro [EB]` (`0fe4df79-cd99-41a1-a8a4-56f0f9d523da`), place 121821352024962, modo Edit.
- **Criado no DataModel:** `ReplicatedStorage.EB-World` (Folder) + `WorldTheme` (ModuleScript, 6.681 bytes) · `ServerScriptService.EB-World` (Folder) + `WorldClockServer` (Script, 2.214 bytes) · `StarterPlayerScripts.WorldAmbienceClient` (LocalScript, 4.600 bytes).
- **Atributos criados:** `Workspace.{WorldClockEnabled, WorldClockStartHour, WorldDayLengthMinutes, WorldLightUpdateInterval}` · `IMO01_orig_*` em `Lighting`, `Atmosphere`, `ColorCorrection` e `Bloom`.
- **Nada foi destruído, movido ou renomeado;** nenhum playtest; nenhum comando de git.
- **Docs lidos:** [[Brief da Operacao]], [[16 - Plano de Imersao do Mundo]], [[13 - Iluminação e VFX - Íris Monteiro]].

## Links

[[Brief da Operacao]] · [[16 - Plano de Imersao do Mundo]] · [[13 - Iluminação e VFX - Íris Monteiro]] · [[Home]]
