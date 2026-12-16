---
tags: [revisao, rodada-final, arquitetura]
status: concluido
---

# Arquitetura - Beatriz Vasconcelos (Rodada Final)

## Resumo

Varredura final (somente leitura no Studio, sem playtest) dos 8 scripts da minha área no estado atual, mais os serviços de bootstrap e a hierarquia. Nenhum finding novo no meu escopo: os 8 scripts compilam, as dependências estáticas existem e os valores antes "esperados e nunca criados" (`Ready`, `Money2x`, `plr.Banned`) agora resolvem. Os itens remanescentes são os já justificados/adiados da Rodada 2. No adendo da Carla adicionei rate limit idempotente ao `LoadingFinished` do `MainMenuService`.

## Escopo verificado

- Scripts relidos (8): `ServerScriptService.LS`, `KnitServer`, `MainMenuService`, `SoftShutdown`; `StarterPlayerScripts.LoadingUI`, `AbreGUI`, `Client`, `Data.LocalScript`.
- Serviços de bootstrap relidos: `services.MoneyService`, `services.PatenteService`, `services.GamepassesService`, `ServerScriptService.TextSafety`, `Gamepasses.Launch`, `Gamepasses.radioconfig`, `Packages.Knit.KnitServer`.
- Hierarquia: `ServerScriptService.services` (3 ModuleScripts + 2 Scripts), `Teams` (8), `ReplicatedStorage` (estáticas).

## Evidência de compilação

`loadstring(inst.Source)` via `execute_luau` (compila sem executar):

```
OK=14 FALHAS=0
```

(8 scripts da minha área + `MoneyService`, `PatenteService`, `GamepassesService`, `TextSafety`, `Gamepasses.Launch`, `Gamepasses.radioconfig`). Após o adendo, nova checagem dos 8 da área:

```
ServerScriptService.MainMenuService -> SINTAXE OK
ServerScriptService.LS -> SINTAXE OK
ServerScriptService.KnitServer -> SINTAXE OK
ServerScriptService.SoftShutdown -> SINTAXE OK
StarterPlayer.StarterPlayerScripts.LoadingUI -> SINTAXE OK
StarterPlayer.StarterPlayerScripts.AbreGUI -> SINTAXE OK
StarterPlayer.StarterPlayerScripts.Client -> SINTAXE OK
StarterPlayer.StarterPlayerScripts.Data.LocalScript -> SINTAXE OK
```

## Ordem de carga e dependências (estado atual)

```mermaid
flowchart TD
    K["KnitServer: require por serviço (pcall)"] --> S1["MoneyService"]
    K --> S2["PatenteService"]
    K --> S3["GamepassesService"]
    S1 --> DS["DataStore PlayerData (Economia)"]
    L["LS: leaderstats + API"] --> R["leaderstats.Ready (BoolValue)"]
    R --> LU["LoadingUI: espera Patente + Ready (deadlines 20 s/30 s)"]
    LU --> LF["LoadingFinished"]
    LF --> PS["PatenteService: LoadingFinished"]
    LF --> GS["GamepassesService: LoadingFinished"]
    LF --> MM["MainMenuService: playerLoaded"]
    MM --> PLAY["MainMenuEvent Play"]
    PLAY --> LC["player:LoadCharacter()"]
    DATA["Data.LocalScript: Data.OnMobile"] --> GUI["GUIs / ACS_Framework"]
```

