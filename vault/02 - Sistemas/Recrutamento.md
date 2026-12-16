---
tags: [sistema, roleplay, recrutamento, chat]
status: analisado
---

# Recrutamento

## Identificação
- **Objetivo:** dar ao instrutor de recrutamento um roteiro de falas pronto (regras, comandos, JJs, pronomes) e um botão "Enviar" que publica cada fala no chat geral, com validação de posse da ferramenta e rate-limit no servidor.
- **Localização (instâncias):**
  - Ferramenta: `ReplicatedStorage.Gd.Recrutamento` (Tool com `Handle`, `RequiresHandle = true`, `CanBeDropped = false`; filhos `LocalScript`, `Falas` (ModuleScript), 6 `Clip`, `Paper`, `Handle`).
  - Gate: `ReplicatedStorage.RecrutamentoChatGate` (RemoteFunction **criado em runtime** por `RecrutamentoChatService`; não existe no Edit).
  - Distribuição: `ServerScriptService.LS` (`DaItem`).
- **Arquivos/scripts envolvidos:**
  - `ReplicatedStorage.Gd.Recrutamento.LocalScript`
  - `ReplicatedStorage.Gd.Recrutamento.LocalScript.Falas` (ModuleScript)
  - `ServerScriptService.RecrutamentoChatService`
  - `ServerScriptService.TextSafety` (dependência de validação)

## Funcionamento
- **Inicialização:**
  - `RecrutamentoChatService` cria o `RemoteFunction` `RecrutamentoChatGate` se não existir e define `OnServerInvoke`.
  - O LocalScript espera o gate e exige `Falas`; o GUI é construído na primeira vez que a ferramenta é equipada e reutilizado depois (não é destruído para preservar o scroll).
- **Condições de execução:**
  - O jogador precisa ter a Tool no `Backpack` ou no `Character` no momento da invocação (`hasRecruitmentTool`).
  - `lineIndex` precisa ser inteiro entre 1 e 70 (`MAX_LINE_INDEX`).
  - Rate-limit de 30 s por jogador/chave `RecruitmentChat` via `TextSafety.CheckRateLimit`.
  - O chat do jogo precisa ser `TextChatService` (`ChatVersion == TextChatService`) e o canal `TextChannels.RBXGeneral` precisa existir.
- **Estados:** `lastSent` (cooldown local de 30 s), `savedScrollPos` (posição do scroll entre aberturas), `screenGui`/`scroll` reutilizados.
- **Eventos que alteram estado:** `tool.Equipped` (abre), `tool.Unequipped` (salva scroll e fecha), `btnSend.MouseButton1Click` (envia), `closeBtn.MouseButton1Click` (fecha).
- **Resultados produzidos:** mensagem enviada no canal geral do chat; feedback visual do botão ("OK!", "Xs", volta a "Enviar." após 1 s).

```mermaid
sequenceDiagram
    participant C as Cliente (Tool)
    participant G as RecrutamentoChatGate (RemoteFunction)
    participant S as RecrutamentoChatService
    participant T as TextChatService
    C->>C: clique "Enviar." (verifica lastSent local)
    C->>G: InvokeServer(lineIndex)
    G->>S: OnServerInvoke(player, lineIndex)
    S->>S: valida inteiro 1..70 + Tool no Backpack/Character
    S->>S: TextSafety.CheckRateLimit(player, "RecruitmentChat", 30)
    S-->>C: true/false
    alt aprovado
        C->>T: TextChannels.RBXGeneral:SendAsync(fala)
    else negado
        C->>C: silêncio (sem erro na tela)
    end
```

## Dependências
- **Módulos utilizados:** `ReplicatedStorage.Gd.Recrutamento.LocalScript.Falas` (lado cliente); `ServerScriptService.TextSafety` (lado servidor).
- **Funções chamadas:** `TextSafety.CheckRateLimit`; `TextChatService` → `channel:SendAsync`.
- **Eventos recebidos:** `tool.Equipped`, `tool.Unequipped`, `btnSend.MouseButton1Click`, `RecrutamentoChatGate.OnServerInvoke`.
- **Eventos enviados:** `RecrutamentoChatGate:InvokeServer(lineIndex)`.
- **Dados consumidos:** `Falas` (array de strings; linhas iniciadas por `#` viram cabeçalhos sem botão), `player.Name` (interpolado na primeira fala em tempo de `require`), `player.Team` (indiretamente, via distribuição pelo `LS`).
- **Dados produzidos:** mensagens de chat (sem persistência).

