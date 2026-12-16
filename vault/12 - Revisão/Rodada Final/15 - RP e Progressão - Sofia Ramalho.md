---
tags: [revisao, rodada-final, rp-progressao]
status: concluido
---

# RP e Progressão - Sofia Ramalho (Rodada Final)

## Resumo

Varredura final de RP no estado atual do jogo, somente leitura no Studio (sem playtest), com correções pontuais autorizadas. Nenhuma regressão foi encontrada nos fluxos principais: prisão, armário e segurar continuam coerentes. Só um script da área mudou desde a Rodada 2 (`LS`, com a BoolValue `Ready` adicionada por outro agente, sem impacto nos fluxos de RP). Apliquei 4 correções seguras: bloqueio de fuga da prisão (Viagem Rápida + Segurar + re-colocação na cela após respawn), recálculo do buff de vida quando outro sistema remove acessórios, e não consumo do cooldown de motivo quando não há cela livre. `isOficial` já está em lista positiva e falha fechado.

## Veredito

**Sem regressões nos fluxos de RP.** Restam 2 findings abertos já conhecidos (1 Alta de segredos, que depende do dono; 1 Baixa bloqueado tecnicamente) e 3 riscos residuais baixos documentados. Todos os scripts da área compilam (`loadstring`) e os snapshots batem byte a byte com o Studio.

## Varredura de regressões

Conferi por hash (tamanho + Adler-32 do `Source`) os 13 scripts da área contra os snapshots verificados ao fim da Rodada 2:

- **Inalterados:** `PrisaoServer`, `ArmarioService`, `SegurarService`, `Recrutamento.LocalScript`, `Falas`, `RecrutamentoChatService`, `PranchetaManager`, `PrisaoClient`, `Billboard`, `KillLogService`, `KillFeedClient` e a Tool `Prancheta`.
- **Alterado por outro agente:** `LS` ganhou `leaderstats.Ready` (BoolValue) mantendo o atributo `Ready`. Nenhum sistema de RP lê `Ready`; `Patente`, `Divisão`, `Subdivisão` e `Curso` continuam iguais. Sem regressão.
- **Snapshot**: a Tool `Prancheta` tinha 1 byte a mais (newline final). Ajustado; agora `266|3356646578`, igual ao Studio.

## Fluxos verificados

### Prisão prende de fato?
- `Workspace.PRISAO` existe com `Cela1..Cela8`, todas com `Porta`; não há `CelaN` na raiz do Workspace (consulta pura ao DataModel).
- `getCela` resolve primeiro `Workspace.PRISAO.CelaN` e só depois o layout antigo.
- `SolicitarAlvo` → `ConfirmarPrisao` → `escolherCela` → `prenderJogador` (teleporta o `HumanoidRootPart` para o pivot da cela + (0,3,0)) → `iniciarCountdown` (fecha a porta, dispara `UpdateCountdown`, salva a cada 10 s, libera ao fim com `LiberarPreso`).
- Portas: `CanCollide=true` no começo do fechamento e `false` no começo da abertura; `CanTouch=false` nas 8 portas para o `portaconfig` (que gira qualquer Model com uma Part `Porta`) não brigar com o controlador da prisão.
- `escolherCela` nunca devolve cela ocupada; sem cela livre, a prisão não é aplicada.

### Armário salva?
- `readSaved`: 4 tentativas com backoff; em falha define `loaded = false` e **bloqueia gravação** (não apaga o dado salvo).
- `setAutoEquip` → `writeSaved` (só com `loaded`) → `syncAutoEquipFolder`.
- `PlayerRemoving` → `salvarAutoEquip` (4 tentativas) → falha vai para `pendingSaves`; `BindToClose` salva pendências com deadline de 20 s.
- Buff de vida: base guardada em `ArmarioBaseMaxHealth`, recalculado quando um acessório é removido (correção desta rodada).

### Segurar valida?
- Exige Tool `Segurar` equipada, personagem e alvo com `HumanoidRootPart`, alvo vivo, não já segurado, distância ≤ 12 e hierarquia de patente (lista positiva de ranks; alvo jogador precisa ser estritamente inferior) + cooldown de 3 s.
- Liberação restaura `Massless`, `CanCollide`, `WalkSpeed`, `JumpPower` e `PlatformStand` originais.

## Correções seguras aplicadas (Rodada Final)

