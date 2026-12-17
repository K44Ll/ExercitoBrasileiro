---
tags: [eb-evolution, baseline, documentacao, vault]
status: concluido
data: 2026-12-16
autor: Diogo Martins
equipe: 10 - Documentação e Vault
---

# Baseline Documental e Estado do Git

Fotografia do vault e do repositório no início da OPERAÇÃO EB EVOLUTION, com as divergências entre documentação e DataModel real. Serve de referência para todas as equipes: qualquer número citado em documentos novos deve ser comparado com esta base.

- **Studio:** `f4086611-5482-4136-b54c-4a6a44edff81` · placeId `121821352024962` · universeId `10150560129` · modo **Edit** · memória do servidor 607 MB.
- **Método:** leitura de arquivos + consultas puras (`execute_luau` somente leitura) no DataModel. Nada foi alterado no jogo.
- **Data da medição:** 2026-12-16.

## 1. Inventário do vault

Inventário no início da baseline (antes deste documento): 151 arquivos no total - **129 documentos Markdown** (17.559 linhas), 1 script de apoio (`.lua`) e 21 arquivos de configuração do Obsidian (`.obsidian/`, plugins brain-graph, galaxy-view e local-rest-api, tema Geode Black Opal).

| Pasta | Documentos | Estado |
|---|---|---|
| `00 - Índice` | 3 | Home, Mapa do Projeto, Glossário - base consolidada, mas Mapa/Home desatualizados (ver §3) |
| `01 - Arquitetura` | 5 + 3 diagramas | Consolidado (visão geral, inicialização, dependências, fluxo, cliente/servidor) |
| `02 - Sistemas` | 24 + 8 anti-cheat | Consolidado; anti-cheat tem manual próprio e é a área mais formalizada |
| `03 - Gameplay` | 4 + 1 mecânica | Consolidado |
| `04 - Comunicação` | 4 | Consolidado (RemoteEvents/Functions, protocolos, eventos internos) |
| `05 - Dados e Persistência` | 3 | Consolidado |
| `06 - Interface` | 6 | Parcialmente desatualizado: o redesign de UI mexe nesta área |
| `07 - Performance` | 3 | Consolidado como diagnóstico inicial |
| `08 - Segurança` | 3 | Consolidado; sobrepõe-se ao anti-cheat |
| `09 - Código` | 1 | Catálogo de Arquivos - desatualizado em contagem (ver §3) |
| `10 - Problemas e Pendências` | 3 | Consolidado; itens migrados para Riscos Aceitos |
| `11 - Relatórios` | 4 | Consolidado (auditoria, cobertura, runtime, limitações) |
| `12 - Revisão` | 4 + Rodada 1 (15) + Rodada 2 (15) + Rodada Final (11) | **Consolidado** em `Estado Final da Revisão` e `Riscos Aceitos`; Rodada Final incompleta (11 de 15 relatórios) |
| `13 - Redesign de UI` | 7 | **Em andamento**: rodada 1 (inventário), rodada 2 (arquitetura), rodada 3 (redesign por GUI) e QA baseline concluídos; falta validação final |
| `14 - EB Evolution` | 1 no início; 2 agora | **Novo**: só havia o Brief antes deste documento |
| `Templates` | 1 | Brief de Análise - útil, porém com números de 170 scripts defasados |

Observações de estrutura:
- `12 - Revisão/Rodada Final` não tem os relatórios 11-14 (Mapa, Assets, Iluminação/VFX, Importação) que existem nas Rodadas 1 e 2; `13 - Redesign de UI` não tem documento `04`. Lacunas numéricas existem e devem ser explicadas pelo coordenador, não preenchidas por conta própria.
- Frontmatter: **120 de 129** documentos têm YAML. Os 9 sem frontmatter são `Home`, `Mapa do Projeto`, `Manual da Equipe`, `Equipe de Revisão`, `Manual da Revisão`, `01 - Pesquisa e Diretrizes`, `Brief do Redesign`, `Brief da Operacao` e `Templates/Brief de Análise`.
- Status usados no frontmatter (vocabulário inconsistente): `analisado` (58), `concluido` (43), `parcial` (10), `projeto` (4), `rodada-1/2/3` (3), `baseline-concluido` (1), `concluído (somente leitura)` (1), sem frontmatter (9).
- 42 documentos usam diagramas Mermaid.
- Links: 13 ocorrências de links `[[...]]` sem destino resolvível (10 alvos únicos): 3 são placeholders do template (`Nome do Documento`, `Documento Relacionado 1/2`), 3 são falsos positivos de trechos de código e 4 são reais: `[[Rodada 1/08 - Rede - Rodrigo Pinheiro]]` e `[[Rodada 2/08 - Rede - Rodrigo Pinheiro]]` (caminho parcial não resolve a partir da raiz do vault), `[[Data Stores]]` (o documento é `DataStores`) e `[[Segurança]]` (é pasta, não nota).

