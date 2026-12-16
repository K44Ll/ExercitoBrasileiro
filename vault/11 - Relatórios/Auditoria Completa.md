---
tags: [relatório, auditoria, síntese, validação]
status: analisado
---

# Auditoria Completa

Síntese executiva da segunda passagem independente sobre a documentação do jogo **Exército Brasileiro [EB]** (placeId `121821352024962`), validada contra o DataModel real no Roblox Studio MCP (`studio_id f4086611-5482-4136-b54c-4a6a44edff81`, modo Edit, somente leitura).

## Veredito
A base de documentação é **estruturalmente sólida e, em geral, fiel ao DataModel**: as contagens centrais batem exatamente, os 51 remotes estáticos estão catalogados e os documentos de segurança/persistência são bem fundamentados. Os problemas encontrados são de **precisão pontual** (4 números/valores errados em documentos específicos), **taxonomia de estado** (tabelas otimistas em [[Visão Geral]]) e **lacunas de terceiros** (96 ModuleScripts de bibliotecas não auditados). Não foi encontrado documento vazio, duplicado ou inventado.

Métricas independentes confirmadas nesta passagem:

| Métrica | Documentado | Verificado agora | Resultado |
|---|---|---|---|
| Containers de código | 307 | 307 (91 `Script` + 79 `LocalScript` + 137 `ModuleScript`) | ✅ exato |
| RemoteEvents / RemoteFunctions | 47 / 4 | 47 / 4 | ✅ exato |
| Descendentes do DataModel | 44.314 | 44.314 | ✅ exato |
| BaseParts no Workspace | 23.745 (42 não ancoradas) | 23.745 (42) | ✅ exato |
| Linhas de Luau | 46.385 | 46.385 (1.353.274 caracteres) | ✅ exato |
| Máximo de jogadores / Streaming | 60 / true | 60 / true | ✅ exato |
| Times | 8 | 8 | ✅ exato |
| Scripts por serviço | 89/26/20/19/13/2/1 | idem | ✅ exato |
| Réplicas de armário / bandeiras | 48 / 13 | 48 / 13 (distribuição idêntica) | ✅ exato |
| `AttModels` / `AttModules` | 16 / 16+Base | 16 / 17 | ⚠️ o catálogo diz 18 |
| `ACS_Framework` | 2.845 em 2 docs, 2.846 em 4 | 2.846 | ⚠️ dois documentos desatualizados |

## Arquitetura em uma página
- **Cliente pesado, servidor autoritário em parte.** 170 scripts: 89 no Workspace (77 são réplicas de armário, bandeiras e botões de porta), 26 no ServerScriptService, 20 no StarterPlayer, 19 no StarterGui, 13 no ReplicatedStorage, 2 no StarterPack, 1 no ServerStorage.
- **Servidor:** scripts soltos no `ServerScriptService` + 3 serviços Knit (`MoneyService`, `PatenteService`, `GamepassesService`) iniciados por `KnitServer`; engine ACS de combate (`ACS_Server`); API HTTP externa de patente (`LS`); 4 DataStores de jogo.
- **Cliente:** ACS no personagem (`ACS_Framework`, 2.846 linhas), HUDs e cerca de 18 LocalScripts de UI; **o cliente nunca chama `Knit.Start()`**, o que torna o PIX inacessível ao jogador legítimo.
- **Comunicação:** 47 RemoteEvents + 4 RemoteFunctions estáticos, com contratos informais; vários relays do ACS repassam dados do cliente sem validação.
- **Persistência:** `PlayerData`, `CodigosUsados_v1`, `AutoEquip_v2`, `PrisaoEB_v1` por `SetAsync` (sem `UpdateAsync`, lock ou retry), + MemoryStore de servidores privados + DataStores internos do HD Admin (desconhecidos).
- **Mundo:** bases do Exército, cidade/Casa Civil, joalheria, prisão com 8 celas, torres/parkour, refeitório com NPC.

