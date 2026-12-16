---
tags: [sistema, anti-cheat, seguranca, ameacas]
status: analisado
---

# Modelo de Ameaças

## Identificação
- **Objetivo:** estabelecer quem ataca o **Exército Brasileiro [EB]**, o que ele ataca, por onde entra, o que ganha e qual é o dano real, para que a política de punição e a arquitetura do anti-cheat sejam construídas sobre fatos e não sobre heurísticas soltas.
- **Localização (instâncias):** o jogo inteiro - `ServerScriptService`, `ReplicatedStorage`, `StarterPlayer`, `StarterGui`, `Workspace`, `ServerStorage`.
- **Fontes desta rodada:** documentação estática do vault ([[Vulnerabilidades Potenciais]], [[Validações]], [[Autoridade do Servidor]], [[RemoteEvents]], [[Administração]], [[ACS - Servidor]], [[DataStores]], [[Economia]], [[Prisão]], [[Heist Joalheria]]) e o [[Brief de Análise]]. O Studio **não** foi consultado nesta rodada e nada foi editado, executado ou testado em playtest.
- **Convenção de confiança:** **Confirmado** = comportamento verificado no código e já documentado no vault; **Inferido** = dedução a partir do código/relatórios, sem runtime; **Desconhecido** = não há evidência suficiente.

> Este documento não contém segredos. Webhooks, tokens e senhas de API aparecem como `<segredo>`.

## Resumo executivo

Um único jogador com um executor comum consegue hoje, sem nenhum pré-requisito além de ter uma arma ACS na mão:

1. aplicar dano arbitrário em **qualquer** Humanoid (jogador ou NPC), inclusive one-shot (`Damage`/`CalculateDMG`, AM-01);
2. abrir/desbloquear **qualquer** porta do mapa (`DoorEvent`, AM-05);
3. imobilizar **qualquer** jogador indefinidamente (`SegurarEvent`, AM-06);
4. destrancar a porta do heist sem resolver o minigame (`Heist_HackSubmit`, AM-07);
5. resgatar **R$ 1.000.000.000** pelo código `DEVTEST` exposto em `ReplicatedStorage` (AM-03);
6. destruir portas e vidros **na visão de todos os clientes** via relay `HitEffect` (AM-25);
7. tocar sons de assédio em qualquer vítima via `Whizz`/`Suppression` (AM-17).

Em paralelo, a persistência de dinheiro pode **perder ou duplicar** valores sem nenhum atacante (AM-04), e o anti-cheat existente é inerte: depende de módulos que não existem e de um sistema de ban quebrado (AM-13). Os únicos controles que realmente funcionam hoje são validação de texto (`TextSafety`), autoridade do servidor sobre escrita de dinheiro/ferramentas e a moderação manual.

Conclusão: a integridade do jogo depende hoje quase inteiramente de **ninguém querer trapacear**. O objetivo do anti-cheat é inverter isso: o servidor deve ser a fonte da verdade mesmo contra um cliente totalmente controlado.

## Ativos

Valor do ativo = o que o jogador/atacante ganha se comprometê-lo.

