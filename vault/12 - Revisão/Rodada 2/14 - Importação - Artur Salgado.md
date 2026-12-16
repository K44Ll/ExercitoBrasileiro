---
tags: [revisao, rodada-2, mapa-assets, importacao]
status: concluido
---

# Importação - Artur Salgado (Rodada 2)

## Resumo

A pasta `assets-3d` existe e tem **8 .glb** válidos (os 6 props citados + `luminaria-pendente.glb` e `poste-iluminacao.glb`, provavelmente da Íris) - todos pequenos, com 1 textura embutida e 432-1.772 triângulos. O bloqueio de Open Cloud **persiste**: uma única chamada GET simples voltou a falhar com `Header x-api-key has a value too long. Maximum length is 4480 characters.`, antes de qualquer checagem de escopo. Não há nenhum assetId no inventário do dono para os props (a busca de inventário só traz packages de terceiros), então o caminho viável agora é **importação manual pelo Studio** e depois verificação por script. Entreguei o checklist para o dono e o `verificar-assets.lua`, já executado em modo leitura (8× PENDENTE, 0 FAIL, nada alterado).

## Status dos findings

| ID | Gravidade | Título | Status na Rodada 2 | Evidência |
|----|-----------|--------|--------------------|-----------|
| I-01 | Alta | Pasta de assets inexistente | **RESOLVIDO** | `assets-3d` agora tem 8 `.glb` (listados abaixo) |
| I-02 | Alta | `insert_asset` não aceita caminho local | Persiste (limitação da ferramenta) | Assinatura só com `assetId` |
| I-03 | Alta | `open_cloud_invoke` inoperante | **PERSISTE** | `GET /cloud/v2/universes/10150560129` → `Header x-api-key has a value too long. Maximum length is 4480 characters.` |
| I-04 | Média | `.obj`/`.stl` não suportados | Sem efeito nesta rodada | Todos os arquivos recebidos são `.glb` |
| I-05 | Média | Import direto por Luau indisponível | Persiste | `AssetImportService` → `nil` em Edit (rechecado) |
| I-06 | Média | Diretório de upload aprovado desconhecido | Desconhecido | Não sondável; só afeta Open Cloud, não o Importador do Studio |
| I-11 | Alta | Nenhum assetId disponível para os props | **Novo** | `search_asset(scope: user, assetType: Model)` → 20 resultados, todos packages de terceiros (`thcruz`), nenhum do EB |
| I-12 | Média | MeshId ≠ assetId do Model | **Novo** | O Importador cria `MeshPart.MeshId` por malha; `insert_asset` precisa do ID do Model/pacote |
| I-13 | Info | São 8 arquivos, não 6 | **Novo** | `luminaria-pendente.glb` e `poste-iluminacao.glb` também estão na pasta |
| I-14 | Info | Arquivos dentro de todos os limites | **Novo** | 22-58,5 KB; 1-8 malhas; 432-1.772 triângulos; 1 imagem embutida cada |
| I-15 | Info | `AssetService.CreateAssetAsync` existe mas não lê disco | **Novo** | `typeof` = `function`; Luau no DataModel não tem API de leitura de arquivo local |

## Inventário dos .glb (parse do chunk JSON, somente leitura)

| Arquivo | Malhas | Triângulos | Materiais | Imagem | Dimensões inferidas (studs) | Maior lado |
|---------|--------|------------|-----------|--------|----------------------------|------------|
| `12-armario-quartel.glb` | 4 | 480 | aco_verde, ferragem, placa, porta_aco, default | 1 | 3,6 × 6,5 × 2,0 | 6,5 |
| `12-beliche-militar.glb` | 4 | 948 | colchao, aco_branco, verde_eb, borracha | 1 | 6,8 × 6,1 × 3,1 | 6,8 |
| `12-cone-transito.glb` | 3 | 850 | laranja, refletivo | 1 | 1,3 × 2,0 × 1,3 | 2,0 |
| `12-mesa-oficial.glb` | 8 | 432 | latao, detalhe_bandeira, jacaranda_escuro, jacaranda, verde_bandeira, couro_verde | 1 | 5,0 × 3,9 × 2,5 | 5,0 |
| `12-placa-unidade.glb` | 4 | 496 | amarelo, parafuso, verde_placa, branco | 1 | 4,0 × 1,5 × 0,2 | 4,0 |
| `12-poste-bandeira.glb` | 6 | 1.772 | dourado, concreto, corda, aluminio, placa | 1 | 1,3 × 10,9 × 1,4 | 10,9 |
| `luminaria-pendente.glb` | 1 | 1.474 | latao, bulbo | 1 | 3,7 × 6,0 × 3,7 | 6,0 |
| `poste-iluminacao.glb` | 1 | 828 | aco, lente | 1 | 8,4 × 26,6 × 2,4 | 26,6 |

