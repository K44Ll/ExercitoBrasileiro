---
tags: [dados, persistência, ciclo-de-vida, salvamento]
status: analisado
---

# Salvamento e Carregamento

## Identificação
- **Objetivo:** descrever o ciclo de vida da persistência por jogador - o que carrega no join, o que salva no leave, o que existe de autosave, retries e `BindToClose` - e onde há corrida entre esses momentos.
- **Localização (instâncias):** `ServerScriptService.Economia`, `ServerScriptService.CodigosService`, `ServerScriptService.ArmarioService`, `ServerScriptService.PrisaoServer`, `ServerScriptService.services.MoneyService`, `ServerScriptService.SoftShutdown`.
- **Arquivos/scripts envolvidos:** os acima + stores listadas em [[DataStores]].

## Quadro-resumo por sistema

| Sistema | Carrega no join | Salva no leave | Autosave | `BindToClose` | Retry | Lock de sessão |
|---|---|---|---|---|---|---|
| Economia (`PlayerData`) | `GetAsync`; falha → **kick** | `SetAsync` sincrono em `pcall` | ❌ | ✅ mas espera só 1 s por `task.wait(1)` | ❌ | ❌ |
| Códigos (`CodigosUsados_v1`) | `GetAsync`; falha → cache vazio | `SetAsync` em `pcall` | grava a cada resgate | ✅ loop sincrono em `pcall` | ❌ | ❌ |
| Armário (`AutoEquip_v2`) | `GetAsync` no `PlayerAdded`; falha → `{}` | `SetAsync` em `pcall` | ❌ | ✅ loop sincrono em `pcall` | ❌ | ❌ |
| Prisão (`PrisaoEB_v1`) | `GetAsync` no join (pendência) | `SetAsync` se preso (em `task.spawn`) | **a cada 10 s preso** | ❌ | ❌ | ❌ |
| MoneyService | - | - | - | - | - | store declarada e não usada |
| HD Admin | desconhecido | desconhecido | desconhecido | desconhecido | desconhecido | desconhecido |

Não existe nenhum uso de `UpdateAsync`, `ProfileStore`, fila de requisições, backoff ou `DataStore` versionado (grep sem resultados).

## Ciclo de vida

### Join
```mermaid
sequenceDiagram
  participant P as Player
  participant E as Economia
  participant CS as CodigosService
  participant AR as ArmarioService
  participant PR as PrisaoServer
  participant GP as GamepassesService
  P->>E: PlayerAdded
  E->>E: GetAsync(UserId) (pcall)
  alt falha
    E->>P: Kick
  else ok
    E->>P: cria Economia/Dinheiro/VIP/2xMoney/Radio/AutoEquip
  end
  P->>CS: PlayerAdded
  CS->>CS: GetAsync(CodigosUsados_v1[uid])
  P->>AR: PlayerAdded
  AR->>AR: GetAsync(AutoEquip_v2[uid]) (ao sincronizar)
  P->>PR: PlayerAdded
  PR->>PR: GetAsync(PrisaoEB_v1[uid]) (pendência)
  P->>GP: PlayerAdded
  GP->>GP: UserOwnsGamePassAsync (VIP/2x/Rádio)
  GP->>P: aplica BoolValues (WaitForChild com timeout de 5 s)
```

- A ordem entre os scripts é a ordem de conexão de `PlayerAdded` - não há dependência explícita. `GamepassesService` espera os valores da Economia com timeout de 5 s; se o DataStore demorar, a vantagem não é aplicada.
- `Economia` só cria `Dinheiro` **depois** do `GetAsync`; sistemas que tentam gastar antes disso falham com mensagem amigável (Kali) ou esperam para sempre (`MoneyService`).

### Leave
- `Players.PlayerRemoving` tem **quatro handlers independentes rodando em paralelo**: Economia, Códigos, Armário e Prisão.
- Cada um usa `pcall` e ignora o resultado: sucesso ou falha, nada é reportado.
- Prisão ainda usa `task.spawn` interno: o save pode não terminar antes do processo encerrar.

### Desligamento do servidor (`BindToClose`)
```mermaid
flowchart TD
  B[BindToClose dispara] --> E[Economia: task.spawn(onPlayerRemoving) para cada jogador + task.wait 1s]
  B --> C[CodigosService: SetAsync sincrono de todo o cache]
  B --> A[ArmarioService: SetAsync sincrono de sessionData]
  B --> S[SoftShutdown: teleporta todos para servidor reservado]
  S --> R[PlayerRemoving de cada jogador no servidor antigo]
  R --> E2[Economia/Códigos/Armário/Prisão salvam de novo]
  S --> N[Novo servidor carrega os mesmos dados]
```
- Callbacks de `BindToClose` rodam simultaneamente e o servidor espera até 30 s por eles.
- `Economia` dispara os saves em `task.spawn` e espera apenas 1 s: se o `SetAsync` demorar (fila/throttle), o servidor pode encerrar antes.
- `SoftShutdown` faz o oposto: reserva um servidor, teleporta todos e fica em `while #Players:GetPlayers() > 0 do task.wait(1) end`.
- **Corrida do teleporte:** o `PlayerRemoving` do servidor antigo grava em paralelo; o servidor novo carrega os dados assim que o jogador entra. Não há lock nem confirmação de gravação - o jogador pode carregar o estado antigo e depois o save antigo sobrescrever o novo (rollback/perda).
- Duplo salvamento (PlayerRemoving + BindToClose) da mesma chave é comum, sem idempotência.

