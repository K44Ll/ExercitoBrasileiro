---
tags: [gameplay, progressao, patente, hierarquia, times]
status: analisado
---

# Progressão

## Identificação
- **Objetivo:** descrever como o jogo define a patente de um jogador, como ela vira time, farda, ferramentas e tags, e como um jogador sobe na hierarquia do Exército Brasileiro.
- **Localização (instâncias):**
  - `ServerScriptService.LS` (cria `leaderstats`, consulta a API externa, define time e entrega ferramentas).
  - `ServerScriptService.services.PatenteService` (farda + arma + auto-equip).
  - `ServerScriptService.Billboard` (tag sobre a cabeça).
  - `Teams` (8 times), `ReplicatedStorage.Character.Fardas` (8 pastas de farda).
  - `ServerScriptService.PrisaoServer`, `ServerScriptService.services.SegurarService`, `StarterGui.Prancheta`, `ReplicatedStorage.Gd.Recrutamento`, `Workspace.Build-EB.Armario-armario` etc. (consumidores da patente/time).
  - `ReplicatedStorage.PrivateServer.Config` (restrições e treinamentos).
- **Arquivos/scripts envolvidos (lidos para este documento):**
  - `ServerScriptService.LS`
  - `ServerScriptService.services.PatenteService`
  - `ServerScriptService.Billboard`
  - `ServerScriptService.PrisaoServer`, `ServerScriptService.services.SegurarService`
  - `StarterGui.Prancheta.PranchetaManager`, `ReplicatedStorage.Gd.Recrutamento.LocalScript.Falas`
  - `StarterPlayer.StarterPlayerScripts.LoadingUI` (trecho relevante)
  - `ReplicatedStorage.PrivateServer.Config`, `ServerScriptService.TorreServer` (trechos relevantes)
  - `StarterPack.Continência.continencia`, `StarterPack.Descansar.descansar`

## Funcionamento
- **Inicialização:**
  - `LS.PlayerAdded` cria `leaderstats` com `Patente`, `Divisão`, `Subdivisão`, `Curso` (inicialmente `"CARREGANDO..."`) e `Dispositivo` (`"-"`).
  - Em paralelo consulta a API externa (`http://node62.lunes.host:3233`) com senha fixa no código: `/patente/<senha>/<userId>`, `/div/divisao/...`, `/subdiv/...`, `/curso/...`.
  - Com a patente recebida, aplica o time (`datime`), depois a divisão (`dadivisao`, que pode sobrescrever o time), preenche subdivisão/curso e chama `DaItem`.
  - `LoadingUI` aguarda `Patente ~= "CARREGANDO..."` antes de liberar o botão de entrada, então o menu só libera depois da API responder (ou do fallback).
  - `PatenteService` espera o evento `LoadingFinished` do cliente para vestir a farda do time, dar a `FN FAL` (não-civil) e disparar `TriggerAutoEquip`.
- **Condições de execução:** se a API falhar (HTTP local desligado, erro de rede), `puxapat` retorna `"[C]"` e o jogador vira Civil; `dadivisao` retorna `"N/A"`.
- **Estados:** `leaderstats.Patente/Divisão/Subdivisão/Curso/Dispositivo`; `Player.Team`; `Player.VIP` (criado por `GamepassesService`, fora desta área); `Player.AutoEquip`.
- **Eventos que alteram estado:** `Players.PlayerAdded`, `Player.Team`, `LoadingFinished.OnServerEvent`, `EnviarDevice.OnServerEvent`, `Team` changed (`PatenteService` e `ArmarioService`), `Patente.Value` changed (`PrisaoServer`, `TorreServer`).
- **Resultados produzidos:** time, farda, arma, ferramentas (Prancheta/Recrutamento/Segurar/Prisão), acessórios de auto-equip e tag de nome.

```mermaid
flowchart TD
    A[Jogador entra] --> B[LS cria leaderstats]
    B --> C[GET API /patente]
    C -->|sucesso| D[Patente.Value = ex. '[Cap]']
    C -->|falha| E[Patente = '[C]']
    D --> F[datime: patente -> Team base]
    E --> F
    F --> G[dadivisao: consulta /div/divisao]
    G -->|BAC/PE/CIE/FE| H[Sobrescreve Team da divisão]
    G -->|N/A| I[Mantém Team base]
    H --> J[DaItem: ferramentas por patente/time]
    I --> J
    J --> K[LoadingUI libera menu]
    K --> L[LoadingFinished]
    L --> M[PatenteService: farda + FN FAL + TriggerAutoEquip]
    M --> N[Billboard monta a tag da Head]
```

