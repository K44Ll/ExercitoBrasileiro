---
tags: [auditoria, dívidas-técnicas, manutenção]
status: analisado
---

# Dívidas Técnicas

Dívidas estruturais do EB: padrões que continuam gerando defeitos, código duplicado/morto, persistência frágil, segredos embutidos, APIs legadas e a própria documentação do vault. Defeitos pontuais estão em [[Bugs Identificados]]; funcionalidades ausentes em [[Sistemas Incompletos]].

> Convenções: **[C]** confirmado nesta auditoria no código/DataModel · **[D]** reportado por outro documento e não reverificado · **[I]** inferido. Sem playtest.

## Resumo por gravidade

| Gravidade | Dívidas |
|---|---|
| **Alta** | D-01 acoplamento por nome · D-02 persistência sem atomicidade · D-03 segredos embutidos · D-04 duplicação de sistemas inteiros |
| **Média** | D-05 código morto/órfãos · D-06 contratos de remotes sem schema · D-07 APIs legadas · D-08 três sistemas de UI · D-09 pacotes duplicados · D-10 documentação desatualizada |
| **Baixa** | D-11 nomenclatura inconsistente · D-12 comentários enganosos · D-13 sem testes/CI · D-14 sem observabilidade · D-15 `IntValue`/`math.huge` · D-16 sobreposição de documentos |

---

## D-01 · Acoplamento por nome de instância e cadeias de `WaitForChild`

- **Gravidade:** Alta.
- **Evidência (confirmado):** quatro bloqueios no estado atual têm a mesma causa:
  - `ServerScriptService.HeistJoalheriaV2` → `Workspace:WaitForChild("Joalheria")` (modelo em `LADO DE FORA`).
  - `StarterPlayer.StarterPlayerScripts.HeistClientSystem` → `Workspace:WaitForChild("Kali")`.
  - `ServerScriptService.BankSystemServer` → `Workspace:WaitForChild("BankBuild")`.
  - `ServerScriptService.PrisaoServer` → `workspace:FindFirstChild("Cela"..i)` (celas em `Workspace.PRISAO`).
  ```lua
  -- HeistJoalheriaV2 (linha 8)
  local joalheria = Workspace:WaitForChild("Joalheria")
  ```
- **Por que é dívida:** renomear, mover ou aninhar uma instância quebra o sistema inteiro sem erro de tipo; `WaitForChild` sem timeout suspende a thread para sempre. A mesma classe de risco aparece em `portaconfig` (depende de `Porta`), `ViagemRapidaServer` (`Workspace["Viagem Rapida"]`), `TorreServer` (`findPart` por nome) e `PrivateServerClient` (`Workspace.TopbarPlus`).
- **Sistemas afetados:** [[Heist Joalheria]], [[PIX]], [[Prisão]], [[Portas e Interações do Mundo]], [[Viagem Rápida]], [[Torres]], [[Private Server]].
- **Recomendação:** centralizar referências em um módulo de configuração com `WaitForChild(nome, timeout)` e erro explícito; ou marcar instâncias com `CollectionService`/atributos estáveis em vez de caminhos.

## D-02 · Persistência sem atomicidade, lock, retry, autosave ou `BindToClose` confiável

- **Gravidade:** Alta.
- **Evidência (confirmado):**
  - `PlayerData` escrita por `Economia` (leave/BindToClose) e por `CodigosService` (resgate), ambas com `SetAsync`:
    ```lua
    -- Economia (linha 61)
    store:SetAsync(plr.UserId, dadosParaSalvar)
    -- CodigosService (linha 268)
    ecoStore:SetAsync(player.UserId, { Dinheiro = dinheiro.Value })
    ```
  - `Economia` espera apenas 1 s no `BindToClose`:
    ```lua
    game:BindToClose(function() ... task.wait(1) end)
    ```
  - `AutoEquip_v2` e `CodigosUsados_v1` gravam no leave com `pcall` silencioso; falha de leitura vira `{}` e é regravada por cima.
  - `PrisaoEB_v1` é o único com autosave (a cada 10 s), em `task.spawn` sem retry.