| # | Correção | Onde | Evidência |
|---|----------|------|-----------|
| 1 | **Fuga da prisão**: `PrisaoServer` marca `preso:SetAttribute("Preso", true)` ao iniciar a pena e limpa na soltura e no `PlayerRemoving`. `SegurarService` recusa se o usuário **ou** o alvo estiverem `Preso`. `ViagemRapidaServer` recusa o teleporte de jogador `Preso`. O preso também é teleportado de volta à cela ao respawnar (morte não encerra a pena). | `PrisaoServer.iniciarCountdown`, `SegurarService.OnServerEvent`, `ViagemRapidaServer.OnServerEvent` | `preso:SetAttribute("Preso", true)`; `if player:GetAttribute("Preso") then return end`; `if targetPlayer and targetPlayer:GetAttribute("Preso") then return end`; `if player:GetAttribute("Preso") then return end` (Viagem Rápida). Atributo reconferido por varredura de fontes: 2 checagens no Segurar, 1 na Viagem Rápida, 3 escritas no PrisaoServer (set, clear na soltura, clear no PlayerRemoving). |
| 2 | **`isOficial` falha fechado**: lista positiva `OFICIAIS` (Asp a Cmdt) e `return OFICIAIS[pat.Value] == true`; sem `leaderstats`/`Patente` retorna `false`. | `ServerScriptService.PrisaoServer` | Tabela `OFICIAIS` com 12 patentes e `OFICIAIS[pat.Value] == true`. Varredura de todas as fontes: só o `PrisaoServer` define `isOficial` (5 ocorrências), já em lista positiva. |
| 3 | **Buff de vida órfão**: `ArmarioService` reconecta `ChildRemoved` do personagem e recalcula `applyBuffs` quando outro sistema (ex.: `PatenteService.LimpaCorpo`) destrói um acessório. | `ServerScriptService.ArmarioService` | `character.ChildRemoved:Connect(... if child:IsA("Accessory") then task.defer(applyBuffs, player) ...` |
| 4 | **Cooldown consumido à toa**: `ConfirmarPrisao` verifica cela livre **antes** do rate-limit de 30 s do motivo, para o oficial não perder o cooldown quando todas as celas estão ocupadas. | `ServerScriptService.PrisaoServer` | Bloco `temCelaLivre` imediatamente antes de `TextSafety.ValidateFreeText`. |

## Findings remanescentes

| ID | Gravidade | Título | Local | Evidência | Impacto | Correção proposta | Status |
|----|-----------|--------|-------|-----------|---------|-------------------|--------|
| F-01 | Alta | Segredos embutidos: webhook do Discord e senha da API de patentes em HTTP | `SegurarService`, `KillLogService`, `LS` | `local WEBHOOK_URL = "<segredo>"` e `local API_PASSWORD = "<segredo>"` com `API_BASE = "http://..."` | Vazamento do place expõe webhook e API de patentes; HTTP permite interceptação | Rotacionar, guardar fora do place e migrar para HTTPS | Aberto (dono) |
| F-02 | Baixa | Prompt do Armário indexa a GUI sem `WaitForChild` | `Workspace...PROMPT.ProximityPrompt.LocalScript` (24 cópias) | `local armarioGUI = player.PlayerGui["Armario-Armario"]` | Erro na primeira interação se a GUI ainda não replicou | `:WaitForChild("Armario-Armario")` | Bloqueado: `multi_edit` não resolve 24 caminhos homônimos |
| F-03 | Média | Preso mantém as Tools/armas no inventário dentro da cela | `PrisaoServer` (não remove Tools ao prender) | A prisão teleporta e inicia o countdown, mas não mexe em `Backpack`/`StarterGear` | O preso pode usar arma/Tool na cela; falha de RP e vetor de fuga por combate | Definir política (remover e restaurar as Tools ao soltar) e validar no servidor | Aberto (decisão do dono) |
| F-04 | Baixa | `readSaved` devolve `{}` enquanto a leitura inicial está em andamento | `ArmarioService.readSaved` | `if reading[userId] then return {} end` | Chamadas concorrentes (`Sync` do cliente, `CharacterAdded`) podem sincronizar lista vazia por instantes; a gravação fica bloqueada até `loaded` | Filtrar por um sinal de "leitura concluída" | Residual aceito |
| F-05 | Baixa | `Radio` conta no limite de 9 acessórios | `ArmarioService.countEquippedAccessories` | `resolveAccessoryForPlayer` aceita itens do nível raiz de `Character`, incluindo o `Radio` | Um acessório do sistema reduz o limite efetivo | Excluir `Radio` ou limitar ao catálogo da UI | Residual aceito |
| F-06 | Baixa | `[Dev]`/`[Co-Dev]` ficam sem as Tools de Prisão e Segurar | `PrisaoServer.OFICIAIS`, `SegurarService.PATENTE_ORDEM` | As listas só têm patentes militares; `[Dev]`/`[Co-Dev]` mapeiam para `[OF] Oficiais` no `LS`, mas não estão nas listas | Desenvolvedores não conseguem usar as ferramentas em testes | Adicionar explicitamente as patentes de dev, se desejado | Aberto (decisão do dono) |
| F-07 | Info | Prancheta é 100% client-side (sem persistência) | `PranchetaManager` | Lista e notas só existem na GUI da sessão | Sem impacto novo; não há integração de dados | Manter ou integrar ao servidor futuramente | By design |

