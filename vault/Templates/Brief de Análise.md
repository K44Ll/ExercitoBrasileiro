# Brief de Análise - Jogo "Exército Brasileiro [EB]"

Documento de coordenação para agentes de engenharia reversa. Leia inteiro antes de começar.

## Contexto

- O jogo está aberto no **Roblox Studio** (modo Edit). Não existe cópia do código em disco: o código-fonte vive no DataModel do Studio e deve ser lido via **Roblox Studio MCP**.
- `studio_id`: `f4086611-5482-4136-b54c-4a6a44edff81` (nome: Exército Brasileiro [EB], placeId 121821352024962).
- O vault Obsidian fica em `C:\Users\Dell\ExercitoBrasileiro\vault`.
- Você é um entre vários agentes analisando áreas diferentes em paralelo. **Fique estritamente dentro da sua área e dos seus arquivos de documentação.**

## Regras invioláveis

1. **Somente leitura no jogo.** Nunca chame ferramentas que alterem o DataModel (`multi_edit`, `save_place`, `start_stop_play`, `insert_asset`, `generate_*`, `open_plugin`, `user_mouse_input`, `user_keyboard_input`, `character_navigation`, `create_skill`, `edit_skill`, `submit_feedback`, `close_place`, `open_place`, `auto_setup_avatar`, etc.).
2. `execute_luau` só pode ser usado para **consultas puras** (ler propriedades, contar instâncias, montar resumos). Proibido escrever `.Parent`, `Destroy()`, atribuir propriedades, criar instâncias ou disparar remotes.
3. Não rode playtest. Não publique. Não salve.
4. Não edite arquivos fora dos documentos que lhe foram atribuídos. Nunca edite o projeto do jogo.
5. Não invente comportamento. Se não conseguiu verificar, escreva **Desconhecido** com a razão.
6. Só documente o que o código confirma; o que for dedução deve ser marcado como **inferido**.

## Como acessar o código (Roblox Studio MCP via Code Mode)

As ferramentas do Roblox Studio só existem dentro do tool `execute` (Code Mode), através de `tools.Roblox_Studio`. Exemplos válidos:

```js
// Ler um script inteiro (o parâmetro é target_file, não path):
const src = await tools.Roblox_Studio.script_read({
  studio_id: "f4086611-5482-4136-b54c-4a6a44edff81",
  target_file: "ServerScriptService.ACS_Server"
});
return src;
```

```js
// Procurar scripts por nome:
const hits = await tools.Roblox_Studio.script_search({
  studio_id: "f4086611-5482-4136-b54c-4a6a44edff81",
  query: "Remote"
});
return hits;
```

```js
// Procurar um padrão no conteúdo de todos os scripts:
const matches = await tools.Roblox_Studio.script_grep({
  studio_id: "f4086611-5482-4136-b54c-4a6a44edff81",
  pattern: "FireServer"
});
return matches;
```

```js
// Explorar a hierarquia (datamodel_type é obrigatório aqui):
const tree = await tools.Roblox_Studio.search_game_tree({
  studio_id: "f4086611-5482-4136-b54c-4a6a44edff81",
  datamodel_type: "Edit",
  path: "ReplicatedStorage",
  max_depth: 4
});
return tree;
```

```js
// Inspecionar uma instância (propriedades, atributos, filhos):
const info = await tools.Roblox_Studio.inspect_instance({
  studio_id: "f4086611-5482-4136-b54c-4a6a44edff81",
  datamodel_type: "Edit",
  path: "ReplicatedStorage.Remotes"
});
return info;
```

Dicas:
- Mensagens de erro de argumentos são informativas: se um parâmetro for rejeitado, ajuste o nome/valor e tente de novo.
- Saídas muito grandes podem ser truncadas; prefira consultas filtradas e leia scripts um a um.
- `script_read` usa caminho completo com pontos. Scripts duplicados com o mesmo caminho podem retornar múltiplos resultados: leia um representante e registre todas as cópias.
- Se uma ferramenta falhar de forma transitória, tente novamente uma vez.

## Inventário de scripts do jogo (170 no total; sua área usa apenas os listados na sua atribuição)

Os caminhos são completos, como o `script_read` espera. Muitos scripts são réplicas idênticas entre bases (ex.: `Armario-armario.Part.Script` aparece 8x, `Flag.AnimatedFlag.Animate` 2x por base). Documente o comportamento uma vez e liste todas as ocorrências.

## Template de documento de sistema

```markdown
---
tags: [sistema, <area>]
status: analisado   # analisado | parcial | desconhecido
---

# <Nome do Sistema>

## Identificação
- **Objetivo:**
- **Localização (instâncias):**
- **Arquivos/scripts envolvidos:**

## Funcionamento
- **Inicialização:**
- **Condições de execução:**
- **Estados:**
- **Eventos que alteram estado:**
- **Resultados produzidos:**

## Dependências
- **Módulos utilizados:**
- **Funções chamadas:**
- **Eventos recebidos:**
- **Eventos enviados:**
- **Dados consumidos:**
- **Dados produzidos:**

## Integrações
- **Sistemas relacionados:**
- **Como se comunicam:**
- **O que acontece se a dependência falhar:**

## Implementação
- **Funções importantes:**
- **Variáveis relevantes:**
- **Estruturas de dados:**
- **Algoritmos:**
- **Regras de negócio:**
- **Limitações conhecidas:**

## Estado
Classificação (Completo / Parcialmente implementado / Experimental / Inativo / Aparentemente abandonado / Indeterminado) e justificativa.

## Rastreabilidade
- `Caminho.Do.Script` → função/variável relevante → trecho citável (sem depender só de número de linha).

## Links
[[Documento Relacionado 1]] · [[Documento Relacionado 2]]
```

## Convenções de escrita

- Escreva em **português**.
- Título do arquivo = nome do documento; use `[[Nome do Documento]]` para links internos do Obsidian (sem pasta, sem `.md`).
- Todo documento deve terminar com seção `## Links` conectando a outros documentos da base.
- Use blocos ````mermaid```` para diagramas (fluxogramas, sequência, dependências).
- Referencie scripts e instâncias entre crases: `ServerScriptService.ACS_Server`.
- Distinga sempre: confirmado pelo código vs. inferido vs. incompleto vs. abandonado vs. desconhecido.
- Evite repetição: um documento por conceito, com links.

## Relatório final (sua mensagem de encerramento)

Ao terminar, responda com um resumo estruturado contendo:
1. Documentos criados (caminhos relativos ao vault).
2. Scripts/instâncias analisados (quantidade e lista).
3. Sistemas identificados e estado de cada um.
4. Problemas, riscos e gargalos encontrados (com gravidade).
5. Dependências externas da sua área.
6. Pontos desconhecidos ou que precisam de confirmação.
Não declare cobertura total sem evidência.