- **Por que é dívida:** o padrão `GetAsync` → memória → `SetAsync` (*last write wins*) permite perda e duplicação entre servidores, no shutdown e no resgate de código. Ver [[Bugs Identificados]] (B-04, B-14).
- **Sistemas afetados:** [[Economia]], [[Códigos e Recompensas]], [[Armário]], [[Prisão]], [[DataStores]], [[Salvamento e Carregamento]].
- **Recomendação:** um único dono por chave com `UpdateAsync` + session lock (ex.: ProfileStore), fila de saves, retry/backoff, autosave e `BindToClose` aguardando a conclusão real.

## D-03 · Segredos embutidos no código e em módulo replicado

- **Gravidade:** Alta.
- **Evidência (confirmado):**
  - `ServerScriptService.LS`: API externa em **HTTP puro** com senha fixa no código (valor redigido aqui).
  - `ServerScriptService.ACS_Server`: URL de webhook do Discord embutida (redigida).
  - `ServerScriptService.services.SegurarService` e `services.KillLogService`: o **mesmo** webhook embutido.
  - `ServerScriptService.Gamepasses.radioconfig`: webhook embutido.
  - `ReplicatedStorage.PrivateServer.Config` (linha 43): `TrainingWebhookUrl` com token, em ModuleScript **replicado a todos os clientes**.
- **Por que é dívida:** não é possível rotacionar sem publicar; qualquer vazamento do place expõe os segredos; o webhook replicado permite spam/exclusão por qualquer cliente.
- **Sistemas afetados:** [[Progressão]], [[ACS - Servidor]], [[Segurar]], [[KillLog e Billboard]], [[Rádio]], [[Private Server]].
- **Recomendação:** `HttpService` + `Secrets`/secret store; nunca colocar webhook em `ReplicatedStorage`; rotacionar os já expostos.

## D-04 · Duplicação de sistemas inteiros (mesmo código em vários lugares)

- **Gravidade:** Alta (manutenção e risco de divergência).
- **Evidência (confirmado):**
  - `ServerScriptService.RopeDamper`: **duas implementações completas no mesmo script** (dois `Heartbeat:Connect`, parâmetros divergentes `MAX_ANGULAR_SPEED = 0.5` e `1.5`; a segunda começa depois de um bloco de comentário que fecha em `--]]` e o código seguinte executa).
  - 13 cópias idênticas de `Flag.AnimatedFlag.Animate`.
  - 24 cópias de `Armario-armario.Part.Script` e 24 de `PROMPT.ProximityPrompt.LocalScript` (8/4/4/4/4 por base).
  - 5 scripts de portão de base com a mesma estrutura (posições e times mudam).
  - 5 bases do mundo com a mesma planta (~12.800 partes para o mesmo projeto).
  - `Signal` em duas versões (`1.5.0` e `2.0.1`) e `Trove` em duas (`0.4.2` e `1.1.0`).
  - Três adaptadores de UI mobile e dois sistemas de hover.
  - Lista de admins duplicada no servidor e no cliente.
- **Por que é dívida:** correções precisam ser feitas N vezes; cópias divergem; o `RopeDamper` chega a disputar a mesma propriedade física com regras diferentes.
- **Sistemas afetados:** [[Parkour e Obby]], [[Portas e Interações do Mundo]], [[Armário]], [[Mobile]], [[Menus]], [[Administração]].
- **Recomendação:** template/instanciação para bases, CollectionService para flags e portas, um único `RopeDamper`, uma única versão de cada pacote.

## D-05 · Código morto e objetos órfãos

- **Gravidade:** Média.
- **Evidência (confirmado por varredura literal do `Source`, exceto onde indicado):**

