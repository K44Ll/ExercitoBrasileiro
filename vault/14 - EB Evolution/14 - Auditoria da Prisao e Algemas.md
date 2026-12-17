---
tags: [eb-evolution, gameplay, prisao, algemas, auditoria, equipe-5]
status: auditado-e-corrigido (rodada 2)
autor: Pedro Siqueira (Equipe 5 - Gameplay e Sistemas Militares)
equipe: [Sofia Ramalho, Lucas Andrade, Mariana Castro, Pedro Siqueira]
data: 2026-12-17
studio_id: f4086611-5482-4136-b54c-4a6a44edff81
---

# 14 - Auditoria da Prisão e Algemas

> [!info] Papel deste documento
> Auditoria de **somente leitura** dos sistemas de **prisão**, **algemas (`Segurar`)** e **"rack"/apreensão de armas** do Exército Brasileiro [EB], feita no Studio `f4086611-5482-4136-b54c-4a6a44edff81` (Edit). Nada foi editado no jogo: este é o único artefato produzido. Nenhum segredo aparece aqui; webhook e senha de API são citados apenas por nome de variável.
>
> Par das matrizes [[05 - Matriz de Autorizacao]] (autorização) e [[04 - Matriz de Ameacas e Seguranca]] (ameaças): aqui o recorte é o **fluxo de gameplay** de detenção, com bugs concretos e correções.

## Identificação

- **Objetivo:** auditar o estado atual da prisão (prender, escoltar, colocar na cela, soltar, pena persistida, hierarquia, fuga, respawn, múltiplos presos por cela, HUD), das algemas (`Segurar`) e do "rack" de armas/apreensão, separando o que já foi corrigido do que resta.
- **Instâncias e scripts inspecionados:**
  - `ServerScriptService.PrisaoServer` (Script, 21.758 bytes)
  - `ServerScriptService.services.SegurarService` (Script)
  - `ServerStorage.Prisão` (Tool, `RequiresHandle = false`, `CanBeDropped = false`, sem `Handle`) + `ToolClient` (LocalScript)
  - `StarterPlayer.StarterPlayerScripts.PrisaoClient` (LocalScript)
  - `ReplicatedStorage.PrisaoRemotes` → `AbrirGUI`, `ConfirmarPrisao`, `CancelarPrisao`, `UpdateCountdown`, `LiberarPreso`, `SolicitarAlvo` (6 `RemoteEvent`)
  - `ReplicatedStorage.Gd.Segurar` (Tool) → `Segurar` (LocalScript); `ReplicatedStorage.Eventos.SegurarEvent`
  - `Workspace.PRISAO.Cela1..Cela8` (cada uma com `Porta` `UnionOperation`)
  - Dependências: `LS` (patente/time/Tools), `TextSafety`, `ViagemRapidaServer`, `MainMenuService`, `portaconfig`, `ServerSecrets`, `AntiCheat.src.ACRemoteRegistry`/`ACRuntime`
- **Método:** leitura das fontes no Studio em modo Edit via `execute_luau` somente-leitura (`Source`, `GetDescendants`, propriedades), varredura de todo o DataModel por nomes e por texto de fonte, e cruzamento com os snapshots de `game-source/`. **O Studio é a fonte de verdade**: `SegurarService`, `PrisaoClient`, `ViagemRapidaServer`, `LS`, `TextSafety` e `portaconfig` divergem dos arquivos locais (os locais estão desatualizados). `PrisaoServer` (21.758 bytes, Adler-32 4060463976), `ToolClient` (1.130 bytes) e a Tool `Segurar` (1.750 bytes) batem byte a byte entre Studio e snapshot.
- **Fora de escopo:** playtest, execução de handlers, edição de propriedades, servidor fora deste place.

## Resumo executivo

- **3 Altas · 10 Médias · 19 Baixas · 6 Info.** Nenhuma Crítica confirmada: não há caminho estático em que o cliente escreva `Preso`, patente ou cela; a cela é decidida no servidor.
- **O que funciona:** o fluxo oficial `prender → confirmar → cela → countdown → soltura` existe e tem validações reais de patente (lista positiva), distância (15 studs), linha de visão, texto filtrado e limite 1–60 min; o preso é re-teleportado ao respawnar; `Preso` bloqueia `Segurar` e `Viagem Rápida`; as celas estão no caminho certo (`Workspace.PRISAO`).
- **O que está quebrado:**
  1. **As algemas não algemam jogadores.** O cliente envia o *personagem* (`Model`) e o servidor rejeita todo `Model` que mapeia para um jogador. Só NPCs são pegos.
  2. **A prisão não tem hierarquia:** um `[Asp]` prende um `[Cmdt]`.
  3. **O preso não é desarmado**: mantém armas, Tools e a própria Tool de prisão, e pode usá-las dentro da cela. **Não existe "rack"/apreensão de armas no jogo** (ver §4).
- **O que é parcial:** a pena persistida (5 min fixos no rejoin, sem lock de sessão), a contenção (sem verificação de que o preso continua na cela) e o HUD (sem retorno de erro ao oficial).

## 1. Estado atual (inventário e comportamento)

### 1.1 Prisão
- `PrisaoServer` espera os 6 remotes, o `TextSafety` e a Tool `ServerStorage.Prisão`; em `PlayerAdded` chama `darTool` e `verificarPendencia`.
- `darTool` exige `leaderstats.Patente` em lista **positiva** `OFICIAIS` (12 ranks, `[Asp]` a `[Cmdt]`), espera sair de `CARREGANDO...` (até 15 s), clona a Tool no `Backpack` e no `StarterGear` e reage a mudança de patente.
- `ToolClient` (na Tool) em `Activated` acha o alvo sob o mouse e dispara `SolicitarAlvo:FireServer(targetPlayer ou char)`.
- `SolicitarAlvo` valida oficial, alvo ≠ self, tipo (Player ou Model NPC), distância ≤ 15, LOS e "já preso"; abre a GUI do oficial via `AbrirGUI`.
- `ConfirmarPrisao` revalida oficial, alvo vivo e distância, exige cela livre **antes** do rate limit, valida/filtra o motivo (`TextSafety`, ≤ 100) e clampa 1–60 min; escolhe uma cela livre e chama `prenderJogador`.
- `prenderJogador` teleporta o `HumanoidRootPart` para o pivot da cela + `(0,3,0)` e `iniciarCountdown` marca a cela, seta `Player:SetAttribute("Preso", true)`, fecha a porta, notifica o cliente e conta 1 s por vez (salvando a cada 10 s). Ao fim, abre a porta, limpa `Preso` e a pena, e dispara `LiberarPreso`.
- `PrisaoClient` constrói a GUI do oficial (motivo + minutos) e a do preso (motivo, oficial, countdown), escuta `AbrirGUI`, `UpdateCountdown` e `LiberarPreso`.
- `Workspace.PRISAO` tem 8 celas com `Porta` (`CanTouch=true` no Edit; o servidor seta `CanTouch=false` em runtime). `Cela1` tem pivot em Y≈10.