## Pontos fortes da base de código (o que funciona)
- Núcleo ACS de armas de fogo: equipar, atirar, recarregar, HUD e dano (com validações parciais) operam pelo código.
- Serviços Knit no servidor e fluxo de patente/time/farda/ferramentas bem reconstruído em [[Progressão]].
- Economia persistente com um único autor no fluxo normal (`Economia`), loja, códigos e prisão com validação textual (`TextSafety`).
- Recrutamento, servidor privado e administração têm validação server-side acima da média.
- A documentação distingue com honestidade confirmado × inferido × desconhecido, e os documentos de [[DataStores]], [[Vulnerabilidades Potenciais]], [[Gargalos]] e [[Análise Geral]] citam evidência verificável.

## Vulnerabilidades (síntese)
Detalhes, evidências e recomendações em [[Vulnerabilidades Potenciais]]. Resumo por gravidade:

**Críticas**
- **C-01** Dano de combate controlado pelo cliente: vítima, membro, distância e `ModTable` vêm do cliente; sem raycast no servidor. Uma Tool ACS basta. *(Confirmado por leitura: `Evt.Damage.OnServerInvoke = Damage` e uso de `SKP_6.DamageMod`.)*
- **C-02** O "código de acesso" do ACS (`ACS_0-UserId`) é devolvido ao próprio cliente por `AcessId` - não é segredo.
- **C-03** Código `DEVTEST` de R$ 1 bilhão em `ReplicatedStorage.CodigosModule`, resgatável. *(Confirmado: `script_grep DEVTEST` no módulo replicado.)*

**Altas**
- **A-01** `DoorEvent` abre/desbloqueia qualquer porta; sem checagem de instância, distância ou chave real.
- **A-02** `SegurarEvent` imobiliza qualquer jogador/NPC sem rank, time, distância ou Tool.
- **A-03** Heist: o cliente envia o resultado do hack (`true`) e o servidor confia. *(Hoje condicionado: o heist está provavelmente inativo - ver contradições.)*
- **A-04** Persistência sem `UpdateAsync`/session lock e com dois escritores em `PlayerData`.
- **A-05** Anti-cheat inerte: `AntiCheatClient` depende de `AntiCheatConfig`/`AntiCheatRemote` inexistentes e nenhum script do servidor consome `EXECUTOR_DETECTED`/`PLAYER_GUI_ADDITION`. *(Confirmado por `script_grep`.)*
- **A-06** Prisão: `SolicitarAlvo` aceita qualquer `Model` e não valida distância.

**Médias** (amostra): granada com CFrame/potência do cliente; `Equip` aplica tabelas do cliente; `Whizz`/`Suppression` sem rate limit; `MainMenuEvent` força respawn; `TorreEvent` sem limite de duração; `CDA Revision AC` quebrado (`plr.Banned` não existe); lista `_G.TempBannedPlayers` ineficaz por comparação de tipos; PIX sem checagem de NaN/∞; compras sem proximidade; rádio com asset arbitrário; **`RestrictedTeams` com `"[Gd] Graduados"` (time real é `"[GD] Graduados"`)**; HD Admin replicado no Workspace; gamepass 2x sem efeito; armadilhas `Breach`/`Refil` que punem o jogador legítimo; segredos embutidos; detector de fly falso-positivo; permissão de oficial que falha aberta.
- **Baixas** (amostra): `Surrender` de outro jogador; `Drag` morto; checagem de grupo inútil no admin; `SetAsync` a cada 10 s na prisão; comparação `"[Cb] Cabo"`; proteção de colete; friendly fire; remotes órfãos.

> Nenhuma vulnerabilidade foi explorada; as gravidades são julgamento estático.

## Gargalos e custo estrutural
Números verificados nesta passagem: **307 scripts, 46.385 linhas, Workspace com 39.115 descendentes e 23.745 BaseParts** (dup: [[Mapa do Projeto]], [[Gargalos]]).