| ID | Ativo | Onde vive | Dono legítimo | Impacto se comprometido | Valor |
|----|-------|-----------|---------------|--------------------------|-------|
| AT-01 | Dinheiro (`Dinheiro` IntValue + `PlayerData`) | `Player.Economia`, DataStore `PlayerData` | Jogador / economia do jogo | Inflação, compra de tudo, perda de dados | **Crítico** |
| AT-02 | Patente, time, divisão | `leaderstats.Patente`, API externa `eb-bot` | Jogador / cadeia de comando | Permissão de oficial, admin, exclusão de time | **Crítico** |
| AT-03 | Armas, inventário, armário | Backpack/StarterGear, `AutoEquip_v2`, `ServerStorage` | Jogador | Vantagem em combate, duplicação | **Alto** |
| AT-04 | Estado de liberdade (prisão) | `PrisaoServer`, `PrisaoEB_v1`, `Workspace.PRISAO` | Jogador | Prender/escapar indevidamente | **Alto** |
| AT-05 | Acesso físico (portas, áreas restritas) | `ACS_WorkSpace.Doors`, `Workspace` | Facções / oficiais | Entrar em armarias, prisão, joalheria, comando | **Alto** |
| AT-06 | Integridade de partida (vida, kill, posição) | Humanoid, `creator`, kill feed | Todos | Griefing, mortes injustas, fuga de estados | **Alto** |
| AT-07 | Credenciais e segredos operacionais | `LS`, webhooks no ACS/Segurar/KillLog/Rádio/`PrivateServer.Config` | Dono do jogo | Spam/exclusão de webhooks, abuso da API, vazamento | **Crítico** |
| AT-08 | Poder administrativo | `AdminService`, HD Admin | Dono / admins | Ban, kick, speed, team, freeze; abuso ou conta comprometida | **Crítico** |
| AT-09 | Persistência (saves) | `PlayerData`, `CodigosUsados_v1`, `AutoEquip_v2`, `PrisaoEB_v1`, HD Admin | Todos | Perda/duplicação silenciosa, rollback | **Crítico** |
| AT-10 | Experiência da sessão | Clientes de todos | Todos | Earrape, portas sumindo, travamento de tela | **Médio** |
| AT-11 | Réguas de conduta (chat, RP) | `TextSafety`, `TextChatService` | Todos | Assédio textual (fora do anti-cheat) | **Médio** |

## Atores

| ID | Ator | Motivação | Capacidade | Recursos | Alvos prováveis | Probabilidade |
|----|------|-----------|------------|----------|-----------------|---------------|
| AC-01 | **Explorador casual** | Vantagem fácil, curiosidade | Executor gratuito, scripts copiados (speed, fly, ESP, "auto-kill" de hub) | Baixa | AT-01, AT-03, AT-05, AT-06 | **Muito alta** |
| AC-02 | **Cheater experiente** | Dominar o servidor, farmar, trollar | Executor pago, leitura de remotes e de `ReplicatedStorage`, scripts próprios | Média | AT-01 a AT-06, AT-08 | **Alta** |
| AC-03 | **Duplicador / economista** | Lucro e vantagem permanente | Entende DataStore, rejoin, códigos, janela de save | Média-alta | AT-01, AT-03, AT-09 | **Média** |
| AC-04 | **Troll / griefer** | Caos, assédio, atenção | Executor básico; abusa de remotes de relay e ferramentas de RP | Baixa | AT-06, AT-10 | **Alta** |
| AC-05 | **Insider** (oficial/admin) | Abuso de poder, vingança, favorecimento | Patente de oficial, HD Admin, IDs fixos de admin | Alta (dentro do jogo) | AT-02, AT-04, AT-08 | **Média** |
| AC-06 | **Conta alternativa** | Evasão de ban, farm | Alt accounts baratas | Baixa | AT-01, AT-09 | **Alta** se houver banimento |
| AC-07 | **Atacante externo** | Usar segredos vazados | Lê webhook replicado, API base/password embutidos | Média | AT-07 | **Média** |

Observação: **AC-02 com AC-03 é o pior caso** - vantagem em combate + persistência + economia. É o adversário que a política de punição precisa julgar com evidência.

## Superfícies e fronteiras de confiança

