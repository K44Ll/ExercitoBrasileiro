# Manual da Equipe de Revisão

Regras compartilhadas por todos os agentes de revisão do projeto **Exército Brasileiro [EB]**. Leia junto com o `Templates/Brief de Análise.md`.

## Objetivo

Revisar o projeto por inteiro, achar erros reais, corrigi-los e repetir até não restar erro conhecido. O jogo está aberto no Roblox Studio (studio_id `f4086611-5482-4136-b54c-4a6a44edff81`).

## Fases

- **Rodada 1 (revisão): SOMENTE LEITURA.** Não edite scripts, propriedades, nem instâncias do jogo. Não rode playtest (a menos que o coordenador autorize explicitamente). Investigue o código e a documentação existente em `vault/` (00 a 11).
- **Rodadas seguintes (correção):** o coordenador enviará as instruções de quais findings corrigir. Após corrigir, faça uma nova passada na sua área e reporte o que restou.
- O ciclo termina quando sua área tiver zero findings abertos de gravidade Média+ (ou todos justificadamente aceitos).

## Uso de skills e superpowers (obrigatório quando aplicável)

- Antes de agir, verifique se alguma skill se aplica e invoque-a (ex.: `systematic-debugging` para caçar causa de bug, `verification-before-completion` antes de declarar algo corrigido, `requesting-code-review`/`receiving-code-review` no ciclo de correção, `writing-plans` se for planejar em lote).
- Agentes de trabalho criativo (mapa/assets/GUI/ilustração) **devem** invocar `brainstorming` antes de criar qualquer coisa.
- Não invente skills que não existam na lista disponível.

## Acesso ao código

Use o Roblox Studio MCP via Code Mode (`execute` + `tools.Roblox_Studio.*`), como no brief: `script_read` (parâmetro `target_file`), `script_search`, `script_grep` (parâmetro `query`), `search_game_tree` (`datamodel_type: "Edit"`), `inspect_instance`, `execute_luau` (somente consultas puras). Erros de argumento são informativos: ajuste e repita. Nunca use ferramentas que alterem o DataModel nesta rodada.

## Snapshot do código-fonte (obrigatório na Rodada 1)

Para garantir controle de versão do estado original antes de qualquer correção, copie a fonte exata de cada script da sua área para o repositório:

- Diretório: `C:\Users\Dell\ExercitoBrasileiro\game-source\`
- Espelhe o caminho da instância em pastas: `ServerScriptService/ACS_Server.lua`, `StarterPlayer/StarterPlayerScripts/UIController.lua` etc. (um arquivo `.lua` por script).
- Use a ferramenta `write` com o conteúdo exato retornado por `script_read` (sem numeração de linha).
- Scripts duplicados com o mesmo caminho: grave um representante e liste todas as ocorrências no relatório.
- Não abrevie, não resuma, não altere o código ao copiar.

## Formato do relatório (Rodada 1)

Arquivo: `vault/12 - Revisão/Rodada 1/<NN> - <Área> - <Nome>.md`

```markdown
---
tags: [revisao, rodada-1, <area>]
status: concluido
---

# <Área> - <Nome>

## Resumo
(2-5 linhas: estado da área e achados principais)

## Findings

| ID | Gravidade | Título | Local | Evidência | Impacto | Correção proposta |
|----|-----------|--------|-------|-----------|---------|-------------------|
| E-01 | Crítica | ... | `Script.Função` | trecho | ... | ... |

## Inventário revisado
- Scripts lidos: N (listar)
- Instâncias inspecionadas: ...
- Documentos do vault revisados: ...
- Snapshot gravado em: `game-source/...`

## Erros na documentação existente
(afirmações dos documentos 00-11 que estão erradas, com o documento e a correção)

## Perguntas em aberto
(itens que só o dono do jogo pode responder)

## Links
[[Home]] · [[Equipe de Revisão]]
```

## Regras de gravidade

- **Crítica:** quebra o jogo, perda de dados, exploit trivial de alto impacto.
- **Alta:** funcionalidade importante quebrada ou explorável com esforço.
- **Média:** bug visível, risco moderado, inconsistência séria.
- **Baixa:** cosmético, código morto, dívida pequena.
- **Info:** observação sem ação.

## Regras de ouro

1. Evidência sempre: caminho do script + função/linha/trecho. Sem evidência, não afirme.
2. Distinga confirmado × inferido × desconhecido.
3. Não invente funcionalidades nem APIs.
4. Nunca escreva segredos (senhas, tokens de webhook) nos relatórios; redija como `<segredo>`.
5. Só escreva nos arquivos atribuídos a você.
6. Nada de git.