| Item | Tipo | Onde | Por que está morto |
|---|---|---|---|
| `Eventos.Check` | RemoteFunction | `ReplicatedStorage.Eventos` | Nenhuma referência no código; sem `OnServerInvoke`. |
| `Eventos.AbreUIs` | RemoteEvent | idem | Nenhuma referência. |
| `Eventos.JoalheriaAlarme` | RemoteEvent | idem | Nenhuma referência. |
| `Eventos.Heist_BreakGlass` | RemoteEvent | idem | Nenhuma referência. |
| `Eventos.ID` | RemoteEvent | idem | `radioconfig` tem handler, mas nenhum script dispara `ID:FireServer`. |
| `ACS_Engine.Events.HeadRot` | RemoteEvent | `ACS_Engine.Events` | Servidor repassa e cliente escuta; nenhum cliente emite. |
| `ACS_Engine.Events.Refil` | RemoteEvent | idem | Servidor nunca emite `OnClientEvent`; o handler do servidor é honeypot de kick. |
| `Eventos.CompraArmaKali` / `CompraArmaKaliResult` | RemoteEvents (runtime) | `KaliShopService` | Único script que os referencia é o próprio serviço. |
| `ReplicatedStorage.Shared.Hello` | ModuleScript | `ReplicatedStorage.Shared` | Nenhum `require`/referência. |
| `CoreTextureSystem` | Script | `GunModels.golden AK-47...Shell` | Nenhuma referência fora dele mesmo. |
| `PlayEmote` | BindableFunction | `Workspace.Refeitório.Edvaldo.Animate` | `OnInvoke` definido, nenhum `Invoke`. |
| `Workspace.FE_BASE` | Part | `Workspace` | Nenhum script a referencia; o destino real está em `Workspace["Viagem Rapida"]`. |
| `MoneyService.store` | variável | `ServerScriptService.services.MoneyService` (linha 3) | Declarada e nunca usada. |
| `MoneyService:AddMoney` / `RemoveMoney` | funções | idem | Nenhum chamador. |
| `Explosion` | variável local | `ACS_Server` [D] | Nunca usada. |
| `pendencias` | tabela | `PrisaoServer` [D] | Não usada como tabela; o DataStore é a fonte. |
| `uiScale` | variável | `PranchetaManager` [D] | Fixa em 1. |

- **Por que é dívida:** remotes órfãos continuam invocáveis (superfície de ataque), `WaitForChild` em módulos ausentes esconde erros e o leitor não sabe se o sistema está morto ou apenas adormecido.
- **Sistemas afetados:** [[RemoteEvents]], [[RemoteFunctions]], [[ACS Framework]], [[Economia]], [[Prancheta]].
- **Recomendação:** remover ou marcar explicitamente com comentário `-- DEPRECATED` e um teste que falhe se voltarem a ser referenciados.

## D-06 · Contratos de remotes sem schema e relays puros

- **Gravidade:** Média.
- **Evidência (confirmado):** os handlers indexam tabelas do cliente (`WeaponData`, `ModTable`, `Settings`, `Anim`, `Data` de GunStance) sem validar campos; vários eventos só repassam ao `FireAllClients` (`Atirar`, `HitEffect`, `GunStance`, `ServerBullet`, `SVLaser`, `SVFlash`, `HeadRot`); `DoorEvent` aceita qualquer instância como porta; `Whizz`/`Suppression` aceitam qualquer `Instance` como vítima.
- **Por que é dívida:** erros aparecem apenas em runtime, no handler, e a validação fica espalhada/incompleta. Ver [[Validações]] e [[Autoridade do Servidor]].
- **Sistemas afetados:** [[ACS - Servidor]], [[Prisão]], [[Heist Joalheria]], [[Segurar]].
- **Recomendação:** módulos tipados de contrato por remote (tipo, tamanho, faixa, instância permitida, rate limit) e validação no servidor antes de qualquer efeito.

## D-07 · Uso massivo de APIs legadas

