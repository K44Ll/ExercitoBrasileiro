---
tags: [performance, gargalos]
status: analisado
---

# Gargalos

Cada item traz **localização**, **explicação técnica**, **impacto**, **gravidade** e **solução possível**.
Escala de gravidade: **Crítica** (roda sempre, para todos, e escala mal) · **Alta** (custo contínuo relevante ou crescimento sem limite) · **Média** (custo condicional, de rede ou de instanciação) · **Baixa** (desperdício pequeno / manutenção).
Impacto marcado como **confirmado** (lido no código/medido) ou **inferido** (estimativa sem profiler).

---

## Críticos

### G-01 · Laço de render do ACS cria Tween e varre a arma inteira a cada frame

- **Localização:** `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework`, bloco `Run.RenderStepped:Connect` (linhas ~2633–2827).
- **Explicação técnica (confirmado):**
  - A cada frame, com a arma equipada, `TS:Create(cam, AimTween, {FieldOfView = 70}):Play()` é chamado (linha 2727; e 2715/2718/2722 nas variantes de mira). Isso instancia um objeto `Tween` novo ~60×/s, o mesmo faz `TS:Create(SE_GUI.GunHUD.Att.Bipod, ...)` no bloco do bipé, e `WeaponInHand:GetDescendants()` é percorrido duas vezes por frame (linha 2731 para achar `SightMark` e 2808 no laser).
  - `WeaponInHand:SetPrimaryPartCFrame(...)` (linha 2688) move o modelo inteiro da arma por frame (API legada).
  - Com bipé/laser ativos há `FindPartOnRayWithIgnoreList` por frame.
  - `SwaySpring.p` / `RecoilSpring.p` são acessados por frame via metametodo que recalcula a equação da mola.
- **Impacto:** custo de CPU por frame no cliente de **todos** os jogadores armados, com alocação de lixo contínua (tweens descartados). **Inferido:** um dos maiores consumidores de CPU cliente. Também há disputa de tweens no mesmo FOV (um novo por frame, todos animando a mesma propriedade).
- **Gravidade:** **Crítica**.
- **Solução possível:** criar o Tween de FOV uma única vez e só ajustar `Info`/valores quando a mira mudar; cachear as referências de `SightMark`/`LaserPoint` na equipagem (evento de arma equipada) em vez de `GetDescendants()` por frame; trocar `SetPrimaryPartCFrame` por `PivotTo`; mover cálculo de câmera para `BindToRenderStep` com prioridade explícita.

### G-02 · HUD de interação clona duas GUIs por frame (e a função não retorna nada)

- **Localização:** `ReplicatedStorage.ACS_Engine.HUD.StatusUI.Main` — `getNearest()` (linhas 49–89) chamada no `RenderStepped` (linhas 346–492).
- **Explicação técnica (confirmado):**
  - A cada frame, `getNearest()` executa `Engine.HUD.DoorTag:Clone()` e `Engine.HUD.BreachTag:Clone()` (linhas 54–55) e descarta os clones. São **~120 clones por segundo**.
  - O mesmo laço faz `player.Character or player.CharacterAdded:Wait()`, `workspace:FindPartOnRayWithIgnoreList` (API legada) e varreduras de `mouse.Target` com `game.Players:FindFirstChild(...)` por frame.
  - `getNearest()` **nunca retorna** `nearest`: não há `return` no fim da função, então `Porta` é sempre `nil` e todo o bloco de portas (linhas 349–399) é código morto.
  - Na linha 437, `Human(Hit)` tenta **chamar** `Char.Humanoid` como função; com o menu de interação aberto e um alvo na mira isso lança erro **a cada frame**, interrompendo o resto do callback e enchendo o Output (linha 213 também usa `Sis.Visible` com `Sis = nil`).