## Hierarquia de patentes
String exata gravada em `leaderstats.Patente` (retornada pela API) e o time para o qual ela mapeia (`LS.datime`):

| Patente | Time base |
|---|---|
| `[C]` | `[C] Civil` |
| `[Rcr]`, `[Sd]`, `[Cb]` | `[PR] Praças` |
| `[3° Sgt]`, `[2° Sgt]`, `[1° Sgt]`, `[ST]` | `[GD] Graduados` |
| `[Asp]`, `[2° Ten]`, `[1° Ten]`, `[Cap]`, `[Maj]`, `[Ten-Cel]`, `[Cel]`, `[Gen-Brig]`, `[Gen-Div]`, `[Gen-Ex]`, `[SCmdt]`, `[Cmdt]` | `[OF] Oficiais` |

- `[C]` é também o fallback de erro e o valor especial quando a API devolve `"0"`.
- `NAO_OFICIAIS` (em `PrisaoServer`) considera oficiais tudo que **não** é `[C]`, `[Rcr]`, `[Sd]`, `[Cb]`, `[3° Sgt]`, `[2° Sgt]`, `[1° Sgt]`, `[ST]` ou `CARREGANDO...`.
- `[Asp]` é tratado como oficial pela prisão, coerente com o mapeamento para `[OF] Oficiais`.

## Times (grupos do jogo)
Criados em `Teams` (não existe Roblox Group configurado; `game.CreatorType = User`, `CreatorId = 416122579`):

| Time | Cor | Papel |
|---|---|---|
| `[C] Civil` | New Yeller | jogador sem patente militar |
| `[PR] Praças` | Bright green | recruta, soldado, cabo |
| `[GD] Graduados` | Parsley green | sargentos e subtenente |
| `[OF] Oficiais` | Really red | aspirante a comandante |
| `[BAC] Comandos` | Really black | divisão BAC |
| `[FE] Forças Especiais` | Maroon | divisão FE |
| `[CIE] Centro de Inteligência do Exército` | Lily white | divisão CIE |
| `[PE] Polícia do Exército` | Deep blue | divisão PE |

- `datime` define o time pela patente e `dadivisao` pode sobrescrevê-lo com a divisão retornada pela API (`[BAC]`, `[FE]`, `[CIE]`, `[PE]`; `[Dev]`/`[Co-Dev]` vão para `[OF] Oficiais`).
- `ReplicatedStorage.Character.Fardas` tem uma pasta por nome exato de time (`[PR] Praças`, `[GD] Graduados`, `[OF] Oficiais`, `[BAC] Comandos`, `[PE] Polícia do Exército`, `[FE] Forças Especiais`, `[CIE] Centro de Inteligência do Exército` e `[T] Treino`). A pasta `[T] Treino` não corresponde a nenhum time existente (entrada órfã).
- `PrivateServer.Config.RestrictedTeams` restringe criação de servidor privado a `[C] Civil`, `[PR] Praças` e `"[Gd] Graduados"` — a grafia `[Gd]` não bate com `[GD] Graduados`, então a restrição provavelmente não se aplica aos Graduados reais (bug de case).

## Como um jogador progride
1. **Entrada:** sem cadastro na API, o jogador é `[C]` e cai no time `[C] Civil`: sem farda, sem `FN FAL`, sem Prancheta/Recrutamento/Segurar/Prisão, e sem acessórios de auto-equip.
2. **Recrutamento:** um militar com a Tool `Recrutamento` (ver [[Recrutamento]]) conduz o roteiro de instrução; ao ser aprovado, a entrada do jogador no sistema externo de patentes é atualizada (a promoção em si acontece fora do jogo, na API/painel/Discord).
3. **Promoção:** a API passa a retornar a nova patente (ex.: `[Rcr]`). Como `Patente` só é lida no `PlayerAdded`, a mudança vale no próximo servidor/rejoin (a `Patente` também pode ser alterada ao vivo por um script/admin, e `PrisaoServer`/`TorreServer` reagem na hora).
4. **Treinamento:** cursos na “Torre” (`TorreServer`) e treinamentos anunciados por webhook ( `PrivateServer.Config.TrainingTypes` = `Praças` / `Graduados`, com `RoleId` de menção no Discord e painel de configuração que bloqueia certas patentes).
5. **Efetivação/time:** com `[Cb]`+ ou fora de Praças/Civil o jogador recebe `Prancheta` + `Recrutamento`; fora de Praças/Civil recebe `Segurar`; oficiais recebem `Prisão`.
6. **Divisão:** a API de divisão pode colocar o jogador em BAC/PE/CIE/FE, mudando farda, acesso ao Armário da base e permissões de prisão (a divisão continua sendo oficial se a patente for de oficial).