- **Gravidade:** Média.
- **Evidência (confirmado por [[Análise Geral]] e [[Gargalos]] G-18, com contagens de código):** 74 scripts com `wait(`, 30 com `spawn(`, 25 com `delay(`, 10 com `:connect(` minúsculo, 12 com `tick()`, 2 com `FindPartOnRay*`/`SetPrimaryPartCFrame`; `StarterPack` usa `Humanoid:LoadAnimation` em vez de `Animator:LoadAnimation`.
- **Por que é dívida:** timing impreciso, APIs depreciadas e comportamento imprevisível; migrar depois fica mais caro.
- **Sistemas afetados:** transversal.
- **Recomendação:** `task.wait/spawn/delay`, `:Connect`, `Workspace:Raycast`, `os.clock`, `Model:PivotTo`; começar pelos laços por frame.

## D-08 · Três sistemas de UI concorrentes e três camadas de estilo

- **Gravidade:** Média.
- **Evidência (confirmado):** `UIController`, `MobileGuiAdapter` e `MobileOptimizer` escrevem nas mesmas propriedades; `UIController` re-estiliza a GUI inteira a cada `DescendantAdded`; `UniversalHoverEffect` adiciona outro hover além do `UIController`. Ver [[Mobile]] e [[Gargalos]] G-13.
- **Por que é dívida:** resultado depende da ordem de execução, custo O(n²) na construção das GUIs e manutenção triplicada.
- **Sistemas afetados:** [[Menus]], [[Mobile]], [[HUD]], [[Configurações]].
- **Recomendação:** eleger o `UIController` como único dono de layout/tema e absorver ou desligar os outros dois.

## D-09 · Pacotes duplicados e terceiros no Workspace

- **Gravidade:** Média.
- **Evidência (confirmado por [[Dependências]] e [[Catálogo de Arquivos]]):** `Signal@1.5.0` e `@2.0.1`; `Trove@0.4.2` e `@1.1.0`; sem Wally/pesde (módulos embutidos). `HD Admin` (com `LoadString`, `RemoteEvent`, `DataStore`) e `TopbarPlus` vivem em `Workspace`, replicados ao cliente, em vez de `ServerScriptService`/`ReplicatedStorage`.
- **Por que é dívida:** duas versões da mesma biblioteca convivem; admin de terceiros exposto e fora do padrão recomendado pelo próprio README.
- **Sistemas afetados:** [[Dependências]], [[Administração]], [[Menus]].
- **Recomendação:** fixar uma versão por pacote; mover HD Admin para `ServerScriptService` e TopbarPlus para `ReplicatedStorage` (com revisão de caminhos).

## D-10 · Documentação desatualizada, contraditória ou com links quebrados

- **Gravidade:** Média.
- **Evidência:** abaixo, na tabela de divergências documentais e na de links quebrados. Os documentos foram escritos por vários agentes em paralelo e nem sempre refletem o mesmo estado do DataModel.

### D-10.1 Divergências entre documentos e código