- 77 dos 89 scripts do Workspace são réplicas ou botões de porta (48 armário + 13 bandeiras + 16 portas/bases): muita duplicação de lógica idêntica.
- 23.745 partes com 96,5% colidindo e 98,3% com sombra (medido em [[Análise Geral]]) - cenário pesado para mobile.
- `ACS_Framework` (2.846 linhas) roda no personagem a cada spawn; `ACS_Server` tem 1.015 linhas.
- A análise é estática: **não há FPS, memória ou MicroProfiler** para confirmar impacto (ver [[Limitações da Investigação]]).
- Recomendações priorizadas em [[Recomendações]].

## Sistemas incompletos ou inativos
Não existe ainda um documento dedicado `Sistemas Incompletos` (link quebrado - ver abaixo); este quadro compila o que os documentos de sistema declaram:

| Sistema | Estado | Evidência | Impacto |
|---|---|---|---|
| PIX | inativo (dois bloqueios independentes) | `BankSystemServer` espera `Workspace.BankBuild`, que está em `LADO DE FORA`; cliente não chama `Knit.Start()` | jogador legítimo não envia PIX; explorador que invocar o RF direto encontra o handler do servidor |
| Heist Joalheria | provavelmente inativo | `WaitForChild("Joalheria")`/`WaitForChild("Kali")` no topo do Workspace, mas estão em `LADO DE FORA` | A-03 e M-10 ficam latentes até corrigir a hierarquia |
| Banimento por fly (`CDA Revision AC`) | quebrado | `plr.Banned` não existe em nenhum script | ban nunca aplica |
| Gamepass 2x dinheiro | quebrado | `MoneyService:AddMoney` espera `Money2x`, mas `Economia`/`GamepassesService` criam/usam `2xMoney` | compra não entrega efeito |
| Drag/arrastar jogador | código morto | atributo `Collapsed` nunca é escrito | função não engaja |
| Sistema médico | resquícios | `Bleeding`/`Injured`/`Tourniquet` e kit sem MedSys | HUD e atributos órfãos |
| Botões de torre/parkour/Kit-Obby/teleportador | placeholder | 8 scripts `print("Hello world!")` | lógica vem de `TorreServer`/`TorreClient` |
| AntiCheatClient | inerte | módulos `AntiCheatConfig`/`AntiCheatRemote` ausentes | nenhuma proteção real |
| `Eventos.Check` | órfão | sem emissor/receptor | superfície morta |
| `CoreTextureSystem` | abandonado | não é requerido por ninguém | código inerte no modelo |

## Contradições entre documentos
Pares encontrados na validação cruzada (gravidade = quão enganoso o valor errado é):

| # | Documento A | Documento B | Divergência | Fonte da verdade | Gravidade |
|---|---|---|---|---|---|
| 1 | [[Mapa do Projeto]] ("2.845 linhas") e [[ACS - Cliente]] ("2845 linhas") | [[Catálogo de Arquivos]], [[Inicialização]], [[Visão Geral]], [[Análise Geral]] ("2.846") | 2.845 vs 2.846 | `Source` de `ACS_Framework` = **2.846** | Baixa (cosmética) |
| 2 | [[Catálogo de Arquivos]] ("18 `AttModules`") | [[ACS - Armas e Modelos]] ("16 modelos", "16 módulos + `Base`") | 18 vs 16+Base | `ACS_Engine.AttModules` tem **17** filhos (16 + `Base`); o catálogo erra | Média (inventário) |
| 3 | [[Fluxo de Dados]] (`CodigosUsados_v1` chave `UserId`) | [[DataStores]] e [[Códigos e Recompensas]] (`tostring(uid)`) | número vs string | `CodigosService` usa `tostring(player.UserId)` | Média (persistência) |
| 4 | [[Visão Geral]] (Heist "Ativo", Prisão "Ativo", Anti-cheat "Ativo", Loja "Ativo", Economia "Ativo") | [[Heist Joalheria]] ("provavelmente inativo"), [[Prisão]] ("quebrado na colocação"), [[Vulnerabilidades Potenciais]] ("anti-cheat inerte"), [[Loja e Gamepasses]] e [[Economia]] ("parcialmente implementado") | classificação de estado | O código sustenta "parcial/inativo" nos casos citados | **Alta (taxonomia)** |
| 5 | [[ACS Framework]] ("22 remotes do ACS") | [[Cliente e Servidor]] e [[Visão Geral]] ("21") | 22 vs 21 | `ACS_Engine.Events` = 21 remotes (18 RE + 3 RF) + 1 `BindableEvent` (`NVG`) | Baixa |
| 6 | [[Mapa do Projeto]] ("BindableEvents 4") | [[Eventos Internos]] (2 do jogo no Edit + 1 em runtime) | 4 vs 2 | 4 no DataModel inclui 2 dentro de `PluginGuiService.PluginGui.Close` (internos do editor) | Baixa (escopo) |
| 7 | [[PIX]] (inativo por causa do `BankBuild`) | [[RemoteFunctions]] e [[Vulnerabilidades Potenciais]] (inacessível por falta de `Knit.Start()` no cliente) | "causa" diferente | **Ambas são verdadeiras**; os documentos não se cruzam | Média (documentação) |
| 8 | [[Heist Joalheria]] ("provavelmente inativo") | [[Vulnerabilidades Potenciais]] A-03/M-10 (descrevem exploração do heist) | estado vs impacto | O impacto só existe depois de corrigir os `WaitForChild` | Média |