## Itens e acessos por patente/time
| Concessão | Regra (código) | Fonte |
|---|---|---|
| `Prancheta` + `Recrutamento` | `isCaboOrHigher` **ou** `notPracaOrCivil` | `LS.DaItem` |
| `Segurar` | `notPracaOrCivil` (Graduados, Oficiais, BAC, FE, CIE, PE) | `LS.DaItem` |
| `Prisão` | `isOficial` (exclusão da lista de não-oficiais) | `PrisaoServer.darTool` |
| Farda do time + `FN FAL` | não-civil, após `LoadingFinished` | `PatenteService` |
| Categorias do Armário | acessórios comuns + pasta do time (BAC/PE/CIE/FE) | [[Armário]] |
| Tag de nome | `leaderstats` carregado | [[KillLog e Billboard]] |

- `isCaboOrHigher` é aproximado: qualquer patente diferente de `[Rcr]`, `[Sd]` e `[C]` conta como Cabo+, inclusive valores desconhecidos.

## Tags e identidade visual
- **Billboard (tag):** `Nome - Patente` (dourado + `[VIP]` se `Player.VIP`), segunda linha `Divisão | Subdivisão | Curso`. Cor do nome = cor do time (ou dourado VIP); cor da segunda linha = cor do time.
- **Kill feed:** `[Patente] Nome` com a cor do time via RichText.
- **Dispositivo:** `leaderstats.Dispositivo` recebe o emoji do aparelho (`M` → 📱, `P` → 💻, `C` → 🎮) pelo RemoteEvent `EnviarDevice`; é informado pelo cliente, sem validação do aparelho real.
- **VIP:** `Player.VIP` (BoolValue) é criado pelo sistema de gamepasses (fora desta área) e consumido pelo Billboard.

## Ferramentas iniciais (StarterPack)
Todo jogador recebe `Continência` e `Descansar` no `StarterPack` (Tools com `RequiresHandle = true` no DataModel, sem `Handle`, cada uma com um LocalScript):
- `StarterPack.Continência.continencia` → em `Equipped`, carrega a animação `rbxassetid://77948358510083` (`Action`, não loop), toca, espera `track.Length - 0.05` e faz `track:AdjustSpeed(0)` para congelar no último quadro; em `Unequipped`, `track:Stop()`.
- `StarterPack.Descansar.descansar` → mesmo fluxo com `rbxassetid://138612448361197`.
- Ambas fazem `tool.RequiresHandle = false` em runtime (no DataModel continua `true`) e usam `Humanoid:LoadAnimation`, que é uma API legada (o recomendado é `Humanoid.Animator:LoadAnimation`).
- Sem playtest não foi possível confirmar se a Tool equipa antes do `RequiresHandle = false` valer; se a checagem de Handle ocorrer antes, as duas Tools não equipam (incerteza registrada).

## Dependências
- **Módulos utilizados:** `TextSafety` (Prisão); `Knit` (PatenteService); `Falas` (Recrutamento).
- **Funções chamadas:** `puxapat`, `datime`, `dadivisao`, `buscarDadoPerfil`, `DaItem`, `BotaFarda`, `LimpaCorpo`, `DaArma`, `isOficial`.
- **Eventos recebidos:** `LoadingFinished.OnServerEvent`, `EnviarDevice.OnServerEvent`, `Player.Team`, `Patente.Value`, `Player.CharacterAdded`.
- **Eventos enviados:** `TriggerAutoEquip` (BindableEvent) para o Armário.
- **Dados consumidos:** API externa de patentes/divisão/subdivisão/curso; `ReplicatedStorage.Character.Fardas`; `ReplicatedStorage.Armas["FN FAL"]`; `Player.VIP`.
- **Dados produzidos:** `leaderstats`, `Player.Team`, farda no personagem, Tool no Backpack/StarterGear, `Player.AutoEquip`.