| Documento | Afirmação | Fonte da verdade (verificada) | Correção |
|---|---|---|---|
| [[Visão Geral]] | Heist Joalheria "Ativo" | `HeistJoalheriaV2` l. 8 trava em `WaitForChild("Joalheria")` (raiz não tem o modelo) | Inativo/Bloqueado |
| [[Visão Geral]] | Prisão "Ativo" | `PrisaoServer` procura `workspace.CelaN`; celas em `Workspace.PRISAO`; `prenderJogador` retorna | Bloqueado |
| [[Catálogo de Arquivos]] | `HeistJoalheriaV2`, `HeistClientSystem`, `PrisaoServer` "Ativo" | idem + `HeistClientSystem` l. 274 | Bloqueados |
| [[Catálogo de Arquivos]] | `BankSystemServer`, `portaconfig` "Ativo" | `BankSystemServer` l. 22; `Joalheria.Porta` é `Model` | Bloqueados |
| [[Catálogo de Arquivos]] | `FomeSede`, `GPS`, `AntiCheatClient` "Ativo" | requires de `ServerConfigs`/`AntiCheatConfig` inexistentes | Quebrados |
| [[Regras]] | "Preso entra na cela, mas a porta não abre/fecha" (inferido) | `prenderJogador` retorna em l. 210-215 antes do teleporte | Nenhuma prisão é aplicada |
| [[Heist Joalheria]] | `portaconfig` gira a `Joalheria.Porta` por toque | `Porta` é `Model`; `porta.Touched` erra | O script aborta |
| [[Progressão]] | `VIP` é criado pelo `GamepassesService` | `Economia` l. 39 cria; `GamepassesService` faz `WaitForChild("VIP")` | Economia cria |
| [[ACS - Armas e Modelos]] | `CoreTextureSystem` é `ModuleScript` | É `Script` | Script |
| [[Vulnerabilidades Potenciais]] (B-06) | Proteção compara `IntValue` com número | `SKP_4` é a zona de acerto (número); `== 1` é o teste de cabeça | Não é bug |
| [[DataStores]] | `PlayerData` escrita por `CodigosService` com chave `tostring(uid)` | `ecoStore:SetAsync(player.UserId, ...)` (chave numérica) | Mesma chave do `Economia`; risco nº 7 não se aplica |
| [[ACS - Servidor]] | `Surrender` sem validação | Handler checa `Player.Character` e `ACS_Client` (l. 397-418) | Há validação parcial |
| [[RemoteEvents]] | `ID` é disparado pela `GUI_RADIO`/`radioconfig` | Nenhum `ID:FireServer`; a GUI só dispara `RadioAction` | Sem emissor |
| [[ACS Framework]] | `Events` tem "22 remotes" | 22 filhos = 18 RemoteEvents + 3 RemoteFunctions + 1 BindableEvent (`NVG` não é remote) | 18 RE + 3 RF + NVG |
| [[Mapa do Projeto]] | `LoadingUI` listado no `StarterGui` | `LoadingUI` está em `StarterPlayerScripts` (o próprio Mapa também o lista lá) | Remover da lista do StarterGui |
| [[Economia]] | Compra da FN FAL na Kali como dreno ativo | Nenhum cliente dispara `CompraArmaKali` | Sistema inativo |
| [[Gargalos]] (G-09) e [[Análise Geral]] | 16 cópias de `AnimatedFlag.Animate` | 13 cópias (contagem no DataModel) | 13 |
| [[ACS - Cliente]] | `ACS_Framework` tem 2845 linhas | 2846 | 2846 |
| [[ACS - Servidor]] | `ACS_Server` tem 1014 linhas | 1015 | 1015 |
| [[Prancheta]] | `PranchetaManager` tem 784 linhas | 785 | 785 |
| [[Private Server]] | `PrivateServerClient` tem 763 linhas | 764 | 764 |
| [[Mapa do Projeto]] | `ACS_Framework` tem 2.845 linhas | 2846 | 2846 |
| [[Análise Geral]] | "ServerScriptService 32 scripts", "StarterPlayer 21 scripts" | 26 scripts + 6 módulos; 20 scripts + 1 módulo | Rótulo "scripts" inclui ModuleScripts |

> O padrão das contagens de linha é um *off-by-one* sistemático em quatro documentos (contam quebras de linha em vez de linhas). As demais contagens (170 scripts, 137 módulos, 47 RemoteEvents, 4 RemoteFunctions, 4 BindableEvents, 1 BindableFunction, 0 UnreliableRemoteEvents, 23.745 partes, 42 não ancoradas) batem com o DataModel.

### D-10.2 Links quebrados

| Origem | Link | Situação |
|---|---|---|
| [[Home]] | `[[Auditoria Completa]]`, `[[Cobertura da Análise]]`, `[[Limitações da Investigação]]` | Não existem; a pasta `11 - Relatórios` está vazia |
| [[Fluxo de Dados]] | `[[Segurança]]` (2×) | Não existe nota "Segurança" |
| [[Private Server]] | `[[Data Stores]]` (2×), `[[Segurança]]` (2×) | O nome correto é `[[DataStores]]`; não há nota "Segurança" |
| [[Rádio]] | `[[Data Stores]]` | Nome correto: `[[DataStores]]` |
| [[Parkour e Obby]] | `[[... --]]` | Falso positivo: é um comentário Lua `--[[ ... --]]`, não um link |

