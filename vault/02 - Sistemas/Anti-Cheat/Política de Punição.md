---
tags: [sistema, anti-cheat, seguranca, punicao, politica]
status: analisado
---

# Política de Punição

## Identificação
- **Objetivo:** definir quando o anti-cheat **registra**, **mitiga**, **expulsa** ou **bane**, com que evidência, com que aprovação e como um admin revisa ou reverte - sem punir jogador legítimo.
- **Escopo:** punições automáticas e manuais do jogo **Exército Brasileiro [EB]**, incluindo o anti-cheat novo, o ACS, a prisão, a economia e o HD Admin.
- **Documentos base:** [[Modelo de Ameaças]] (ameaças AM-xx), [[Arquitetura do Anti-Cheat]] (módulos), [[Manual da Equipe]].
- **Confiança:** os níveis e regras abaixo são a proposta; os limiares numéricos são calibráveis e **devem** passar por modo sombra antes de punir alguém (ver [[Arquitetura do Anti-Cheat]]).

## Princípios

1. **Evidência antes de punição.** Nenhuma consequência visível ao jogador sem evidência de nível N3 ou superior (definido abaixo). Sinais de cliente são no máximo N0.
2. **Mitigação silenciosa antes de punição.** Primeiro cancelar/clamp/reaplicar estado; punir só quando a mitigação não resolve - e quando o ato é deliberado, não um bug do jogo.
3. **O servidor decide.** Detecção client-side, heurística e "suspeita" nunca são veredito; são entradas de correlação.
4. **Toda punição é registrada e reversível.** Ban automático é sempre temporário (máximo 7 dias) e expira sozinho; ban permanente é decisão humana.
5. **Nenhuma punição por heurística única.** Ban exige duas fontes independentes (ou um invariante de servidor impossível de forjar + bundle completo).
6. **Falso positivo é falha grave do anti-cheat.** Uma regra com falso positivo confirmado é desligada até recalibrar.
7. **Não comunicar o gatilho ao punido.** Mensagem genérica, sem detalhes que permitam bissecar as checagens.
8. **Punição não é correção.** Um exploit conhecido deve ser corrigido na origem; banir quem o usa não fecha a brecha.

## Níveis de evidência

| Nível | Nome | Definição | Fontes típicas | Confiança | Pode punir? |
|-------|------|-----------|----------------|-----------|-------------|
| **N0** | Sinal advisory | Detecção local no cliente (executor, GUI injetada, speed local, script alterado) | `ACClientSignal` (Bruno), `AntiCheatClient` legado | ≤ 0,2 | **Não** - só telemetria |
| **N1** | Rejeição de entrada | Argumento inválido/fora de faixa/NaN/tipo errado/rate limit excedido em um handler | `ACRemoteGuard` (Aline) | 0,5 | **Não** - mitigar e logar; pode ser bug |
| **N2** | Violação repetida de invariante | Mesma violação N1 N vezes na janela, ou anomalia de domínio isolada (ex.: 1 dano sem LOS, 1 porta fora da lista) | `ACMovement`, `ACCombat`, `ACEconomy` | 0,7 | **Não** - mitigar + sinalizar + coletar |
| **N3** | Violação impossível para cliente legítimo | Ação que um cliente íntegro não consegue produzir, com contexto completo: ex. dano com vítima fora de alcance **e** `ModTable` acima do teto **e** sem evento de tiro correspondente; venda de joia sem assalto ativo; escrita em `PlayerData` fora do dono da sessão | Correlação de 1-2 invariantes de servidor | 0,9 | **Sim** - kick + bundle obrigatório |
| **N4** | N3 corroborado | N3 repetido em sessões distintas, ou N3 + segunda fonte independente (advisory N0 não conta sozinho; N1/N2 de outro domínio conta) | Correlação multi-domínio | 0,97 | **Sim** - ban temporário (1-7 dias) |
| **N5** | Revisão humana | N4 com bundle revisado por admin, histórico consultado e justificativa escrita | Admin | 1,0 | **Sim** - ban permanente ou ação manual |