### 1.2 Algemas (`Segurar`)
- Tool em `ReplicatedStorage.Gd.Segurar`, distribuída por `LS.DaItem` a quem não é Praça/Civil (por **time**). O LocalScript destaca o personagem sob o mouse e dispara `SegurarEvent:FireServer("Toggle", hoveredChar)`.
- `SegurarService` exige a Tool equipada, alvo vivo, não segurado, distância ≤ 12, **hierarquia estrita** por `PATENTE_ORDEM` para alvos jogador (fail-closed para rank desconhecido), cooldown de 3 s, hold máximo de 30 s com token de geração, e bloqueia usuário/alvo `Preso`. O handler passa pelo `ACRuntime.bindEvent("world.segurar", ...)` (guard em **sombra**).
- O grab solda o alvo ao `HumanoidRootPart` do usuário (3 studs à frente), deixa o alvo `Massless`, `CanCollide=false`, `WalkSpeed=0`, `JumpPower=0`, `PlatformStand=true`, e guarda os valores originais em atributos. O release restaura. O webhook vem de `ServerSecrets.WebhookUrl`.

### 1.3 "Rack" / apreensão de armas
- **Não existe.** Varredura do DataModel inteiro (Workspace, ServerScriptService, ReplicatedStorage, ServerStorage, StarterPlayer, StarterGui, StarterPack, Teams) por nomes contendo `rack`/`apreen`: o único resultado é `StarterGui...Volume.SliderBg.Track` (slider de volume). Varredura das fontes: só um comentário em `ACRuntime` sobre "apreensão" no contexto de `SegurarEvent`.
- O mais próximo de "apreensão" hoje é o `Segurar` (apreender **pessoa**) e a Tool `Prisão`. **Nenhum sistema apreende armas**: a prisão não mexe em `Backpack`/`StarterGear` e o `Segurar` não desarma o alvo.

### 1.4 O atributo `Preso`
- **Escritores (3):** `PrisaoServer:223` (`true`), `PrisaoServer:269` (`nil` na soltura), `PrisaoServer:564` (`nil` no `PlayerRemoving`).
- **Leitores (2 sistemas):** `SegurarService:201` (usuário) e `:233` (alvo), `ViagemRapidaServer:50`. Nada mais consulta.

## 2. Fluxos verificados

| Fluxo | Estado | Evidência |
|---|---|---|
| Prender (solicitar alvo) | **Funciona com falhas** | `PrisaoServer:334-386` valida oficial, tipo, distância 15, LOS e já-preso; **sem hierarquia de patente** e sem rate limit. |
| Escoltar | **Não existe** | Não há estado de escolta nem caminhada até a cela; o `Segurar` (carregar) não pega jogadores (`ALG-01`). A prisão teleporta direto. |
| Colocar na cela | **Funciona no código; playtest pendente** | `getCela` acha `Workspace.PRISAO.CelaN` (`:62-67`); teleport para pivot +3 (`:304`); porta fecha/abre por Tween (`:94-107`). |
| Soltar | **Só automático** | Não há remote nem comando de soltura manual. Se a thread do countdown morrer, o preso não é solto (`PRI-11`). |
| Pena persistida | **Parcial** | `PrisaoEB_v1` com fila por jogador e `BindToClose` (`:141-214`, `:582-605`), mas **5 min fixos** no rejoin (`:545-555`) e sem lock de sessão (`AM-35`). |
| Hierarquia de patentes | **Ausente na prisão; presente no Segurar** | `PrisaoServer`: só `isOficial`. `SegurarService:166-193`: `PATENTE_ORDEM` + `isAllowedToGrab`. |
| Fuga | **Mitigada em parte** | `Preso` bloqueia Viagem Rápida e Segurar; armas/Tools ficam; `Drag`, portas e saída da cela não são cobertos (`PRI-02`, `PRI-10`). |
| Respawn | **Funciona com timeout** | `CharacterAdded` re-teleporta (`:226-237`), mas desiste após 5 s de espera pelo HRP (`PRI-09`). |
| Múltiplos presos por cela | **Impedido, sem fila** | `escolherCela` nunca devolve cela ocupada (`:126-139`); sem cela livre a pena não é aplicada (`PRI-05`); dupla prisão do mesmo alvo é possível (`PRI-03`). |
| HUD | **Funciona; sem feedback de erro** | GUI do preso atualiza a cada segundo (`PrisaoClient:298-311`); a do oficial fecha antes da resposta do servidor (`:197-199`). |
| Rack de armas | **Inexistente** | Nenhuma instância/módulo; preso mantém armas (`PRI-02`). |

## 3. Findings por gravidade

Legenda: **Confirmado** = lido no código/DataModel nesta rodada; **Inferido** = dedução sem runtime.

### 3.1 Altas