## Afirmações sem evidência direta ou inferidas
Não encontrei afirmações inventadas nos documentos de sistema; as ressalvas são:

- [[Regras]] marca como *(inferido)* o bug `"[Cb] Cabo"`, enquanto [[Vulnerabilidades Potenciais]] B-05 afirma como fato que o valor canônico é `[Cb]`. A evidência interna (`ServerScriptService.LS`: `['[Cb]'] = teams['[PR] Praças']`) é forte, mas a resposta real da API externa não foi consultada - o status correto é "confirmado no código interno, não confirmado na fonte externa".
- [[Visão Geral]] afirma estados "Ativo" para sistemas que os próprios documentos de sistema descrevem como parciais/inativos (contradição 4). São afirmações sem suporte do código lido.
- Crimes "provavelmente inativo" do heist/PIX são conclusões por `WaitForChild`, não observação de runtime - estão marcadas como inferência, o que é adequado.
- O [[DataStores]] declara explicitamente o que é desconhecido (HD Admin), o que é o comportamento correto.
- Papéis de 10 scripts do catálogo são marcados *inferido* (5,9% dos 170).

## Links internos quebrados
Varredura de todos os links internos (duplo colchete) contra os nomes de arquivo existentes. Alvos quebrados no momento da auditoria (excluindo placeholders do template):

| Alvo | Onde é citado | Situação |
|---|---|---|
| `Bugs Identificados` | [[Home]], [[Administração]] | sem documento; pasta `10 - Problemas e Pendências` está vazia |
| `Sistemas Incompletos` | [[Home]] | sem documento (compilado nesta auditoria) |
| `Dívidas Técnicas` | [[Home]], [[DataStores]] | sem documento |
| `Data Stores` | [[Private Server]], [[Rádio]] | grafia errada: o documento existente é [[DataStores]] |
| `Segurança` | [[Fluxo de Dados]], [[Private Server]] | não existe documento com esse nome; há [[Autoridade do Servidor]], [[Validações]] e [[Vulnerabilidades Potenciais]] |
| `Auditoria Completa` | [[Home]] | resolvido por este documento |
| `Cobertura da Análise` | [[Home]] | resolvido por [[Cobertura da Análise]] |
| `Limitações da Investigação` | [[Home]] | resolvido por [[Limitações da Investigação]] |

Após este conjunto de relatórios restam **5 alvos quebrados** (3 documentos ausentes + 2 nomes errados). O comentário de bloco Luau em [[Parkour e Obby]] não é link (está em um bloco de código). Placeholders do [[Brief de Análise]] (seções de modelo como "Documento Relacionado 1") não contam.

## Documentos duplicados ou vazios
- **Vazios:** nenhum. Menor arquivo: 3.078 bytes.
- **Duplicados exatos:** nenhum (hash MD5 distinto para os 59 arquivos).
- **Sobreposições intencionais:** [[DataStores]] ↔ [[Salvamento e Carregamento]]; [[ACS Framework]] ↔ [[ACS - Servidor]]/[[ACS - Cliente]]/[[ACS - HUD]]/[[ACS - Armas e Modelos]] - complementares, não cópias.
- **Pasta vazia:** `10 - Problemas e Pendências` (explica 3 links quebrados).