## Integrações
- **Sistemas relacionados:** [[Armário]] · [[Prancheta]] · [[Recrutamento]] · [[Prisão]] · [[Segurar]] · [[KillLog e Billboard]]
- **Como se comunicam:** todos leem `leaderstats.Patente` e/ou `Player.Team`; o Armário recebe `TriggerAutoEquip` do `PatenteService`; o `LS` entrega as Tools.
- **O que acontece se a dependência falhar:**
  - API indisponível → todos viram `[C] Civil` (sem farda, sem armas, sem ferramentas).
  - `leaderstats` ausente → Billboard, Prisão e Torre desistem após timeout.
  - `VIP` ausente → Billboard fica sem tag após 30 s de espera.

## Implementação
- **Funções importantes:** `puxapat` (fallback `[C]`), `datime` (patente → time), `dadivisao` (divisão → time), `buscarDadoPerfil`, `DaItem` (gate de ferramentas), `PatenteService:BotaFarda/DaArma/LimpaCorpo`.
- **Variáveis relevantes:** `API_BASE = "http://node62.lunes.host:3233"`, `API_PASSWORD = "ThG@_98340428"`, `RestrictedTeams`, `TrainingTypes`.
- **Estruturas de dados:** `pat_div` (patente → Team), `mapDiv` (divisão → Team), `leaderstats` (StringValues), `NAO_OFICIAIS`.
- **Regras de negócio:** a patente é a fonte de autoridade para time, itens e prisão; a divisão sobrepõe o time; civis não recebem farda/arma/auto-equip.
- **Limitações conhecidas / riscos:**
  - **Segredo embutido (gravidade alta):** `API_PASSWORD` fixa no código do servidor e API em **HTTP puro** (sem TLS): qualquer vazamento do place permite consultar/forjar dados.
  - Sem cache/retry na API: uma falha momentânea rebaixa o jogador a Civil até o próximo join.
  - A patente não é atualizada em tempo real: promoção só vale no próximo servidor (a menos que um admin altere o `StringValue`).
  - `PrivateServer.Config` usa `[Gd]` em vez de `[GD]`.
  - `PrisaoServer.isOficial` é lista de exclusão: patente desconhecida ganha a ferramenta de prisão.
  - `AdminService`/`AdminBarClient` usam `GetRankInGroup(0) >= 200` (grupo 0 inválido) e `ACS_Server` usa `player:IsInGroup(game.CreatorId)` com `CreatorId` de usuário: a autorização por grupo efetivamente depende de listas de IDs (fora desta área, mas afeta cargos administrativos).
  - `Fardas.[T] Treino` não tem time correspondente.

## Estado
**Completo** para patente/time/farda/ferramentas, porém **dependente de um serviço externo frágil e inseguro** (HTTP + senha hardcoded) e com inconsistências de grafia de patente/time.

## Rastreabilidade
- `ServerScriptService.LS` → `puxapat` → `local url = API_BASE .. "/patente/" .. API_PASSWORD .. "/" .. plr.UserId`.
- `ServerScriptService.LS` → `datime` → `['[Cb]'] = teams['[PR] Praças']`.
- `ServerScriptService.LS` → `dadivisao` → `if divisaoStr ~= "N/A" and mapDiv[divisaoStr] then plr.Team = mapDiv[divisaoStr]`.
- `ServerScriptService.LS` → `DaItem` → `local hasPrancheta = isCaboOrHigher or notPracaOrCivil; local hasSegurar = notPracaOrCivil`.
- `ServerScriptService.services.PatenteService` → `loadingFinished.OnServerEvent` → `self:BotaFarda(plr); self:DaArma(plr); trigger:Fire(plr)`.
- `ServerScriptService.Billboard` → `atualizar` → `nome.Text = player.Name .. " - " .. patente.Value`.
- `ReplicatedStorage.PrivateServer.Config` → `RestrictedTeams = { "[C] Civil", "[PR] Praças", "[Gd] Graduados" }`.

## Links
[[Armário]] · [[Prancheta]] · [[Recrutamento]] · [[Prisão]] · [[Segurar]] · [[KillLog e Billboard]]