```mermaid
flowchart LR
    A["00-11 Base técnica"] --> B["12 Revisão"]
    B --> C["12 Rodada Final + Riscos Aceitos"]
    C --> D["13 Redesign de UI"]
    D --> E["14 EB Evolution"]
    E --> F["Baseline (este doc)"]
    F --> G["Equipes 1-12"]
    G --> H["Novos docs por operação"]
    H --> B
```

## 2. Estado do Git

Repositório `C:\Users\Dell\ExercitoBrasileiro` (é um repositório Git válido, embora o cabeçalho do ambiente o tenha reportado como "não é repo" - a checagem via shell confirma o contrário).

| Item | Valor |
|---|---|
| Branch | `main`, sincronizada com `origin/main` (nada à frente/atrás) |
| Último commit | `d9d4080` · 2026-12-16 21:30:37 -0300 · "Encerramento do goal: aceite final do dono (remotes em sombra) e critério de saída concluído" |
| Remoto | `K44Ll/ExercitoBrasileiro` (privado) |

Modificações não commitadas:
- `game-source/ReplicatedStorage/UITheme.lua` (modificado)
- `vault/.obsidian/graph.json`, `vault/.obsidian/plugins/brain-graph/layout.json`, `vault/.obsidian/workspace.json` (modificados - são estado local do Obsidian, não documentação)
- `game-source/ReplicatedStorage/UIComponents.lua` (novo, não versionado)
- `vault/13 - Redesign de UI/` (inteira não versionada)
- `vault/14 - EB Evolution/` (inteira não versionada, incluindo este documento)

Consequência: o trabalho do redesign de UI e da EB Evolution **não está no Git**. Quem depender do histórico do repositório não verá esses documentos. `.gitignore` cobre apenas `.agents/`, `.serena/` e `*.log`, então não há motivo técnico para essas pastas ficarem de fora - é apenas falta de commit. (O commit é decisão do coordenador; esta equipe não faz git.)

## 3. Divergências documentação × código real

### 3.1 Mapa do Projeto × DataModel medido hoje

| Métrica | Documentado | Real (2026-12-16) | Δ |
|---|---|---|---|
| Descendentes do DataModel | 44.314 | 43.642 | −672 |
| Scripts + LocalScripts | 170 | 172 (92 + 80) | +2 |
| ModuleScripts | 137 | 154 | +17 |
| Containers Luau totais | 307 | 326 | +19 |
| BaseParts no Workspace | 23.745 | 23.812 | +67 |
| BaseParts não ancoradas | 42 | 40 | −2 |
| RemoteEvents | 47 | 47 | 0 |
| RemoteFunctions | 4 | 4 | 0 |
| UnreliableRemoteEvents | 0 | 0 | 0 |
| BindableEvents / BindableFunctions | 4 / 1 | 4 / 1 | 0 |
| Máximo de jogadores | 60 | 60 | 0 |
| StreamingEnabled | true | true | 0 |

Scripts por serviço (documentado → real): Workspace 89 → 89 · ServerScriptService 26 → **27** · StarterPlayer 20 → **21** · StarterGui 19 → 19 · ReplicatedStorage 13 → 13 · StarterPack 2 → 2 · ServerStorage 1 → 1.

Times conferem exatamente (8): `[C] Civil`, `[PR] Praças`, `[OF] Oficiais`, `[GD] Graduados`, `[BAC] Comandos`, `[FE] Forças Especiais`, `[CIE] Centro de Inteligência do Exército`, `[PE] Polícia do Exército`.

Leitura: a malha de remotes está estável (51 remotes, igual ao inventário da revisão final), mas o **código cresceu** (19 containers Luau, 17 ModuleScripts) desde a revisão - coerente com o redesign de UI (`UITheme.lua`/`UIComponents.lua`). O Mapa do Projeto foi medido antes desse crescimento e precisa de nova medição ao final da operação.

### 3.2 Estado Final da Revisão / Riscos Aceitos