## Integrações
- **Sistemas relacionados:** [[Progressão]] (concessão da Tool por patente/time em `LS.DaItem`), [[Prancheta]] (recebida junto), `TextChatService` da plataforma.
- **Como se comunicam:** `LS.DaItem` clona a Tool; o gate é uma RemoteFunction própria; o chat usa o canal padrão do Roblox.
- **O que acontece se a dependência falhar:**
  - Sem `TextSafety` o serviço quebra no require e o gate nunca é definido → o cliente fica preso em `WaitForChild`.
  - Sem `RBXGeneral` ou com chat legado, o botão não envia nada (retorno silencioso).
  - Se o jogador invocar sem a Tool (exploit), o servidor devolve `false`.

## Implementação
- **Funções importantes:**
  - `hasRecruitmentTool(player)` → verifica `Backpack.Recrutamento` ou `Character.Recrutamento`.
  - `gate.OnServerInvoke(player, lineIndex)` → valida tipo/inteiro, faixa e Tool, e aplica o rate-limit.
  - `sendChatMessage(lineIndex, msg)` (cliente) → valida string não vazia e ≤ 500 caracteres, invoca o gate e só então `SendAsync`.
  - `buildGUI()` → cria painel arrastável 400x500, título "SCRIPT DE RECRUTAMENTO", botão fechar, scroll e uma entrada por fala.
- **Variáveis relevantes:** `REMOTE_NAME = "RecrutamentoChatGate"`, `MAX_LINE_INDEX = 70`, `COOLDOWN = 30`, `lastSent`.
- **Estruturas de dados:** `Falas` (array de 68 entradas: 12 cabeçalhos iniciados por `#` e 56 falas enviáveis), `savedScrollPos` (Vector2).
- **Regras de negócio:**
  - Só militares com a Tool podem anunciar pelo script.
  - Uma fala a cada 30 s (cooldown duplo: cliente e servidor).
  - Cabeçalhos (`#`) não têm botão de envio.
- **Limitações conhecidas:**
  - O servidor valida apenas o **índice**, não o conteúdo: um exploit pode enviar qualquer texto para o chat pelo canal (o filtro do próprio Roblox ainda se aplica).
  - `MAX_LINE_INDEX = 70` é maior que o número real de falas (68); índices 69/70 não têm botão, mas seriam aceitos pelo gate se invocados manualmente.
  - O cooldown local é global (não por fala) e é burlável reabrindo a Tool; o servidor é a única barreira real.
  - As falas com `#` no início são renderizadas como cabeçalho, mas o texto enviado remove o `#` apenas na exibição; ao enviar uma linha comum o `#` não existe.
  - O `Falas` interpola `player.Name` no `require`; se o módulo for exigido antes de `LocalPlayer` existir (não é o caso em ToolGui), quebraria.

## Estado
**Completo** e funcional; a proteção de conteúdo é parcial (gate por índice/posse/cooldown).

## Rastreabilidade
- `ServerScriptService.RecrutamentoChatService` → `gate.OnServerInvoke` → `if not hasRecruitmentTool(player) then return false end`.
- `ServerScriptService.RecrutamentoChatService` → `TextSafety.CheckRateLimit(player, "RecruitmentChat", COOLDOWN)`.
- `ReplicatedStorage.Gd.Recrutamento.LocalScript` → `btnSend.MouseButton1Click` → `if now - lastSent >= 30 then ... sendChatMessage(i, fala)`.
- `ReplicatedStorage.Gd.Recrutamento.LocalScript.Falas` → `return { "Saudações a todos. Eu me chamo " .. player.Name .. ... }`.

## Links
[[Progressão]] · [[Prancheta]] · [[Armário]]