> Dimensões em studs = accessor POSITION min/max do glTF (metros) ÷ 0,28. **Inferido:** transforms de nó foram ignoradas, então trate como referência com tolerância de ~20%, não como medida exata.

## Pipeline - status e decisão

```mermaid
flowchart LR
    A[8 .glb em assets-3d] --> B{Open Cloud?}
    B -- sim --> C[POST /assets/v1/assets]
    B -- NÃO - I-03 --> D[Importação manual<br/>Importador 3D / Gerenciador de ativos]
    C --> E[assetId]
    D --> E
    E --> F[insert_asset / LoadAsset]
    F --> G[verificar-assets.lua]
    G --> H[OK / FAIL por asset]
```

Decisão da rodada: **seguir pela importação manual** (D). O upload Open Cloud (C) fica documentado e pronto, mas bloqueado por I-03.

## Checklist - importação manual pelo dono

Curto e passo a passo; rótulos de menu podem variar com a versão do Studio.

1. **Abrir o Studio** no lugar Exército Brasileiro [EB] (já está aberto, modo Edit).
2. **Abrir o Importador 3D:** guia Início → botão de importação 3D (ou Gerenciador de ativos → Importar). Nesta sessão existem os plugins "Importar" (MeshImporter), "Gerenciador de ativos" (AssetManager) e "Caixa de ferramentas" (Toolbox).
   - Não é preciso aprovar pasta nem escopo: a importação manual é UI do Studio, fora da conexão MCP.
