---
tags: [revisao, rodada-2, arquitetura]
status: concluido
---

# Arquitetura - Beatriz Vasconcelos (Rodada 2)

## Resumo

Corrigi 9 findings da Rodada 1 nos 7 scripts editados da minha área (`LS`, `LoadingUI`, `MainMenuService`, `KnitServer`, `AbreGUI`, `Data.LocalScript`, `SoftShutdown`). Nenhuma propriedade do DataModel foi alterada. Verificação estática: os 7 scripts compilam (`loadstring` no Studio → SINTAXE OK) e os `script_grep` de controle não encontram mais o print da URL com a senha.
Resultado: 6 corrigidos (A-01, A-04, A-05, A-06, A-08, A-12), 1 justificado (A-02) e 2 parciais com parte adiada (A-07, A-10). A-03 é da Helena e segue aberto. Nenhum finding novo confirmado.

## Findings corrigidos

| ID | Gravidade | Status | O que mudou (antes → depois) | Como verificar |
|----|-----------|--------|-----------------------------|----------------|
| A-05 | Alta | **Corrigido** | `LS`: removidos `print("[DEBUG] URL montada:")` e `print(url)` (a URL contém a senha). Adicionado helper `redact()` que troca a senha por `<segredo>`; aplicado aos warns de erro de `puxapat`, `dadivisao` e `buscarDadoPerfil` (mensagens do HttpService podem conter a URL). A senha segue embutida no código (mudar para config/secret é decisão do dono — proposta em aberto). | `script_grep "URL montada"` → 0 resultados; `script_grep "API_PASSWORD"` → só declaração, montagem de URL e `redact`; leitura do `LS`. |
| A-01 | Média | **Corrigido** | `LS`: `Patente.Value` passou a ser setado **depois** de `datime`, `dadivisao`, subdivisão e curso, imediatamente antes de `DaItem`; ao final, `leaderstats:SetAttribute("Ready", true)` (com `DaItem` em `pcall` para o Ready não ficar preso em erro). `LoadingUI`: além de esperar a patente (agora com deadline de 20 s), espera o atributo `Ready` com deadline de 30 s e avisa se estourar. | Ler `LS` linhas do pipeline do `task.spawn` e `LoadingUI` no bloco `GetAttribute("Ready")`. |
| A-04 | Média | **Corrigido** | `KnitServer`: `Knit.AddServices(...)` trocado por laço em `services` que faz `pcall(require, child)` por ModuleScript e loga o caminho do serviço que falhou; `Knit.Start():catch(warn)` virou handler nomeado com warn. Um serviço com erro não impede mais os demais de iniciar. | Ler `ServerScriptService.KnitServer`; comportamento do Knit confirmado no próprio pacote (`AddServices` só aceita ModuleScript). |
| A-06 | Baixa | **Corrigido** | `LS`: corpo do `PlayerAdded` virou `onPlayerAdded(plr)` (com guarda `if plr:FindFirstChild("leaderstats") then return end`) conectado ao evento **e** aplicado aos jogadores já presentes via `Players:GetPlayers()`. `LoadingUI`: os dois `while` de espera agora têm deadline por `os.clock()`. Limitação: o `HttpService` não expõe timeout configurável por requisição; a mitigação é o deadline do `LoadingUI`. | Ler `LS` (guarda + catch-up) e `LoadingUI` (deadlines). |
| A-08 | Baixa | **Corrigido** | `Data.LocalScript`: removido `script.Parent = OnMobile` (o valor fica em `Data`, o script não se move mais). Detecção de input passou de `KeyboardEnabled`/`TouchEnabled` + `LastInputTypeChanged(inputtype, chat)` para `UserInputService.PreferredInput` + `GetPropertyChangedSignal("PreferredInput")`, com `Touch` → `OnMobile=true` e `KeyboardAndMouse`/`Gamepad` → `false`. Consumidores (`ACS_Framework`, `RadioGUI`, `Loja`, `ConfigLogic`) continuam achando `Data.OnMobile`. | Ler `Data.LocalScript`; `script_grep "OnMobile"` mostra os mesmos consumidores. |
| A-12 | Baixa | **Corrigido** | `MainMenuService`: `MainMenuEvent("Play")` só é aceito se `LoadingFinished` já foi recebido (`playerLoaded`) e se o jogador ainda não jogou (`playerPlayed`), mantendo o debounce de 4 s; `LoadCharacter` em `pcall`, com rollback da flag em caso de erro e warn; tabelas limpas no `PlayerRemoving`. | Ler `ServerScriptService.MainMenuService`. |
| A-02 | Média | **Justificado** | `LoadingUI`: os controles do jogador (`PlayerModule:GetControls()`) são desabilitados quando o menu aparece (`showMenu`) e reabilitados no clique PLAY. Nenhuma propriedade mudou: `Players.CharacterAutoLoads` continua `true`, porque desligá-la alteraria o ciclo de vida de todos os sistemas que esperam personagem no join (PatenteService, ACS, GUIs) e não há playtest nesta rodada para validar. O segundo spawn no PLAY permanece, mas agora é único por sessão (A-12) e os serviços reaplicam farda/arma no `CharacterAppearanceLoaded`. Durante o loading (antes do menu) os controles seguem ativos, como antes. | Ler `LoadingUI` (`controls:Disable/Enable`) e conferir `Players.CharacterAutoLoads = true` no DataModel. |
| A-07 | Baixa | **Corrigido (vazamento) · Adiado (duplicação)** | `AbreGUI`: ao conectar um prompt, registra `prompt.Destroying` e remove a entrada de `connectedPrompts` (antes a tabela crescia com prompts destruídos pelo streaming). A duplicação de abertura continua: `AbreGUI` e o LocalScript de cada prompt fazem o mesmo `Enabled = true`; remover um dos lados exige decidir o dono e mexer em 24 LocalScripts do Workspace (área do Horácio). | Ler `AbreGUI` linhas 25-35; `script_grep "Armario"` mostra o LocalScript do prompt. |
| A-10 | Média | **Corrigido (espera) · Adiado (teleporte)** | `SoftShutdown`: `ReserveServer` em `pcall`, com warn e `return` se falhar; a espera do `BindToClose` agora tem limite (`os.clock() + 20`) em vez de `while` sem fim. `TeleportToPrivateServer` (obsoleto) foi mantido: migrar para `TeleportAsync` + `ReservedServerId` mudaria a detecção de servidor reservado (`VIPServerId`/`VIPServerOwnerId`) usada no `PlayerAdded` e precisa de playtest. | Ler `SoftShutdown` (reserve em `pcall`, bloco de espera limitado). |