| ID | Gravidade | Título | Local | Evidência | Impacto | Correção recomendada | Status |
|---|---|---|---|---|---|---|---|
| **ALG-01** | Alta | `Segurar` não consegue algemar jogadores | `ReplicatedStorage.Gd.Segurar.Segurar` + `ServerScriptService.services.SegurarService` | Cliente: `hoveredChar` é o **Model** do personagem (`Segurar:22-33, 47-69`) e `Segurar:73` faz `SegurarEvent:FireServer("Toggle", hoveredChar)`. Servidor: `SegurarService:222-225` → `elseif targetEntity:IsA("Model") then if Players:GetPlayerFromCharacter(targetEntity) then return end`. | Algemas/escolta só funcionam em NPC. O fluxo de "apreender jogador" é inalcançável pelo cliente oficial, apesar de o servidor ter todo o tratamento de `Player`. | No cliente: `local plr = Players:GetPlayerFromCharacter(charToHighlight); SegurarEvent:FireServer("Toggle", plr or charToHighlight)`. | **Aberto** (Confirmado) |
| **PRI-01** | Alta | Prisão sem hierarquia de patentes | `ServerScriptService.PrisaoServer` | `:334-338` e `:389-390` só checam `isOficial`; não há comparação de rank em `SolicitarAlvo`/`ConfirmarPrisao` (nenhum `rankOf`/`Outranks`). | `[Asp]` prende `[Cmdt]`, oficial prende oficial; abuso interno e RP quebrado (`AUT-05`). | `PermissionService.Outranks(actor, target)` ou regra explícita (só prender Civil/praças, ou exigir superior). | **Aberto** (Confirmado) |
| **PRI-02** | Alta | Preso mantém armas, Tools e a Tool de prisão - sem "rack"/apreensão | `ServerScriptService.PrisaoServer` | `iniciarCountdown` só teleporta/seta `Preso` (`:217-283`); nenhum toque em `Backpack`/`StarterGear` na prisão. `darTool` entrega a Tool de prisão sem olhar `Preso` (`:486-542`); `SolicitarAlvo` não checa `Preso` do oficial (`:334-386`); `SegurarService.grab` não desarma (`:120-159`). | Preso pode atirar no guarda, algemar NPCs, prender outro preso/guarda próximo e manter buffs de armário; falha de RP e vetor de fuga. `F-03` segue aberto. | Definir política de "rack": ao prender, mover armas/Tools para um stash server-side por jogador (com registro) e restaurar na soltura; bloquear `Prisão`/`Segurar`/tiro enquanto `Preso`; ou, no mínimo, negar `SolicitarAlvo`/`Segurar` a `Preso` e remover a Tool de prisão. | **Aberto** (Confirmado) |

### 3.2 Médias

| ID | Gravidade | Título | Local | Evidência | Impacto | Correção recomendada | Status |
|---|---|---|---|---|---|---|---|
| **PRI-03** | Média | Dupla prisão do mesmo alvo (corrida entre dois oficiais) | `ServerScriptService.PrisaoServer` | "Já preso" só em `SolicitarAlvo` (`:373-381`). `ConfirmarPrisao` (`:389-476`) não repete a checagem: dois oficiais que abriram a GUI antes de qualquer confirmação prendem o mesmo jogador em duas celas (`:470-475`). A primeira soltura limpa `Preso` (`:269`) enquanto a segunda pena continua. | Estado corrompido: duas celas para um preso, `Preso` limpo cedo (fuga por Viagem/Segurar), HUD duplicado, duas penas salvas. | Revalidar "já preso" em `ConfirmarPrisao` e reservar alvo por oficial (`aguardandoConfirmacao` invertido: alvo → oficial) antes de escolher cela. | **Aberto** (Confirmado) |
| **PRI-04** | Média | Rejoin encurta (ou alonga) a pena para 5 min fixos | `ServerScriptService.PrisaoServer` | `verificarPendencia` (`:545-555`): `local penalidade = 5 * 60` e `prenderJogador(plr, celaIndex, penalidade, "Fuga durante cumprir pena", "Sistema")`, ignorando `tempoRestante`. | Um preso de 60 min sai e volta para cumprir 5 min (exploit); quem tinha 1 min restante cumpre 5. Shutdown/crash normal do servidor também vira "fuga" punida. | Aplicar `tempoRestante + penalidade` ou `math.max(tempoRestante, penalidade)`, e distinguir saída voluntária de shutdown (`BindToClose`/flag). | **Aberto** (Confirmado) |
| **PRI-05** | Média | Sem cela livre: pena pendente não é aplicada, sem retry e sem aviso | `ServerScriptService.PrisaoServer` + `PrisaoClient` | `verificarPendencia`: `local celaIndex = escolherCela(); if not celaIndex then return end` (`:551-552`), sem warn nem re-tentativa. No fluxo do oficial, `:430-433` avisa só no console e `PrisaoClient:197-199` já destruiu a GUI. | O fugitivo entra e fica solto na sessão com a pena ainda no DataStore; o oficial acha que prendeu. | Fila de espera por cela, retry quando uma cela liberar, e mensagem visível ao oficial/preso. | **Aberto** (Confirmado) |
| **PRI-06** | Média | Persistência da pena sem lock de sessão e com corrida de leitura | `ServerScriptService.PrisaoServer` | DataStore próprio (`:22`) com `SetAsync`/`RemoveAsync`/`GetAsync` (`:161-165`, `:208`), fila **por servidor** (`:141-194`); `PlayerRemoving` salva (`:562-579`); sem `UpdateAsync`/lease. `carregarPendencia` (`:206-214`) não espera a fila do servidor anterior. | Rejoin rápido (mesmo ou outro servidor) pode sobrescrever a pena nova com a antiga; servidor B e A escrevem a mesma chave (`AM-35`). | Migrar para `DataService` namespace `prison` com session lock; até lá, usar `UpdateAsync` com versão/timestamp. | **Aberto** (Confirmado) |
| **PRI-07** | Média | `darTool` não reage a promoção e desiste após 15 s | `ServerScriptService.PrisaoServer` | `:495-500`: espera até 15 s de `CARREGANDO...`; `if not isOficial(plr) then return end` **antes** de conectar `pat:GetPropertyChangedSignal` (`:517`). | Quem entra como não-oficial e é promovido na sessão nunca recebe a Tool; quem tem API lenta (>15 s) idem, até rejoin. | Conectar o listener antes do retorno e re-tentar enquanto a patente mudar; não depender de um único timeout. | **Aberto** (Confirmado) |
| **PRI-08** | Média | Rebaixamento não remove a Tool equipada | `ServerScriptService.PrisaoServer` | `:529-539` remove só de `Backpack` e `StarterGear`; se a Tool estiver equipada, ela está no `Character`. | Rebaixado continua usando a Tool até soltar/morrer. | Remover também `Character:FindFirstChild("Prisão")`. | **Aberto** (Confirmado) |
| **PRI-09** | Média | Re-cela no respawn desiste após 5 s | `ServerScriptService.PrisaoServer` | `:232` `local hrp = char:WaitForChild("HumanoidRootPart", 5)`; se o HRP demorar (mobile/lag), não há segunda tentativa. | Preso morre/reseta e reaparece livre enquanto a pena continua (`Preso` fica true, mas sem contenção). | `WaitForChild` sem timeout + re-tentativa por `CharacterAdded`, ou prender por atributo lido no `CharacterAdded` do personagem. | **Aberto** (Confirmado) |
| **PRI-10** | Média | Sem verificação de contenção durante a pena | `ServerScriptService.PrisaoServer` | `:217-283` não confere a posição do preso depois de colocado; só o respawn re-teleporta (`:226-237`). | Se o preso sair da cela (Drag de caído, porta aberta por `portaconfig`, falha de respawn), cumpre a pena andando pelo mapa. | Checagem periódica de posição (ex.: cada 5 s) com re-teleport para a cela, ou assento/ancoragem na cela. | **Aberto** (Confirmado) |
| **PRI-11** | Média | Thread do countdown sem `pcall`/finalização | `ServerScriptService.PrisaoServer` | `task.spawn(function() ... end)` (`:244-282`) sem `pcall`; a limpeza (`:266-281`) só roda no caminho feliz. | Um erro em `FireClient`/Tween/atributo mantém a cela `ocupado` e `Preso=true` para sempre (sem soltura, sem nova cela). | Envolver em `pcall` + bloco `finally` que limpe cela, atributo, conexão e pena. | **Aberto** (Confirmado) |
| **HUD-01** | Média | GUI do oficial fecha antes da resposta; nenhum erro visível | `StarterPlayer.StarterPlayerScripts.PrisaoClient` + `PrisaoServer` | `PrisaoClient:197-199` faz `ConfirmarPrisao:FireServer(...)` e `gui:Destroy()` imediatamente. O servidor rejeita com `warn` em `:430-433`, `:437-444`, `:456-459`, `:412-419`. | O oficial acha que prendeu quando não prendeu (motivo inválido, rate limit, sem cela, alvo inválido). | Só fechar a GUI no `UpdateCountdown`/confirmação do servidor; criar um remote de resultado/erro. | **Aberto** (Confirmado) |