- **Impacto:** trabalho por frame sem resultado funcional; spam de erros; **inferido** custo relevante com muitas portas/próximos de jogadores.
- **Gravidade:** **Crítica** (custo contínuo + funcionalidade quebrada).
- **Solução possível:** remover os clones; retornar `nearest`; corrigir `Human` para `Hit:FindFirstChildOfClass("Humanoid")` ou `Players:GetPlayerFromCharacter(Hit.Parent)`; rodar a busca de porta em `Heartbeat` com intervalo (ex. 0,1 s) ou só quando o menu estiver aberto; usar `workspace:Raycast` com `RaycastParams` reaproveitado.

### G-03 · Radar GPS reescreve a UI de todos os jogadores a cada frame

> **Não ocorre hoje (Rodada 1/2):** o script travava em `Engine.ServerConfigs:WaitForChild('Config')` (folder inexistente); na Rodada 2 o Rui trocou o path para `GameRules.Config` e deu fallback `or 200` ao `GPSdistance`. Ainda assim `EnableGPS` não existe no `GameRules.Config`, então o GPShud nem é clonado e o laço não roda. O laço abaixo só passa a valer se o radar for reativado.

- **Localização:** `ReplicatedStorage.ACS_Engine.HUD.GPShud.GPS`, `RunService.RenderStepped:connect` (linhas 44–145).
- **Explicação técnica (confirmado):** por frame, itera `game.Players:GetChildren()`, percorre e destrói filhos do radar (`labels[i]:Destroy()`), clona `FoeBlip`/`FriendBlip` por jogador sem blip, atualiza `Position`/`Rotation`/`ImageColor3`, e para cada jogador com esquadrão clona membros do squad. O blip é destruído e recriado quando o nome não está na lista de preservados.
- **Impacto:** O(nº de jogadores) com operações de instância (clone/destroy) **por frame**. Em servidor cheio, é um dos piores consumidores de UI. **Inferido.**
- **Gravidade:** **Crítica** em servidores cheios (moderada em servidor vazio).
- **Solução possível:** conectar a `PlayerAdded/PlayerRemoving` para criar/remover blips uma vez; atualizar só posição/cor no frame (ou em `Heartbeat` a 10–20 Hz); reaproveitar blips; não usar `:Destroy()`/`:Clone()` no laço.

### G-04 · `RopeDamper` contém duas versões do mesmo sistema no mesmo script

- **Localização:** `ServerScriptService.RopeDamper` (259 linhas).
- **Explicação técnica (confirmado):** o `Source` tem **duas implementações coladas** (linhas 1–129 e 130–259), cada uma com seu `Heartbeat:Connect`, seu `DescendantAdded:Connect`, seu `task.spawn` de varredura e um `while true` de re-scan a cada 5 s. Os parâmetros divergem entre as versões (`PASSIVE_DAMPING=0.78`/cap `0.50` na primeira; `DAMPING_STRENGTH=0.85`/cap `1.5` na segunda).
- **Impacto (confirmado + inferido):** duas varreduras completas do Workspace (**39.115 descendentes**) a cada 5 s ≈ **15.600 visitas de instância/s no servidor**, só para achar `RopeConstraint` (existem 107). Os dois dampings disputam a mesma propriedade `AssemblyAngularVelocity` com regras diferentes a cada frame. Custo de CPU desperdiçado e comportamento físico inconsistente.
- **Gravidade:** **Crítica** (por ser 100% desperdício, fácil de corrigir).
- **Solução possível:** manter só a versão mais recente (a primeira, documentada em português); trocar a varredura periódica por `DescendantAdded` + varredura única inicial; ou usar `CollectionService` para marcar as peças com rope; aplicar amortecimento apenas quando `speed > limiar` (já faz) e com `Heartbeat` único.

### G-05 · Leitura de voxels de terreno a cada frame no HUD de posturas

> **Condição confirmada (Rodada 1):** `GameRules.Config.CanDrown = true`, então o laço executa de fato.