```mermaid
flowchart LR
  subgraph CLIENTE["Cliente do jogador (nao confiavel)"]
    C1["LocalScripts e GUI"]
    C2["ACS_Client / ACS_Framework"]
    C3["Personagem e fisica local (network ownership)"]
    C4["AntiCheatClient advisory"]
  end
  subgraph REDE["Remotes"]
    R1["ACS_Engine.Events (18 RemoteEvents)"]
    R2["Eventos (21 RemoteEvents + RemoteFunctions)"]
    R3["PrisaoRemotes (6 RemoteEvents)"]
    R4["LoadingFinished / TorreEvent"]
  end
  subgraph SERVIDOR["Servidor (fonte da verdade pretendida)"]
    S1["ACS_Server / ACS_Framework server"]
    S2["Prisao / Heist / Torre / Viagem Rapida"]
    S3["AdminService / HD Admin"]
    S4["Economia / Codigos / Lojas / PIX"]
    S5["AntiCheat (novo)"]
  end
  subgraph PERSIST["Persistencia"]
    P1[("PlayerData")]
    P2[("CodigosUsados_v1")]
    P3[("AutoEquip_v2 / PrisaoEB_v1")]
    P4[("HD Admin stores")]
  end
  subgraph EXTERNO["Servicos externos"]
    X1["API de patentes eb-bot"]
    X2["Webhooks Discord (via proxy)"]
    X3["MarketplaceService"]
  end
  CLIENTE -->|"intencao (forjavel)"| REDE
  REDE --> SERVIDOR
  SERVIDOR -->|"replicacao"| CLIENTE
  SERVIDOR --> PERSIST
  PERSIST --> SERVIDOR
  SERVIDOR --> EXTERNO
  EXTERNO --> SERVIDOR
```

| ID | Superfície | O que é | Confiança hoje | Evidência |
|----|-----------|---------|----------------|-----------|
| SF-01 | Cliente | Todo LocalScript, GUI, câmera, Humanoid local, física do personagem | **Nenhuma** - o cliente deve ser tratado como hostil | [[Autoridade do Servidor]] |
| SF-02 | Remotes | 47 RemoteEvents confirmados + RemoteFunctions (`Damage`, `Breach`, `AcessId`, `SendPix`, `Check`, PrivateServer) | **Variável** - de boa (Admin, Squad, Prisão motivo) a nenhuma (ACS relays, Door, Segurar, Heist) | [[RemoteEvents]], [[RemoteFunctions]], [[Validações]] |
| SF-03 | DataStores | `PlayerData`, `CodigosUsados_v1`, `AutoEquip_v2`, `PrisaoEB_v1`, HD Admin, MemoryStore | **Baixa** - sem lock, sem `UpdateAsync`, dois escritores | [[DataStores]] |
| SF-04 | Admin | `AdminService` (3 IDs), HD Admin (dono + VIP), chat `/acslog` | **Média** - validação boa, sem auditoria; HD Admin não auditável | [[Administração]] |
| SF-05 | API externa | `eb-bot` (patente), webhooks Discord, MarketplaceService | **Média** - HTTPS no servidor, mas credenciais embutidas e patente manda em permissão | [[API de Patentes (eb-bot)]], [[Administração]] |
| SF-06 | Mundo físico | ProximityPrompts (heist, torre, Kali, banco), ClickDetectors, `Touched`, portas, celas | **Baixa** - prompts podem ser disparados fora de contexto | [[Validações]], [[Heist Joalheria]], [[Torres]] |
| SF-07 | ReplicatedStorage | `CodigosModule` (DEVTEST), `PrivateServer.Config` (webhook), `Armas`, `ACS_Settings` | **Pública** - tudo replicado é legível | [[Vulnerabilidades Potenciais]] |
| SF-08 | ServerStorage | Armas, Jammer, Tool Prisão | **Servidor** - não replicado | - |
| SF-09 | Persistência de punição | BanAsync nativo, HD Admin banland, `_G.TempBannedPlayers`, `plr.Banned` (inexistente) | **Fragmentada** - 4 mecanismos, 2 quebrados | [[Administração]] |

## O que o servidor confia hoje (mapa de confiança)