Regras de composição:
- **N0 nunca sobe para N3 por acumulação.** Vários sinais client-side continuam advisory.
- **N1 repetido** vira N2 apenas se a mesma regra reincidir com os mesmos argumentos anômalos e o cliente legítimo não tiver caminho documentado para aquilo.
- **Um N3 isolado** pode gerar kick, nunca ban. Ban exige N4.
- **Janela de correlação:** 30 dias entre sessões para reincidência (valor inicial; calibrável).
- **Conta alternativa:** N4 em uma conta pode ser aplicado à alt apenas via `BanAsync` com `ExcludeAltAccounts = false` - e a decisão humana revisa.
- **Honeypot** só vale N3 se estiver **provado** que nenhum caminho legítimo o dispara. `Refil` e `Breach` hoje são disparados pela HUD legítima - portanto valem N0 até a correção (ver AM-16).

## Escada de ações

| Ação | Código | Consequência | Quem executa | Reversível | Duração |
|------|--------|--------------|--------------|-----------|---------|
| **Registrar** | T0 | Evento no log de segurança | Sistema | n/a | 30 dias de retenção |
| **Mitigar** | T1 | Cancelar a ação, clamp, reaplicar estado, liberar alvo, fechar porta | Sistema | n/a | imediato |
| **Sinalizar** | T2 | Flag de sessão + bundle de evidência; recurso sensível bloqueado (ex.: dano do jogador entra em "modo validado") | Sistema | Sim (expira) | até fim da sessão |
| **Expulsar** | T3 | `Kick` com mensagem genérica; bundle persistido antes | Sistema | Sim | imediato |
| **Banir temporariamente** | T4 | `Players:BanAsync` com `Duration` 1-7 dias, motivo público genérico, privado = ID do bundle | Sistema (N4) ou admin | Sim (admin pode revogar) | 1-7 dias |
| **Banir permanentemente** | T5 | `BanAsync` `Duration = -1` ou HD Admin banland | **Somente admin**, após revisão | Sim (admin) | permanente |

Mensagens:
- Kick: `"Sua sessão foi encerrada por atividade inconsistente. Código: <código curto>."` - sem dizer qual regra.
- Ban público (máx. 400 caracteres): `"Banido por uso de software não autorizado. Apelação: <canal>."`
- Motivo privado: ID do bundle + resumo técnico, nunca segredo.

## Matriz: ameaça → evidência → ação padrão