> Resolvidos com a criação desta série: `[[Bugs Identificados]]`, `[[Sistemas Incompletos]]` e `[[Dívidas Técnicas]]` (Home, Administração e DataStores). Permanecem quebrados os links acima de "Segurança", "Data Stores" e dos três relatórios.

### D-10.3 Sobreposição de documentos

- [[Mapa do Projeto]], [[Visão Geral]] e [[Catálogo de Arquivos]] repetem métricas do DataModel; hoje batem entre si exceto as contagens de linha acima. Sugestão: uma tabela canônica de métricas.
- [[DataStores]] e [[Salvamento e Carregamento]] se sobrepõem (inventário × ciclo de vida), mas são complementares.
- [[RemoteEvents]], [[RemoteFunctions]], [[Protocolos]] e [[Eventos Internos]] repetem contratos de remotes; consistentes no geral.
- [[HUD]] × [[ACS - HUD]], [[Torres]] × [[Parkour e Obby]], [[Mundo]] × [[Portas e Interações do Mundo]]: escopos distintos, com links cruzados.
- No início desta passada, `Portas e Interações do Mundo.md` existia duplicado na raiz do vault e em `02 - Sistemas`; ao final restava apenas a cópia de `02 - Sistemas`. Nenhuma outra nota tem nome duplicado.

## D-11 · Nomenclatura inconsistente

- **Gravidade:** Baixa.
- **Evidência (confirmado):** `Money2x` × `2xMoney`; `[Gd] Graduados` × `[GD] Graduados`; `AcessId` (remote) × `AccessID` (função); `AcessoriesBAC` × `Accessories`; `parkur5` × `parkour5`; `Character.Saude` (legado) × `ACS_Client`; `ServerConfigs` (inexistente) × `GameRules.Config`; `Black Team` na lista de times do heist (time não existe); `[T] Treino` em Fardas (time não existe).
- **Sistemas afetados:** [[ACS Framework]], [[Private Server]], [[Progressão]], [[Heist Joalheria]].
- **Recomendação:** padronizar nomes de valores/remotes e usar constantes compartilhadas.

## D-12 · Comentários que descrevem outro código

- **Gravidade:** Baixa.
- **Evidência (confirmado):**
  - `portaconfig`: comentário "Procura todos os Models que possuem uma **Part** chamada Porta" - o código aceita qualquer filho chamado `Porta` (inclui o `Model` da Joalheria).
  - `PrisaoServer`: "-- Helper: calcula centro geometrico da cela" - a função procura a cela na raiz do Workspace.
  - `PrisaoServer`: "-- Aguarda personagem" - o ramo `Model` vem antes.
  - `RopeDamper`: o bloco de comentário descreve a segunda configuração (`MAX_ANGULAR_SPEED`, `DAMPING_STRENGTH`) mas está posicionado depois da primeira implementação, e o código após `--]]` executa.
  - `AdminService`: "troque o 0 pelo seu ID" - o código usa `GetRankInGroup(0)`.
  - `HeistJoalheriaV2`: `COOLDOWN_TIME` é duração máxima, não cooldown.
  - `MoneyService`: `store` declarada e nunca usada.
- **Recomendação:** remover comentários mortos ou alinhá-los ao código; comentários de versão antiga ajudam a criar os bugs de duplicação.

## D-13 · Sem testes, CI, type checking ou gerenciador de pacotes

- **Gravidade:** Baixa (mas explica a recorrência dos defeitos).
- **Evidência (confirmado):** o código vive apenas no DataModel do Studio; não há Rojo/Wally/pesde, `.luaurc`, `selene`/`StyLua`, testes do jogo (só `.spec` de pacotes) nem workflow de CI. A documentação do vault não substitui testes.
- **Recomendação:** Rojo + Luau LSP + StyLua/selene + Jest Lua (servidor) e um smoke test de boot que detecte os `WaitForChild` sem timeout.

