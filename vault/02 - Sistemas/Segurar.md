---
tags: [sistema, roleplay, segurar, algemas]
status: analisado
---

# Segurar

## Identificação
- **Objetivo:** ferramenta de "algemar/carregar": o usuário prende o alvo (jogador ou NPC) à sua frente com um weld, imobiliza o alvo e registra a ação num webhook do Discord.
- **Localização (instâncias):**
  - Ferramenta: `ReplicatedStorage.Gd.Segurar` (Tool, `RequiresHandle = false`, `CanBeDropped = true`; filho `Segurar` (LocalScript)).
  - Rede: `ReplicatedStorage.Eventos.SegurarEvent` (RemoteEvent).
  - Distribuição: `ServerScriptService.LS` (`DaItem`).
- **Arquivos/scripts envolvidos:**
  - `ReplicatedStorage.Gd.Segurar.Segurar` (LocalScript)
  - `ServerScriptService.services.SegurarService`

## Funcionamento
- **Inicialização:**
  - `SegurarService` espera `SegurarEvent` e conecta `OnServerEvent`.
  - O LocalScript da Tool conecta `Equipped/Unequipped` e um loop `RenderStepped` que destaca (Highlight branco/contorno vermelho) o personagem sob o mouse.
- **Condições de execução:**
  - O jogador precisa ter a Tool (dada a quem não é Praça/Civil pelo `LS`).
  - O alvo precisa ter `HumanoidRootPart` e não pode ser o próprio personagem nem já estar sendo segurado (`heldBy[targetChar]`).
- **Estados:**
  - Cliente: `isEquipped`, `hoveredChar`, `currentHighlight`.
  - Servidor: `holding[player] = targetChar` e `heldBy[targetChar] = player`.
- **Eventos que alteram estado:**
  - `tool.Equipped/Unequipped` (liga/desliga o modo e limpa o highlight).
  - `tool.Activated` → `SegurarEvent:FireServer("Toggle", hoveredChar)`.
  - `SegurarService.OnServerEvent` → alterna entre `grab` e `release`.
  - `Players.PlayerRemoving` e `CharacterRemoving` → liberam.
- **Resultados produzidos:**
  - Weld `SegurarWeld` no `HumanoidRootPart` do usuário, com `C0 = CFrame.new(0, 0, -3)` (alvo 3 studs à frente).
  - Alvo com todas as `BasePart` `Massless = true` e `CanCollide = false` (valores originais guardados em atributos `WasMassless`/`WasCanCollide`).
  - `Humanoid.WalkSpeed = 0`, `JumpPower = 0`, `PlatformStand = true`.
  - Embed no webhook do Discord ("🔗 Algemou **Nome**").

```mermaid
sequenceDiagram
    participant U as Usuário (Tool)
    participant S as SegurarService
    participant W as Webhook Discord
    U->>U: RenderStepped destaca personagem sob o mouse
    U->>S: SegurarEvent("Toggle", hoveredChar)
    alt já segurando
        S->>S: release(player): remove weld, restaura atributos, WalkSpeed 16, JumpPower 50
    else alvo válido e livre
        S->>S: grab(player, targetChar): Weld + Massless/CanCollide false + imobiliza
        S->>W: PostAsync (embed)
    end
```

## Dependências
- **Módulos utilizados:** nenhum.
- **Funções chamadas:** `clearHighlight`, `applyHighlight`, `release`, `grab`, `sendWebhook`.
- **Eventos recebidos:** `tool.Equipped`, `tool.Unequipped`, `tool.Activated`, `RunService.RenderStepped`, `SegurarEvent.OnServerEvent`, `Players.PlayerRemoving`, `Player.CharacterRemoving`.
- **Eventos enviados:** `SegurarEvent:FireServer("Toggle", hoveredChar)`.
- **Dados consumidos:** `mouse.Target`, `player.Character.HumanoidRootPart`, `leaderstats.Patente` (para o nome no webhook), `Player.Team` (cor do embed).
- **Dados produzidos:** weld no personagem do usuário, atributos temporários no alvo e mensagem no Discord.