| Domínio / ameaça | Regra de exemplo | Nível mínimo | Ação padrão | Escalonamento | Aprovação |
|------------------|------------------|--------------|-------------|---------------|-----------|
| Dano forjado (AM-01/02) | `COMBAT_DMG_NO_LOS`, `COMBAT_MODTABLE_OVER`, `COMBAT_VICTIM_OUT_OF_RANGE` | N2 mitigar; N3 se 2 invariantes | T1 + T2; N3 = T3 | N4 = T4 | Auto até T4 |
| Cadência/ammo (AM-15) | `COMBAT_FIRE_RATE` | N2 | T1 | N3 = T3 | Auto |
| Portas (AM-05) | `WORLD_DOOR_NOT_OWNED`, `WORLD_DOOR_DISTANCE` | N1 | T1 | N3 = T3 | Auto |
| Segurar (AM-06) | `WORLD_GRAB_NO_TOOL`, `WORLD_GRAB_DISTANCE`, `WORLD_GRAB_RANK` | N1 | T1 (soltar) | N3 = T3 | Auto |
| Heist hack (AM-07) | `HEIST_HACK_WITHOUT_STATE`, `HEIST_HACK_TIMEOUT` | N3 após correção | T1 | N4 = T4 | Auto |
| Movimento (AM-08) | `MOV_SPEED`, `MOV_TELEPORT`, `MOV_FLY_SUSPECT` | N2 | T1 (rubber-band) | Só N4 com 3+ sessões = T4 | **Humano sempre** |
| Prisão (AM-09) | `PRISON_TARGET_MODEL`, `PRISON_DISTANCE`, `PRISON_RANK` | N1 | T1 | N3 = T3 | Auto |
| Economia (AM-03/04) | `ECON_GRANT_NO_SOURCE`, `ECON_RACE_SUSPECT`, `ECON_NEGATIVE` | N2 | T1 (segurar transação) + T2 | N4 = T4 após revisão | **Humano sempre** |
| Código `DEVTEST` (AM-03) | `ECON_DEV_CODE` | N3 | Remover código + auditoria de saldo | Repetir após correção = N4 | **Humano** decide ban |
| Admin (AM-12) | `ADMIN_COMMAND_SENSITIVE`, `ADMIN_BAN_WITHOUT_EVIDENCE` | n/a | Registrar tudo | Revogar poder manualmente | **Humano** |
| Patente externa (AM-14) | `RANK_UNKNOWN_FAIL_OPEN` | N1 | T1 (negar a permissão) | - | Auto |
| Honeypot (AM-16) | `HONEYPOT_REFIL`, `HONEYPOT_BREACH` | N0 até corrigir | T0 | Depois: N3 | Humano |
| Relay de efeitos (AM-17/25) | `RELAY_VICTIM_SPOOF`, `RELAY_RATE`, `RELAY_INSTANCE` | N1 | T1 | N3 = T3 | Auto |
| Respawn (AM-18) | `MENU_RESPAWN_RATE` | N1 | T1 | N3 = T3 | Auto |
| Granada (AM-19) | `GRENADE_RANGE`, `GRENADE_POWER` | N1 | T1 | N3 = T3 | Auto |
| Equip (AM-20) | `EQUIP_SETTINGS_SCHEMA` | N1 | T1 | N3 = T3 | Auto |
| Cliente advisory (AM-13/22/26) | `CLIENT_EXECUTOR`, `CLIENT_GUI`, `CLIENT_SPEED` | N0 | T0 | Nunca sobe sozinho | - |
| DataStore / duplicação (AM-04) | `DATA_WRITE_CONFLICT`, `DATA_UNEXPLAINED_DELTA` | N2 | T2 (lock de economia) | N4 = T4 | **Humano** |

## O que NUNCA pune automaticamente

1. Sinal de cliente isolado (N0) - executor, GUI, velocidade local.
2. Movimento isolado - lag, celular, física do Roblox, teleporte legítimo de sistema.
3. `NaN`/`inf` isolado - pode ser bug do próprio cliente legítimo.
4. Honeypot com caminho legítimo documentado (`Refil`, `Breach` enquanto existirem).
5. Erro de script no servidor causado por argumento malformado - isso é bug a corrigir, não prova de má-fé.
6. Comando administrativo legítimo (speed, freeze, bring) executado por admin autorizado.
7. Jogador que apenas recebeu uma Tool de prisão/armário por fluxo do servidor.
8. Qualquer ação baseada em nome, avatar, time ou patente apenas.
9. Discord/webhook: nunca punir jogador por conteúdo de webhook que ele não controla.
10. Desconexão, crash ou rejoin - jamais tratar saída como fuga (a prisão já faz isso de forma punitiva: 5 min fixos por fuga, ver [[Prisão]] - é regra de jogo, não anti-cheat, mas precisa ser distinguida).

## Catálogo de falsos positivos (específico deste jogo)