- **Localização:** `ReplicatedStorage.ACS_Engine.HUD.StatusUI.Stances`, `while wait() do` (linhas 206–244).
- **Explicação técnica (confirmado):** a cada frame (se `ServerConfig.CanDrown`), monta `Region3` em volta da cabeça, `ExpandToGrid(4)` e chama `workspace.Terrain:ReadVoxels(region,4)` para descobrir se o jogador está submerso. `BindToRenderStep("Camera Update", 200, ...)` aplica shake de câmera escrevendo em `Camera.CoordinateFrame`.
- **Impacto:** `ReadVoxels` é uma operação pesada de terreno, repetida ~60×/s por jogador, para uma checagem que muda pouco. **Inferido:** custo alto de CPU cliente e possível hitch em terrenos grandes.
- **Gravidade:** **Crítica** (se `CanDrown` estiver ligado; a execução depende dessa configuração).
- **Solução possível:** checar afogamento a 5–10 Hz ou por evento (`Humanoid.StateChanged` para `Swimming`); ou usar `Terrain:ReadVoxels` em região menor e com throttle (`task.wait(0.25)`); mover a checagem para o servidor junto da autoridade de dano.

### G-06 · `Ignore_Model` cresce para sempre e o raycast recursa por acerto ignorado

- **Localização:** `StarterPlayer.StarterCharacterScripts.ACS_Client.ACS_Framework` (`CastRay`, linhas ~1347–1440) e `StarterPlayer.StarterPlayerScripts.ACS_EventHandler` (`CastRay`, linhas 266–307).
- **Explicação técnica (confirmado):** cada acerto "ignorável" faz `table.insert(Ignore_Model, Hit2)` / `Hit2.Parent` / todos os `Accessory` do personagem de todos os jogadores. A tabela **nunca é limpa** e é usada como `raycastParams.FilterDescendantsInstances`. Além disso, o acerto ignorado chama `CastRay(Bullet, Origin)` recursivamente (uma nova corrotina com `while Bullet do Heartbeat:Wait()`), depois `break` na anterior.
- **Impacto:** a lista de filtro cresce durante toda a sessão (memória + custo de filtragem por raycast), e cada tiro pode abrir várias threads concorrentes vigiando a mesma bala. **Inferido:** degradação progressiva ao longo do servidor, pior em partidas longas.
- **Gravidade:** **Alta** (vazamento lento com efeito crescente).
- **Solução possível:** usar lista local por bala (ou `RaycastParams` por tiro) em vez de estado global; não recursar — continuar o laço reposicionando a origem após o hit ignorado; preferir `FilterType = Exclude` com uma lista fixa de personagens/modelos do jogo.

---

## Alta

### G-07 · Um laço por bala com `Heartbeat:Wait()` + instanciação completa por tiro

- **Localização:** `ACS_Framework.CastRay`/`CreateBullet` (linhas 1363, 1477+), `ACS_EventHandler.CastRay`/`ServerBullet` (linhas 266–393).
- **Explicação técnica (confirmado):** cada projétil é uma `Part` real no Workspace com `BodyForce`, `Trail`, `Attachment`s e, opcionalmente, `BillboardGui` + `ImageLabel`; a simulação avança um `Heartbeat:Wait()` por frame por bala. O servidor também replica o projétil de cada jogador para todos (`ServerBullet:FireAllClients`).
- **Impacto:** com armas automáticas, vários jogadores atirando e `Bullets` > 1 por tiro, dezenas de laços por frame + física de pequenas partes + tráfego de replicação. **Inferido:** queda de FPS e ping durante combate.
- **Gravidade:** **Alta**.
- **Solução possível:** raycast único por tiro no servidor (origem → direção × alcance) com `RaycastParams` reaproveitado; efeitos visuais puramente no cliente (trail via beam instanciado uma vez e reposicionado, sem física); reutilizar um pool de partes.

### G-08 · Broadcast total por tiro, laser e flash