| Domínio | Quem decide hoje | O servidor valida? | Evidência |
|---------|------------------|--------------------|-----------|
| Vida/dano | Cliente escolhe vítima, membro, distância, modificadores; servidor calcula e aplica | **Não** (token público + comparação parcial) | `ACS_Server.Damage`/`CalculateDMG`; [[Vulnerabilidades Potenciais]] C-01 |
| Movimento, velocidade, pulo | Cliente/engine (network ownership) | **Não** (fora de Admin/Segurar) | [[Autoridade do Servidor]] |
| Portas e cadeados | Cliente manda a instância e o modo | **Não** | `DoorEvent`; A-01 |
| Imobilizar (`Segurar`) | Cliente manda o alvo | **Não** | `SegurarEvent`; A-02 |
| Hack do heist | Cliente manda `success` | **Não** | `Heist_HackSubmit`; A-03 |
| Prisão (alvo) | Cliente pode mandar Player **ou Model** | Parcial (oficial, motivo, tempo; **nada** de distância/tipo) | `SolicitarAlvo`; A-06 |
| Dinheiro (escrita) | Servidor | **Sim** - nenhum cliente escreve `Dinheiro` | [[Autoridade do Servidor]] |
| Dinheiro (persistência) | Servidor, mas 2 escritores sem lock | **Não** | [[DataStores]] |
| Patente/time | Servidor, a partir de API externa | **Sim**, mas valor desconhecido vira permissão | M-18 |
| Admin | Servidor, IDs fixos | **Sim** | [[Administração]] |
| Anti-cheat | Cliente | **Não** - inerte | A-05; [[Administração]] `CDA Revision AC` |

## Cenários de ataque

### Cadeia 1 - Dano forjado (AM-01/AM-02/AM-15)

```mermaid
flowchart TB
  A["Objetivo: matar qualquer jogador ou NPC"] --> B["Ler ACS_Settings da arma em ReplicatedStorage (replicado)"]
  B --> C["Obter GUID via AcessId:InvokeServer(UserId)"]
  C --> D["Montar WeaponData + ModTable (DamageMod alto)"]
  D --> E["Damage:InvokeServer(tool, humanoidAlvo, dist, zona, WeaponData, ModTable, nil, nil, GUID-UserId)"]
  E --> F{"ACS_Server"}
  F -->|"token confere"| G["secureSettings compara 10 campos"]
  G --> H["CalculateDMG usa ModTable do cliente"]
  H --> I["Humanoid:TakeDamage(dano arbitrario)"]
  I --> J["Vitima morta; creator por 1s; kill feed"]
```

Pré-requisitos: uma Tool ACS no personagem (a FN FAL é entregue a todo não-Civil por `PatenteService`). O GUID **não** é obstáculo (AM-08). Um único tiro já mata - a heurística `LogDamage` não serve de defesa.

### Cadeia 2 - Economia (AM-03/AM-04)

```mermaid
flowchart TB
  A["Objetivo: dinheiro maximo"] --> B["Ler ReplicatedStorage.CodigosModule"]
  B --> C["Resgatar DEVTEST (1e9) uma vez por conta"]
  C --> D["Dinheiro IntValue = 1e9 (perto do limite Int32)"]
  D --> E["SetAsync do CodigosService grava PlayerData"]
  E --> F{"Corrida com Economia no leave"}
  F -->|"CodigosService chega depois"| G["Rollback de gastos = duplicacao aparente"]
  F -->|"Economia chega depois"| H["Resgate perdido ou saldo antigo"]
  A --> I["Rejoin durante save / 2 servidores"]
  I --> J["Lost update: saldo de outro servidor sobrescrito"]
```

Não exige executor: `DEVTEST` é resgatável pela UI normal de códigos (o módulo está replicado, mas o código também pode ser descoberto por data-mining). A corrida de `SetAsync` não exige atacante nenhum - é um bug de integridade que um jogador atento consegue induzir.

### Cadeia 3 - Domínio de interação (AM-05/AM-06/AM-07)

```mermaid
flowchart LR
  P["Cliente"] --> D["DoorEvent(Door, 4, nil)"]
  P --> S["SegurarEvent('Toggle', Player/Model alvo)"]
  P --> H["Heist_HackSubmit(true)"]
  D --> R1["Qualquer porta Locked -> destrancada"]
  S --> R2["Alvo soldado, WalkSpeed 0, PlatformStand, sem colisao"]
  H --> R3["Porta de aco invisivel, vitrines habilitadas"]
  R1 --> W["Acesso a areas restritas"]
  R2 --> V["Vitima presa ate autor soltar/morrer/sair"]
  R3 --> L["Joias vendidas por dinheiro"]
```