- `KnitServer` continua carregando apenas os 3 ModuleScripts de `services`; `SegurarService` e `KillLogService` seguem como Scripts avulsos (comportamento documentado).
- `MoneyService` agora lê `2xMoney` com timeout de 5 s (A-03 corrigido pela Helena) — a dependência que antes travava resolve.
- `CDA Revision AC` não depende mais de `plr.Banned` (corrigido em outra área; grep confirma só o comentário histórico).
- `Eventos.TriggerAutoEquip` é criado pelo `ArmarioService`; os consumidores em `PatenteService` usam `FindFirstChild` (tolerante).
- `EconomiaGUI` agora usa `WaitForChild("Economia", 30)` com aviso (o problema do playtest anterior foi tratado).
- Dependências estáticas de `LS`/`LoadingUI` conferidas no DataModel: `Eventos.EnviarDevice`, `Eventos.MainMenuEvent`, `LoadingFinished`, `TorreEvent`, `Gd.Prancheta`, `Gd.Segurar`, `Gd.Recrutamento`, `Armas.FN FAL`, `Armas.golden AK-47`, `Character.Fardas`, `Character.Radio`, `CodigosModule`, `PrivateServer.Config` → todos **OK**; `Teams` = 8.

## Valores esperados que nunca são criados (varredura)

| Esperado | Onde | Estado |
|---|---|---|
| `leaderstats.Ready` | `LoadingUI` | **Criado** pelo `LS` (BoolValue `false` → `true` após os itens; atributo homônimo mantido) |
| `Money2x` | `MoneyService` | **Não é mais esperado** — o serviço usa `2xMoney` (corrigido pela Helena) |
| `plr.Banned` | `CDA Revision AC` | **Corrigido** em outra área |
| `Data.OnMobile` | `ACS_Framework`, GUIs | Criado por `Data.LocalScript` |
| `Economia` / `Dinheiro` | `EconomiaGUI` | Criados por `Economia`; GUI com timeout de 30 s |
| `Eventos.ResgataCode` / `CodeResult` | `EconomiaGUI` (linhas 341-342) | Criados em runtime pelo `CodigosService`; a GUI espera **sem timeout** (observação cross-area, fora do meu escopo) |

## Correção aplicada nesta verificação (adendo)

**A-13 (Baixa) · `ServerScriptService.MainMenuService` · `LoadingFinished` sem limite**

- Antes:
  ```lua
  loadingFinished.OnServerEvent:Connect(function(player)
      playerLoaded[player] = true
  end)
  ```
- Depois: handler idempotente com validação explícita de `Player`; disparos repetidos do cliente não têm efeito depois do primeiro.
  ```lua
  loadingFinished.OnServerEvent:Connect(function(player)
      -- Rate limit por jogador: o cliente pode disparar LoadingFinished repetidamente;
      -- só a primeira ocorrência tem efeito (idempotente).
      if not player:IsA("Player") then return end
      if playerLoaded[player] then return end
      playerLoaded[player] = true
  end)
  ```
- O menu/PLAY continua funcionando normalmente (`playerLoaded` → `playerPlayed` → `LoadCharacter` uma vez), e o `LoadingUI` mantém os deadlines de 20 s/30 s com fallback.
- Verificação: `loadstring` → `ServerScriptService.MainMenuService -> SINTAXE OK`; snapshot atualizado em `game-source/ServerScriptService/MainMenuService.lua`.

## Findings remanescentes

- Novos no meu escopo: **ZERO**.
- Justificados/adiados (conhecidos): A-02 (spawn duplo mantido por risco sem playtest), A-05 residual (senha embutida e HTTP sem TLS), A-07 (duplicação da abertura do armário), A-10 (migração do teleporte de shutdown), A-09/A-11 (informativos).
- Cross-area (não corrigido por mim): `EconomiaGUI` espera `Eventos.ResgataCode`/`CodeResult` sem timeout.

## Veredito

**ZERO findings novos de arquitetura no meu escopo.** O bootstrap está consistente após os patches de todas as áreas: compila (14/14), dependências estáticas presentes, `Ready` consumido com sinal duplo (atributo + BoolValue) e fallback por deadline, e `LoadingFinished` idempotente no `MainMenuService`.

## Links

[[Home]] · [[Equipe de Revisão]] · [[12 - Revisão/Rodada 2/03 - Arquitetura - Beatriz Vasconcelos|Rodada 2 - Arquitetura]]