> **Correção (Rodada 1/2):** o `SVLaser` por meio-passo não ocorre hoje — `HalfStep` é `false` fixo (`ACS_Framework` 1267) e `ReplicatedLaser` não está definido no `GameRules.Config`. Os demais broadcasts (Atirar, HitEffect, GunStance, ServerBullet, HeadRot, SVFlash) continuam válidos.

- **Localização:** `ServerScriptService.ACS_Server` linhas 294, 298, 317, 712, 716, 764, 768.
- **Explicação técnica (confirmado):** todo disparo de qualquer jogador faz `FireAllClients` para `Atirar`, `HitEffect`, `GunStance`, `ServerBullet`, `HeadRot`, `SVLaser`, `SVFlash`. O `SVLaser` é emitido pelo cliente a cada meio-passo enquanto o laser está ativo e reenviado a todos.
- **Impacto:** tráfego O(jogadores × tiros × jogadores) e processamento de handler em todos os clientes. **Inferido:** saturação de rede em servidor cheio e picos de lag em combate.
- **Gravidade:** **Alta**.
- **Solução possível:** limitar a distância (enviar só a jogadores próximos), agrupar/limitar laser a 10–15 Hz, usar `UnreliableRemoteEvent` para efeitos cosméticos e nunca para dano, desligar broadcasts de flash/laser quando não há jogadores com NVG/laser equipado.

### G-09 · 13 bandeiras animadas com `while true` + `wait(0.05)` no servidor

- **Localização:** `Workspace.<Base>.Flag.AnimatedFlag.Animate` — 13 cópias (contagem direta no DataModel).
- **Explicação técnica (confirmado):** `while true do wait(waittime); reset(); flag["N"].Transparency = 0 ... end` com 16 passos e `reset()` chamando `flag:GetChildren()` a cada passo. Cada script roda infinitamente no servidor replicando mudanças de `Transparency`.
- **Impacto:** **13 threads permanentes** (13 cópias do script; 16 é o número de mesh parts/passos), ~20 passos/s × 13 bandeiras: cada passo reescreve as 16 transparências + 1 (≈4.420 escritas de propriedade replicadas por segundo). **Inferido:** consumo moderado mas constante de servidor e rede, 100% evitável.
- **Gravidade:** **Alta** (por volume e total falta de necessidade).
- **Solução possível:** substituir por um `SpriteSheet`/`Texture` animada ou uma única imagem com `Decal` trocando `Texture` a cada 0,1 s; ou uma única thread central que anima todas as bandeiras; ou animar apenas o cliente (efeito visual) com `RunService`.

### G-10 · Cursor customizado faz raycast e escreve propriedade a cada frame

- **Localização:** `StarterGui.CustomCursorGUI.CursorHandler` (RenderStepped, linhas 22–56).
- **Explicação técnica (confirmado):** todo frame: `UserInputService.MouseIconEnabled = false`, `GetMouseLocation()`, atualização de 2 UDim2 e `mouse.Target` (raycast implícito) + `FindFirstAncestorOfClass("Model")` + `FindFirstChild("Humanoid")` + `GetPlayerFromCharacter`.
- **Impacto:** raycast e escritas de propriedade desnecessárias 60×/s no cliente. Se o `ScreenGui` for desabilitado (ex. pelo `MobileOptimizer`), **a conexão continua ativa** e o custo permanece. **Inferido:** médio.
- **Gravidade:** **Alta** (barato de corrigir, roda a vida toda).
- **Solução possível:** setar `MouseIconEnabled = false` uma vez; atualizar posição em `UserInputService.InputChanged` (mouse) e fazer o raycast a 10–15 Hz só quando preciso; desconectar quando a GUI for desativada.

### G-11 · Carga do mundo: partes, sombras, colisões e duplicação de bases