### Cadeia 4 - Griefing e assédio (AM-17/AM-25)

```mermaid
flowchart LR
  A["Executador"] --> B["HitEffect(position, HitPart, normal, material, settings)"]
  B --> C["Servidor repassa FireAllClients sem validar"]
  C --> D["Hitmarker.HitEffect em todos os clientes"]
  D --> E["HitPart:Destroy() se Glass/DoorHinge/Knob"]
  A --> F["Whizz(victim) / Suppression(victim, mode, intensity, time)"]
  F --> G["Som e tela distorcida na vitima, duracao arbitraria"]
```

### Cadeia 5 - Insider / admin (AM-12)

```mermaid
flowchart TB
  A["Poder administrativo"] --> B["AdminService: 3 IDs fixos"]
  A --> C["HD Admin: owner automatico + rank VIP via gamepass"]
  A --> D["Patente de oficial (prisao/torre)"]
  D --> E["SolicitarAlvo(Model arbitrario) -> teleporta e trava"]
  D --> F["Prender jogador a distancia, sem LOS"]
  B --> G["BanAsync permanente sem log persistente"]
  C --> H["Banland proprio, nao auditavel"]
  G --> I["Sem trilha de auditoria; recurso depende de boa vontade"]
  H --> I
```

## Matriz de ameaças

Escala de impacto usada: **I1** cosmético · **I2** experiência (griefing/assédio) · **I3** estado de jogo (vida, prisão, posição) · **I4** valor persistente (dinheiro, item, patente) · **I5** perda/integridade de dados · **I6** operacional (segredos, admin). Gravidade segue as regras do projeto (Crítica/Alta/Média/Baixa).

### Críticas

| ID | Ameaça | Ator | Superfície | Evidência | Controle atual | Impacto | Gravidade | Confiança |
|----|--------|-----|-----------|-----------|----------------|---------|-----------|-----------|
| AM-01 | Dano de combate decidido pelo cliente (matar qualquer Humanoid) | AC-01/02 | SF-02 | `ACS_Server.Damage`/`CalculateDMG`; [[Vulnerabilidades Potenciais]] C-01 | Token público, `secureSettings` parcial, `LogDamage` quebrado | I3 (econômico/psych) | Crítica | Confirmado |
| AM-02 | `ModTable` e campos de `WeaponData` fora do `secureSettings` (dano ilimitado, ignorar colete) | AC-02 | SF-02 | [[ACS - Servidor]] limitações 2-3 | Nenhum | I3 | Crítica | Confirmado |
| AM-03 | `DEVTEST` = 1e9 resgatável por qualquer jogador | AC-01/03 | SF-07 | `CodigosModule`; C-03; [[DataStores]] risco 8 | Nenhum (uso único por conta) | I4/I5 | Crítica | Confirmado |
| AM-04 | `SetAsync` concorrente sem lock → perda e duplicação de dinheiro | AC-03 (e acidentes) | SF-03 | [[DataStores]] riscos 1-3, 7-9; A-04 | `pcall` engole erro | I5 | Crítica | Confirmado (mecanismo); probabilidade inferida |

### Altas

