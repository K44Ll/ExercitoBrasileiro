---
tags: [revisao, rodada-1, mapa-assets, importacao]
status: concluido
---

# Importação - Artur Salgado

## Resumo

Rodada 1 somente leitura: investiguei o pipeline viável para trazer os assets 3D do Tomás/Íris para o jogo. Três bloqueios reais foram confirmados neste ambiente: (1) a pasta `C:\Users\Dell\ExercitoBrasileiro\assets-3d\` **não existe** e não há nenhum `.glb/.gltf/.obj/.stl/.fbx` no workspace; (2) `insert_asset` só aceita **asset ID numérico**, nunca caminho local; (3) `open_cloud_invoke` está inoperante nesta sessão: toda chamada falha com `Header x-api-key has a value too long. Maximum length is 4480 characters.` antes de chegar ao endpoint. O caminho técnico correto (upload Open Cloud → operation → asset ID → `insert_asset`) está documentado abaixo com comandos exatos, mas só roda depois de resolver esses bloqueios. Plano B: importação manual pelo Importador do Studio (`.obj/.stl` só entram por ele, aliás).

## Findings

| ID | Gravidade | Título | Local | Evidência | Impacto | Correção proposta |
|----|-----------|--------|-------|-----------|---------|-------------------|
| I-01 | Alta | Pasta de assets inexistente | `C:\Users\Dell\ExercitoBrasileiro\assets-3d\` | `read` da pasta retorna `File not found`; `glob **/*.{glb,gltf,obj,stl,fbx}` no workspace retorna "No files found" | Não há o que importar: o pipeline não tem entrada | Confirmar com o coordenador o caminho real dos arquivos (a pasta pode ser criada depois por Tomás/Íris) |
| I-02 | Alta | `insert_asset` não aceita caminho local | `tools.Roblox_Studio.insert_asset` | Assinatura: `assetId: string` (ID numérico), `assetType?`, `parentPath?` — não há parâmetro de arquivo/caminho | Arquivo local não pode ser inserido direto no DataModel por esta ferramenta | Sempre passar por upload (Open Cloud ou Importador do Studio) e inserir pelo ID resultante |
| I-03 | Alta | `open_cloud_invoke` inoperante nesta sessão | `tools.Roblox_Studio.open_cloud_invoke` | 3 chamadas GET (inclusive `/cloud-authentication/v1/scopes?locale=en_US`, que não exige escopo) falham com `Header x-api-key has a value too long. Maximum length is 4480 characters.` | Upload por Open Cloud impossível agora; também impossível sondar se `asset:read`/`asset:write` estão concedidos (status dos escopos: **Desconhecido**) | Reportar ao coordenador/usuário: é problema de configuração da conexão MCP (token), não de escopo. Corrigir a conexão antes de qualquer upload |
| I-04 | Média | `.obj` e `.stl` não são aceitos pela Assets API | `POST /assets/v1/assets` (docs `usage-assets.md`) | Tipos aceitos para Model: `.fbx`, `.gltf`, `.glb`, `.rbxm`, `.rbxmx`; `.obj`/`.stl` não aparecem em nenhuma linha da tabela | Os formatos citados na tarefa não sobem como Model | Converter `.obj/.stl` para `.glb` (preferido) ou `.fbx` no Blender antes do upload; ou usar o Importador do Studio, que lê esses formatos |
| I-05 | Média | Import direto por Luau não está disponível | `execute_luau` no DataModel Edit | `pcall(game.GetService, game, "AssetImportService")` retorna `nil`; `AssetService`/`InsertService` existem | Não dá para importar arquivo local via script nesta sessão | Usar a UI do Importador (plugin "Importar"/MeshImporter) ou Open Cloud |
| I-06 | Média | Diretório de upload aprovado desconhecido | MCP Permissions (Assistant Settings) | Nenhuma ferramenta lista os diretórios aprovados (confirmado nas descrições de `open_cloud_invoke` e na skill `rbx-permissions`) | Mesmo com Open Cloud funcionando, o arquivo pode ser recusado | Pedir ao usuário para aprovar `C:\Users\Dell\ExercitoBrasileiro\assets-3d` (ou a pasta que for usada) em Assistant Settings → MCP Permissions |
| I-07 | Info | Única ferramenta que aceita caminho local é `upload_image` | `tools.Roblox_Studio.upload_image` | Assinatura: `imagePaths: Array<string>` | Serve só para imagens, não para modelos 3D | Não reutilizável para glb/obj; registrar para não se enganar |
| I-08 | Info | Upload de Mesh puro é restrito | `POST /assets/v1/assets` (docs) | Linha Mesh: "Only content downloaded from Asset delivery API is accepted... use Importer to import meshes instead" | Meshes do Tomás/Íris vão como **Model** (glb/fbx), não como Mesh | Upload com `assetType: "Model"` |
| I-09 | Info | Modelos sobem como package | docs `usage-assets.md` + skill `rbx-import-asset` | "Will be uploaded as packages"; `insert_asset` pode retornar `isPackage: true` | Correções feitas na cópia inserida não voltam para o asset original | Documentar que reparos são locais; republicar como nova versão só com aval do dono |
| I-10 | Info | Uploads são permanentes e não podem ser apagados via MCP | skill `rbx-import-asset` | "Open Cloud can't archive or delete Model or Image assets; only the Creator Dashboard can" | Retry cego gera assets duplicados permanentes | Nunca reenviar o mesmo arquivo após estado pendente; consentimento do dono antes do primeiro upload |

## Pipeline de importação (proposta)

```mermaid
flowchart LR
    A[Tomás/Íris exportam<br/>glb / obj / stl] --> B{Formato}
    B -- glb/fbx --> D[Pasta aprovada]
    B -- obj/stl --> C[Converter no Blender<br/>para glb]
    C --> D
    D --> E[POST /assets/v1/assets<br/>open_cloud_invoke]
    E --> F[GET /assets/v1/operations/&lt;id&gt;<br/>poll até done]
    F --> G{moderationState}
    G -- Approved --> H[insert_asset<br/>assetId + parentPath]
    G -- Reviewing --> F
    G -- Rejected --> X[Parar e reportar]
    H --> I[Verificação in-game<br/>execute_luau somente leitura]
```

### Etapa 0 - Conversão (se necessário)

Só `.fbx`, `.gltf`, `.glb`, `.rbxm`, `.rbxmx` sobem como Model (I-04). Para `.obj/.stl`:

- Abrir no Blender, aplicar escala em metros, exportar **glb** (preferido: arquivo único com texturas embutidas) em `C:\Users\Dell\ExercitoBrasileiro\assets-3d\`.
- Nomear malhas e materiais de forma única (a verificação casa por nome).

### Etapa 1 - Upload via Open Cloud (quando I-03 e I-06 estiverem resolvidos)

Pré-requisito de consentimento: o upload cria um asset **permanente** na conta do usuário `416122579` (dono do lugar, confirmado por `game.CreatorId` e `StudioService:GetUserId()`). Pedir aval do dono antes.

```js
// 1) upload (multipart com arquivo local)
const op = await tools.Roblox_Studio.open_cloud_invoke({
  studio_id: "f4086611-5482-4136-b54c-4a6a44edff81",
  method: "POST",
  endpoint: "/assets/v1/assets",
  body: JSON.stringify({
    request: {
      assetType: "Model",
      displayName: "<nome do prop>",
      description: "<descrição>",
      creationContext: { creator: { userId: "416122579" } }
    }
  }),
  files: [{ name: "fileContent", path: "C:\\Users\\Dell\\ExercitoBrasileiro\\assets-3d\\<arquivo>.glb" }],
  scopes: ["asset:read", "asset:write"]
});

// 2) poll da operação (a cada 3-5 s)
const status = await tools.Roblox_Studio.open_cloud_invoke({
  studio_id: "f4086611-5482-4136-b54c-4a6a44edff81",
  method: "GET",
  endpoint: "/assets/v1/operations/<operationId>",
  scopes: ["asset:read"]
});

// 3) se moderationState estiver pendente, checar o asset
const asset = await tools.Roblox_Studio.open_cloud_invoke({
  studio_id: "f4086611-5482-4136-b54c-4a6a44edff81",
  method: "GET",
  endpoint: "/assets/v1/assets/<assetId>",
  scopes: ["asset:read"]
});
```

Limites: 1 asset por chamada, até 20 MB por arquivo, até 5 arquivos por chamada; `POST /assets/v1/assets` limitado a 120/min.

### Etapa 2 - Inserção no jogo

```js
await tools.Roblox_Studio.insert_asset({
  studio_id: "f4086611-5482-4136-b54c-4a6a44edff81",
  assetId: "<assetId numérico>",
  assetType: "Model",
  assetName: "<nome>",
  parentPath: "game.Workspace.<pasta de destino>"
});
```

Guardar o `tag` ou `insertedInstances[1].fullPath` retornado: é o identificador confiável do modelo (nomes se repetem no lugar).

## Pré-requisitos

| # | Pré-requisito | Estado |
|---|---------------|--------|
| P-01 | Arquivos `.glb` (ou convertíveis) em pasta local | **Faltando** - `assets-3d` não existe (I-01) |
| P-02 | Pasta dos arquivos aprovada em MCP Permissions | **Desconhecido** - não sondável por ferramenta (I-06) |
| P-03 | Escopos `asset:read` + `asset:write` concedidos | **Desconhecido** - probe bloqueado por I-03 |
| P-04 | `open_cloud_invoke` funcional (token dentro do limite de header) | **Faltando** - falha em todas as chamadas (I-03) |
| P-05 | Consentimento do dono para criar assets permanentes | **Pendente** - perguntar antes do primeiro upload |
| P-06 | Conexão com o Studio `f4086611-...` (Edit) | **OK** - `list_roblox_studios` retorna o lugar aberto, universeId 10150560129, placeId 121821352024962 |
| P-07 | Dimensão/contagem de triângulos dentro dos limites do Roblox | **Desconhecido** - sem arquivos para medir |

## Verificação pós-importação

Executar em `execute_luau` (Edit, somente leitura) depois de cada inserção:

```lua
-- 1) geometria e texturas
local model = game.Workspace:FindFirstChild("<nome>", true)
local meshes, textured, unanchored = 0, 0, 0
for _, d in model:GetDescendants() do
    if d:IsA("MeshPart") then
        meshes += 1
        local sa = d:FindFirstChildWhichIsA("SurfaceAppearance")
        if (sa and sa.ColorMap ~= "") or d.TextureID ~= "" then textured += 1 end
    end
    if d:IsA("BasePart") and not d.Anchored then unanchored += 1 end
end
return { meshes = meshes, textured = textured, unanchored = unanchored }
```

```lua
-- 2) escala: comparar com a expectativa (metros / 0.28 = studs)
local _, size = model:GetBoundingBox()
return { sizeStuds = size }
```

Critérios de aceite:
- Nº de `MeshPart` = nº de objetos de malha do arquivo de origem.
- Cada parte com material texturizado tem `ColorMap` ou `TextureID` não vazio (o importador costuma perder textura/cor).
- Altura em studs ≈ altura em metros ÷ 0,28 (GLB em metros costuma chegar 3,57× menor; FBX em cm 28× maior).
- Todas as `BasePart` ancoradas (importadas vêm desancoradas).
- Orientação conferida por uma feição assimétrica conhecida (não pelo pivot).
- Registro do asset ID criado e do caminho da instância no relatório da rodada.

## Plano B - se o caminho local/Open Cloud não estiver disponível

1. **Importador do Studio (manual, pelo usuário):** o plugin existe nesta sessão (`list_plugin_actions` lista `MeshImporter` como "Importar", `AssetManager` como "Gerenciador de ativos" e `Toolbox` como "Caixa de ferramentas"). O usuário abre Importador, arrasta o `.glb/.obj/.stl`, ajusta escala, e o Studio sobe as meshes automaticamente; o asset ID fica no Gerenciador de ativos.
2. Depois disso, eu sigo o fluxo por ID: `insert_asset` com o ID gerado + verificação in-game acima. O snapshot/consentimento dos assets permanentes continua valendo.
3. **Luau/AssetImportService:** não viável nesta sessão (I-05).

## Inventário revisado

- Ferramentas do servidor `Roblox_Studio` inspecionadas: `insert_asset`, `search_asset`, `open_cloud_invoke`, `http_get`, `execute_luau`, `list_plugin_actions`, `list_roblox_studios`, `get_roblox_skill`.
- Skills Roblox carregadas: `rbx-import-asset`, `rbx-open-cloud-usage`, `rbx-permissions`; skills do projeto: `roblox-open-cloud`, `roblox-tooling`.
- Documentação oficial lida: `create.roblox.com/docs/cloud/llms.txt`, `/cloud/reference/features/assets.md`, `/cloud/guides/usage-assets.md`.
- Sondagens executadas (somente leitura, nada alterado): 3 GETs via `open_cloud_invoke` (2× `/cloud/v2/universes/10150560129`, 1× `/cloud-authentication/v1/scopes?locale=en_US`) - todos falharam por I-03; 2 consultas Luau puras (`game.GameId`/`PlaceId`/creator; disponibilidade de serviços).
- Sistema de arquivos: `read` de `assets-3d` (inexistente); `glob` de `glb/gltf/obj/stl/fbx` no workspace (nenhum arquivo).
- Scripts lidos: 0 (não se aplica à minha área); snapshot em `game-source/`: não se aplica.
- Documentos do vault revisados: `Manual da Revisão`, `Equipe de Revisão`, `Brief de Análise`.
- Nada foi importado, inserido, editado ou salvo no jogo.

## Erros na documentação existente

- Nenhum erro factual encontrado nos documentos 00-11 sobre importação (não há documentação de pipeline de assets ainda).
- Observação: o Brief de Análise lista as ferramentas permitidas e não menciona `open_cloud_invoke` nem `http_get`; são ferramentas de leitura/documentação usadas nesta investigação sem tocar no DataModel.

## Perguntas em aberto

1. Onde estão os arquivos exportados por Tomás/Íris? `C:\Users\Dell\ExercitoBrasileiro\assets-3d\` não existe neste momento.
2. A pasta de upload está aprovada em Assistant Settings → MCP Permissions?
3. `asset:read`/`asset:write` estão ligados? (Não foi possível sondar por causa do erro de token.)
4. O erro de token do `open_cloud_invoke` é conhecido? Pode ser corrigido antes da Rodada 2?
5. Quem converte `.obj/.stl` para `.glb` - Tomás/Íris no Blender ou eu depois de receber os arquivos?
6. O dono autoriza a criação de assets permanentes na conta 416122579? (Não há como apagá-los via MCP depois.)

## Links

[[Home]] · [[Equipe de Revisão]] · [[Manual da Revisão]] · [[03 - Arquitetura - Beatriz Vasconcelos]]