| Fonte | Regra afetada | Sintoma | Mitigação |
|-------|---------------|---------|-----------|
| Latência alta / ping variável | `MOV_SPEED`, `MOV_TELEPORT`, `COMBAT_VICTIM_OUT_OF_RANGE` | Posição "salta" e volta; dano em alvo que se moveu | Tolerância = função do ping do jogador; usar média de N amostras, não 1 |
| Celular / framerate baixo | `MOV_SPEED`, input | Input atrasado, movimento errático | Tolerância por plataforma (via `EnviarDevice`, que já existe), nunca punir por isso |
| Física do Roblox / fling | `MOV_TELEPORT`, `COMBAT` | Jogador arremessado por outro, colisão | Ignorar se houve colisão/explosão recente; server-side check |
| ACS cria `BodyGyro`/`BodyVelocity` legítimos (animações, ragdoll, postura) | `CLIENT_FLY` legado | `Eventos.Ok` dispara | Detector deve ignorar os body movers do próprio ACS; hoje não ignora (M-17) |
| Ferramenta de RP (`Segurar`, `Prisão`, `Drag`) | `WORLD_GRAB_*` | Agente legítimo usa a ferramenta | Validar posse da Tool + rank + distância, não proibir a ação |
| Admin dá speed/jump/freeze | `MOV_SPEED` | Movimento fora do padrão | Flag de servidor `AdminGrant` enquanto o efeito durar |
| Heist inativo / prompt noutro lugar | `HEIST_*` | Jogador dispara remote sem UI | Só punir se a UI legítima também puder ser acionada; senão é bug |
| DataStore falhando | `DATA_*` | Leitura vazia interpretada como adulteração | Falha de leitura = "não carregado", nunca "vazio suspeito" |
| Rejoin rápido / soft shutdown | `DATA_WRITE_CONFLICT` | Dois servidores com a mesma chave | Session lock por servidor; não punir, só bloquear escrita |
| Jogador com deficiência / controle adaptativo | `MOV_*`, `COMBAT_FIRE_RATE` | Cadência atípica | Nunca banir por cadência; usar só mitigação |
| Estúdio / servidor privado de teste | Todas | Admins testando | Isenção explícita por lugar/flag de servidor |

## Fluxo de revisão por admin

```mermaid
sequenceDiagram
  participant S as AntiCheat (servidor)
  participant E as EvidenceStore
  participant Q as ReviewQueue
  participant A as Admin (HD Admin / AdminService)
  participant J as Jogador (recurso)

  S->>S: regra dispara (N3/N4)
  S->>E: persistir bundle (UpdateAsync) ANTES de agir
  alt persistencia falhou
    S->>S: mitigar, NAO banir, logar erro
  else bundle gravado
    S->>S: executar T3/T4 (kick/ban temporario)
    S->>Q: enfileirar bundle + acao
    A->>Q: revisar (timeline, regra, versao de config)
    alt confirma
      A->>A: manter/estender (N5) ou aplicar ban permanente
    else falso positivo
      A->>A: revogar ban, restaurar se preciso
      A->>S: desligar/recalibrar regra
    end
  end
  J->>A: recurso (canal a definir)
  A->>E: consultar bundle e historico
  A-->>J: decisao
```

Regras do fluxo:
- **Persistir antes de punir:** se o bundle não puder ser gravado, o ban **não** acontece (kick/mitigação pode).
- **Prazo de revisão:** 48 horas para ban temporário; expira sozinho se ninguém revisar.
- **Recurso:** canal a definir (Discord/forms). O admin consulta o histórico do jogador e o bundle, nunca só o relato.
- **Reverter:** ban via `BanAsync` é revogado com `UnbanAsync` (a confirmar disponibilidade na API atual); HD Admin via banland; `_G.TempBannedPlayers` só dura a sessão.
- **Restaurar dados:** se houve perda/duplicação, o admin aplica o valor do último snapshot íntegro (ver [[Arquitetura do Anti-Cheat]] - ledger/snapshot). Sem snapshot, não há restauração confiável: documentar e compensar manualmente.
- **Calibração:** decisão de falso positivo obriga a ajustar regra + threshold e registrar no histórico da regra.

## Bundle de evidência (conteúdo mínimo)

- ID do bundle (GUID), data/hora, servidor (JobId), versão do config e hash dos módulos do anti-cheat.
- Jogador: UserId, nome de exibição, conta criada em (se disponível), plataforma informada.
- Regra(s) que dispararam, nível de evidência calculado, score e por quê.
- Timeline da sessão: últimos ~128 eventos relevantes (entrada, mitigação, dano, remotes, movimento amostrado), com tempo relativo.
- Fatos objetivos: instâncias por `FullName` + classe, valores numéricos, contagens, hashes - **nunca** segredos, senhas, webhook, conteúdo de chat.
- Ação tomada, quem executou, estado (aplicada/revogada).
- Campos de revisão: admin, decisão, motivo, data.

Formato e limites estão em [[Arquitetura do Anti-Cheat]] (`SecurityEvent`).