- **Playtests:** o texto diz "6 playtests" duas vezes, mas a tabela lista **7** linhas (a #7, de remanescentes). Divergência interna.
- **Compilação:** "307/307 scripts compilam" é um retrato da revisão; hoje há 326 containers Luau. O número não é falso, apenas vencido - deve ser revalidado, não citado como atual.
- **Agentes:** o Brief desta operação fala em 28 agentes / 12 equipes; o Estado Final fala em 30 mobilizados nas missões anteriores. São missões diferentes; não há conflito, mas os números não devem ser misturados.
- **`Registro-de-Remotes`:** citado em Riscos Aceitos, mas **não existe no vault** - vive em `game-source/AntiCheat/docs/Registro-de-Remotes.md`. Links entre vault e `game-source` devem ser textuais (caminho), não `[[...]]`.
- **Riscos Aceitos** continua válido: webhook e API de patentes mantidos, bases duplicadas mantidas, sem portas (ACS PvP), remotes em sombra. A decisão de encerramento é de 2026-12-16, o mesmo dia desta baseline.

### 3.3 Outras divergências pontuais

| Onde | Diz | Realidade |
|---|---|---|
| `Home.md` (linha 10) | "Catálogo de Arquivos - inventário dos 170 scripts" | 172 Scripts/LocalScripts e 326 containers Luau |
| `Templates/Brief de Análise.md` (linha 79) | "Inventário de scripts do jogo (170 no total)" | idem |
| `README.md` | "Este repositório contém apenas documentação" | `game-source/` (193 arquivos rastreados) e `assets-3d/` (8 `.glb`) também estão versionados |
| `13 - Redesign de UI/Brief do Redesign.md` | Equipe "exatamente 5 agentes" (Marcela, Heitor, Luna, Rafael, Camila) | O roster atual da operação tem 4 na Equipe 6 (Marcela, Heitor, Luna, Rafael) e Camila na Equipe 11 |
| `06 - Interface` / `13 - Redesign` | HUD/menus pré-redesign | O redesign já alterou `UITheme`/`UIComponents`; os docs de interface ainda descrevem o estado antigo |

## 4. Convenção para manter o vault sincronizado

Regras que todas as equipes devem seguir ao escrever documentação. O objetivo é que o vault continue navegável e comparável com o código.

### 4.1 Pastas por operação
- A base técnica fica nas pastas `00` a `13`. Cada nova operação ganha **uma pasta numerada própria** (`14 - EB Evolution`, depois `15 - ...`), nunca documentos espalhados nas pastas antigas.
- Dentro da operação, documentos são numerados na ordem do plano (`01`, `02`, ...). Lacunas numéricas são permitidas, mas o coordenador deve saber a que correspondem.
- Não crie subpastas novas dentro de `00-13` sem combinar com a Equipe 10; exceções existentes: `01/Diagramas`, `02/Anti-Cheat`, `03/Mecânicas`, `12/Rodada 1|2|Final`.

### 4.2 Nomes de arquivo
- Padrão: `NN - Título.md` (dois dígitos, espaço, hífen, título em português, acentos mantidos como nos nomes existentes).
- Documentos de referência únicos (Brief, Home, Mapa) podem não ter número.
- Não inclua datas no nome, a menos que seja um retrato histórico intencional; use o frontmatter `data`.
- Um conceito, um documento. Se a informação já existe em outro documento, atualize-o ou linke para ele em vez de duplicar.

### 4.3 Frontmatter
Mínimo recomendado:

```yaml
---
tags: [eb-evolution, <area>]
status: analisado   # analisado | parcial | desconhecido | concluido
data: 2026-12-16
autor: <Nome>
equipe: <número - nome>
---
```

- Use o vocabulário fechado `analisado | parcial | desconhecido | concluido`. Não invente valores como `rodada-1` ou `baseline-concluido` (existem hoje, mas são legado a normalizar).
- `data` é a data da medição/escrita; se um número foi medido no Studio, diga também o método no corpo.
- Nunca escreva segredos, chaves ou webhooks.

### 4.4 Links `[[...]]`
- Use `[[Nome do Documento]]` sem pasta e sem `.md` quando o nome-base é único.
- Se houver homônimos (ex.: `12 - Revisão/Rodada 1/08 - Rede - Rodrigo Pinheiro` e `Rodada 2/...`), use o caminho a partir da raiz do vault: `[[12 - Revisão/Rodada 1/08 - Rede - Rodrigo Pinheiro]]`.
- Todo documento termina com `## Links` apontando para documentos relacionados (o template já faz isso).
- Referências a código e a arquivos fora do vault usam caminho em crase: `ServerScriptService.ACS_Server`, `game-source/AntiCheat/docs/Registro-de-Remotes.md`.
- Antes de criar um link, confirme que o destino existe; links para pastas (`[[Segurança]]`) não navegam para uma nota.

### 4.5 Diagramas Mermaid
- Use blocos ````mermaid```` para fluxo, sequência, dependência e estado; prefira Mermaid a imagem.
- Mantenha rótulos em português e sem caracteres que quebram o parser (evite `[]`, `()`, `:` dentro de rótulos sem aspas - use `A["rótulo"]`).
- Diagramas pequenos ficam no próprio documento; diagramas estruturais grandes ficam em `01 - Arquitetura/Diagramas`.

### 4.6 Evidência e números
- Toda afirmação técnica cita caminho do script/instância e, quando houver mudança, o teste ou medição correspondente.
- Contagens do DataModel mudam: sempre registre **data + método** e, se divergir do Mapa do Projeto, aponte a divergência em vez de corrigir silenciosamente o documento.
- Distinga sempre **confirmado**, **inferido** e **desconhecido**.
- Não sobrescreva documento de outra equipe: corrija o seu ou proponha a correção ao dono do documento.

## Links

[[Brief da Operacao]] · [[Home]] · [[Mapa do Projeto]] · [[Estado Final da Revisão]] · [[Riscos Aceitos]] · [[Brief do Redesign]] · [[Glossário]]
