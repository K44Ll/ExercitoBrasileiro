# Checklist de Integração - AntiCheat no Studio

Passo a passo para o coordenador inserir os módulos no jogo **Exército Brasileiro [EB]**, em modo
sombra e sem alterar nenhum sistema existente. Rodada de integração: somente inserção; enforcement
fica para depois da calibração.

Referências: `docs/API-Contratos.md`, `docs/Testes-manuais-Sonia.md`,
`vault/02 - Sistemas/Anti-Cheat/Arquitetura do Anti-Cheat.md`.

---

## 1. Pré-requisitos

- [ ] Backup do lugar atual (File → Save a Copy) antes de qualquer inserção.
- [ ] Nenhum outro agente editando o Studio ao mesmo tempo.
- [ ] Fontes em staging conferidas: `game-source/AntiCheat/src/*.lua`.
- [ ] Testes verdes na máquina de desenvolvimento:
  `& "C:\Users\Dell\.local\bin\lune.exe" run tests\bootstrap_test.luau` (em `game-source/AntiCheat`).

## 2. Estrutura a criar no Studio

```
ServerScriptService
└─ AntiCheat                      (Folder)
   ├─ ACBootstrap                 (Script, RunContext = Server)
   └─ src                         (Folder)
      ├─ ACConfig                  (ModuleScript)
      ├─ ACEvidence               (ModuleScript)
      ├─ ACEventBus               (ModuleScript)
      ├─ ACValidate               (ModuleScript)
      ├─ ACRateLimiter            (ModuleScript)
      ├─ ACRemoteGuard            (ModuleScript)
      ├─ ACGrants                 (ModuleScript)
      ├─ ACMovement               (ModuleScript)
      └─ ACDecisionEngine         (ModuleScript)
```

| Caminho no Studio | Classe | Server-only? | Fonte em staging |
|---|---|---|---|
| `ServerScriptService.AntiCheat` | Folder | Sim | - |
| `...AntiCheat.ACBootstrap` | Script (`RunContext = Server`) | Sim | `src/ACBootstrap.server.lua` |
| `...AntiCheat.src` | Folder | Sim | - |
| `...src.ACConfig` | ModuleScript | Sim | `src/ACConfig.lua` |
| `...src.ACEvidence` | ModuleScript | Sim | `src/ACEvidence.lua` |
| `...src.ACEventBus` | ModuleScript | Sim | `src/ACEventBus.lua` |
| `...src.ACValidate` | ModuleScript | Sim | `src/ACValidate.lua` |
| `...src.ACRateLimiter` | ModuleScript | Sim | `src/ACRateLimiter.lua` |
| `...src.ACRemoteGuard` | ModuleScript | Sim | `src/ACRemoteGuard.lua` |
| `...src.ACGrants` | ModuleScript | Sim | `src/ACGrants.lua` |
| `...src.ACMovement` | ModuleScript | Sim | `src/ACMovement.lua` |
| `...src.ACDecisionEngine` | ModuleScript | Sim | `src/ACDecisionEngine.lua` |

> **Server-only:** todos os módulos acima ficam em `ServerScriptService` e nunca devem ser copiados
> para `ReplicatedStorage`, `StarterPlayer` ou `StarterGui`. O único módulo de cliente previsto é o
> `ACClientAdvisory` (Bruno), que ainda não existe e não faz parte desta integração.

## 3. Inserção passo a passo

1. Abrir o lugar no Studio (modo Edit).
2. Em `ServerScriptService`, criar um `Folder` chamado exatamente **AntiCheat**.
3. Dentro dele, criar um `Folder` chamado exatamente **src**.
4. Para cada module da tabela acima: criar um `ModuleScript` com o **nome exato** e colar o conteúdo
   do arquivo correspondente, sem abreviar e sem alterar.
   - Os nomes importam: `ACRemoteGuard` faz `require` de `ACRateLimiter` irmão; `ACMovement` depende de
     `ACGrants`. Um nome errado vira `[AntiCheat] modulo ausente` no Output.
5. Criar em `AntiCheat` um `Script` chamado **ACBootstrap**:
   - colar `src/ACBootstrap.server.lua`;
   - confirmar `RunContext = Server` (padrão de Script em `ServerScriptService`);
   - deixar `Disabled = false`.
6. Não alterar remotes, scripts existentes, ACS, prisão, heist, admin ou HD Admin nesta rodada.
7. Salvar localmente. **Não publicar** sem autorização.

## 4. Ordem de require (já garantida pelo bootstrap)

| # | Módulo | Por quê |
|---|--------|---------|
| 1 | `ACConfig` | números, regras e limites de tudo |
| 2 | `ACEvidence` | formato de evento usado por guard/log |
| 3 | `ACEventBus` | sink dos eventos do guard e da decisão |
| 4 | `ACValidate` | validadores de schema do guard |
| 5 | `ACRateLimiter` | `ACRemoteGuard` faz require dele no load |
| 6 | `ACRemoteGuard` | portão de entrada; depende dos anteriores |
| 7 | `ACGrants` | concessões consumidas por `ACMovement` |
| 8 | `ACMovement` | autoridade de movimento; depende de grants |
| 9 | `ACDecisionEngine` | consome a config e os eventos do bus |