## Pós-playtest (A-01)

**Diagnóstico:** o playtest verificou `leaderstats.Ready` como *filho* do Folder. A implementação da Rodada 2 criava apenas o atributo `leaderstats:SetAttribute("Ready", true)` (o código está no lugar certo, logo após o `pcall(DaItem, plr)`); atributo não aparece como filho, então `leaderstats.Ready` era nil mesmo com o sinal existindo. Não era erro de posição no `LS`.

**Correção:** o `LS` agora cria `leaderstats.Ready` como `BoolValue` (`false`) junto dos demais valores e, após a entrega dos itens, seta `Ready.Value = true` e o atributo homônimo. O `LoadingUI` passou a consumir os dois formatos (`isReady()` lê atributo e `BoolValue`) e mantém o deadline de 30 s com fallback, então não trava o loading em caso de erro.

**EconomiaGUI × Economia:** `Economia` é criado pelo script `Economia` (área da Helena) e não é referenciado pelo `LS`; o `WaitForChild("Economia")` infinito está no `EconomiaGUI` (StarterGui), fora da minha área. Nada a corrigir no `LS`; recomendo timeout/guarda no `EconomiaGUI` (Helena/Lúcia).

**Nova passada "valor esperado que nunca é criado" (bootstrap):**

| Espera por | Onde | Existe? |
|---|---|---|
| `leaderstats`, `Patente`, `Ready` | `LoadingUI` | Sim — criados pelo `LS` |
| `PlayerModule` | `LoadingUI` | Sim — engine (wait com timeout de 10 s) |
| `LoadingFinished`, `Eventos.MainMenuEvent` | `LoadingUI`, `MainMenuService` | Sim — estáticos no `ReplicatedStorage` |
| `Eventos.EnviarDevice` | `LS` | Sim — estático |
| `Teams[...]` (8), `Gd.Prancheta/Segurar/Recrutamento` | `LS` | Sim |
| `Armario-Armario` (ScreenGui) | `AbreGUI` | Sim — `StarterGui` |
| `Money2x` | `services.MoneyService` | **Não** — `Economia` cria `2xMoney` (A-03, Helena) |
| `VIP`, `2xMoney`, `Radio` | `services.GamepassesService` | Sim, mas com timeout de 5 s (tolerante) |
| `Economia` | `EconomiaGUI` | Depende do script `Economia`, sem timeout (fora da área) |

## Novos findings

Nenhum confirmado na nova passada. Observação sem ação: `LS` ainda imprime a resposta bruta da API (`print(response)`) no Output — não é segredo, mas é ruído de depuração.

## Em aberto

- **A-03** (`MoneyService:AddMoney` esperando `Money2x`) não foi corrigido: é da Helena.
- **A-05 (residual):** a senha continua embutida no `LS` e o endpoint é `http://` (sem TLS). Corrigir exige config/secret e confirmar que a API aceita HTTPS; proposto aos donos, não implementado.
- **A-07 (duplicação):** decidir se a abertura do armário fica no `AbreGUI` ou nos 24 LocalScripts dos prompts.
- **A-10 (teleporte):** migrar para `TeleportAsync`/`ReservedServerId` exige playtest.
- **A-02 (spawn duplo):** avaliar `CharacterAutoLoads = false` em uma rodada com playtest.

## Verificação executada

- `loadstring(inst.Source)` no Studio para os 7 scripts editados → **SINTAXE OK** (sem executar).
- `script_grep` de controle: `"URL montada"` → 0 resultados.
- Releitura completa dos 7 scripts alterados.
- Nenhuma alteração de propriedade no DataModel; nenhum playtest.

## Snapshots atualizados

`game-source/ServerScriptService/LS.lua` (senha redigida como `<segredo>`), `MainMenuService.lua`, `KnitServer.lua`, `SoftShutdown.lua`, `StarterPlayer/StarterPlayerScripts/LoadingUI.lua`, `AbreGUI.lua`, `Data/LocalScript.lua`.

## Links

[[Home]] · [[Equipe de Revisão]] · [[12 - Revisão/Rodada 1/03 - Arquitetura - Beatriz Vasconcelos|Rodada 1 - Arquitetura]]
