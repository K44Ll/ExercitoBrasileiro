# Exército Brasileiro [EB] - Base de Conhecimento

Documentação técnica completa do jogo Roblox **Exército Brasileiro [EB]**, reconstruída por engenharia reversa direto do DataModel aberto no Roblox Studio (placeId `121821352024962`).

## Comece por aqui

- [[Mapa do Projeto]] - visão estrutural do jogo e do que existe onde
- [[Visão Geral]] - arquitetura em alto nível
- [[Inicialização]] - como o servidor e o cliente sobem
- [[Catálogo de Arquivos]] - inventário dos 170 scripts
- [[Glossário]] - termos do domínio (EB, BAC, CIE, FE, PE, ACS...)

## Seções

### Arquitetura
[[Visão Geral]] · [[Inicialização]] · [[Cliente e Servidor]] · [[Fluxo de Dados]] · [[Dependências]] · [[Arquitetura Geral]] · [[Comunicação Cliente-Servidor]] · [[Mundo]]

### Sistemas
[[ACS Framework]] · [[ACS - Servidor]] · [[ACS - Cliente]] · [[ACS - HUD]] · [[ACS - Armas e Modelos]] · [[Economia]] · [[Administração]] · [[Loja e Gamepasses]] · [[Códigos e Recompensas]] · [[Armário]] · [[Prancheta]] · [[Recrutamento]] · [[Prisão]] · [[Segurar]] · [[KillLog e Billboard]] · [[Private Server]] · [[Rádio]] · [[Som e Áudio]] · [[Heist Joalheria]] · [[Torres]] · [[Viagem Rápida]] · [[Portas e Interações do Mundo]] · [[Parkour e Obby]] · [[PIX]]

### Gameplay
[[Combate]] · [[Progressão]] · [[Regras]] · [[Estados]]

### Comunicação
[[RemoteEvents]] · [[RemoteFunctions]] · [[Eventos Internos]] · [[Protocolos]]

### Dados e Persistência
[[DataStores]] · [[Salvamento e Carregamento]] · [[API de Patentes (eb-bot)]]

### Interface
[[HUD]] · [[Menus]] · [[Configurações]] · [[Mobile]] · [[Loading]] · [[Fluxos de Interface]]

### Performance
[[Análise Geral]] · [[Gargalos]] · [[Recomendações]]

### Segurança
[[Autoridade do Servidor]] · [[Validações]] · [[Vulnerabilidades Potenciais]]

### Problemas e Pendências
[[Bugs Identificados]] · [[Sistemas Incompletos]] · [[Dívidas Técnicas]]

### Relatórios
[[Auditoria Completa]] · [[Cobertura da Análise]] · [[Limitações da Investigação]] · [[Confirmações em Runtime]]

### Revisão e Anti-Cheat
[[Equipe de Revisão]] · [[Manual da Revisão]] · [[Manual da Equipe]]

### Redesign de UI e EB Evolution
[[Brief do Redesign]] · [[Brief da Operacao]] · [[Estado Final da Revisão]] · [[Riscos Aceitos]]

## Identificação do jogo

| Campo | Valor |
|---|---|
| Nome no Studio | Exército Brasileiro [EB] (DataModel: `Place1`) |
| Place ID | 121821352024962 |
| Máximo de jogadores | 60 |
| StreamingEnabled | true |
| Times | [C] Civil, [PR] Praças, [OF] Oficiais, [GD] Graduados, [BAC] Comandos, [FE] Forças Especiais, [CIE] Centro de Inteligência do Exército, [PE] Polícia do Exército |

## Convenções desta base

- `Caminho.Do.Script` referencia uma instância do DataModel do Studio.
- **Confirmado** = comportamento comprovado pela leitura do código; **inferido** = dedução; **desconhecido** = não foi possível verificar.
- Os diagramas usam Mermaid e aparecem inline nos documentos ou em `01 - Arquitetura/Diagramas`.
- Documentação gerada em 2026-12-16 a partir do estado atual do jogo no Studio; pode divergir de versões publicadas.

## Vault e versionamento

- Repositório privado: [K44Ll/ExercitoBrasileiro](https://github.com/K44Ll/ExercitoBrasileiro)
- Vault local: `C:\Users\Dell\ExercitoBrasileiro\vault`