- **Localização:** `Workspace` (39.115 descendentes; 23.745 `BasePart`).
- **Explicação técnica (confirmado):** 22.914 partes colidem (96,5%), 23.332 projetam sombra (98,3%), 23.478 são tocáveis; **927 partes invisíveis no DataModel (867 no Workspace, medido na Rodada 1)**, das quais 724 ainda colidem no Workspace, 847 ainda são consultáveis, 845 tocáveis e 836 ainda projetam sombra. Atenção: a maioria das invisíveis que colidem é funcional (cerca, assento, spawn) — auditar em vez de apagar. `MeshPart`s são 589 `Precise` contra 30 `Performance`. As cinco bases principais são a mesma planta replicada (~12.800 partes para 1 projeto). Só existe o grupo de colisão `Default`.
- **Impacto:** memória, custo de render (sombras de 23 mil partes, muitos `BlockMesh`/`SpecialMesh` sem LOD), custo de colisão física e tempo de carregamento/entrada. `StreamingEnabled=true` (raio 1024) reduz memória, mas com raio-alvo alto o cliente carrega muita coisa perto das bases. **Inferido.**
- **Gravidade:** **Alta** (estrutural, afeta todo jogador).
- **Solução possível:** desligar `CastShadow` em decoração (paredes internas, detalhes), `CanQuery=false`/`CanTouch=false` em decorativos, `CanCollide=false` + grupo de colisão "Decor" nos objetos que não precisam colidir; auditar (não apagar) as 724 partes invisíveis que colidem — a maioria é funcional — e desligar `CastShadow` das que não precisam projetar sombra; `RenderFidelity = Performance/Automatic` nos `MeshPart`s distantes; reduzir `StreamingTargetRadius` (ex. 512–640) e testar; converter a base duplicada em template único.

### G-12 · 42 partes não ancoradas espalhadas pelo Workspace

- **Localização:** `Workspace.TAF-REC.REC-P1.Part` (21), `Workspace.Parkour 1.Part` (11), `Workspace.Parkour 4.Part` (7), `Workspace.Part`, `Workspace.chao_planalto`.
- **Explicação técnica (confirmado):** todas com `Anchored=false`, `CanCollide=true`, `Massless=false`.
- **Impacto:** assemblies simulados continuamente no servidor (sono físico nem sempre acontece), possibilidade de queda/deslizamento indesejado — inclusive `chao_planalto`, que é chão e está solto. **Inferido:** custo pequeno de física, risco funcional grande.
- **Gravidade:** **Alta** (risco de bug e simulação desnecessária).
- **Solução possível:** ancorar tudo o que é estático; manter soltas apenas as peças que devem balançar (ex.: pranchas de parkour com rope, proposital) e revisar `chao_planalto`.

---

## Média

### G-13 · Três sistemas de UI concorrentes re-estilizando as mesmas GUIs

- **Localização:** `StarterPlayer.StarterPlayerScripts.UIController`, `StarterPlayer.StarterPlayerScripts.MobileGuiAdapter`, `StarterGui.MobileOptimizer`.
- **Explicação técnica (confirmado):**
  - `UIController` conecta `playerGui.DescendantAdded` → `styleObject` + `adaptAll`; `adaptAll` percorre todos os filhos e, para cada ScreenGui gerenciada, refaz `GetDescendants()` e re-estiliza tudo. Cada descendente novo agenda um re-estilo completo (debounce só por `task.defer`, sem janela de tempo).
  - `MobileGuiAdapter` e `MobileOptimizer` também ajustam tamanhos/posições das mesmas GUIs em `ChildAdded`/`ViewportSize`; o `MobileOptimizer` **destrói** `UIAspectRatioConstraint`s.
- **Impacto:** trabalho O(n²) durante a construção de cada GUI, resultados conflitantes entre os três sistemas e alterações destrutivas de layout em mobile. **Inferido.**
- **Gravidade:** **Média**.
- **Solução possível:** eleger um sistema de layout único (idealmente o `UIController` com tema); remover/desligar os outros dois; trocar o re-estilo por descendente por um debounce temporal (`task.delay(0.2)` coalescente) e aplicar estilo só a objetos novos.