| ID | Ameaça | Ator | Superfície | Evidência | Controle atual | Impacto | Gravidade | Confiança |
|----|--------|-----|-----------|-----------|----------------|---------|-----------|-----------|
| AM-05 | `DoorEvent` abre/destranca qualquer porta | AC-01/02 | SF-02/SF-06 | A-01; [[RemoteEvents]] | Nenhum | I3 | Alta | Confirmado |
| AM-06 | `SegurarEvent` imobiliza qualquer jogador/NPC | AC-04 | SF-02 | A-02 | Nenhum | I3 | Alta | Confirmado |
| AM-07 | Resultado do hack do heist vem do cliente | AC-01 | SF-02 | A-03; [[Heist Joalheria]] | Nenhum (assalto depende de prompt) | I4 | Alta | Confirmado (se o heist iniciar - hoje trava no `WaitForChild`, inferido) |
| AM-08 | Movimento sem autoridade de servidor (speed, fly, teleport, noclip) | AC-01/02 | SF-01 | A-05; [[Autoridade do Servidor]] | Nenhum eficaz | I3 | Alta | Confirmado |
| AM-09 | Prisão aceita `Model` arbitrário e prende sem distância/LOS | AC-05 | SF-02/SF-06 | A-06; [[Prisão]] | `isOficial` apenas | I3 | Alta | Confirmado (código); efeito hoje limitado por bug das celas |
| AM-10 | GUID do ACS entregue ao cliente não é segredo | AC-02 | SF-02 | C-02 | Nenhum | Facilita AM-01 | Alta | Confirmado |
| AM-11 | Segredos/webhooks embutidos, um deles em módulo replicado | AC-07 | SF-05/SF-07 | M-16; [[ACS - Servidor]] limitação 10 | Nenhum | I6 | Alta | Confirmado |
| AM-12 | Insider/admin abusivo ou conta de admin comprometida (ban permanente sem auditoria, freeze sem timeout) | AC-05 | SF-04 | [[Administração]] limitações | IDs fixos, whitelist; sem log | I3/I4/I6 | Alta | Confirmado (código); abuso inferido |
| AM-13 | Anti-cheat efetivamente inerte (`AntiCheatClient` sem módulos; `CDA` ban quebrado) | AC-01/02 | SF-01 | A-05; [[Administração]] `CDA Revision AC` | Sensação falsa de proteção | I3 | Alta | Confirmado |
| AM-14 | Patente de API externa vira permissão por lista de exclusão (fail-open) | AC-05 | SF-05 | M-18; `PrisaoServer.isOficial` | Nenhum | I3/I6 | Alta | Confirmado (lógica); exploração inferida |
| AM-15 | Cadência/consumo de munição não controlados no servidor | AC-02 | SF-02 | [[ACS - Servidor]] limitação 4 | `LogDamage` quebrado | I3 | Alta | Confirmado |

### Médias

| ID | Ameaça | Ator | Superfície | Evidência | Controle atual | Impacto | Gravidade | Confiança |
|----|--------|-----|-----------|-----------|----------------|---------|-----------|-----------|
| AM-16 | Honeypots `Refil`/`Breach` expulsam caminho legítimo | AC-04 (ou ninguém) | SF-02 | M-15; [[ACS - Servidor]] limitação 6 | Kick | I2 | Média | Confirmado |
| AM-17 | `Whizz`/`Suppression` sem validação → assédio direcionado | AC-04 | SF-02 | M-03 | Nenhum | I2 | Média | Confirmado |
| AM-18 | `MainMenuEvent` força respawn a cada 4 s (fuga de prisão/estado, reposição) | AC-04 | SF-02 | M-04 | Debounce 4 s | I3 | Média | Confirmado |
| AM-19 | Granada com CFrame/impulso do cliente → DoS de física | AC-04 | SF-02 | M-01 | Token + tipo | I2 | Média | Confirmado |
| AM-20 | `Equip` aplica `Settings`/`Anim` do cliente (attachments grátis, juntas) | AC-02 | SF-02 | M-02 | Nome da arma | I3 | Média | Confirmado |
| AM-21 | HD Admin replicado em `Workspace` e não auditável | AC-05/07 | SF-04 | M-13; [[Administração]] | Config local | I6 | Média | Confirmado |
| AM-22 | `CDA Revision AC`: ban quebrado; se consertado, cliente dispara ban em si/outro | AC-04 | SF-01/SF-04 | M-07/M-17 | Nenhum | I2 | Média | Confirmado |
| AM-23 | Evasão de ban por conta alternativa | AC-06 | SF-09 | [[Administração]] BanAsync | Ban por UserId | I4 | Média | Inferido |
| AM-24 | Dados de jogador (nome, UserId) enviados a Discord via proxy externo | AC-07 | SF-05 | [[ACS - Servidor]] limitação 10 | Nenhum | Privacidade | Média | Confirmado |
| AM-25 | Relay `HitEffect` destrói portas/vidros na visão de todos | AC-04 | SF-02 | [[ACS - Servidor]] limitação 5 | Nenhum | I2 | Média | Confirmado |
| AM-26 | Aimbot/ESP/auto-aim | AC-01/02 | SF-01 | Não documentado no vault; **inferido** do ecossistema | Nenhum | I2/I3 | Média | Inferido |