## Partes ainda desconhecidas
1. Internos do HD Admin (DataStores, ranks, banland) - `require(3239236979)`, asset externo.
2. Formato real e disponibilidade da API externa de patente (`node62.lunes.host:3233`).
3. Coerção de chave numérica em DataStore (se `UserId` e `tostring(uid)` colidem em `PlayerData`).
4. Comportamento em runtime do cliente Knit (inferido: `OnStart()` nunca resolve).
5. Desempenho real (sem playtest/profiler).
6. Propósito do `Eventos.Check` e dos 3 RemoteEvents órfãos.
7. Papel exato de 10 scripts marcados *inferido*.
8. Se a versão publicada do jogo corresponde ao DataModel aberto no Edit.
9. Segredos reais (redigidos) e quem controla os webhooks.

## Cobertura (resumo)
Detalhamento e denominadores em [[Cobertura da Análise]]:
- Containers de código: **307/307 = 100%** contados.
- `Script`/`LocalScript`: **170/170 = 100%** enumerados; **160/170 = 94,1%** com papel confirmado (10 inferidos).
- ModuleScripts: **137/137 = 100%** contados; **41/137 = 29,9%** descritos por função em grupo (12 do jogo + 29 de ACS/armas); **96/137 = 70,1%** (terceiros) não analisados individualmente.
- Remotes estáticos: **51/51 = 100%** documentados (47 RE + 4 RF).
- Remotes dinâmicos: inventário nominal, sem contagem exata.
- DataStores identificados: **5/5 = 100%**; HD Admin: **0%**.
- Times: **8/8 = 100%**.
- Documentos: 59 no snapshot, **0 vazios, 0 duplicados exatos**.

## Próximos passos recomendados
1. **Segurança crítica:** validar dano no servidor (raycast/distância/linha de visão), remover `DEVTEST`, restringir `DoorEvent` a portas do servidor, exigir Tool/rank/distância em `SegurarEvent`, validar o hack do heist no servidor.
2. **Persistência:** `UpdateAsync` + session lock, um único dono de `PlayerData`, retry com backoff e `BindToClose` que espera o save.
3. **Economia:** alinhar `Money2x`/`2xMoney`, corrigir `RestrictedTeams` (`[GD]`), decidir o destino do PIX (ligar `Knit.Start()` no cliente ou remover a UI).
4. **Hierarquia:** corrigir `WaitForChild` de `BankBuild`/`Joalheria`/`Kali` ou remover os sistemas mortos; mover HD Admin para `ServerScriptService`.
5. **Documentação:** corrigir os 4 valores divergentes (2.845, 18 AttModules, chave `UserId`, "22 remotes"), unificar a taxonomia de estado, criar os documentos `Bugs Identificados`/`Sistemas Incompletos`/`Dívidas Técnicas` e corrigir os links `Data Stores`/`Segurança`.
6. **Validação em runtime:** um playtest instrumentado (MicroProfiler/Script Profiler) para confirmar os gargalos e os bloqueios de PIX/Knit/heist.
7. **Terceiros:** versionar e registrar a origem dos 96 módulos de biblioteca; auditar HD Admin só se ele continuar exposto.

## Estado
**Auditoria concluída para o que é possível estaticamente.** Inventário completo por contagem; análise do código do jogo majoritariamente coberta; terceiros e comportamento em runtime permanecem fora de alcance, declarados em [[Limitações da Investigação]].

## Links
[[Cobertura da Análise]] · [[Limitações da Investigação]] · [[Mapa do Projeto]] · [[Visão Geral]] · [[Catálogo de Arquivos]] · [[RemoteEvents]] · [[RemoteFunctions]] · [[DataStores]] · [[Vulnerabilidades Potenciais]] · [[Gargalos]] · [[Análise Geral]] · [[Home]]