### 3.3 Baixas

| ID | Gravidade | Título | Local | Evidência | Impacto | Correção recomendada | Status |
|---|---|---|---|---|---|---|---|
| **PRI-12** | Baixa | `aguardandoConfirmacao` não é limpo em caminhos de falha | `PrisaoServer` | `:430-445` retornam sem `aguardandoConfirmacao[oficial.UserId] = nil` (só `:469` limpa no sucesso e `:479-481` no cancelar). | Mapa cresce e fica com alvo velho; oficial pode confirmar depois sem novo clique. | Limpar em todo caminho terminal. | **Aberto** (Confirmado) |
| **PRI-13** | Baixa | LOS não é revalidado na confirmação | `PrisaoServer` | `:399-420` revalida raiz, vida e distância, mas não `hasClearPath`. | Alvo pode ir para trás de parede entre clique e confirmação. | Rechamar `hasClearPath` em `ConfirmarPrisao`. | **Aberto** (Confirmado) |
| **PRI-14** | Baixa | `SolicitarAlvo` sem rate limit | `PrisaoServer` | `:334-386` faz raycast (`hasClearPath`) a cada chamada, sem cooldown (`AUT-06`). | Oficial pode floodar raycasts. | Rate no `ACRemoteGuard`/`ACRateLimiter`. | **Aberto** (Confirmado) |
| **PRI-15** | Baixa | `respawnConn` vaza quando a thread sai por troca de dono | `PrisaoServer` | `:249` `if celaState[celaIndex].preso ~= preso then return end` antes do `respawnConn:Disconnect()` de `:268`. | Conexão pendurada no Player até o objeto morrer. | Desconectar antes de qualquer `return`. | **Aberto** (Confirmado) |
| **PRI-16** | Baixa | `prenderJogador` pode esperar `CharacterAdded` para sempre | `PrisaoServer` | `:295-297` `if not char then char = preso.CharacterAdded:Wait() end`: se o jogador sair sem personagem, nunca dispara. | Thread presa e cela marcada depois com jogador ausente. | Timeout + validar `preso.Parent`. | **Aberto** (Confirmado) |
| **PRI-17** | Baixa | Ramo NPC é uma linha comprimida que ignora os contratos | `PrisaoServer` | `:294` concentra teleport, marcação, porta, countdown e limpeza; não seta `Preso`, não notifica `UpdateCountdown`/`LiberarPreso`, não persiste, não tem `pcall` nem checagem de dono antes de liberar a cela. | NPC preso não tem HUD nem pena persistida; comportamento divergente do preso jogador. | Extrair para função própria e reusar `iniciarCountdown` (ou remover o ramo se não for necessário ao RP). | **Aberto** (Confirmado) |
| **PRI-18** | Baixa | Falha de leitura da pena é silenciosa | `PrisaoServer` | `:206-214` `pcall(GetAsync)`; em falha retorna `nil` sem log. | Preso pode reentrar sem cumprir pena se o DataStore falhar (direção segura ao jogador, injusta com o jogo). | Log + retry curto (Débora já justificou a prioridade baixa). | **Aberto** (Confirmado; aceito por Dados) |
| **PRI-19** | Baixa | Duplicata da Tool no `Backpack` quando equipada | `PrisaoServer` | `:506-527`: se a Tool está no `Character` (equipada), `bp:FindFirstChild("Prisão")` é nil e uma segunda cópia é clonada a cada mudança de patente. | Inventário duplicado. | Checar também `Character`. | **Aberto** (Confirmado) |
| **HUD-02** | Baixa | `LiberarPreso` anima o Frame errado | `PrisaoClient` | `:316-320` `presoGui:FindFirstChildOfClass("Frame")` pega a `topBar` (primeiro Frame), não o quadro do countdown; depois destrói a GUI. | Efeito cosmético quebrado. | Referenciar o `cdFrame` guardado. | **Aberto** (Confirmado) |
| **HUD-03** | Baixa | Hovers tweenam para a mesma cor | `PrisaoClient` | `:173-184`: `Danger → Danger` e `Border → Border` após a migração para `UITheme`. | Sem feedback visual de hover. | Usar uma cor de hover (ex.: `Accent`/clarear) ou remover os tweens. | **Aberto** (Confirmado) |
| **HUD-04** | Baixa | Segunda pena reutiliza a GUI antiga | `PrisaoClient` | `:298-311`: se `presoGui` existe, só atualiza o texto; título/estrutura da pena anterior permanecem (e o pisca vermelho de `≤30 s`). | HUD mistura duas penas. | Recriar a GUI quando `celaIndex`/motivo/oficial mudarem. | **Aberto** (Confirmado) |
| **HUD-05** | Baixa | Layout fixo 420×300 sem adaptação | `PrisaoClient` | `:38-41` painel `UDim2.new(0, 420, 0, 300)` centrado por offset, sem `UISizeConstraint`/safe area. | Em telas pequenas (mobile) o painel pode estourar. | `UISizeConstraint` + escala relativa/`ScreenInsets`. | **Aberto** (Inferido; depende de playtest) |
| **ALG-02** | Baixa | O hold do `Segurar` atravessa a prisão | `SegurarService` + `PrisaoServer` | `grab` (`:120-159`) solda o alvo ao usuário; a prisão não solta holds ao prender (`:217-223`). O `Preso` só impede **novos** grabs (`:201`, `:233`). | Quem já estava algemado é teleportado junto com o guarda; o weld puxa o preso de volta para fora da cela. **Hoje só alcançável para NPC**, pois `ALG-01` bloqueia jogadores; após corrigir `ALG-01`, vira Média. | Ao prender, liberar holds do alvo (e do oficial) antes do teleport. | **Aberto** (Confirmado) |
| **ALG-03** | Baixa | Sem postura/desarme de algemado | `SegurarService` + `ReplicatedStorage.ACS_Engine...Stances.Algemado` | `Algemado` (`BoolValue`) existe, mas `SegurarService` não o seta; `Stances.lua:84` está comentado; o alvo mantém as armas. | Algemado continua atirando e sem pose de rendido. | Setar `Algemado` e desarmar enquanto segurado; restaurar no release. | **Aberto** (Confirmado) |
| **ALG-04** | Baixa | `heldBy`/`holding` podem vazar | `SegurarService` | `:76-118` só limpa quando há `holding[player]`; `:261-285` cobre `CharacterRemoving`, mas um `Model` destruído sem esse evento fica na tabela. | Referência morta impede reuso do alvo. | Limpar por `AncestryChanged`/verificação de `Parent` no release. | **Aberto** (Confirmado) |
| **ALG-05** | Baixa | `lastWebhook` e `grabGeneration` não são limpos no `PlayerRemoving` | `SegurarService` | `:272-278` limpa `lastGrab`, mas não `lastWebhook` (`:38`) nem `grabGeneration` (`:195-196`). | Vazamento pequeno por jogador. | Limpar as duas tabelas. | **Aberto** (Confirmado) |
| **ALG-06** | Baixa | NPC sem hierarquia | `SegurarService` | `:182-193`: a comparação de rank só roda quando o alvo é `Player` (`AUT-08`). | `[Sd]` pode algemar um NPC-General. | Aplicar ordem de patente a NPCs de facção, se existirem. | **Aberto** (Confirmado) |
| **ALG-07** | Baixa | Guard do `Segurar` em sombra e schema 8 × handler 12 | `SegurarService` + `ACRemoteRegistry` + `ACRuntime` | Handler: `MAX_GRAB_DISTANCE = 12` (`:161`). Schema: `ctx.near(player, character, 8)` (`ACRemoteRegistry:302`). `ACRuntime.ENFORCED` (`:57-70`) não inclui `world.segurar`. | Hoje só registra; se promovido a enforcement com 8, bloqueia apreensões legítimas entre 8 e 12 (`AM-34`). | Alinhar para 12 antes de promover. | **Aberto** (Confirmado) |
| **ALG-08** | Baixa | Bloqueio de Civil só pelo nome do time | `SegurarService` | `:183` `if player.Team and player.Team.Name == "[C] Civil" then return false end`; sem time, rank `[C]` (1) passa e pode pegar NPCs. | Regra inconsistente com a identidade por patente (`AUT-27`). | Decidir por patente/`PermissionService`, não pelo nome do time. | **Aberto** (Confirmado) |

