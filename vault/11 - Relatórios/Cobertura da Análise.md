---
tags: [relatório, cobertura, métricas, auditoria]
status: analisado
---

# Cobertura da Análise

## Identificação
- **Objetivo:** medir, de forma independente, quanto do jogo foi efetivamente inventariado e documentado pelos agentes anteriores, usando o DataModel do Studio como fonte da verdade.
- **Método:** segunda passagem somente-leitura via Roblox Studio MCP (`execute_luau` com consultas puras, `script_grep`, `script_read`) no place `Exército Brasileiro [EB]` (`studio_id f4086611-5482-4136-b54c-4a6a44edff81`, placeId `121821352024962`), seguida de varredura textual do vault `C:\Users\Dell\ExercitoBrasileiro\vault`.
- **Data do snapshot:** 2026-12-16, Studio em modo Edit, vault com **59 arquivos `.md`** (incluindo o template do briefing).
- **Como ler os percentuais:** todos os denominadores estão explícitos. "Documentado" significa que existe documentação sobre o item, **não** que a documentação está correta (isso é tratado em [[Auditoria Completa]]).

## Resumo geral

| Categoria | Existe no DataModel | Coberto pela documentação | Percentual | Evidência |
|---|---|---|---|---|
| Containers de código Luau (`Script`+`LocalScript`+`ModuleScript`) | 307 | 307 contados e classificados por tipo | **100%** (contagem) | `game:GetDescendants()` com `IsA("BaseScript")`/`IsA("ModuleScript")` |
| `Script` + `LocalScript` | 170 | 170 enumerados no [[Catálogo de Arquivos]] | **100%** (enumeração) | 91 `Script` + 79 `LocalScript`; 170 linhas de tabela somando réplicas |
| `ModuleScript` | 137 | 137 contados; 12 do jogo com descrição funcional, 29 de ACS/armas em grupo, 96 de terceiros apenas agrupados | **100% contados; ~30% descritos por função** | agrupamento por prefixo no DataModel |
| RemoteEvents estáticos | 47 | 47 listados em [[RemoteEvents]] | **100%** | nomes conferidos um a um |
| RemoteFunctions estáticas | 4 | 4 listadas em [[RemoteFunctions]] | **100%** | `AcessId`, `Breach`, `Damage`, `Check` |
| DataStores do jogo | 4 (+ MemoryStore) | 4 stores + MemoryStore documentados em [[DataStores]] | **100% dos identificados**; HD Admin = desconhecido | `script_grep` de `GetDataStore` |
| Times (`Teams`) | 8 | 8 descritos em [[Progressão]]/[[Regras]] | **100%** | `Teams:GetChildren()` |
| Linhas de código Luau | 46.385 | citadas em [[Análise Geral]] | **100%** (contagem) | soma de `Source` de 307 scripts = 46.385 linhas / 1.353.274 caracteres |
| Documentos do vault | 59 `.md` | 0 vazios, 0 duplicados exatos, 5 alvos de link inexistentes após estes relatórios | — | verificação de links internos (formato de duplo colchete) |

## 1. Containers de código

Varredura independente do DataModel Edit:

| Classe | Quantidade |
|---|---|
| `Script` | 91 |
| `LocalScript` | 79 |
| **Subtotal de `BaseScript`** | **170** |
| `ModuleScript` | 137 |
| **Total** | **307** |

Distribuição dos 170 por serviço (confirmada, igual à do [[Catálogo de Arquivos]]): Workspace 89 · ServerScriptService 26 · StarterPlayer 20 (18 em `StarterPlayerScripts` + 2 em `StarterCharacterScripts`) · StarterGui 19 · ReplicatedStorage 13 · StarterPack 2 · ServerStorage 1.

**Veredito:** o inventário de containers está completo por contagem. Nenhum `Script`/`LocalScript` fora desses sete serviços.

## 2. Scripts e LocalScripts (170)