### Baixas / Info

| ID | Ameaça | Ator | Superfície | Evidência | Controle atual | Impacto | Gravidade | Confiança |
|----|--------|-----|-----------|-----------|----------------|---------|-----------|-----------|
| AM-27 | `Surrender` limpa rendição de outro jogador | AC-04 | SF-02 | B-01 | Nenhum | I2 | Baixa | Confirmado |
| AM-28 | `HeadRot` órfão: relay de CFrame sem emissor legítimo | AC-04 | SF-02 | B-08; [[RemoteEvents]] | Nenhum | I2 | Baixa | Confirmado |
| AM-29 | Restrição de servidor privado com nome de time errado (falha aberta) | AC-01 | SF-02 | M-12 | Nenhum | I2 | Baixa | Confirmado |
| AM-30 | Gamepass 2x Dinheiro sem efeito (integridade de produto) | - | SF-05 | M-14 | Nenhum | I1 | Baixa | Confirmado |

## Controles existentes e eficácia

| Controle | Onde | O que realmente impede | Veredito |
|----------|------|------------------------|----------|
| `TextSafety` (tipo, UTF-8, tamanho, filtro, rate limit) | Admin, Prisão, Códigos, Rádio, Recrutamento | Texto malformado e spam nesses fluxos | **Mantém** no escopo; não protege argumentos não textuais |
| `AdminService` (IDs fixos + whitelist + cooldown) | `AdminEvent` | Comando não autorizado fora dos 3 IDs | **Parcial** - sem auditoria persistente, ban permanente imediato |
| Escrita de dinheiro só no servidor | Economia, lojas, heist, códigos | Cliente escrever saldo diretamente | **Mantém** na escrita; **falha** na persistência |
| Prisão decidida no servidor | `PrisaoServer` | Cliente setar pena | **Parcial** - gatilho sem distância/tipo, cela com caminho errado |
| ACS token + `secureSettings` | `ACS_Server` | Scripts genéricos que não conhecem o esquema | **Ineficaz** contra atacante com executor |
| Heurística `LogDamage`/webhook | `ACS_Server` | Nada na prática (`getLog` recebe tabela) | **Ineficaz** |
| Filtro `nan`/`inf` textual do `ServerBullet` | `ACS_Server` | Apenas strings óbvias | **Parcial** |
| Kicks de honeypot (`Refil`, `Breach`) | `ACS_Server` | Nada - punem legítimos | **Prejudicial** |
| Detector de fly client-side + `Eventos.Ok` | `ACS_Framework` → `CDA` | Nada; FP e ban quebrado | **Ineficaz/Prejudicial** |
| `AntiCheatClient` | StarterPlayer | Nada - depende de módulos inexistentes | **Ineficaz** |
| HD Admin | `Workspace` | Moderação manual | **Parcial** - não auditável, replicado |
| Ban API nativa | `AdminService` | Retorno da conta banida | **Parcial** - evasão por alt, sem histórico de auditoria próprio |
| Física do Roblox (network ownership do personagem) | Engine | Nada contra o dono do personagem | **Estrutural** - precisa de autoridade de servidor |
| Filtro de chat do Roblox | Plataforma | Texto impróprio entre jogadores | **Mantém** (fora do escopo) |

## Suposições, lacunas e desconhecidos