## Falhas e sintomas

| Cenário | Sintoma no jogo | Onde |
|---|---|---|
| DataStore fora do ar no join | jogador é expulso | Economia |
| DataStore fora do ar no leave | dinheiro/itens voltam ao estado anterior, sem aviso | todos |
| Throttle por excesso de requisições | saves falham em silêncio; alguns jogadores perdem progresso | todos |
| Servidor cai (crash) | perde tudo desde o join (exceto prisão, até 10 s) | todos |
| Leitura falha em Códigos/Armário | histórico apagado na próxima gravação | CodigosService, ArmarioService |
| Teleporte de shutdown | possível rollback de saldo/itens | SoftShutdown + Economia |
| Studio sem acesso a API | kick no join | Economia |

## Dependências
- **Módulos utilizados:** nenhum específico de persistência (DataStoreService nativo).
- **Funções chamadas:** `GetAsync`, `SetAsync`, `RemoveAsync`; `game:BindToClose`; `TeleportService:ReserveServer/TeleportToPrivateServer/TeleportAsync`.
- **Eventos recebidos:** `Players.PlayerAdded`, `Players.PlayerRemoving`, `game:BindToClose`.
- **Eventos enviados:** nenhum.
- **Dados consumidos/produzidos:** ver [[DataStores]].

## Integrações
- **Sistemas relacionados:** [[DataStores]] · [[Economia]] · [[Códigos e Recompensas]] · [[Armário]] · [[Prisão]] · [[Private Server]] (MemoryStore) · [[Administração]] (HD Admin).
- **Como se comunicam:** cada sistema acessa sua store isoladamente; o único dado compartilhado é `PlayerData`.
- **O que acontece se uma dependência falhar:** ver tabela acima; em geral falha silenciosa.

## Implementação
- **Funções importantes:** `Economia.onPlayerAdded/onPlayerRemoving`; `CodigosService` (PlayerAdded/PlayerRemoving/BindToClose); `ArmarioService.readSaved/writeSaved` e os handlers; `PrisaoServer.carregarPendencia/salvarPendencia/limparPendencia/verificarPendencia`; `SoftShutdown` (`createShutdownGUI`, `BindToClose`, `PlayerAdded`).
- **Variáveis relevantes:** `sessionData` (Armário), `cache` (Códigos), `celaState` (Prisão).
- **Regras de negócio:** carregar uma vez por sessão; salvar no fim; prisão persiste pendência entre servidores; códigos persistem por conta.
- **Limitações conhecidas:** sem lock, sem retry, sem fila, sem versionamento, sem autosave (exceto prisão), `BindToClose` da Economia curto, ordem entre scripts indefinida.

## Recomendações (documentadas, não aplicadas)
- Um único módulo de persistência por jogador (ex.: ProfileStore) com session-lock e `UpdateAsync`.
- `BindToClose` aguardando todos os saves (com timeout real de 30 s e fila).
- Retry com backoff e telemetria de falhas.
- Autosave periódico e save em eventos-chave (compra, código, PIX, prisão, morte).
- Não gravar dados quando a leitura falhou.
- Coordenar `SoftShutdown` com a persistência (só teleportar depois de salvar).

## Estado
**Parcialmente implementado.** O carregamento e o salvamento básicos existem e cobrem a maioria dos sistemas, mas o ciclo de vida não é confiável sob falha, throttle ou desligamento.

## Rastreabilidade
- `ServerScriptService.Economia` → `players.PlayerRemoving:Connect(onPlayerRemoving)` e `game:BindToClose(function() ... task.wait(1) end)`.
- `ServerScriptService.CodigosService` → `Players.PlayerRemoving:Connect` + `game:BindToClose` com `codesStore:SetAsync`.
- `ServerScriptService.ArmarioService` → `Players.PlayerRemoving:Connect` + `game:BindToClose` com `autoEquipStore:SetAsync`.
- `ServerScriptService.PrisaoServer` → `if remaining % 10 == 0 then salvarPendencia(preso.UserId, remaining) end`.
- `ServerScriptService.SoftShutdown` → `TeleportService:TeleportToPrivateServer(game.PlaceId, jobId, players)` e `while #Players:GetPlayers() > 0 do task.wait(1) end`.

## Links
[[DataStores]] · [[Economia]] · [[Códigos e Recompensas]] · [[Armário]] · [[Prisão]] · [[Private Server]] · [[Administração]]