- O [[Catálogo de Arquivos]] cobre todos os 170: 112 linhas de tabela, das quais 3 são linhas agregadas de réplicas (`Armario-armario.Part.Script` 24×, `Armario-armario...ProximityPrompt.LocalScript` 24×, `Flag.AnimatedFlag.Animate` 13×); 109 linhas simples + 24 + 24 + 13 = **170**.
- Classificação de papel: **10 script(s)** marcado(s) *inferido* (papel deduzido só do nome/estrutura) = 10/170 = **5,9%** sem leitura confirmatória registrada.
- Estados: **10 placeholders** (`print("Hello world!")` ou equivalente) = 5,9%; **1 de terceiros** (`Workspace.HD Admin.Core.Loader`); os demais `Ativo`/`Parcial`.
- Réplicas conferidas por consulta direta: Armário 48 scripts (24 + 24) e bandeiras 13 (Build-EB 2, Base-BAC 2, Base-CIE 2, Base-FE 2, Base-PE 2, BASE-TREINO 1, LADO DE FORA 2) - **bate exatamente** com o catálogo.

## 3. ModuleScripts (137)

| Grupo | Quantidade | % dos 137 | Análise existente |
|---|---|---|---|
| Pacotes de terceiros (`ReplicatedStorage.Packages`, incluindo `_Index` versionado) | 70 | 51,1% | só agrupados; bibliotecas (Knit, Comm, Component, Input, Promise, Signal, Trove, Timer, Streamable, TableUtil, Option, EnumList, Symbol)
| HD Admin (`Workspace.HD Admin`) | 5 | 3,6% | só agrupados; código real é `require(3239236979)` (asset externo)
| TopbarPlus (`Workspace.TopbarPlus.Icon`) | 21 | 15,3% | só agrupados
| **Subtotal de terceiros** | **96** | **70,1%** | **não auditados linha a linha**
| ACS (`ReplicatedStorage.ACS_Engine`: 17 `AttModules`, 5 `Modules`, 2 `GameRules`, 1 `CoreTextureSystem.TextureConfiguration`) | 25 | 18,2% | cobertos em grupo por [[ACS Framework]] e [[ACS - Armas e Modelos]]
| Configurações/animacões de armas (`ReplicatedStorage.Armas`) | 4 | 2,9% | descritos em [[ACS - Armas e Modelos]]
| **Subtotal ACS/armas** | **29** | **21,2%** | parcial (em grupo)
| Código do jogo: `CodigosModule`, `Gd.Recrutamento...Falas`, `PrivateServer.Config`, `Shared.Hello`, `UITheme`, `TextSafety`, `ACS_Server.Webhook`, `ACS_Server.kick_message`, `services.GamepassesService`, `services.MoneyService`, `services.PatenteService`, `FX.config` | 12 | 8,8% | referenciados em documentos de sistema; `Shared.Hello` e `FX.config` só no catálogo

**Veredito:** todos os 137 foram contados, mas **não** foram analisados individualmente: 96 (70,1%) são bibliotecas de terceiros tratadas como caixa-preta. A afirmação de análise de ModuleScript só se sustenta ao nível "inventariado e agrupado", não "analisado".

## 4. Remotes

| Grupo | RemoteEvents | RemoteFunctions | Observação |
|---|---|---|---|
| `ReplicatedStorage.ACS_Engine.Events` | 18 | 3 (`AcessId`, `Breach`, `Damage`) | + 1 `BindableEvent` (`NVG`) |
| `ReplicatedStorage.Eventos` | 21 | 1 (`Check`) | 22 filhos no total |
| `ReplicatedStorage.PrisaoRemotes` | 6 | 0 | |
| `ReplicatedStorage.LoadingFinished` | 1 | 0 | |
| `ReplicatedStorage.TorreEvent` | 1 | 0 | |
| **Total Edit** | **47** | **4** | **51 remotes estáticos** |

- **100% dos remotes estáticos estão documentados** em [[RemoteEvents]] e [[RemoteFunctions]], com emissor, receptor, argumentos e validações.
- Órfãos confirmados: `Eventos.AbreUIs`, `Eventos.JoalheriaAlarme`, `Eventos.Heist_BreakGlass` (RemoteEvents) e `Eventos.Check` (RemoteFunction).
- Remotes criados em runtime são listados por nome (`ResgataCode`, `CodeResult`, `CompraArmaKali`, `CompraArmaKaliResult`, `RecrutamentoChatGate`, `PrivateServer.Events.CreateServer/JoinServer`, `TriggerAutoEquip` e os `RF/RE` dos serviços Knit), mas **não há contagem exaustiva** dos remotes que o Knit cria em runtime.
- `UnreliableRemoteEvent` = 0; `BindableEvent` = 4 (2 do jogo no Edit, 2 dentro de `PluginGuiService.PluginGui.Close`), `BindableFunction` = 1.