O bootstrap falha de forma isolada: se um módulo faltar, os demais continuam e o Output mostra
`[AntiCheat] modulo ausente: <nome>`.

## 5. O que verificar no Output (servidor)

Sequência saudável no primeiro start:

```
[AntiCheat] modulo carregado: ACConfig
[AntiCheat] modulo carregado: ACEvidence
[AntiCheat] modulo carregado: ACEventBus
[AntiCheat] modulo carregado: ACValidate
[AntiCheat] modulo carregado: ACRateLimiter
[AntiCheat] modulo carregado: ACRemoteGuard
[AntiCheat] modulo carregado: ACGrants
[AntiCheat] modulo carregado: ACMovement
[AntiCheat] modulo carregado: ACDecisionEngine
[AntiCheat] dependencias: config=true evidence=true bus=true validate=true limiter=true guard=true grants=true movement=true decision=true
[AntiCheat] movement authority em modo sombra
[AntiCheat] remote guard em observacao (registros por sistema ficam para a etapa de enforcement)
[AntiCheat] decision engine pronto (tiers nao punem: apenas veredito/encaminhamento)
[AntiCheat] bootstrap pronto: modo=shadow movement=true guard=true engine=true
```

- [ ] Todas as 9 linhas `modulo carregado` presentes.
- [ ] Nenhum `[AntiCheat] modulo ausente`, `falha ao carregar` ou `... falhou`.
- [ ] Nenhum stack trace com origem em `AntiCheat`.
- [ ] Nenhum jogador foi expulso ao entrar.
- [ ] Ao entrar um jogador, nenhuma linha de punição aparece (modo sombra).
- [ ] Ao fechar o servidor de teste: `[AntiCheat] shutdown: BindToClose` (eventos pendentes, se houver,
      aparecem apenas como contagem).

Avisos que **não** são desta integração (mas podem aparecer): erros do HD Admin, webhooks do ACS,
`CDA Revision AC` (ban quebrado) e `AntiCheatClient` legado. O bootstrap não mexe neles.

## 6. Teste de fumaça (após autorização de playtest)

1. Entrar com um jogador.
2. No Output do servidor, nenhum kick e nenhuma mudança de WalkSpeed visível (sombra).
3. Disparar um remote inválido de um cliente de teste (quando algum sistema estiver registrado no
   guard): esperar `[AntiCheat] [N1] ...` e, se o score passar de tier 2, uma linha
   `[AntiCheat] [decisao] ... (sombra: sem acao)`.
4. **Critério de aceite:** nenhuma punição, nenhum erro, e o jogador continua jogando normalmente.

> Nesta integração o guard não tem remotes registrados: ele sobe e fica pronto, mas ainda não observa
> nenhum remote. O registro por sistema é a próxima etapa (exige refatorar cada handler para ser
> dono do remote, começando pelos de maior risco: `Damage`, `DoorEvent`, `SegurarEvent`, `Heist_*`).

## 7. Reversão

Rollback granular, sem apagar código (flags no topo de `ACBootstrap`):

| Flag | Efeito |
|------|--------|
| `ENABLED = false` | bootstrap não faz nada |
| `ENABLE_MOVEMENT = false` | não inicia autoridade de movimento |
| `ENABLE_GUARD = false` | não cria/inicia o remote guard |
| `ENABLE_ENGINE = false` | não cria o motor de decisão |
| `ENFORCE = false` | modo sombra (obrigatório; não mudar nesta fase) |

Procedimento completo:

1. Parar o servidor de teste.
2. Desabilitar o `ACBootstrap` (propriedade `Disabled = true`) ou a flag desejada.
3. Se necessário, apagar a pasta `ServerScriptService.AntiCheat` inteira.
4. Republicar/reiniciar. Nada mais precisa ser desfeito: o bootstrap não altera remotes, scripts,
   DataStores, economia ou estado de jogador. Ele apenas conecta listeners e inicia módulos em
   memória.
5. Conferir no Output que não há mais linhas `[AntiCheat]`.

## 8. Limitações desta integração

1. `ACRemoteGuard` sobe em observação, mas **sem remotes registrados** - nenhuma interceptação real ainda.
2. `ACMovement` roda em `mode = "shadow"`: registra, não corrige posição.
3. Não há persistência de evidência nesta etapa (o `ACEvidenceStore` de auditoria pertence à Paula).
4. `ACClientAdvisory` (Bruno) ainda não existe; nenhum código vai para o cliente.
5. Nenhum handler existente (ACS, prisão, heist, admin) foi refatorado - isso é pré-requisito para o enforcement.
6. O bootstrap não cria punições e não contém chamadas de kick/ban.

## 9. Checklist final

- [ ] Pasta `AntiCheat` + `src` criadas em `ServerScriptService`.
- [ ] 9 ModuleScripts com nomes exatos.
- [ ] `ACBootstrap` como Script de servidor.
- [ ] Output conforme a seção 5.
- [ ] Nenhum kick/ban.
- [ ] Nada copiado para `ReplicatedStorage`.
- [ ] Reversão testada em servidor local (desabilitar o Script e ver o jogo seguir normal).
- [ ] Coordenador autorizou salvar/publicar.
