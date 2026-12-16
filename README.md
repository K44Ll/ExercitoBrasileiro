# Exército Brasileiro [EB] - Documentação Técnica

Base de conhecimento em Obsidian sobre o jogo Roblox **Exército Brasileiro [EB]** (placeId `121821352024962`), produzida por engenharia reversa do DataModel aberto no Roblox Studio.

- A documentação fica em [`vault/`](vault/) - abra essa pasta como vault no Obsidian.
- O ponto de entrada é [`vault/00 - Índice/Home.md`](vault/00%20-%20%C3%8Dndice/Home.md).
- O mapa estrutural do projeto é [`vault/00 - Índice/Mapa do Projeto.md`](vault/00%20-%20%C3%8Dndice/Mapa%20do%20Projeto.md).

## Estrutura

```
vault/
├── 00 - Índice/          Home, mapa do projeto, glossário
├── 01 - Arquitetura/     Visão geral, inicialização, dependências, diagramas
├── 02 - Sistemas/        Um documento por sistema do jogo
├── 03 - Gameplay/        Mecânicas, progressão, regras, estados
├── 04 - Comunicação/     RemoteEvents, RemoteFunctions, protocolos
├── 05 - Dados e Persistência/
├── 06 - Interface/       HUD, menus, mobile, loading
├── 07 - Performance/
├── 08 - Segurança/
├── 09 - Código/          Catálogo de arquivos e módulos
├── 10 - Problemas e Pendências/
├── 11 - Relatórios/      Auditoria, cobertura e limitações
└── Templates/            Template de documento e brief de análise
```

## Convenções

- **Confirmado** = comprovado pela leitura do código; **inferido** = dedução; **desconhecido** = não verificável.
- Caminhos como `ServerScriptService.ACS_Server` referem-se a instâncias do DataModel do Studio.
- Diagramas usam Mermaid.

## Aviso

Este repositório contém apenas documentação. Nenhum arquivo do jogo foi modificado durante a análise.