## Integrações
- **Sistemas relacionados:** [[Prisão]] (outra ferramenta de detenção), [[Progressão]] (quem recebe a Tool), [[KillLog e Billboard]] (mesmo webhook do Discord).
- **Como se comunicam:** via `SegurarEvent` e via `leaderstats.Patente`/`Player.Team` para o embed.
- **O que acontece se a dependência falhar:**
  - Sem `HumanoidRootPart` no alvo ou no usuário, `grab` retorna silenciosamente.
  - Se o webhook falhar, `pcall` engole o erro e a mecânica continua.
  - Se o alvo morrer durante o hold, `CharacterRemoving` libera (via conexão por jogador).

## Implementação
- **Funções importantes:**
  - `grab(player, targetChar)` → cria o weld, salva atributos e desativa física/movimento do alvo.
  - `release(player)` → remove o weld, restaura `Massless`/`CanCollide`, `WalkSpeed = 16`, `JumpPower = 50`, `PlatformStand = false`.
  - `sendWebhook(grabber, targetChar)` → monta o embed JSON e faz `HttpService:PostAsync`.
  - `onCharacterRemoving(char)` → percorre `holding` e libera pares afetados.
- **Variáveis relevantes:** `WEBHOOK_URL` (hardcoded), `holding`, `heldBy`, `isEquipped`, `hoveredChar`.
- **Estruturas de dados:** dois mapas espelhados (jogador → alvo, alvo → jogador).
- **Regras de negócio:**
  - Um alvo só pode ser segurado por um jogador por vez.
  - O próprio usuário não pode se segurar.
  - Alvo pode ser Player ou Model (NPC/personagem).
- **Limitações conhecidas:**
  - **Segurança:** o servidor confia no `targetEntity` do cliente; qualquer jogador com a Tool pode algemar qualquer outro (inclusive oficiais), sem checagem de patente, distância, cooldown ou vida do alvo.
  - Um exploit pode enviar `Model` arbitrário (não precisa ser personagem) desde que tenha `HumanoidRootPart`.
  - `release` restaura valores fixos (`WalkSpeed = 16`, `JumpPower = 50`): se o alvo tinha velocidade/jump diferentes (farda, buff, item), o valor original é perdido.
  - O alvo fica `PlatformStand = true` e sem colisão; pode ser arrastado por buracos/paredes (noclip) e sofrer comportamento estranho em escadas.
  - O webhook do Discord está **hardcoded com token** no código do servidor (mesmo URL usado no KillLogService) — segredo embutido no projeto.
  - Se o usuário morrer enquanto segura, `CharacterRemoving` chama `release` e restaura o alvo; se o servidor cair, os atributos `WasMassless`/`WasCanCollide` e o estado imobilizado não persistem ao respawn, mas o alvo pode ficar preso até morrer/respawnar.

## Estado
**Completo** como mecânica, mas sem qualquer validação de autoridade e com segredo de webhook exposto.

## Rastreabilidade
- `ServerScriptService.services.SegurarService` → `SegurarEvent.OnServerEvent` → `if action == "Toggle" then if holding[player] then release(player) elseif targetEntity then ... grab(player, targetChar)`.
- `ServerScriptService.services.SegurarService` → `grab` → `weld.C0 = CFrame.new(0, 0, -3)`.
- `ServerScriptService.services.SegurarService` → `release` → `hum.WalkSpeed = 16; hum.JumpPower = 50; hum.PlatformStand = false`.
- `ReplicatedStorage.Gd.Segurar.Segurar` → `tool.Activated` → `SegurarEvent:FireServer("Toggle", hoveredChar)`.

## Links
[[Prisão]] · [[Progressão]] · [[KillLog e Billboard]]