### 3.4 Info (comportamento a decidir, não bug)

| ID | Item | Evidência | Observação |
|---|---|---|---|
| **INF-01** | `Preso` só é lido por 2 sistemas | Escritas `PrisaoServer:223/269/564`; leituras `SegurarService:201/233`, `ViagemRapidaServer:50` | `MainMenuEvent.Play`, `Armario`, `Radio`, `Drag`, `AdminEvent` não checam. Respawn é mitigado pela re-cela; os outros são política. |
| **INF-02** | Payloads ignorados | `PrisaoServer:385` envia `(nome, userId)`; `PrisaoClient:340-342` lê só o nome. `UpdateCountdown` envia `celaIndex` (`:242`); `PrisaoClient:298` ignora. | `N-27` da revisão de Rede. |
| **INF-03** | Motivo digitado para NPC é descartado | `PrisaoServer:460-463` usa `"Detencao"` fixo para Model | A GUI pede motivo para NPC e o servidor ignora; ou esconder o campo, ou mostrar o texto. |
| **INF-04** | `[Dev]`/`[Co-Dev]` sem Tools | `OFICIAIS` (`:26-39`) e `PATENTE_ORDEM` (`SegurarService:166-174`) só têm ranks militares | `F-06` segue aberto por decisão de dono. |
| **INF-05** | Tool `Segurar` pode ser dropada | `CanBeDropped = true` (propriedade lida no Studio) | Qualquer um pega a Tool do chão; o rank ainda barra o uso. Decidir se é intencional. |
| **INF-06** | `MainMenuEvent.Play` não bloqueia preso | `MainMenuService:19-40` não olha `Preso`; `PrisaoServer:226-237` re-teleporta no `CharacterAdded` | `AUT-24` mitigado pela re-cela, mas `LoadCharacter` ainda permite escapar se a re-cela falhar (`PRI-09`). |

## 4. "Rack" de armas / apreensão - o que existe

Nada, no estado atual:

- **DataModel:** nenhuma instância `Rack`, `Apreensão`, `Armas` ou similar no Workspace/ServerStorage/ReplicatedStorage/StarterPlayer/StarterGui/StarterPack; o único `rack` textual é o slider `Track` da GUI de volume.
- **Fontes:** nenhum módulo ou função de apreensão; o único termo é o comentário de `ACRuntime` sobre `SegurarEvent`.
- **Comportamento real:** prender não tira armas (`PrisaoServer` não toca no inventário); algemar não tira armas (`SegurarService` só imobiliza). Se o "rack" era esperado como depósito de armas apreendidas, ele **não está implementado** - o achado dono é `PRI-02`.