### G-14 · `Thread:Spawn` cria um `BindableEvent` por chamada

- **Localização:** `ReplicatedStorage.ACS_Engine.Modules.Thread` (`Spawn`/`Delay`).
- **Explicação técnica (confirmado):** `Spawn` faz `Instance.new("BindableEvent")`, conecta, dispara e destrói. É usado por tiro (`Thread:Spawn(CreateBullet)`), recoil e queda.
- **Impacto:** 2 instâncias (create/destroy) por tiro por primeira bala, com custo de GC e de thread. **Inferido:** moderado em combate.
- **Solução possível:** trocar por `task.spawn(callback)` / `task.delay(t, callback)` diretamente; manter a API do módulo apenas como wrapper.

### G-15 · Efeitos de impacto instanciam dezenas de objetos por acerto

- **Localização:** `ReplicatedStorage.ACS_Engine.Modules.Hitmarker` (847 linhas; ~65 chamadas de `Instance.new`/`Destroy`/`Clone` no caminho de impacto).
- **Explicação técnica (confirmado):** por impacto são criados `Attachment` no terreno, `Sound`, `ParticleEmitter`, `BillboardGui` + `ImageLabel`, e a parte do projétil é destruída.
- **Impacto:** churn de instâncias e de áudio por tiro acertado, agravado pelo broadcast do servidor (G-08). **Inferido.**
- **Gravidade:** **Média**.
- **Solução possível:** pool de efeitos por material reutilizáveis; `Debris` em vez de `Destroy` imediato; emitir partículas de um único emissor compartilhado.

### G-16 · Arrasto de jogador escreve `CFrame` no servidor a cada frame

- **Localização:** `ServerScriptService.ACS_Server`, `Evt.Drag.OnServerEvent` (linhas 860–864).
- **Explicação técnica (confirmado):** `while ... do wait() Torso.Anchored = true; Torso.CFrame = ... end` reescreve a âncora e o CFrame do jogador arrastado a cada frame no servidor.
- **Impacto:** replicação contínua de CFrame para todos os clientes + trabalho de física/âncora. **Inferido.**
- **Gravidade:** **Média**.
- **Solução possível:** usar uma `Weld`/`Motor6D` entre os torsos e mover só pelo jogador que arrasta, ou atualizar em `Heartbeat` com interpolação menos frequente; ancorar uma única vez ao iniciar e desafixar ao terminar.

### G-17 · Prancheta: raycast + `RaycastParams.new()` por frame e reconstrução total dos cards

- **Localização:** `StarterGui.Prancheta.PranchetaManager` (RenderStepped linhas 744–763; `renderCards` 586–685).
- **Explicação técnica (confirmado):** quando o modo de captura está ativo, cada frame cria `RaycastParams` e faz `workspace:Raycast`; `renderCards()` destrói todos os cards e recria a lista inteira a cada inclusão/remoção de jogador (com tweens e conexões por card).
- **Impacto:** custo por frame apenas durante uso ativo (aceitável), mas o rebuild O(n²) cresce com o tamanho da lista. **Inferido.**
- **Gravidade:** **Média**.
- **Solução possível:** reaproveitar o `RaycastParams`; atualizar/inserir apenas o card alterado em vez de reconstruir todos; trocar o `RenderStepped` condicional por `Heartbeat` com throttle.

### G-18 · Base legada: `wait`, `spawn`, `delay`, `:connect` e APIs depreciadas