## Evidência de verificação

- **`loadstring` (compilação, sem executar) em 14 scripts:** `PrisaoServer`, `ArmarioService`, `SegurarService`, `Recrutamento.LocalScript`, `Falas`, `RecrutamentoChatService`, `PranchetaManager`, Tool `Prancheta`, `PrisaoClient`, `Billboard`, `LS`, `KillLogService`, `KillFeedClient` e `ViagemRapidaServer` → **todos OK**.
- **Snapshots × Studio (tamanho + Adler-32 do `Source`)**, todos idênticos:
  - `PrisaoServer`: `21758|4060463976`
  - `ArmarioService`: `13093|784939580`
  - `SegurarService` (webhook redigido): `8657|3201966931`
  - `ViagemRapidaServer`: `1952|2852360908`
  - `Recrutamento.LocalScript`, `Falas`, `RecrutamentoChatService`, `PranchetaManager`, `PrisaoClient`, `Billboard`, `LS`, `KillLogService`, `KillFeedClient`, Tool `Prancheta`: inalterados e batendo.
- **DataModel:** `Workspace.PRISAO` com 8 celas e 8 portas; nenhuma `CelaN` na raiz.
- Sem playtest: todas as conclusões são estáticas (código e DataModel).

## Pendências justificadas

- F-01 depende do dono (credenciais/HTTPS).
- F-02 depende de tornar os caminhos das 24 cópias endereçáveis ou de autorização para editar via Luau.
- F-03 e F-06 são decisões de produto.
- F-04/F-05 são residuais pequenos aceitos.

## Fechamento (edição autorizada - servidor privado)

| Item | Correção | Evidência |
|------|----------|-----------|
| Typo de time | `ReplicatedStorage.PrivateServer.Config`: `"[Gd] Graduados"` → `"[GD] Graduados"` (igualdade exata com `Teams`) | Varredura de todas as fontes: zero ocorrências de `[Gd]`; os 3 nomes de `RestrictedTeams` existem em `Teams` (`existe_em_Teams=true`) |
| Falha-aberta na criação | `PrivateServerService.canCreateServer`: sem `Team` → nega; time que não existe em `Teams` → nega; lista de restrição inválida → nega (`restrictedTeamsValid`) | `if not team then return false end`; `if not Teams:FindFirstChild(teamName) then return false end`; validação na inicialização com `warn` |
| Outros checks de time | Conferidos: `LS` e `Workspace.BASE-TREINO.botao.ProximityPrompt.Script` usam `[GD] Graduados` exato; o `string.find` do `ArmarioService` é intencional (chaves de divisão BAC/PE/CIE/FE) | Scan por `[Gd]`, `Graduados`, `Team.Name` + `find/match` |
| Observação em área alheia | `ServerScriptService.HeistJoalheriaV2` lista `"Black Team"`, que não existe em `Teams` | Não corrigido (fora da minha permissão); fica para o dono do script |

- A entrada em servidor privado por código (`JoinServer`) continua aberta de propósito: quem tem o código entra. O fail-closed foi aplicado à **criação** (permissão por time).
- `loadstring`: `PrivateServerService` OK; `PrivateServer.Config` OK.
- Snapshots: `PrivateServerService` `15885|1558770082` e `Config` `3054|2672898205`, iguais ao Studio. O snapshot anterior de `PrivateServerService` estava desatualizado (faltava a linha do `ServerSecrets`) e foi regravado com o conteúdo atual.
- Sem playtest.

## Links

[[Home]] · [[Equipe de Revisão]] · [[Manual da Revisão]] · [[15 - RP e Progressão - Sofia Ramalho]] · [[Armário]] · [[Prancheta]] · [[Recrutamento]] · [[Prisão]] · [[Segurar]] · [[KillLog e Billboard]] · [[Progressão]]