### 4.1 Correção recomendada para o "rack"
1. No servidor, ao prender (e opcionalmente ao algemar), mover armas/Tools para um stash por jogador (`ServerStorage` ou tabela em memória com atributo), exceto itens permanentes definidos pelo dono.
2. Registrar o que foi apreendido (arma, assetId, hora, oficial) para devolução/auditoria.
3. Bloquear disparo e ativação de Tools enquanto `Preso`/algemado (`ACS_Server` e handlers de Tool).
4. Na soltura, restaurar o stash no `Backpack` do jogador vivo.
5. Nunca confiar no cliente para guardar/restaurar as armas.

## 5. Correções já aplicadas (Sofia / Carla / Débora / Horácio)

| # | Correção | Evidência atual | Onde foi documentada |
|---|---|---|---|
| 1 | Celas achadas em `Workspace.PRISAO` (antes só na raiz) | `PrisaoServer:62-67` `getCela` tenta `PRISAO.CelaN` e depois a raiz | Rodada Final - Construção (W-05), RP e Progressão |
| 2 | `isOficial` em lista **positiva** (fail-closed) | `:26-39` `OFICIAIS`; `:52-58` `return OFICIAIS[pat.Value] == true` | Segurança (F-04), RP e Progressão (#2) |
| 3 | Distância (15) + LOS + ramo Model sem personagem de jogador | `:312-371` `MAX_PRISON_DISTANCE`, `hasClearPath`, `Players:GetPlayerFromCharacter` | Segurança (S-10), RP e Progressão |
| 4 | `Preso` bloqueia fuga por Viagem Rápida e Segurar + re-cela no respawn | `:223`, `:226-237`, `SegurarService:201/233`, `ViagemRapidaServer:50` | Segurança (F-02), RP e Progressão (#1) |
| 5 | Cooldown de motivo não é consumido sem cela livre | `:422-445` (checa cela antes de `ValidateFreeText`/`CheckRateLimit`) | RP e Progressão (#4) |
| 6 | Fila de escrita por jogador, retry, coalescing e `BindToClose` | `:141-214`, `:582-605` | Dados (Débora) |
| 7 | Checagem de dono da cela no countdown (não sobrescreve outro preso) | `:248-267` | Dados / RP |
| 8 | Timer de 30 s do `Segurar` com token de geração | `SegurarService:246-252` `grabGeneration` | Segurança (F-13) |
| 9 | Restauração de `WalkSpeed`/`JumpPower`/`PlatformStand` originais | `SegurarService:76-118` via atributos `Was*` | RP e Progressão / Segurança |
| 10 | Webhook saiu do script para `ServerSecrets` | `SegurarService:17` `require(...ServerSecrets).WebhookUrl` | Segurança (consolidação de segredos) |
| 11 | Porta da cela não briga com `portaconfig` | `PrisaoServer:118-123` `porta.CanTouch = false` | Matriz de Autorização (AUT-22) |

Ainda abertos da revisão anterior: `F-01` (senha da API de patentes em HTTP, dono), `F-03` (`PRI-02`), `F-06` (`INF-04`), `AUT-05` (`PRI-01`), `AM-32` (guard dos `PrisaoRemotes`), `AM-34` (`ALG-07`), `AM-35` (`PRI-06`), `AUT-23` (Drag), `AUT-22` (portas), `N-27` (`INF-02`).

## 6. O que depende de playtest

Nada abaixo foi concluído sem runtime; recomenda-se uma sessão no Studio (Server + 2 Clients):

1. **Cela e porta:** o teleport para `GetPivot() + (0,3,0)` coloca o preso dentro da cela (não no telhado/parede)? A porta fecha, colide e abre no fim? O preso consegue pular para fora enquanto ela abre?
2. **Tool por patente:** para os 12 ranks, a Tool é entregue? (A lista usa U+00B0; a tabela do `LS` também usa U+00B0 - confirmado por byte, mas a API externa é quem manda no valor final.)
3. **Dar Tool no join:** `Backpack`/`StarterGear` existem quando `darTool` roda (CharacterAutoLoads=true)? O oficial recebe a Tool após morrer?
4. **HUD:** a GUI do preso aparece/atualiza/some em prisão, morte e respawn? Em mobile o painel 420×300 cabe?
5. **Dupla prisão (`PRI-03`):** dois oficiais clicam e confirmam o mesmo alvo - confirmar as duas celas.
6. **Pena persistida:** prender, sair, voltar - confirmar os 5 min (`PRI-04`) e a corrida de DataStore (`PRI-06`).
7. **Sem cela:** ocupar 8 celas e prender o 9º / reentrar com pendência - confirmar o silêncio (`PRI-05`).
8. **Fuga:** preso tenta `Viagem Rápida`, `Segurar`, `Drag` de caído, `MainMenu Play`, armas e Tool `Prisão` dentro da cela.
9. **Segurar:** hoje só NPC; após corrigir `ALG-01`, testar jogador, hierarquia, 30 s, restauração e o schema `world.segurar` em sombra.
10. **DataStore:** API access habilitada no lugar; confirmar `SetAsync`/`GetAsync`/`RemoveAsync` e o `BindToClose` (25 s).

## 7. Rodada 2 - correções

> [!success] Nesta rodada o Studio foi editado (autorizado). Todas as edições compilam (`loadstring` OK) e os snapshots de `game-source/` foram sincronizados byte a byte com o Studio (tamanho + Adler-32). Sem playtest.

### 7.1 Altas - corrigidas

| ID | Correção aplicada | Evidência (script + trecho) |
|---|---|---|
| **ALG-01** | O cliente resolve o jogador antes de enviar: `Players:GetPlayerFromCharacter(hoveredChar)` → `targetPlayer or hoveredChar`. O servidor continua rejeitando `Model` que mapeia para jogador (defesa em profundidade) e ganhou checagem explícita de auto-alvo. | `ReplicatedStorage.Gd.Segurar.Segurar` → `local targetPlayer = Players:GetPlayerFromCharacter(hoveredChar); SegurarEvent:FireServer("Toggle", targetPlayer or hoveredChar)` · `SegurarService` → `if targetEntity.Parent ~= Players or targetEntity == player then return end` |
| **PRI-01** | Hierarquia de patente na prisão com a mesma escada oficial do `Segurar`/`Policy` (20 níveis). Rank desconhecido nega (fail-closed); NPC não é afetado. Revalidada na solicitação **e** na confirmação. | `PrisaoServer` → `PATENTE_ORDEM`, `podePrender(oficial, alvo)` (`meu > dele`), `if alvo:IsA("Player") and not podePrender(oficial, alvo) then ... return end` em `SolicitarAlvo` e `ConfirmarPrisao` |
| **PRI-02** | Preso perde as Tools: ao iniciar a pena, no respawn e a cada segundo, `Backpack`/`StarterGear`/`Character` são varridos e as Tools ficam num stash de sessão; na soltura são devolvidas (a Tool de prisão só volta se o jogador ainda for oficial). `darTool` não entrega a preso; `SolicitarAlvo`/`ConfirmarPrisao` negam oficial preso; `Segurar` solta a algema quando alguém vira preso. O "rack" persistente segue como sugestão (§4). | `PrisaoServer` → `apreenderTools`/`devolverTools`/`descartarApreensao`, `if oficial:GetAttribute("Preso") then return end`, `if isOficial(plr) and not plr:GetAttribute("Preso") then` · `SegurarService` → `onPresoChanged` |

### 7.2 Médias e Baixas

| ID | Status na Rodada 2 | O que foi feito / por quê |
|---|---|---|
| **PRI-03** | **Corrigido** | `ConfirmarPrisao` revalida `alvoIndisponivel` (cela **e** reserva de outro oficial) e a cela só é escolhida dentro de `prenderJogador`, depois de qualquer espera - duas prisões não pegam mais a mesma cela nem prendem o mesmo alvo duas vezes. |
| **PRI-04** | **Corrigido** | A pena pendente vira `tempoRestante + PENALIDADE_FUGA` (nunca encurta). No shutdown, `BindToClose` grava com `semPenalidade = true`, então queda normal de servidor não é tratada como fuga. |
| **PRI-05** | **Parcial** | `verificarPendencia` agora re-tenta por até 5 min (5 s cada) enquanto o jogador estiver no servidor, em vez de desistir. A mensagem visível ao oficial continua pendente (`HUD-01`). |
| **PRI-06** | **Adiado** | Migração para `DataService` namespace `prison` com session lock é da Equipe 3 (`AM-35`); mexer no DataStore legado agora reabriria o risco. |
| **PRI-07** | **Corrigido** | O listener de `Patente` é conectado antes da espera inicial e `darTool` reaplica em promoção; não há mais `return` antecipado que perde a Tool. |
| **PRI-08** | **Corrigido** | `removerTool` cobre `Backpack`, `StarterGear` **e** `Character` (Tool equipada). |
| **PRI-09** | **Corrigido** | A re-cela no respawn espera o HRP em loop (até 15 s) em vez de desistir em 5 s, e a contenção periódica reteleporta. |
| **PRI-10** | **Corrigido** | A cada 5 s o countdown compara a posição do preso com o pivot da cela; se estiver a mais de 30 studs, reteleporta. |
| **PRI-11** | **Corrigido** | O countdown roda em `pcall` com `finalizarPena` garantido (cela, atributo `Preso`, conexão, pena e porta). Erro não trava mais a cela. |
| **HUD-01** | **Adiado** | Exige um remote de resultado (`ResultadoPrisao`) e decisão de contrato com a UI; hoje o oficial ainda não vê o erro. |
| **PRI-12** | **Corrigido** | `aguardandoConfirmacao[oficial.UserId] = nil` em todos os caminhos terminais (sem cela, motivo inválido, rate limit, filtro, tempo inválido). |
| **PRI-13** | **Corrigido** | `hasClearPath` é revalidado em `ConfirmarPrisao`. |
| **PRI-14** | **Corrigido** | Cooldown de 1 s por oficial em `SolicitarAlvo` (`SOLICITAR_COOLDOWN`). |
| **PRI-15** | **Corrigido** | `respawnConn` é desconectado em `finalizarPena` e no caminho de troca de dono da cela. |
| **PRI-16** | **Corrigido** | `prenderJogador` espera personagem/HRP no máximo 15 s em loop, sem `CharacterAdded:Wait()` infinito. |
| **PRI-17** | **Parcial** | O ramo NPC foi reescrito com checagem de dono antes de liberar a cela; segue sem HUD/persistência por desenho e sem `pcall` próprio (o countdown é simples). |
| **PRI-18** | **Corrigido** | Falha de leitura da pena agora gera `warn` (continua fail-safe para o jogador). |
| **PRI-19** | **Corrigido** | `darTool` checa `Character` antes de clonar, evitando duplicata com a Tool equipada. |
| **HUD-02** | **Corrigido** | A animação de saída usa a referência guardada do quadro do countdown. |
| **HUD-03** | **Corrigido** | Hover usa `Color3:Lerp` (cor visivelmente mais clara) em vez de tweenar para a mesma cor. |
| **HUD-04** | **Corrigido** | `UpdateCountdown` recria a GUI quando o `celaIndex` muda (nova pena não mistura com a anterior). |
| **HUD-05** | **Corrigido** | Painel responsivo: `AnchorPoint` central + `UISizeConstraint` 420×300 + botões em escala relativa. |
| **ALG-02** | **Corrigido** | `SegurarService` solta holds do usuário e do alvo quando `Preso` vira true. |
| **ALG-03** | **Adiado** | Integrar a stance `Algemado` do ACS e desarmar durante o hold exige mexer no ACS do cliente; o desarme do preso já é coberto por `PRI-02`. |
| **ALG-04** | **Adiado** | Vazamento de `heldBy`/`holding` quando um Model é destruído sem `CharacterRemoving`; correção exige conexão por alvo no `grab`. |
| **ALG-05** | **Corrigido** | `lastWebhook` e `grabGeneration` são limpos no `PlayerRemoving`. |
| **ALG-06** | **Adiado** | Hierarquia para NPCs depende de definir patente de NPC - decisão de produto. |
| **ALG-07** | **Parcial** | Schema alinhado ao handler (`ctx.near(..., 12)`); o guard segue em sombra por decisão da Equipe 2 (`ACRuntime.ENFORCED` não inclui `world.segurar`). |
| **ALG-08** | **Adiado** | A regra Civil por nome de time será substituída pelo `PermissionService` (`AUT-27`). |

### 7.3 Verificação

- **`loadstring` (compilação, sem executar) - 5/5 OK:** `PrisaoServer` (32.084 bytes), `SegurarService` (9.932), `Segurar` Tool client (1.942), `PrisaoClient` (12.734), `ACRemoteRegistry` (30.977).
- **Snapshots `game-source/` × Studio (tamanho + Adler-32), todos idênticos:**
  - `PrisaoServer.lua`: `32084 | 23529457`
  - `SegurarService.lua`: `9932 | 3149586504`
  - `PrisaoClient.lua`: `12734 | 3733762675`
  - `Gd/Segurar/Segurar.lua`: `1942 | 2946733882`
  - `ACRemoteRegistry.lua`: `30977 | 1317157453`
- `SegurarService` e `PrisaoClient` tinham snapshots locais desatualizados (o Studio já tinha o bind do `ACRuntime` e a migração para `UITheme`); nesta rodada eles foram ressincronizados junto com as correções.

### 7.4 Residual (documentado, não corrigido)

- Tools que o preso pegue do chão ou receba de outro sistema ficam no máximo ~1 s no inventário até a varredura seguinte (não há `ChildAdded` por container).
- Promoção **enquanto preso** não dá a Tool de prisão na soltura (o listener de patente só reage a mudanças de patente; a soltura devolve apenas o que estava no stash).
- Sem feedback visível ao oficial quando a prisão é rejeitada (`HUD-01`).
- Sem lock de sessão na pena (`PRI-06`/`AM-35`).

## Dependências

- **Módulos/serviços lidos (somente leitura):** `PrisaoServer`, `SegurarService`, `PrisaoClient`, `ToolClient`, `Segurar` (Tool), `LS`, `TextSafety`, `ViagemRapidaServer`, `MainMenuService`, `portaconfig`, `ACRemoteRegistry`, `ACRuntime`, `UITheme`.
- **Dependência externa crítica:** a API de patentes do `LS` define `leaderstats.Patente`; todas as permissões da prisão e das algemas derivam dela (`AUT-16`/`AUT-17`).

## Integrações

- **Sistemas relacionados:** [[Prisão]] · [[Segurar]] · [[Progressão]] · [[KillLog e Billboard]] · [[05 - Matriz de Autorizacao]] · [[04 - Matriz de Ameacas e Seguranca]] · [[01 - EB Core - Contratos]].
- **Como se comunicam:** `leaderstats.Patente`/`Team` (autorização), atributo `Preso` (RP), `PrisaoRemotes` (6 remotes), `SegurarEvent` (1 remote), DataStore `PrisaoEB_v1`.
- **O que acontece se a dependência falhar:** sem `leaderstats.Patente`, não há Tool de prisão e `Segurar` nega; sem DataStore, a pena não persiste; sem cela livre, a prisão não é aplicada; sem `Preso`, as mitigações de fuga caem.

## Implementação

- **Regras de negócio confirmadas:** só oficial prende; motivo de jogador é filtrado; tempo 1–60 min; preso não usa Viagem Rápida nem é algemado; a cela é do servidor.
- **Correções aplicadas nesta rodada:** **nenhuma.** Rodada somente leitura; este documento é o único artefato.
- **Limitações do método:** auditoria estática (código + DataModel), sem playtest; a geometria das celas e o comportamento físico do teleport/weld não foram exercitados.
- **Próxima rodada (proposta):** corrigir `ALG-01` (cliente envia `Player`), `PRI-01` (`Outranks`), `PRI-02` (desarmar/bloquear Tool), `PRI-03` (recheck + reserva), `PRI-04` (pena restante) e `HUD-01`; em paralelo, migrar `PrisaoEB_v1` para `DataService` (`AM-35`).

## Estado

Auditado em 2026-12-17 (Fase 1/5, somente leitura) e **corrigido na Rodada 2** (Studio editado com autorização). As **3 Altas foram fechadas**: algemas agora pegam jogadores (`ALG-01`), prisão tem hierarquia de patente (`PRI-01`) e o preso é desarmado/bloqueado enquanto cumpre pena (`PRI-02`). Também foram fechadas `PRI-03`, `PRI-04`, `PRI-07` a `PRI-11`, `PRI-12` a `PRI-16`, `PRI-18`, `PRI-19`, `HUD-02` a `HUD-05`, `ALG-02` e `ALG-05`. Permanecem: `PRI-06` (DataService/session lock, Equipe 3), `HUD-01` (remote de resultado), `ALG-03`, `ALG-04`, `ALG-06`, `ALG-08` e as decisões de produto. O "rack" de armas persistente **não existe** - segue como sugestão (§4). Todos os scripts editados compilam e os 5 snapshots batem byte a byte com o Studio. Sem playtest.

## Rastreabilidade

- `ServerScriptService.PrisaoServer` → `OFICIAIS`/`isOficial` (`:26-58`), `getCela` (`:62-67`), `iniciarCountdown` (`:217-283`), `prenderJogador` (`:286-307`), `SolicitarAlvo` (`:334-386`), `ConfirmarPrisao` (`:389-476`), `darTool` (`:486-542`), `verificarPendencia` (`:545-555`), `PlayerRemoving` (`:562-579`), `BindToClose` (`:582-605`).
- `ServerScriptService.services.SegurarService` → `release`/`grab` (`:76-159`), `PATENTE_ORDEM`/`isAllowedToGrab` (`:166-193`), `handleSegurar` (`:198-253`), `ACRuntime.bindEvent` (`:255-259`).
- `ReplicatedStorage.Gd.Segurar.Segurar` → `hoveredChar` (`:22-33`, `:47-69`), `FireServer` (`:73`).
- `ServerStorage.Prisão.ToolClient` → `SolicitarAlvo:FireServer(targetPlayer/char)` (`:30-36`).
- `StarterPlayer.StarterPlayerScripts.PrisaoClient` → `ConfirmarPrisao`/`gui:Destroy()` (`:197-199`), `UpdateCountdown` (`:298-311`), `LiberarPreso` (`:314-327`), `AbrirGUI` (`:340-342`).
- `Workspace.PRISAO.Cela1..Cela8.Porta` → `CanTouch` desligado em runtime por `PrisaoServer:118-123`.
- `ReplicatedStorage.PrisaoRemotes` → 6 `RemoteEvent`; `ReplicatedStorage.Eventos.SegurarEvent` → 1 `RemoteEvent`.

## Links

[[Brief da Operacao]] · [[Prisão]] · [[Segurar]] · [[05 - Matriz de Autorizacao]] · [[04 - Matriz de Ameacas e Seguranca]] · [[01 - EB Core - Contratos]] · [[08 - Carreira Militar]] · [[Home]]