3. **Selecionar os 8 arquivos** de `C:\Users\Dell\ExercitoBrasileiro\assets-3d\` (`.glb`).
4. **No preview**, conferir por prop: escala (comparar com a tabela acima), orientação em pé, materiais/texturas com cor. O importador costuma chegar com escala errada (1 m = 1 stud, ~3,57× menor) - se o preview estiver pequeno, use a opção de escala do próprio importador.
5. **Importar.** O Studio envia as meshes para a conta dona (`416122579`) e insere o Model no Workspace. Isso cria assets **permanentes** (não dá para apagar via MCP depois).
6. **Organizar:** renomear cada Model com o nome exato do arquivo, **sem `.glb`** (ex.: `12-beliche-militar`), ancorar todas as partes (`Anchored = true`) e mover para a pasta `EB_Assets_Importados` dentro do Workspace. É esse caminho que o script espera (`Workspace.EB_Assets_Importados.<nome>`).
7. **Obter o assetId de cada Model:**
   - Gerenciador de ativos → localizar o item pelo nome → botão direito → copiar ID; ou
   - botão direito no Model no Explorer → "Salvar no Roblox" → publicar como Model → o ID aparece no resultado.
   - **Cuidado (I-12):** o `MeshId` de cada `MeshPart` **não** é o ID do Model. `insert_asset` precisa do ID do Model/pacote, não da malha.
8. **Me passar os IDs** no formato `12-beliche-militar → 1234567890` (um por linha), ou colar no chat.
9. Eu preencho o `MANIFEST` do script, rodo e devolvo OK/FAIL por asset (com os motivos).

> Se preferir não publicar IDs: basta deixar os Models na pasta staging com os nomes certos - o script verifica por caminho sem precisar de assetId. Os IDs só são necessários para re-inserção automática futura.

## Script de verificação

Arquivo: `vault\12 - Revisão\Rodada 2\scripts\verificar-assets.lua`

O que ele faz, por asset do `MANIFEST`:
- Localiza a instância pelo caminho (`Workspace.EB_Assets_Importados.<nome>`) ou, se autorizado e com `assetId` preenchido, insere via `InsertService:LoadAsset` (equivalente Luau do `insert_asset` do MCP).
- Conta `MeshPart`s, quantas estão texturizadas (`SurfaceAppearance.ColorMap` ou `TextureID`) e quantas `BasePart`s estão desancoradas.
- Mede o bounding box em studs e compara com o esperado: maior dimensão (tolerância 15%) e eixo a eixo (20%), sinalizando possível rotação/deitado quando as dimensões ordenadas batem mas o Y diverge. Reporta o **fator de escala sugerido** (ex.: 3,57).
- Devolve `status = OK | FAIL | PENDENTE`, `motivos`, `avisos` e `info` por asset, mais um resumo.

Segurança: `CONFIG.permitirInsercao = false` por padrão - o script não altera nada. Só insere (e chama `ChangeHistoryService:SetWaypoint`) se essa flag for ligada em rodada de correção autorizada.

**Execução nesta rodada (via `execute_luau`, Edit, somente leitura):**

```json
{ "resumo": { "OK": 0, "FAIL": 0, "PENDENTE": 8 }, "modoInsercao": false }
```

Todos os 8 retornaram `PENDENTE` com motivo `sem assetId e sem instância no DataModel` - nada foi inserido ou alterado.

Uso futuro, junto com o insert via MCP:

```js
// rodada de correção, com autorização:
const ins = await tools.Roblox_Studio.insert_asset({
  studio_id: "f4086611-5482-4136-b54c-4a6a44edff81",
  assetId: "<id>", assetType: "Model", assetName: "12-beliche-militar",
  parentPath: "game.Workspace.EB_Assets_Importados"
});
const check = await tools.Roblox_Studio.execute_luau({
  studio_id: "f4086611-5482-4136-b54c-4a6a44edff81",
  datamodel_type: "Edit",
  code: "<conteúdo de verificar-assets.lua com o MANIFEST preenchido>"
});
```

## Alternativas sem Open Cloud - viabilidade

| Alternativa | Viável? | Prós | Contras |
|-------------|---------|------|---------|
| **Importação manual** (Importador 3D / Gerenciador de ativos) | **Sim, agora** | Único caminho disponível; aceita glb/obj/stl; preview e ajuste de escala; não depende de MCP Permissions | Manual e feita pelo dono; cria assets permanentes; IDs coletados à mão |
| **`insert_asset` com assetId existente** | **Parcial** | Direto e rápido; funciona bem após a importação manual | Só se o asset já existir - o inventário atual não tem os props (I-11) |
| **`InsertService:LoadAsset` via Luau** | Parcial | Scriptável; permite inserir e verificar na mesma execução | Também exige assetId já existente; requer acesso à API no Studio |
| **`generate_mesh`** (recriar a partir de render da Sculta como referência) | Não recomendado | Sem upload manual; gera malha texturizada no próprio Studio | É recriação por IA, não o asset real: perde geometria exata, UVs, splits de malha e nomes de material; não determinístico; também cria asset permanente |
| **`generate_procedural_model`** | Não recomendado | Local, paramétrico, sem upload | Ignora os .glb; menos detalhe; muitas partes primitivas |
| **`AssetImportService` via `execute_luau`** | **Não** | - | Retorna `nil` no DataModel Edit (I-05); a API só existe no contexto do plugin Importador |
| **`AssetService:CreateAssetAsync` via Luau** | **Não** para arquivo local | API existe (`function`) | Luau no DataModel não tem acesso a arquivo local; precisaria de um `Content` já publicado |
| **`upload_image`** | Não para 3D | Aceita caminho local | Só imagens (png/jpg/etc.), não modelos |

## Inventário revisado

- Arquivos: 8 `.glb` em `assets-3d` lidos (chunk JSON do GLB via PowerShell, somente leitura).
- Ferramentas: `open_cloud_invoke` (1 GET simples nesta rodada), `search_asset` (inventário do usuário, Model), `execute_luau` (reflexão de serviços/APIs; execução do script de verificação), `search` no catálogo (`mesh`, `generate`, `sculta`), `list_plugin_actions`, `list_roblox_studios` (rodada anterior).
- Documentos: docs oficiais de Assets (`features/assets.md`, `usage-assets.md`), skills `rbx-import-asset`, `rbx-open-cloud-usage`, `rbx-permissions`.
- Nada foi importado, inserido, editado ou salvo no jogo; nenhum arquivo fora da minha área foi tocado.

## Erros na documentação existente

- Nenhum erro novo nos documentos 00-11. Observação: ainda não há documento de pipeline de assets no vault; a única referência é a linha da `Equipe de Revisão` ("upload glb → asset id → inserir no mapa"), que continua correta como intenção, mas hoje está bloqueada no passo de upload.

## Perguntas em aberto

1. O dono pode rodar a importação manual agora? (é o único caminho viável nesta rodada)
2. Prefere publicar um Model por prop (gera assetId) ou deixar só no staging com nome correto?
3. O erro de token do `open_cloud_invoke` será corrigido pelo coordenador? Sem isso não há sondagem de escopos nem upload.
4. `luminaria-pendente.glb` e `poste-iluminacao.glb` são da Íris e entram no mesmo pacote de importação?

## Links

[[Home]] · [[Equipe de Revisão]] · [[Manual da Revisão]] · [[03 - Arquitetura - Beatriz Vasconcelos]]