## D-14 · Sem observabilidade e sem auditoria de ações

- **Gravidade:** Baixa.
- **Evidência (confirmado):** erros são `print`/`warn` no Output; `pcall` de persistência engole falha; não há log persistente de comandos admin, compras, PIX ou prisões; os únicos registros externos são webhooks do Discord (kill, segurar, ACS, rádio, servidor privado).
- **Recomendação:** telemetria de falhas de DataStore, auditoria de comandos administrativos e de transações de dinheiro.

## D-15 · `IntValue` para dinheiro e `math.huge` para munição

- **Gravidade:** Baixa.
- **Evidência (confirmado):** `Economia.Dinheiro` é `IntValue` (Int32, máx. ~2.147.483.647); `DEVTEST` concede 1e9; `golden AK-47.ACS_Settings` usa `StoredAmmo = math.huge` e `MaxStoredAmmo = math.huge`.
- **Efeito:** overflow potencial na economia; aritmética `inf - x` quebra telas de munição/refil.
- **Recomendação:** `number` em perfil server-side com limite explícito; munição infinita como flag, não como `math.huge`.

## D-16 · Confiança no cliente (dívida transversal de segurança)

- **Gravidade:** Alta.
- **Evidência:** ver [[Autoridade do Servidor]], [[Validações]] e [[Vulnerabilidades Potenciais]]. Resumo: dano, vítima, zona, distância e `ModTable` vêm do cliente; portas aceitam instância arbitrária; `Segurar` não exige Tool/rank/distância; heist confia no booleano do hack; movimento não é validado no servidor.
- **Recomendação:** priorizar validação server-side em dano, portas e movimento; detalhes nas notas de segurança.

## D-17 · Performance estrutural

- **Gravidade:** Alta.
- **Evidência:** [[Gargalos]] e [[Análise Geral]]. Os maiores: `ACS_Framework` cria Tween e varre a arma por frame; `StatusUI.Main` clona 2 GUIs por frame; `GPS` reescreve a UI por frame; `RopeDamper` roda duas vezes; `Stances` lê voxels de terreno por frame; 23.332 partes projetam sombra e 724 partes invisíveis ainda colidem.
- **Observação:** a contagem de bandeiras animadas é **13**, não 16 (G-09 corrigido em D-10.1).
- **Recomendação:** seguir a ordem de [[Recomendações]].

---

## Panorama de estado

| Camada | Estado atual |
|---|---|
| Arquitetura | Sem framework único: scripts legados + Knit (3 serviços) + ACS + UI acoplada + pacotes de terceiros no Workspace. |
| Persistência | Funciona no caminho feliz; frágil sob falha, throttle e shutdown. |
| Combate | Núcleo de armas funcional; autoridade no cliente; subsistemas secundários removidos/quebrados. |
| Economia | Núcleo server-side; PIX e lojas parcialmente inacessíveis; 2x morto. |
| Roleplay | Ferramentas/prompts existem; prisão e armário com defeitos; segurar sem validação. |
| Administração | AdminService funcional para 3 IDs; anti-cheat inerte; HD Admin externo. |
| Mundo | Construído e detalhado; bases duplicadas; vários placeholders. |
| Documentação | Ampla e útil, mas com ~20 divergências factuais e 4 famílias de links quebrados. |

## Links

[[Bugs Identificados]] · [[Sistemas Incompletos]] · [[Home]] · [[Catálogo de Arquivos]] · [[Dependências]] · [[DataStores]] · [[Salvamento e Carregamento]] · [[RemoteEvents]] · [[RemoteFunctions]] · [[Eventos Internos]] · [[Protocolos]] · [[Autoridade do Servidor]] · [[Validações]] · [[Vulnerabilidades Potenciais]] · [[Análise Geral]] · [[Gargalos]] · [[Recomendações]] · [[Mundo]] · [[Portas e Interações do Mundo]] · [[ACS Framework]] · [[Heist Joalheria]] · [[Prisão]] · [[PIX]] · [[Private Server]] · [[Mobile]]