- **Localização:** todo o código (74 scripts com `wait(`; 30 com `spawn(`; 25 com `delay(`; 10 com `:connect(`; 2 com `FindPartOnRay`/`SetPrimaryPartCFrame`; 12 com `tick()`).
- **Explicação técnica (confirmado):** `wait()` tem resolução mínima de ~1/60 s e é depreciado; `spawn`/`delay` são agendadores legados; `:connect` é minúsculo legado; `FindPartOnRay*` foi substituído por `Workspace:Raycast`; `tick()` é depreciado.
- **Impacto:** jitter de timing, custo extra de agendador e APIs sem otimizações modernas. **Inferido:** baixo a médio por uso, mas alto agregado.
- **Gravidade:** **Média** (manutenção e comportamento imprevisível).
- **Solução possível:** migrar para `task.wait/task.spawn/task.delay`, `:Connect`, `Workspace:Raycast` e `os.clock`/`time` de forma incremental, começando pelos laços por frame.

---

## Baixa

### G-19 · Sons duplicados

- **Localização:** todo o DataModel.
- **Explicação técnica (confirmado):** 341 instâncias `Sound` para apenas **46 `SoundId` únicos** (298 no Workspace), 4 em loop.
- **Impacto:** memória de áudio duplicada e gerenciamento confuso; nenhum custo de reprodução enquanto parados. **Inferido:** pequeno.
- **Gravidade:** **Baixa**.
- **Solução possível:** consolidar ids em um módulo de áudio, usar `Sound` reutilizáveis ou o sistema novo de áudio (`AudioPlayer`/`AudioEmitter`) onde fizer sentido.

### G-20 · Organização do mundo e cópias de scripts entre bases

- **Localização:** `Workspace` raiz (44 `Part` sem nome significativo diretamente na raiz), bases duplicadas (13–14 scripts cada, mesmo porte), `StylingService` com 529 `StyleRule` de origem não determinada.
- **Explicação técnica (confirmado para as partes soltas e scripts; a origem dos StyleRules é indeterminada):** a mesma lógica de porta/bandeira existe em 5 lugares; partes soltas sem nome no root dificultam manutenção e auditoria.
- **Impacto:** manutenção e risco de correções divergentes; os `StyleRule` podem custar no momento de criação de GUIs (a origem pode ser de plugin/Studio, por isso não classifico como gargalo confirmado). **Inferido/Desconhecido.**
- **Gravidade:** **Baixa** (manutenção).
- **Solução possível:** mover partes para pastas nomeadas; transformar a base em template; investigar os `StyleRule` fora do Studio (rodando o jogo) antes de agir.

---

## Observações que NÃO são gargalos (mas foram verificadas)

- `StarterPlayer.StarterPlayerScripts.AntiCheatClient`: laço de 3 s com checagens leves; custo desprezível. (A eficácia do anti-cheat é tema de segurança, não de performance.)
- `StarterPlayer.StarterPlayerScripts.LoadingUI`: constrói o menu uma vez, com 190 `task.wait(0.01)` para a barra de progresso; custo irrelevante.
- `StarterPlayer.StarterPlayerScripts.PrivateServerClient`: constrói a GUI de servidores privados no boot (≈70 instâncias + conexões de hover), mas é inerte depois; custo de inicialização baixo.
- `StarterPlayer.StarterPlayerScripts.MobileGuiAdapter` / `StarterGui.MobileOptimizer`: o problema é a sobreposição com o `UIController` (G-13), não o custo individual.
- `StarterGui.*`, `ReplicatedStorage.Packages.*` (Promise, Knit, Component, Trove, Signal…): bibliotecas padrão, sem laços por frame próprios além dos `Trove`/`Component` esperados.
- `Workspace.HD Admin.Core.Loader`: 4 linhas, só inicializa o módulo principal.
- `StarterPlayer.StarterPlayerScripts.ACS_EventHandler`: handlers por evento (não por frame) com exceção dos projéteis (G-06/G-07).
- `Lighting` com `Atmosphere` + `SunRays` + `ColorCorrection`: custo comum e moderado de pós-processamento; manter.

## Links

[[Análise Geral]] · [[Recomendações]] · [[ACS Framework]]