- **Confirmado:** o cliente é tratado como não confiável pela própria documentação; o servidor é dono da escrita de dinheiro e ferramentas; 47 RemoteEvents existem; o anti-cheat atual não tem receptor funcional.
- **Inferido:** o Studio roda em hardware que aguenta 60 jogadores; a maioria dos atacantes usará hubs prontos para as brechas mais conhecidas; `Aimbot/ESP` existem mesmo sem documentação; o heist está inativo por causa dos `WaitForChild`.
- **Desconhecido:** internals do HD Admin (código externo `require(3239236979)`); contrato da API `eb-bot`; se o DataStore converte chave numérica para string; quem opera a revisão de bans; se há Discord de apelação; se existe segundo servidor de testes; se o dono quer banimento universal.
- **Risco aceito por enquanto:** detectar executor no cliente é impossível de provar; qualquer detecção client-side é sinal, nunca veredito.
- **Fora de escopo:** exploits do motor Roblox, segurança de conta (2FA), fraude de pagamento por Robux, moderação de chat textual, legalidade de data scraping do place.

## Impacto agregado

O pior caso realista não é "um jogador mata outro": é um jogador com executor, em 10 minutos, **matar todo mundo repetidamente, abrir a armária e a prisão, se dar 1 bilhão e depois vender uma vantagem permanente** enquanto a persistência corrompe o saldo de quem não fez nada. O anti-cheat precisa cobrir:

1. **integridade de estado** (dano, portas, alvos, prisão) - sem depender de detecção;
2. **integridade de valor** (economia, inventário, persistência);
3. **integridade de contexto** (remotes só fazem sentido dentro de um fluxo legítimo);
4. **evidência** para punir quem insistir depois que as três primeiras estiverem fechadas.

## Dependências
- **Documentos consumidos:** [[Vulnerabilidades Potenciais]] · [[Validações]] · [[Autoridade do Servidor]] · [[RemoteEvents]] · [[Administração]] · [[ACS - Servidor]] · [[DataStores]] · [[Economia]] · [[Prisão]] · [[Heist Joalheria]].
- **Dados produzidos:** IDs de ameaça (AM-xx) e de ativos (AT-xx) usados por [[Política de Punição]] e [[Arquitetura do Anti-Cheat]].

## Integrações
- **Sistemas relacionados:** ACS, prisão, heist, torres, viagem rápida, admin/HD Admin, economia e persistência.
- **O que acontece se a dependência falhar:** se a documentação do vault estiver desatualizada em relação ao Studio, o modelo deve ser re-verificado por leitura somente-leitura do DataModel antes de qualquer implementação.

## Estado
Analisado. Modelo construído a partir de documentação estática confirmada; exploração real não foi executada (somente leitura, sem playtest). As gravidades são priorização de risco, não prova de exploração.

## Rastreabilidade
- `ServerScriptService.ACS_Server` → `Damage`, `CalculateDMG`, `secureSettings`, `DoorEvent`, `Refil`, `Breach`.
- `ServerScriptService.services.SegurarService` → `SegurarEvent.OnServerEvent`.
- `ServerScriptService.HeistJoalheriaV2` → `r_HackSubmit.OnServerEvent`.
- `ServerScriptService.PrisaoServer` → `SolicitarAlvo.OnServerEvent`, `prenderJogador`, `isOficial`.
- `ServerScriptService.Economia` / `CodigosService` / `MoneyService` → escrita de `PlayerData`.
- `ReplicatedStorage.CodigosModule` → `DEVTEST`; `ReplicatedStorage.PrivateServer.Config` → webhook (redigido).
- `ServerScriptService.LS` → API base/senha (redigidas).
- `StarterPlayer.StarterPlayerScripts.AntiCheatClient` → dependências inexistentes.
- `ServerScriptService.CDA Revision AC` → `plr.Banned.Value`.
- `Workspace.HD Admin` → pacote externo replicado.

## Links
[[Política de Punição]] · [[Arquitetura do Anti-Cheat]] · [[Manual da Equipe]] · [[Vulnerabilidades Potenciais]] · [[Validações]] · [[Autoridade do Servidor]] · [[RemoteEvents]] · [[Administração]] · [[ACS - Servidor]] · [[DataStores]] · [[Home]]