## 5. Persistência

| Store | Escopo | Documentado? |
|---|---|---|
| `PlayerData` | economia (3 escritores/leitores conceituais) | sim, [[DataStores]] |
| `CodigosUsados_v1` | códigos por conta | sim |
| `AutoEquip_v2` | acessórios do armário | sim |
| `PrisaoEB_v1` | pena restante | sim |
| MemoryStore `PrivateServerCodes_v1` | shortCode → accessCode | sim |
| DataStores internos do HD Admin | ranks/banland | **não (desconhecido)** |

Verificação independente: `UpdateAsync` e `ProfileStore` **não aparecem em nenhum script**; `GetDataStore` aparece em 5 scripts (`Economia`, `ArmarioService`, `CodigosService` 2×, `PrisaoServer`, `MoneyService`), exatamente como o documento descreve.

## 6. Sistemas, mecânicas e fluxos

- **24 documentos de sistema** em `02 - Sistemas`, **4** de gameplay, **6** de interface, **3** de segurança, **3** de performance, **4** de comunicação, **2** de dados, **8** de arquitetura (5 + 3 diagramas).
- Os **26 scripts do ServerScriptService** têm um documento-destino (sistema ou arquitetura): cada um aparece em pelo menos um dos documentos fora do catálogo.
- Os **18 LocalScripts de StarterPlayerScripts** também aparecem em algum documento (verificado por nome).
- Inicialização: coberta em [[Inicialização]] (servidor, cliente, ciclo do jogador). Fluxos: [[Fluxo de Dados]] + [[Comunicação Cliente-Servidor]] + [[Arquitetura Geral]] + [[Mundo]].
- Mecânicas: [[Combate]], [[Progressão]], [[Regras]], [[Estados]].

## 7. Documentos do vault

| Pasta | Documentos |
|---|---|
| 00 - Índice | 3 |
| 01 - Arquitetura | 8 |
| 02 - Sistemas | 24 |
| 03 - Gameplay | 4 |
| 04 - Comunicação | 4 |
| 05 - Dados e Persistência | 2 |
| 06 - Interface | 6 |
| 07 - Performance | 3 |
| 08 - Segurança | 3 |
| 09 - Código | 1 |
| 10 - Problemas e Pendências | **0** |
| 11 - Relatórios | 0 (3 após estes relatórios) |
| Templates | 1 |
| **Total** | **59** (62 após) |

- **Vazios:** nenhum (o menor tem 3.078 bytes / 65 linhas).
- **Duplicados exatos:** nenhum (comparação por hash MD5).
- **Sobreposição de assunto:** [[DataStores]] e [[Salvamento e Carregamento]]; [[ACS Framework]] e os quatro [[ACS - Servidor|ACS - ...]] - são complementares, não duplicatas.

## Limites da medição
- Percentual de scripts é por **contagem de instâncias**, não por linhas: um script de 1 linha e um de 2.846 pesam igual.
- "Documentado" não significa "verificado": a auditoria de contradições está em [[Auditoria Completa]].
- Não há playtest, portanto nada sobre comportamento em runtime foi medido (ver [[Limitações da Investigação]]).

## Estado
**Inventário: completo por contagem (307/307 containers, 100%). Análise individual: majoritária nos scripts do jogo (170/170 enumerados), minoritária nos ModuleScripts (12 do jogo descritos; 96 de terceiros apenas agrupados).** Não se declara cobertura total de análise.

## Rastreabilidade
- Contagens de containers/remotes/times/partes/linhas: `execute_luau` com `game:GetDescendants()` no DataModel Edit.
- Multiplicidade de réplicas: consulta por `GetFullName` filtrando `Armario-armario` e `Flag.AnimatedFlag.Animate`.
- Módulos por grupo: contagem por prefixo (`ReplicatedStorage.Packages`, `ACS_Engine`, `HD Admin`, `TopbarPlus`, `services`, etc.).
- Documentos: varredura de `*.md` no vault; links internos (duplo colchete) extraídos por regex e comparados com os nomes-base dos arquivos.

## Links
[[Auditoria Completa]] · [[Limitações da Investigação]] · [[Catálogo de Arquivos]] · [[Mapa do Projeto]] · [[Visão Geral]] · [[RemoteEvents]] · [[RemoteFunctions]] · [[DataStores]] · [[Home]]