## Retenção, privacidade e acesso

- Eventos de sessão: memória do servidor; bundles persistidos: **30 dias** (proposta inicial) e depois apagados ou anonimizados.
- Acesso ao EvidenceStore: administradores autorizados (3 IDs + dono). Toda consulta é logada.
- Nada de conteúdo de chat, nome real, e-mail ou dado fora da plataforma.
- Webhooks/segredos nunca aparecem em bundle (redigir `<segredo>`).
- Dados enviados a Discord: mínimo necessário (UserId, regra, ação), sem PII além do nome Roblox, e idealmente substituídos por um canal interno autenticado.

## Comunicação e dissuasão

- O jogador punido vê mensagem genérica + código curto.
- O público não vê detalhes; a documentação interna fica no vault.
- Não anunciar limiares; anunciar **que existe** validação de servidor e auditoria.
- Demoras entre detecção e ação podem ser aplicadas em lote para impedir bissecção de regras.

## Governança

- Versão da política com data; mudanças exigem aprovação do coordenador/dono.
- Toda regra tem: ID, dono, nível mínimo, ação, limite, taxa de FP observada, estado (sombra/ativa/desligada).
- Revisão periódica mensal com métricas de [[Logs e Auditoria]].

## Exemplos aplicados

**Exemplo 1 - dano forjado.** Jogador A acerta B a 300 studs com `ModTable.DamageMod = 50`. `ACCombat` recalcula alcance/LOS no servidor (N2 → mitiga, dano cai para o válido ou 0). A repete 5 vezes em 10 s com `Damage` sem `Atirar` correspondente e `WeaponData` adulterado (2 invariantes = N3) → kick, bundle. Reincide noutra sessão → N4 → ban de 3 dias. Bundle mostra tudo; admin confirma ou absolve.

**Exemplo 2 - `DEVTEST`.** Jogador resgata o código. Isso é N3 pela regra `ECON_DEV_CODE` (código de teste não deveria existir). Ação: remover o saldo (auditoria) + registrar; ban só depois de revisão humana, porque o jogador pode ter descoberto o código sem entender (e a culpa original é do desenvolvedor que o deixou exposto). Após remover o código, repetir a exploração em outro servidor é N4.

**Exemplo 3 - movimento.** Jogador em celular com ping 200 ms aparece 40 studs à frente por 1 amostra. `ACMovement` N2: corrige a posição (rubber-band) e loga, sem punir. Se em 3 sessões a velocidade horizontal média estourar o teto em > 2× por > 30 s, N4, mas ban **somente** com revisão humana e depois de o servidor realmente ser autoridade de movimento.

## Dependências
- **Documentos consumidos:** [[Modelo de Ameaças]] · [[Arquitetura do Anti-Cheat]] · [[Administração]] · [[DataStores]] · [[Prisão]].

## Integrações
- **Sistemas relacionados:** `AdminService` (executor humano), HD Admin (revisão/banland), `Players:BanAsync` (ban nativo), DataStores (bundle), webhooks (notificação - redigida).
- **O que acontece se a dependência falhar:** BanAsync indisponível → kick + registro + fila para banir depois; EvidenceStore indisponível → não banir; HD Admin indisponível → revisão pelo AdminService/chat.

## Estado
Proposta aprovada tecnicamente na equipe, pendente de calibração em modo sombra. Os limiares (N, janelas, durações, retenção) são pontos de partida, não verdades.

## Rastreabilidade
- [[Vulnerabilidades Potenciais]] → C-01..C-03, A-01..A-06, M-01..M-18, B-01..B-10.
- [[Administração]] → `AdminService` (`ADMIN_IDS`, `BanAsync`), `CDA Revision AC`, HD Admin.
- [[DataStores]] → riscos 1-11.
- [[ACS - Servidor]] → limitações 1-13.

## Links
[[Modelo de Ameaças]] · [[Arquitetura do Anti-Cheat]] · [[Manual da Equipe]] · [[Vulnerabilidades Potenciais]] · [[Administração]] · [[DataStores]] · [[Prisão]] · [[Home]]
